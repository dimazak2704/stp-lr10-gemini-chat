/// Тип помилки, від якого залежить повідомлення користувачу.
enum GeminiErrorKind {
  noInternet,
  timeout,
  badRequest,
  invalidKey,
  rateLimit,
  serverBusy,
  emptyResponse,
  missingKey,
  unknown,
}

/// Помилка Gemini API з готовим українським текстом для SnackBar.
class GeminiException implements Exception {
  GeminiException(this.kind, {this.statusCode, this.details});

  /// Перетворює HTTP-код відповіді на тип помилки.
  factory GeminiException.fromStatus(int statusCode, [String? details]) {
    final kind = switch (statusCode) {
      // Неправильний ключ Gemini повертає як 400 з причиною API_KEY_INVALID.
      400 when details?.contains('API_KEY_INVALID') ?? false =>
        GeminiErrorKind.invalidKey,
      400 => GeminiErrorKind.badRequest,
      401 || 403 => GeminiErrorKind.invalidKey,
      429 => GeminiErrorKind.rateLimit,
      500 || 502 || 503 || 504 => GeminiErrorKind.serverBusy,
      _ => GeminiErrorKind.unknown,
    };
    return GeminiException(kind, statusCode: statusCode, details: details);
  }

  final GeminiErrorKind kind;
  final int? statusCode;

  /// Технічний текст від сервера, лише для журналу розробника.
  final String? details;

  String get message => switch (kind) {
    GeminiErrorKind.noInternet =>
      'Немає з’єднання з інтернетом. Перевірте мережу й спробуйте ще раз.',
    GeminiErrorKind.timeout =>
      'Сервер не відповів за 30 секунд. Спробуйте ще раз.',
    GeminiErrorKind.badRequest =>
      'Некоректний запит (400). Змініть повідомлення й повторіть.',
    GeminiErrorKind.invalidKey =>
      'Проблема з API-ключем ($statusCode). Перевірте GEMINI_API_KEY у .env.',
    GeminiErrorKind.rateLimit =>
      'Перевищено ліміт безкоштовного тарифу (429). Зачекайте хвилину.',
    GeminiErrorKind.serverBusy =>
      'Сервер Gemini перевантажений ($statusCode). Спробуйте трохи пізніше.',
    GeminiErrorKind.emptyResponse =>
      'Модель не повернула відповіді. Спробуйте переформулювати запит.',
    GeminiErrorKind.missingKey =>
      'API-ключ не знайдено. Додайте GEMINI_API_KEY у файл .env.',
    GeminiErrorKind.unknown =>
      statusCode == null
          ? 'Сталася невідома помилка. Спробуйте ще раз.'
          : 'Помилка сервера ($statusCode). Спробуйте ще раз.',
  };

  @override
  String toString() => 'GeminiException($kind, $statusCode): $details';
}
