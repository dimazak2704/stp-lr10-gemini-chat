/// Хто автор повідомлення. Назви збігаються з ролями в Gemini API.
enum ChatRole { user, model }

/// Одне повідомлення в історії чату.
class ChatMessage {
  ChatMessage({required this.text, required this.role, DateTime? timestamp})
    : timestamp = timestamp ?? DateTime.now();

  final String text;
  final ChatRole role;
  final DateTime timestamp;

  bool get isUser => role == ChatRole.user;
  bool get isModel => role == ChatRole.model;

  /// Нова копія з іншим текстом (для дописування стріму).
  ChatMessage copyWith({String? text}) =>
      ChatMessage(text: text ?? this.text, role: role, timestamp: timestamp);

  /// Формат елемента `contents` у запиті до Gemini.
  Map<String, dynamic> toContent() => {
    'role': role.name,
    'parts': [
      {'text': text},
    ],
  };
}
