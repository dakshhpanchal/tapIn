import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:opennutritracker/core/utils/https_only_client.dart';

void main() {
  late List<http.BaseRequest> sent;
  late HttpsOnlyClient client;

  setUp(() {
    sent = [];
    client = HttpsOnlyClient(
      MockClient.streaming((request, _) async {
        sent.add(request);
        return http.StreamedResponse(const Stream.empty(), 200);
      }),
    );
  });

  for (final url in [
    'http://example.com/v1/models',
    'http://192.168.1.5:11434/v1/models',
    'http://127.0.0.1:11434/v1/models',
    'http://[::1]:11434/v1/models',
    'http://ollama.lan/v1/models',
    'HTTP://ollama.lan/v1/models',
  ]) {
    test('$url is refused and nothing is sent', () async {
      await expectLater(
        client.get(Uri.parse(url)),
        throwsA(isA<InsecureDestinationException>()),
      );
      expect(sent, isEmpty);
    });
  }

  test('https goes through unchanged, to any address', () async {
    for (final url in [
      'https://example.com/v1/models',
      'https://192.168.1.5:11434/v1/models',
    ]) {
      await client.get(Uri.parse(url));
      expect(sent.last.url, Uri.parse(url));
    }
  });

  test('a redirect is never followed, so it cannot lead to http', () async {
    await client.post(Uri.parse('https://example.com/v1'), body: 'x');
    expect(sent.single.followRedirects, isFalse);
  });

  test('the refusal names the host and not the path', () {
    expect(
      const InsecureDestinationException('ollama.lan').toString(),
      'InsecureDestinationException(ollama.lan)',
    );
  });
}
