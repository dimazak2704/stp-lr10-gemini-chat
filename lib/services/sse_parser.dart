import 'dart:convert';

import 'gemini_exception.dart';

/// Розбирає потік Server-Sent Events від streamGenerateContent?alt=sse.
///
/// Мережа ріже потік на шматки довільно, тому один рядок `data: {...}`
/// може прийти у двох шматках. Неповний хвіст зберігаємо в [_buffer]
/// і розбираємо лише тоді, коли прийде кінець рядка.
class SseTextParser {
  final StringBuffer _buffer = StringBuffer();

  /// Додає новий шматок тексту й повертає тексти з повних рядків.
  List<String> addChunk(String chunk) {
    _buffer.write(chunk);
    final data = _buffer.toString();
    final lastBreak = data.lastIndexOf('\n');
    if (lastBreak == -1) return const []; // рядок ще не закінчився

    // Усе до останнього \n — повні рядки, решта чекає наступного шматка.
    final complete = data.substring(0, lastBreak);
    _buffer
      ..clear()
      ..write(data.substring(lastBreak + 1));
    return _parseLines(complete.split('\n'));
  }

  /// Викликати в кінці потоку: розбирає останній рядок без \n.
  List<String> close() {
    final rest = _buffer.toString();
    _buffer.clear();
    return _parseLines([rest]);
  }

  List<String> _parseLines(List<String> lines) {
    final texts = <String>[];
    for (final raw in lines) {
      final line = raw.trimRight(); // прибирає \r з кінця рядка
      // Беремо лише рядки з даними, решту (порожні, коментарі) пропускаємо.
      if (!line.startsWith('data:')) continue;
      final payload = line.substring(5).trim();
      if (payload.isEmpty || payload == '[DONE]') continue;

      final json = jsonDecode(payload) as Map<String, dynamic>;
      final text = extractText(json);
      if (text.isNotEmpty) texts.add(text);
    }
    return texts;
  }
}

/// Дістає текст із JSON-відповіді Gemini (повної або одного фрагмента).
///
/// Повертає порожній рядок, якщо candidates немає або вони порожні.
/// Якщо сервер повернув об'єкт error, кидає [GeminiException].
String extractText(Map<String, dynamic> json) {
  final error = json['error'];
  if (error is Map<String, dynamic>) {
    throw GeminiException.fromStatus(
      (error['code'] as num?)?.toInt() ?? 0,
      error['message'] as String?,
    );
  }

  final candidates = json['candidates'];
  if (candidates is! List || candidates.isEmpty) return '';

  final content = (candidates.first as Map<String, dynamic>)['content'];
  if (content is! Map<String, dynamic>) return '';
  final parts = content['parts'];
  if (parts is! List) return '';

  // Частини з thought: true — це «роздуми» моделі, у чат їх не виводимо.
  return parts
      .whereType<Map<String, dynamic>>()
      .where((part) => part['thought'] != true)
      .map((part) => part['text'])
      .whereType<String>()
      .join();
}
