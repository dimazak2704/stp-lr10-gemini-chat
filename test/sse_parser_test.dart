import 'package:flutter_test/flutter_test.dart';
import 'package:gemini_chat_app/services/gemini_exception.dart';
import 'package:gemini_chat_app/services/sse_parser.dart';

String _event(String text) =>
    'data: {"candidates":[{"content":{"parts":[{"text":"$text"}],'
    '"role":"model"}}]}\n\n';

void main() {
  group('SseTextParser', () {
    test('розбирає кілька data-рядків з одного шматка', () {
      final parser = SseTextParser();
      expect(parser.addChunk(_event('Привіт') + _event(', світе')), [
        'Привіт',
        ', світе',
      ]);
    });

    test('склеює JSON-фрагмент, розірваний між шматками', () {
      final parser = SseTextParser();
      final event = _event('Вінниця');
      final cut = event.length ~/ 2;

      // Перша половина — неповний рядок, нічого не віддаємо.
      expect(parser.addChunk(event.substring(0, cut)), isEmpty);
      expect(parser.addChunk(event.substring(cut)), ['Вінниця']);
    });

    test('рядок, розрізаний на багато дрібних шматків', () {
      final parser = SseTextParser();
      final texts = <String>[];
      for (final char in _event('Посимвольно').split('')) {
        texts.addAll(parser.addChunk(char));
      }
      expect(texts, ['Посимвольно']);
    });

    test('пропускає порожні рядки, коментарі й інші поля SSE', () {
      final parser = SseTextParser();
      final chunk = ': keep-alive\nevent: message\nid: 1\n\n${_event('Ок')}';
      expect(parser.addChunk(chunk), ['Ок']);
    });

    test('підтримує \\r\\n як кінець рядка', () {
      final parser = SseTextParser();
      expect(parser.addChunk(_event('CRLF').replaceAll('\n', '\r\n')), [
        'CRLF',
      ]);
    });

    test('останній рядок без \\n розбирається в close()', () {
      final parser = SseTextParser();
      final event = _event('Кінець').trimRight();
      expect(parser.addChunk(event), isEmpty);
      expect(parser.close(), ['Кінець']);
    });

    test('фрагмент без тексту (лише thoughtSignature) пропускається', () {
      final parser = SseTextParser();
      const chunk =
          'data: {"candidates":[{"content":{"parts":'
          '[{"text":"","thoughtSignature":"abc"}]}}]}\n';
      expect(parser.addChunk(chunk), isEmpty);
    });

    test('помилка всередині потоку стає GeminiException', () {
      final parser = SseTextParser();
      const chunk = 'data: {"error":{"code":429,"message":"quota"}}\n';
      expect(
        () => parser.addChunk(chunk),
        throwsA(
          isA<GeminiException>().having(
            (e) => e.kind,
            'kind',
            GeminiErrorKind.rateLimit,
          ),
        ),
      );
    });
  });

  group('extractText', () {
    test('порожні candidates дають порожній рядок', () {
      expect(extractText({'candidates': []}), '');
      expect(
        extractText({
          'promptFeedback': {'blockReason': 'SAFETY'},
        }),
        '',
      );
    });

    test('ігнорує частини з thought: true', () {
      final json = {
        'candidates': [
          {
            'content': {
              'parts': [
                {'text': 'думки', 'thought': true},
                {'text': 'Відповідь'},
              ],
            },
          },
        ],
      };
      expect(extractText(json), 'Відповідь');
    });
  });
}
