import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../models/chat_message.dart';
import 'gemini_exception.dart';
import 'sse_parser.dart';

/// Усі запити до Gemini API в одному місці.
class GeminiService {
  GeminiService({
    required this._apiKey,
    http.Client? client,
    this.model = defaultModel,
  }) : _client = client ?? http.Client();

  /// gemini-1.5-flash з методички вже вимкнена, тому беремо актуальну
  /// безкоштовну flash-модель, яку радить сам API.
  static const defaultModel = 'gemini-3.5-flash-lite';
  static const timeout = Duration(seconds: 30);
  static const _baseUrl = 'https://generativelanguage.googleapis.com/v1beta';

  final String _apiKey;
  final http.Client _client;
  final String model;

  /// Звичайний запит: чекаємо, поки модель згенерує всю відповідь.
  Future<String> generateContent(List<ChatMessage> history) async {
    _checkKey();
    final uri = Uri.parse('$_baseUrl/models/$model:generateContent');
    try {
      final response = await _client
          .post(uri, headers: _headers, body: _body(history))
          .timeout(timeout);

      // Спершу код відповіді, і лише потім розбір JSON.
      if (response.statusCode != 200) {
        throw GeminiException.fromStatus(response.statusCode, response.body);
      }

      final json = jsonDecode(response.body) as Map<String, dynamic>;
      final text = extractText(json);
      // Порожні candidates (наприклад, запит заблоковано фільтром).
      if (text.trim().isEmpty) {
        throw GeminiException(
          GeminiErrorKind.emptyResponse,
          details: response.body,
        );
      }
      return text;
    } catch (error) {
      throw _mapError(error);
    }
  }

  /// Потоковий запит: повертає шматки тексту по мірі надходження.
  Stream<String> streamGenerateContent(List<ChatMessage> history) async* {
    _checkKey();
    final uri = Uri.parse(
      '$_baseUrl/models/$model:streamGenerateContent?alt=sse',
    );
    final request = http.Request('POST', uri)
      ..headers.addAll(_headers)
      ..body = _body(history);

    var gotText = false;
    try {
      final response = await _client.send(request).timeout(timeout);
      if (response.statusCode != 200) {
        final body = await response.stream.bytesToString();
        throw GeminiException.fromStatus(response.statusCode, body);
      }

      final parser = SseTextParser();
      // utf8.decoder сам склеює байти літер, розрізаних між шматками.
      final chunks = response.stream.transform(utf8.decoder).timeout(timeout);
      await for (final chunk in chunks) {
        for (final text in parser.addChunk(chunk)) {
          gotText = true;
          yield text;
        }
      }
      for (final text in parser.close()) {
        gotText = true;
        yield text;
      }
    } catch (error) {
      throw _mapError(error);
    }

    if (!gotText) throw GeminiException(GeminiErrorKind.emptyResponse);
  }

  void close() => _client.close();

  Map<String, String> get _headers => {
    'Content-Type': 'application/json',
    // Ключ у заголовку, а не в ?key=, щоб він не потрапляв у журнали URL.
    'x-goog-api-key': _apiKey,
  };

  /// Уся історія діалогу, щоб модель пам'ятала контекст.
  String _body(List<ChatMessage> history) => jsonEncode({
    'contents': [for (final message in history) message.toContent()],
  });

  void _checkKey() {
    if (_apiKey.trim().isEmpty) {
      throw GeminiException(GeminiErrorKind.missingKey);
    }
  }

  /// Перетворює технічні винятки на зрозумілі [GeminiException].
  GeminiException _mapError(Object error) => switch (error) {
    GeminiException() => error,
    TimeoutException() => GeminiException(
      GeminiErrorKind.timeout,
      details: '$error',
    ),
    // На Android http загортає SocketException у ClientException,
    // а у вебі так приходить помилка fetch, коли немає мережі.
    http.ClientException() => GeminiException(
      GeminiErrorKind.noInternet,
      details: error.message,
    ),
    _ => GeminiException(GeminiErrorKind.unknown, details: '$error'),
  };
}
