import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:logging/logging.dart';
import 'package:opennutritracker/core/utils/app_const.dart';
import 'package:opennutritracker/core/utils/app_locale.dart';
import 'package:opennutritracker/core/utils/off_const.dart';
import 'package:opennutritracker/core/utils/ont_http_client.dart';
import 'package:opennutritracker/core/utils/retry_util.dart';
import 'package:opennutritracker/core/utils/supported_language.dart';
import 'package:opennutritracker/features/add_meal/data/dto/off/off_product_dto.dart';
import 'package:opennutritracker/features/add_meal/data/dto/off/off_product_response_dto.dart';
import 'package:opennutritracker/features/add_meal/data/dto/off/off_word_response_dto.dart';
import 'package:opennutritracker/features/scanner/data/off_unavailable_exception.dart';
import 'package:opennutritracker/features/scanner/data/product_not_found_exception.dart';
import 'package:sentry_flutter/sentry_flutter.dart';

class OFFDataSource {
  static const _timeoutDuration = Duration(seconds: 60);

  /// A scan waits on this, so it gives up on a silent connection far sooner
  /// than a search does; the retries cover a slow patch.
  static const _barcodeTimeout = Duration(seconds: 15);

  /// The longest pause between barcode retries, whatever the server asks for.
  static const _maxBarcodeRetryDelay = Duration(seconds: 10);

  /// How long to skip Search-a-licious after a failure before probing it
  /// again. Its outages historically last hours, and every probe of a dead
  /// service costs the user a ~2 s wait before the fallback kicks in — so
  /// during the cooldown searches go straight to the classic API.
  static const _salCooldown = Duration(minutes: 5);

  final log = Logger('OFFDataSource');

  /// Injectable for tests; production uses a fresh client per call, matching
  /// the previous behaviour.
  final http.Client Function() _clientFactory;

  /// Injectable clock for testing the Search-a-licious cooldown.
  final DateTime Function() _now;

  /// End of the current Search-a-licious cooldown, null when the service
  /// is considered healthy. Instance state — the data source is a locator
  /// singleton, so the breaker spans searches.
  DateTime? _skipSalUntil;

  OFFDataSource({
    http.Client Function()? clientFactory,
    DateTime Function()? now,
  }) : _clientFactory = clientFactory ?? http.Client.new,
       _now = now ?? DateTime.now;

  /// The app's language as a Search-a-licious relevance context, always with
  /// English appended as a fallback so non-English locales still match the
  /// large English-only slice of the catalogue.
  String _searchLangs() {
    final lang = SupportedLanguage.fromCode(AppLocale.localeName).name;
    return lang == 'en' ? 'en' : '$lang,en';
  }

  Future<OFFWordResponseDTO> fetchSearchWordResults(String searchString) async {
    try {
      return await withRetry(() async {
        // Search-a-licious runs on its own infrastructure and goes down
        // independently of the main OFF site — its 502s can last hours.
        // After a failure the circuit breaker sends searches straight to
        // the classic API for [_salCooldown] instead of paying the dead
        // round-trip on every keystroke, then probes again.
        final skipUntil = _skipSalUntil;
        final salInCooldown = skipUntil != null && _now().isBefore(skipUntil);
        if (!salInCooldown) {
          try {
            final result = await _fetchWordResults(
              OFFConst.getOffWordSearchUrl(searchString, langs: _searchLangs()),
            );
            _skipSalUntil = null;
            return result;
          } catch (error) {
            _skipSalUntil = _now().add(_salCooldown);
            log.warning(
              'Search-a-licious failed ($error); using the classic OFF '
              'search API for the next ${_salCooldown.inMinutes} minutes',
            );
          }
        }
        return await _fetchWordResults(
          OFFConst.getOffLegacyWordSearchUrl(searchString),
        );
      });
    } catch (exception, stacktrace) {
      log.severe('Exception while getting OFF word search $exception');
      Sentry.captureException(exception, stackTrace: stacktrace);
      return Future.error(exception);
    }
  }

  /// The products a search expression finds, for when the words alone find
  /// few. Only Search-a-licious understands one, so nothing is asked while it
  /// is down.
  Future<List<OFFProductDTO>> fetchExpression(String? expression) async {
    final skipUntil = _skipSalUntil;
    if (expression == null ||
        (skipUntil != null && _now().isBefore(skipUntil))) {
      return const [];
    }
    try {
      final result = await _fetchWordResults(
        OFFConst.getOffWordSearchUrl(expression, langs: _searchLangs()),
      );
      return result.products;
    } catch (error) {
      log.warning('Widened Open Food Facts search failed: $error');
      return const [];
    }
  }

  /// The nutrition and countries of [codes], best match first, by code. Open
  /// Food Facts' search index carries neither for most products, though their
  /// pages do. A code missing from the answer could not be looked up.
  ///
  /// One request answers for all of them, but the main site turns that kind
  /// away in patches. Its product pages hold up, so then the first few are
  /// read one by one: few enough to stay well inside what it allows.
  Future<Map<String, OFFProductDTO>> fetchDetails(List<String> codes) async {
    final unknown = [
      for (final c in codes)
        if (!_details.containsKey(c)) c,
    ];
    if (unknown.isNotEmpty && !await _fetchDetailsTogether(unknown)) {
      final few = unknown.take(_singleLookups).toList();
      final deadline = _now().add(_detailsTimeout);
      for (var i = 0; i < few.length; i += _atOnce) {
        if (_now().isAfter(deadline)) break;
        final answers = await Future.wait(
          few.skip(i).take(_atOnce).map(_fetchDetail),
        );
        // Not one answer: the site is down, so the rest would fail as well.
        if (!answers.contains(true)) break;
      }
    }
    while (_details.length > _detailsMax) {
      _details.remove(_details.keys.first);
    }
    return {for (final c in codes) c: ?_details[c]};
  }

