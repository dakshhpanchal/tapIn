import 'dart:io';

import 'package:collection/collection.dart';
import 'package:logging/logging.dart';
import 'package:opennutritracker/core/utils/off_country.dart';
import 'package:opennutritracker/features/add_meal/data/data_sources/off_data_source.dart';
import 'package:opennutritracker/features/add_meal/data/dto/off/off_product_dto.dart';
import 'package:opennutritracker/features/add_meal/data/local_food/food_region.dart';
import 'package:opennutritracker/features/add_meal/domain/search/food_words.dart';
import 'package:opennutritracker/features/add_meal/domain/search/search_ranking.dart';
import 'package:opennutritracker/features/add_meal/data/data_sources/sp_food_data_source.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_entity.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_portion_entity.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_nutriments_entity.dart';
import 'package:sentry_flutter/sentry_flutter.dart';

class ProductsRepository {
  static final _log = Logger('ProductsRepository');

  // Number of re-ranked OFF results to surface from the larger relevance pool.
  static const _searchResultLimit = 25;

  // Reciprocal-rank-fusion constant. Lower values let relevance dominate (keeps
  // specific multi-word queries sharp); higher values let popularity dominate.
  // 10 keeps exact matches near the top while floating popular, well-maintained
  // products up and sinking sparse/duplicate entries — validated across brand
  // ("nutella"), descriptive ("oat milk", "greek yogurt") and specific queries.
  static const _rankFusionK = 10;

  // Soft multiplier applied to the fused score of products sold in the user's
  // country. 1.3 lifts locally-available products a clear notch without burying
  // a much more popular/relevant global match — non-local products still
  // appear, just lower. Tuned against live results for a GB user.
  static const _localCountryBoost = 1.3;

  final OFFDataSource _offDataSource;
  final SpFoodDataSource _spBackendDataSource;

  /// The user's country, as an ISO code.
  final String? Function() _region;

  ProductsRepository(
    this._offDataSource,
    this._spBackendDataSource, {
    String? Function()? region,
  }) : _region = region ?? FoodRegion.current;

  Future<List<MealEntity>> getOFFProductsByString(String searchString) async {
    final (worldwide, here) = await (
      _offDataSource.fetchSearchWordResults(searchString),
      _offDataSource.fetchExpression(countryQuery(searchString, _countryTag)),
    ).wait;
    final local = {for (final p in here) p.code};
    var products = [
      ...here,
      for (final p in worldwide.products)
        if (!local.contains(p.code)) p,
    ];
    Future<void> widen(String? expression) async {
      final codes = {for (final p in products) p.code};
      products = [
        ...products,
        for (final p in await _offDataSource.fetchExpression(expression))
          if (codes.add(p.code)) p,
      ];
    }

    // What a product is need not be in its name: Amul Gold is filed under
    // "Full cream milk". And when hardly any has every word, those with most
    // of them are better than nothing.
    if (products.length < _someResults) await widen(labelQuery(searchString));
    if (products.length < _fewResults) await widen(relaxedQuery(searchString));
    products = await _fillIn(products, searchString);

    // The API returns hits in relevance order. Keep that as the relevance
    // signal, drop items without nutriments or that fail plausibility, then
    // re-rank by fusing relevance position with OFF's popularity_key so
    // popular, well-maintained products surface first — without letting
    // popularity drag in off-topic matches the way a hard popularity sort does.
    // The country boost follows the device on purpose, not the language
    // picked in the app: a German speaker in Austria wants Austrian
    // products ranked up. Food-name language is AppLocale's job (#1214).
    final candidates = <_RankedOffProduct>[];
    for (var i = 0; i < products.length; i++) {
      final dto = products[i];
      final meal = MealEntity.fromOFFProduct(dto);
      if (dto.nutriments == null) markNotLookedUp(meal);
      setLabels(meal, dto.categories_tags);
      if (!_keepIfConsistent(meal)) continue;
      final inUserCountry = _soldInUserCountry(dto);
      if (inUserCountry) markSoldHere(meal);
      candidates.add(
        _RankedOffProduct(meal, dto.popularity_key ?? 0, i, inUserCountry),
      );
    }

    return _fuseRelevanceAndPopularity(candidates);
  }

