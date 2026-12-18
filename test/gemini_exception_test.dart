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

  test('400 з причиною API_KEY_INVALID — це проблема з ключем', () {
    const body =
        '{"error":{"code":400,"status":"INVALID_ARGUMENT",'
        '"details":[{"reason":"API_KEY_INVALID"}]}}';
    final error = GeminiException.fromStatus(400, body);
    expect(error.kind, GeminiErrorKind.invalidKey);
    expect(error.message, contains('ключ'));
  });
}
