import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:gemini_chat_app/models/chat_message.dart';
import 'package:gemini_chat_app/services/gemini_exception.dart';
import 'package:gemini_chat_app/services/gemini_service.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

final _history = [
  ChatMessage(text: 'Привіт', role: ChatRole.user),
  ChatMessage(text: 'Вітаю!', role: ChatRole.model),
  ChatMessage(text: 'Як справи?', role: ChatRole.user),
];

const _okBody =
    '{"candidates":[{"content":{"parts":[{"text":"Добре!"}],'
    '"role":"model"}}]}';

Matcher _kind(GeminiErrorKind kind) =>
    throwsA(isA<GeminiException>().having((e) => e.kind, 'kind', kind));

http.Response _utf8(String body, int status) => http.Response.bytes(
  utf8.encode(body),
  status,
  headers: {'content-type': 'application/json; charset=utf-8'},
);

void main() {
  group('generateContent', () {
    test('надсилає історію з ролями й розбирає відповідь', () async {
      late http.Request sent;
      final service = GeminiService(
        apiKey: 'test-key',
        client: MockClient((request) async {
          sent = request;
          return _utf8(_okBody, 200);
        }),
      );

      expect(await service.generateContent(_history), 'Добре!');

      expect(sent.method, 'POST');
      expect(sent.url.path, endsWith(':generateContent'));
      expect(sent.headers['x-goog-api-key'], 'test-key');
      expect(sent.headers['content-type'], startsWith('application/json'));
      final body = jsonDecode(sent.body) as Map<String, dynamic>;
      final roles = (body['contents'] as List).map((c) => c['role']);
      expect(roles, ['user', 'model', 'user']);
    });

    test('порожні candidates — помилка emptyResponse', () async {
      final service = GeminiService(
        apiKey: 'k',
        client: MockClient((_) async => _utf8('{"candidates":[]}', 200)),
      );
      expect(
        service.generateContent(_history),
        _kind(GeminiErrorKind.emptyResponse),
      );
    });

    test('statusCode перевіряється до розбору JSON', () async {
      // Тіло не JSON: якби його парсили першим, була б FormatException.
      final service = GeminiService(
        apiKey: 'k',
        client: MockClient((_) async => _utf8('Too Many Requests', 429)),
      );
      expect(
        service.generateContent(_history),
        _kind(GeminiErrorKind.rateLimit),
      );
    });

    test('401 і 403 — проблема з ключем', () async {
      for (final code in [401, 403]) {
        final service = GeminiService(
          apiKey: 'k',
          client: MockClient((_) async => _utf8('{}', code)),
        );
        await expectLater(
          service.generateContent(_history),
          _kind(GeminiErrorKind.invalidKey),
        );
      }
    });

    test('немає мережі — noInternet', () async {
      final service = GeminiService(
        apiKey: 'k',
        client: MockClient((_) => throw http.ClientException('Failed')),
      );
      expect(
        service.generateContent(_history),
        _kind(GeminiErrorKind.noInternet),
      );
    });

    test('порожній ключ — missingKey без запиту в мережу', () async {
      var calls = 0;
      final service = GeminiService(
        apiKey: '',
        client: MockClient((_) async {
          calls++;
          return _utf8(_okBody, 200);
        }),
      );
      await expectLater(
        service.generateContent(_history),
        _kind(GeminiErrorKind.missingKey),
      );
      expect(calls, 0);
    });

    // testWidgets працює з «фальшивим» часом, тож 30 с минають миттєво.
    testWidgets('сервер мовчить 30 с — timeout', (tester) async {
      final service = GeminiService(
        apiKey: 'k',
        client: MockClient((_) => Completer<http.Response>().future),
      );
      Object? error;
      unawaited(
        service
            .generateContent(_history)
            .then<void>((_) {}, onError: (Object e) => error = e),
      );

      await tester.pump(GeminiService.timeout + const Duration(seconds: 1));
      expect(
        error,
        isA<GeminiException>().having(
          (e) => e.kind,
          'kind',
          GeminiErrorKind.timeout,
        ),
      );
    });
  });

  group('streamGenerateContent', () {
    MockClient streamingClient(List<String> chunks, {int status = 200}) =>
        MockClient.streaming((request, _) async {
          expect(request.url.query, 'alt=sse');
          expect(request.url.path, endsWith(':streamGenerateContent'));
          final stream = Stream.fromIterable(chunks.map(utf8.encode));
          return http.StreamedResponse(stream, status);
        });

    test('віддає текст шматками, навіть якщо JSON розірвано', () async {
      const event1 =
          'data: {"candidates":[{"content":{"parts":'
          '[{"text":"Вінниця — "}]}}]}\n\n';
      const event2 =
          'data: {"candidates":[{"content":{"parts":'
          '[{"text":"місто на Бузі."}]}}]}\n\n';
      final service = GeminiService(
        apiKey: 'k',
        client: streamingClient([
          event1.substring(0, 30),
          event1.substring(30) + event2.substring(0, 50),
          event2.substring(50),
        ]),
      );

      final chunks = await service.streamGenerateContent(_history).toList();
      expect(chunks, ['Вінниця — ', 'місто на Бузі.']);
    });

    test('кирилична літера, розрізана між байтовими шматками', () async {
      final bytes = utf8.encode(
        'data: {"candidates":[{"content":{"parts":'
        '[{"text":"Ї"}]}}]}\n',
      );
      final cut = bytes.indexOf(utf8.encode('Ї').first) + 1;
      final service = GeminiService(
        apiKey: 'k',
        client: MockClient.streaming(
          (_, _) async => http.StreamedResponse(
            Stream.fromIterable([bytes.sublist(0, cut), bytes.sublist(cut)]),
            200,
          ),
        ),
      );
      expect(await service.streamGenerateContent(_history).toList(), ['Ї']);
    });

    test('код 429 у стрімі — rateLimit', () async {
      final service = GeminiService(
        apiKey: 'k',
        client: streamingClient(['{"error":{"code":429}}'], status: 429),
      );
      expect(
        service.streamGenerateContent(_history).toList(),
        _kind(GeminiErrorKind.rateLimit),
      );
    });

    test('стрім без жодного тексту — emptyResponse', () async {
      final service = GeminiService(
        apiKey: 'k',
        client: streamingClient(['data: {"candidates":[]}\n\n']),
      );
      expect(
        service.streamGenerateContent(_history).toList(),
        _kind(GeminiErrorKind.emptyResponse),
      );
    });
  });
}
