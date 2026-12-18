import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:material_ui/material_ui.dart';

import 'screens/chat_screen.dart';
import 'services/gemini_service.dart';

Future<void> main() async {
  // Ключ читаємо з .env (asset), а не тримаємо в коді.
  await dotenv.load(fileName: '.env');
  final service = GeminiService(apiKey: dotenv.env['GEMINI_API_KEY'] ?? '');
  runApp(GeminiChatApp(service: service));
}

class GeminiChatApp extends StatelessWidget {
  const GeminiChatApp({super.key, required this.service});

  final GeminiService service;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Gemini Chat',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF1A73E8)),
      ),
      home: ChatScreen(service: service),
    );
  }
}