  /// Below this many matches the labels are searched as well.
  static const _someResults = 10;

  /// Below this many matches a word may be missing.
  static const _fewResults = 3;

  /// How many of the best matches are looked up for their nutrition.
  static const _detailsLimit = 50;

  /// The region chosen in Settings, else the phone's: the language the app is
  /// in says nothing about where its user shops.
  String? get _countryTag =>
      OffCountry.fromRegion(_region()) ??
      OffCountry.fromLocale(Platform.localeName);

  bool _soldInUserCountry(OFFProductDTO dto) =>
      dto.countries_tags?.contains(_countryTag) ?? false;

  MealEntity _labelled(OFFProductDTO dto) {
    final meal = MealEntity.fromOFFProduct(dto);
    setLabels(meal, dto.categories_tags);
    if (_soldInUserCountry(dto)) markSoldHere(meal);
    return meal;
  }

  /// Gives search hits the nutrition and countries the search index leaves
  /// out, and drops the products that really have no nutrition. One that could
  /// not be looked up is kept without if it is among the best: opening it
  /// fetches the whole product, and it cannot be logged before that.
  Future<List<OFFProductDTO>> _fillIn(
    List<OFFProductDTO> found,
    String query,
  ) async {
    final products = [
      for (final p in found)
        if (p.nutriments != null || !p.saysNoNutrition) p,
    ];
    const noHabits = SearchContext();
    final lacking = [
      for (final p in products)
        if (p.code != null && p.nutriments == null)
          (
            code: p.code!,
            score: scoreForSearch(_labelled(p), query, noHabits),
          ),
    ];
    mergeSort(lacking, compare: (a, b) => b.score.compareTo(a.score));
    final codes = [for (final p in lacking.take(_detailsLimit)) p.code];
    final details = await _offDataSource.fetchDetails(codes);
    final filled = <OFFProductDTO>[];
    for (final p in products) {
      final page = details[p.code];
      final product = page == null ? p : p.filledFrom(page);
      final known = p.nutriments != null || page != null;
      final hasEnergy =
          MealEntity.fromOFFProduct(product).nutriments.energyKcal100 != null;
      if (known ? hasEnergy : codes.contains(p.code)) filled.add(product);
    }
    return filled;
  }

  /// Re-orders the relevance-ordered candidate pool by reciprocal-rank fusion
  /// of each item's relevance position and its popularity rank, then trims to
  /// [_searchResultLimit]. Items with no popularity_key sort to the bottom of
  /// the popularity dimension, so sparse/never-scanned entries sink.
  List<MealEntity> _fuseRelevanceAndPopularity(
    List<_RankedOffProduct> candidates,
  ) {
    final byPopularity = [...candidates]
      ..sort((a, b) => b.popularity.compareTo(a.popularity));
    final popularityRank = <_RankedOffProduct, int>{};
    for (var i = 0; i < byPopularity.length; i++) {
      popularityRank[byPopularity[i]] = i;
    }

    double score(_RankedOffProduct p) {
      final fused = 1 / (_rankFusionK + p.relevanceRank) +
          1 / (_rankFusionK + popularityRank[p]!);
      return p.inUserCountry ? fused * _localCountryBoost : fused;
    }

    // Soft Atwater demotion: products whose declared energy is incoherent with
    // their macros sink below all coherent ones (then by fused score within
    // each group). It is a demotion, not a drop — sparse queries still surface
    // them — but on a full result page they fall off the visible slice.
    int consistencyBucket(_RankedOffProduct p) =>
        isAtwaterConsistent(p.meal.nutriments) ? 0 : 1;

    final ranked = [...candidates]
      ..sort((a, b) {
        final byConsistency =
            consistencyBucket(a).compareTo(consistencyBucket(b));
        if (byConsistency != 0) return byConsistency;
        return score(b).compareTo(score(a));
      });
    return ranked.take(_searchResultLimit).map((p) => p.meal).toList();
  }