  Future<bool> _fetchDetailsTogether(List<String> codes) async {
    final skipUntil = _skipTogetherUntil;
    if (skipUntil != null && _now().isBefore(skipUntil)) return false;
    final body = await _getJson(OFFConst.getOffDetailsUri(codes));
    final products = body?['products'];
    if (products is! List) {
      _skipTogetherUntil = _now().add(_salCooldown);
      return false;
    }
    for (final p in products) {
      _remember(p);
    }
    return true;
  }

  Future<bool> _fetchDetail(String code) async {
    final body = await _getJson(OFFConst.getOffDetailUri(code));
    if (body == null) return false;
    _remember(body['product']);
    return true;
  }

  void _remember(Object? json) {
    if (json is! Map<String, dynamic>) return;
    try {
      final dto = OFFProductDTO.fromJson(json);
      if (dto.code case final code?) _details[code] = dto;
    } catch (error) {
      log.warning('Unreadable Open Food Facts product: $error');
    }
  }

  Future<Map<String, dynamic>?> _getJson(Uri uri) async {
    try {
      final client = ONTHttpClient(
        await AppConst.getUserAgentString(),
        _clientFactory(),
      );
      final response = await client.get(uri).timeout(_detailsTimeout);
      if (response.statusCode == OFFConst.offHttpSuccessCode) {
        return jsonDecode(response.body) as Map<String, dynamic>;
      }
      log.warning('Open Food Facts details: HTTP ${response.statusCode}');
    } catch (error) {
      log.warning('Open Food Facts details failed: $error');
    }
    return null;
  }

  static const _detailsTimeout = Duration(seconds: 5);
  static const _singleLookups = 10;
  static const _atOnce = 5;
  static const _detailsMax = 1000;

  /// What was looked up this session.
  final Map<String, OFFProductDTO> _details = {};
  DateTime? _skipTogetherUntil;

  Future<OFFWordResponseDTO> _fetchWordResults(Uri searchUrl) async {
    final userAgentString = await AppConst.getUserAgentString();
    final httpClient = ONTHttpClient(userAgentString, _clientFactory());
    final response = await httpClient.get(searchUrl).timeout(_timeoutDuration);
    log.fine('Fetching OFF results from: $searchUrl');
    if (response.statusCode == OFFConst.offHttpSuccessCode) {
      final wordResponse = OFFWordResponseDTO.fromJson(
        jsonDecode(response.body),
      );
      log.fine('Successful response from OFF');
      return wordResponse;
    }
    log.warning('Failed OFF call: ${response.statusCode}');
    throw Exception('OFF HTTP ${response.statusCode}');
  }

  Future<OFFProductResponseDTO> fetchBarcodeResults(String barcode) async {
    try {
      return await withRetry(
        () async {
          final searchUrl = OFFConst.getOffBarcodeSearchUri(barcode);
          final userAgentString = await AppConst.getUserAgentString();
          final httpClient = ONTHttpClient(userAgentString, _clientFactory());
          final response = await httpClient
              .get(searchUrl)
              .timeout(_barcodeTimeout);
          log.fine('Fetching OFF result from: $searchUrl');
          if (response.statusCode == OFFConst.offHttpSuccessCode) {
            final productResponse = OFFProductResponseDTO.fromJson(
              jsonDecode(response.body),
            );
            log.fine('Successful response from OFF');
            return productResponse;
          } else if (response.statusCode == OFFConst.offProductNotFoundCode) {
            log.warning('404 OFF Product not found');
            throw ProductNotFoundException();
          } else if (OffUnavailableException.isUnavailable(
            response.statusCode,
          )) {
            log.warning('OFF busy or down: ${response.statusCode}');
            throw OffUnavailableException(
              response.statusCode,
              retryAfter: OffUnavailableException.parseRetryAfter(
                response.headers['retry-after'],
              ),
            );
          }
          log.warning('Failed OFF call: ${response.statusCode}');
          throw Exception('OFF HTTP ${response.statusCode}');
        },
        shouldRetry: (e) => e is! ProductNotFoundException,
        // A rate limit needs a real pause, not the 1 s default: go by what the
        // server asked for, capped so a scan never hangs for long.
        delayFor: (error, attempt) {
          if (error is OffUnavailableException) {
            final asked = error.retryAfter ?? Duration(seconds: 2 << attempt);
            return asked > _maxBarcodeRetryDelay
                ? _maxBarcodeRetryDelay
                : asked;
          }
          return Duration(seconds: 1 << attempt);
        },
      );
    } catch (exception, stacktrace) {
      log.severe('Exception while getting OFF barcode search $exception');
      Sentry.captureException(exception, stackTrace: stacktrace);
      return Future.error(exception);
    }
  }
}
