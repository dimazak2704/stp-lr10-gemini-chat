// Перевірка реального Gemini API без UI: dart run tool/smoke.dart
// Ключ читається з .env і ніде не виводиться.
import 'dart:io';

import 'package:gemini_chat_app/models/chat_message.dart';
import 'package:gemini_chat_app/services/gemini_exception.dart';
import 'package:gemini_chat_app/services/gemini_service.dart';

Future<void> main() async {
  final service = GeminiService(apiKey: _readKey());
  final history = [
    ChatMessage(text: 'Привіт! Відповідай коротко.', role: ChatRole.user),
    ChatMessage(text: 'Привіт! Добре.', role: ChatRole.model),
    ChatMessage(
      text: 'Назви три факти про Вінницю одним абзацом.',
      role: ChatRole.user,
    ),
  ];

  try {
    stdout.writeln('Модель: ${service.model}');

    var watch = Stopwatch()..start();
    final answer = await service.generateContent(history);
    stdout.writeln(
      'generateContent OK за ${watch.elapsedMilliseconds} мс: '
      '${_preview(answer)}',
    );

    watch = Stopwatch()..start();
    var count = 0;
    final buffer = StringBuffer();
    await for (final chunk in service.streamGenerateContent(history)) {
      count++;
      buffer.write(chunk);
      stdout.writeln(
        '  шматок $count на ${watch.elapsedMilliseconds} мс: '
        '${_preview(chunk)}',
      );
    }
    stdout.writeln(
      'streamGenerateContent OK: $count шматків, '
      '${buffer.length} символів',
    );
  } on GeminiException catch (error) {
    stdout.writeln('Помилка: ${error.message}');
    exitCode = 1;
  } finally {
    service.close();
  }
}

String _readKey() {
  final file = File('.env');
  if (!file.existsSync()) return '';
  for (final line in file.readAsLinesSync()) {
    if (line.startsWith('GEMINI_API_KEY=')) {
      return line.substring('GEMINI_API_KEY='.length).trim();
    }
  }
  return '';
}

String _preview(String text) {
  final flat = text.replaceAll('\n', ' ').trim();
  return flat.length <= 60 ? flat : '${flat.substring(0, 60)}…';
}
