import 'package:material_ui/material_ui.dart';

import '../models/chat_message.dart';
import '../services/gemini_exception.dart';
import '../services/gemini_service.dart';
import '../utils/text_format.dart';
import '../widgets/chat_input.dart';
import '../widgets/message_bubble.dart';

/// Екран чату з Gemini.
class ChatScreen extends StatefulWidget {
  const ChatScreen({super.key, required this.service});

  /// Сервіс створює main(), і він живе весь час роботи застосунку.
  final GeminiService service;

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  final _messages = <ChatMessage>[];
  final _inputController = TextEditingController();
  final _scrollController = ScrollController();

  bool _isLoading = false;
  bool _streaming = true; // true — «Потоково», false — «Одразу»

  @override
  void dispose() {
    _inputController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final text = _inputController.text.trim();
    if (text.isEmpty || _isLoading) return;

    final userMessage = ChatMessage(text: text, role: ChatRole.user);
    setState(() {
      _messages.add(userMessage);
      _isLoading = true;
    });
    _inputController.clear();
    _scrollToBottom();

    final history = List<ChatMessage>.of(_messages);
    final answersBefore = _messages.length;
    try {
      if (_streaming) {
        await _receiveStream(history);
        // Стрім міг принести лише пробіли: тоді бульбашки моделі немає.
        if (mounted && !_messages.last.isModel) {
          throw GeminiException(GeminiErrorKind.emptyResponse);
        }
      } else {
        final answer = await widget.service.generateContent(history);
        _addOrUpdateAnswer(answer);
      }
    } on GeminiException catch (error) {
      debugPrint('$error');
      _rollback(userMessage, answersBefore);
      _showError(error.message);
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  /// Накопичує шматки стріму в буфері й одразу показує їх у чаті.
  Future<void> _receiveStream(List<ChatMessage> history) async {
    final buffer = StringBuffer();
    await for (final chunk in widget.service.streamGenerateContent(history)) {
      // Екран закрито: виходимо з циклу, і стрім разом із запитом скасовується.
      if (!mounted) break;
      buffer.write(chunk);
      _addOrUpdateAnswer(buffer.toString());
    }
  }

  /// Перший шматок додає бульбашку моделі, наступні оновлюють її текст.
  void _addOrUpdateAnswer(String rawText) {
    if (!mounted) return;
    final text = normalizeModelText(rawText);
    if (text.isEmpty) return; // порожню бульбашку не показуємо
    setState(() {
      final last = _messages.last;
      if (last.role == ChatRole.model) {
        _messages[_messages.length - 1] = last.copyWith(text: text);
      } else {
        _messages.add(ChatMessage(text: text, role: ChatRole.model));
      }
    });
    _scrollToBottom();
  }

  /// Після помилки прибираємо невдалий обмін і повертаємо текст у поле,
  /// щоб історія лишалась коректною, а запит можна було повторити.
  void _rollback(ChatMessage userMessage, int answersBefore) {
    if (!mounted) return;
    setState(() {
      if (_messages.length > answersBefore) _messages.removeLast();
      _messages.remove(userMessage);
    });
    // Якщо користувач уже почав писати нове, його чернетку не чіпаємо.
    if (_inputController.text.isEmpty) {
      _inputController.text = userMessage.text;
    }
  }

  void _showError(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _confirmClear() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Очистити історію?'),
        content: const Text('Усі повідомлення цього чату буде видалено.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Скасувати'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Очистити'),
          ),
        ],
      ),
    );
    if (confirmed == true && mounted) setState(_messages.clear);
  }

  /// Прокручує список до останнього повідомлення.
  void _scrollToBottom({bool again = true}) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scrollController.hasClients) return;
      _scrollController.jumpTo(_scrollController.position.maxScrollExtent);
      // Точну висоту нової бульбашки ListView знає лише після прокрутки,
      // тому в наступному кадрі докручуємо ще раз.
      if (again) _scrollToBottom(again: false);
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Gemini Chat'),
        actions: [
          IconButton(
            tooltip: 'Очистити історію',
            onPressed: _messages.isEmpty || _isLoading ? null : _confirmClear,
            icon: const Icon(Icons.delete_outline),
          ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(52),
          child: Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: SegmentedButton<bool>(
              segments: const [
                ButtonSegment(value: true, label: Text('Потоково')),
                ButtonSegment(value: false, label: Text('Одразу')),
              ],
              selected: {_streaming},
              onSelectionChanged: _isLoading
                  ? null
                  : (value) => setState(() => _streaming = value.first),
            ),
          ),
        ),
      ),
      body: Column(
        children: [
          Expanded(
            child: _messages.isEmpty
                ? const Center(
                    child: Padding(
                      padding: EdgeInsets.all(24),
                      child: Text(
                        'Напишіть повідомлення, щоб почати розмову з Gemini.',
                        textAlign: TextAlign.center,
                      ),
                    ),
                  )
                : ListView.builder(
                    controller: _scrollController,
                    padding: const EdgeInsets.all(12),
                    itemCount: _messages.length,
                    itemBuilder: (context, index) =>
                        MessageBubble(message: _messages[index]),
                  ),
          ),
          if (_isLoading)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 8),
              child: SizedBox.square(
                dimension: 24,
                child: CircularProgressIndicator(strokeWidth: 3),
              ),
            ),
          ChatInput(
            controller: _inputController,
            enabled: !_isLoading,
            onSend: _send,
          ),
        ],
      ),
    );
  }
}