  /// [forResolution]: the page is the resolver's, and the data source's
  /// cut reads each row's `has_portion` column; false — the Food tab's
  /// search — and it does not. `SpFoodDataSource.fetchSearchWordResults`
  /// says why the two are cut differently (#1164, #1190).
  Future<List<MealEntity>> getSupabaseFoodsByString(
    String searchString, {
    bool forResolution = false,
  }) async {
    final spWordResponse = await _spBackendDataSource.fetchSearchWordResults(
      searchString,
      forResolution: forResolution,
    );
    final products = spWordResponse
        .map((foodItem) => MealEntity.fromSpFood(foodItem))
        .where(_keepIfConsistent)
        .toList();

    // The serving label a food record carries is English on every path, so a
    // German row read "3 slice" until #966 gated it off. This puts the
    // reader's own word back where a human has verified one. #864.
    //
    // After the consistency filter, so nothing is fetched for rows that were
    // just dropped. One call for the whole page rather than one per row.
    final ids = products
        .map((meal) => int.tryParse(meal.code ?? ''))
        .nonNulls
        .toList();
    // Both lookups in flight together: they answer different questions of the
    // same page and neither depends on the other, so serialising them would
    // just add a round trip to every search.
    final (labels, portions) = await (
      _spBackendDataSource.fetchPortionLabels(ids),
      _spBackendDataSource.fetchPortions(ids),
    ).wait;

    return [
      for (final meal in products)
        _decorate(meal, labels, portions),
    ];
  }

  /// Applies whichever of the two lookups had something for this meal.
  ///
  /// Either can be absent independently — a food may have a verified default
  /// label and only one portion, or several portions and no translation — so
  /// they are applied separately rather than as a pair.
  ///
  /// [portions] is null when the lookup could not be made at all, and then
  /// the meal is marked rather than left bare: bare is what a food the
  /// backend has no portion for looks like, and the resolver penalises that
  /// (`MealEntity.portionsUnavailable` says why the two must not be
  /// confused). A food missing from a map the backend did answer is that
  /// confirmed case, and stays bare.
  MealEntity _decorate(
    MealEntity meal,
    Map<int, String> labels,
    Map<int, List<MealPortionEntity>>? portions,
  ) {
    final id = int.tryParse(meal.code ?? '');
    if (id == null) return meal;
    var result = meal;
    if (labels[id] case final label?) result = result.withServingLabel(label);
    if (portions == null) {
      result = result.withPortionsUnavailable();
    } else if (portions[id] case final found? when found.isNotEmpty) {
      result = result.withPortions(found);
    }
    return result;
  }

  Future<MealEntity> getOFFProductByBarcode(String barcode) async {
    final productResponse = await _offDataSource.fetchBarcodeResults(barcode);

    return MealEntity.fromOFFProduct(productResponse.product, detailed: true);
  }

  /// Drops items whose nutriments fail the physical-plausibility rules from
  /// issue #222 (sugar > carbs, saturated fat > total fat, macros summing to
  /// more than 100g per 100g basis). The failure is logged locally and a
  /// Sentry breadcrumb is attached so we can spot whether a particular FDC
  /// id is consistently bad upstream vs. a one-off parse glitch.
  ///
  /// Applied to both the FDC and OFF parse paths: the rules are physics, not
  /// source-specific, and we have seen both corpora carry the occasional
  /// nonsense entry.
  bool _keepIfConsistent(MealEntity meal) {
    final result = validateNutriments(meal.nutriments);
    if (result.isConsistent) return true;

    final reason = result.failureReason ?? 'unknown';
    _log.warning(
      'Dropping ${meal.source.name} item code=${meal.code} '
      'name="${meal.name}" — failed rule: $reason',
    );
    Sentry.addBreadcrumb(Breadcrumb(
      category: 'food_import.validation',
      level: SentryLevel.warning,
      message: 'Dropped corrupt food entry from search results',
      data: {
        'source': meal.source.name,
        'code': meal.code,
        'name': meal.name,
        'rule': reason,
      },
    ));
    return false;
  }
}

/// A search candidate paired with the ranking signals used to fuse a final
/// order: its [popularity] (OFF popularity_key, 0 when absent), its
/// [relevanceRank] (position in the API's relevance-ordered response), and
/// [inUserCountry] (whether it is sold in the user's country, for a soft boost).
class _RankedOffProduct {
  final MealEntity meal;
  final num popularity;
  final int relevanceRank;
  final bool inUserCountry;

  _RankedOffProduct(
    this.meal,
    this.popularity,
    this.relevanceRank,
    this.inUserCountry,
  );
}
