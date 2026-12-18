import 'package:flutter_test/flutter_test.dart';
import 'package:gemini_chat_app/services/gemini_exception.dart';

void main() {
  test('HTTP-коди перетворюються на правильні типи помилок', () {
    const expected = {
      400: GeminiErrorKind.badRequest,
      401: GeminiErrorKind.invalidKey,
      403: GeminiErrorKind.invalidKey,
      429: GeminiErrorKind.rateLimit,
      500: GeminiErrorKind.serverBusy,
      503: GeminiErrorKind.serverBusy,
      404: GeminiErrorKind.unknown,
    };
    expected.forEach((code, kind) {
      expect(GeminiException.fromStatus(code).kind, kind, reason: 'код $code');
    });
  });

  test('повідомлення українською і з кодом помилки', () {
    expect(GeminiException.fromStatus(429).message, contains('ліміт'));
    expect(GeminiException.fromStatus(403).message, contains('ключ'));
    expect(GeminiException.fromStatus(403).message, contains('403'));
    expect(GeminiException.fromStatus(400).message, contains('400'));
  });
}
