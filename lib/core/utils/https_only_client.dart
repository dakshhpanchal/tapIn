import 'package:http/http.dart' as http;

/// Raised when a request would leave without encryption. Carries the host,
/// never the path or the body: this is thrown on a request that may be a
/// photograph of somebody's dinner.
class InsecureDestinationException implements Exception {
  final String host;

  const InsecureDestinationException(this.host);

  @override
  String toString() => 'InsecureDestinationException($host)';
}

/// Sends `https://` requests and refuses every other scheme, home network
/// included. Google Play's data safety form says everything tapIn sends is
/// encrypted in transit, and this is what makes that true for the one address
/// a user types themselves. An address saved by an older version is refused
/// here too, whatever the settings dialog accepted at the time.
///
/// **Redirects are not followed.** `dart:io` follows them below this layer,
/// where an `http://` target would never be checked, so a 30x comes back to
/// the caller as it is.
class HttpsOnlyClient extends http.BaseClient {
  final http.Client _inner;

  HttpsOnlyClient(this._inner);

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    if (request.url.scheme != 'https') {
      throw InsecureDestinationException(request.url.host);
    }
    request.followRedirects = false;
    return _inner.send(request);
  }

  @override
  void close() => _inner.close();
}
