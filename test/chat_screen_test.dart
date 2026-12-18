import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:gemini_chat_app/screens/chat_screen.dart';
import 'package:gemini_chat_app/services/gemini_service.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:material_ui/material_ui.dart';

Future<void> _pumpChat(WidgetTester tester, MockClient client) async {
  final service = GeminiService(apiKey: 'k', client: client);
  await tester.pumpWidget(MaterialApp(home: ChatScreen(service: service)));
}

Future<void> _sendText(WidgetTester tester, String text) async {
  await tester.enterText(find.byType(TextField), text);
  await tester.tap(find.byIcon(Icons.send));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('режим «Одразу»: показує запит і відформатовану відповідь', (
    tester,
  ) async {
    const body =
        '{"candidates":[{"content":{"parts":'
        '[{"text":"  Привіт!\\n\\n\\n\\nЯ Gemini.  "}]}}]}';
    await _pumpChat(
      tester,
      MockClient(
        (_) async => http.Response.bytes(
          utf8.encode(body),
          200,
          headers: {'content-type': 'application/json; charset=utf-8'},
        ),
      ),
    );

    await tester.tap(find.text('Одразу'));
    await tester.pump();
    await _sendText(tester, 'Привіт');

    expect(find.text('Привіт'), findsOneWidget);
    expect(find.text('Привіт!\n\nЯ Gemini.'), findsOneWidget);
  });

  testWidgets('помилка 429: SnackBar українською, текст повертається в поле', (
    tester,
  ) async {
    await _pumpChat(tester, MockClient((_) async => http.Response('', 429)));

    await tester.tap(find.text('Одразу'));
    await tester.pump();
    await _sendText(tester, 'Питання');

    expect(find.textContaining('Перевищено ліміт'), findsOneWidget);
    final field = tester.widget<TextField>(find.byType(TextField));
    expect(field.controller!.text, 'Питання');
  });

  testWidgets('очищення історії після підтвердження', (tester) async {
    const sse =
        'data: {"candidates":[{"content":{"parts":'
        '[{"text":"Відповідь"}]}}]}\n\n';
    await _pumpChat(
      tester,
      MockClient.streaming(
        (_, _) async =>
            http.StreamedResponse(Stream.value(utf8.encode(sse)), 200),
      ),
    );

    // Stream.timeout не завершується на «фальшивому» часі тестів,
    // тому стрім проганяємо в реальному часі через runAsync.
    await tester.enterText(find.byType(TextField), 'Запит');
    await tester.tap(find.byIcon(Icons.send));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 200)),
    );
    await tester.pumpAndSettle();
    expect(find.text('Відповідь'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);

    await tester.tap(find.byIcon(Icons.delete_outline));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Очистити'));
    await tester.pumpAndSettle();

    expect(find.text('Відповідь'), findsNothing);
    expect(find.textContaining('почати розмову'), findsOneWidget);
  });
  testWidgets('закриття екрана під час стріму скасовує запит', (tester) async {
    var cancelled = false;
    final body = StreamController<List<int>>(onCancel: () => cancelled = true);
    String chunk(String text) =>
        'data: {"candidates":[{"content":{"parts":'
        '[{"text":"$text"}]}}]}\n\n';

    await _pumpChat(
      tester,
      MockClient.streaming(
        (_, _) async => http.StreamedResponse(body.stream, 200),
      ),
    );
    await tester.enterText(find.byType(TextField), 'Запит');
    await tester.tap(find.byIcon(Icons.send));
    await tester.runAsync(() async {
      body.add(utf8.encode(chunk('Перший шматок')));
      await Future<void>.delayed(const Duration(milliseconds: 100));
    });
    await tester.pump();
    expect(find.text('Перший шматок'), findsOneWidget);

    // Прибираємо екран, поки відповідь ще надходить.
    await tester.pumpWidget(const SizedBox());
    await tester.runAsync(() async {
      body.add(utf8.encode(chunk('Другий шматок')));
      await Future<void>.delayed(const Duration(milliseconds: 100));
    });

    expect(cancelled, isTrue);
  });

  testWidgets('стрім лише з пробілів: без порожньої бульбашки, є SnackBar', (
    tester,
  ) async {
    const sse =
        'data: {"candidates":[{"content":{"parts":'
        '[{"text":"   "}]}}]}\n\n';
    await _pumpChat(
      tester,
      MockClient.streaming(
        (_, _) async =>
            http.StreamedResponse(Stream.value(utf8.encode(sse)), 200),
      ),
    );

    await tester.enterText(find.byType(TextField), 'Запит');
    await tester.tap(find.byIcon(Icons.send));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 200)),
    );
    await tester.pumpAndSettle();

    expect(find.textContaining('не повернула відповіді'), findsOneWidget);
    expect(find.textContaining('почати розмову'), findsOneWidget);
  });

  testWidgets('після помилки нова чернетка в полі не затирається', (
    tester,
  ) async {
    final response = Completer<http.Response>();
    await _pumpChat(tester, MockClient((_) => response.future));

    await tester.tap(find.text('Одразу'));
    await tester.pump();
    await tester.enterText(find.byType(TextField), 'Перше');
    await tester.tap(find.byIcon(Icons.send));
    await tester.pump();

    // Поки чекаємо відповідь, користувач уже пише наступне питання.
    await tester.enterText(find.byType(TextField), 'Друге');
    response.complete(http.Response('', 503));
    await tester.pumpAndSettle();

    final field = tester.widget<TextField>(find.byType(TextField));
    expect(field.controller!.text, 'Друге');
    expect(find.textContaining('перевантажений'), findsOneWidget);
  });
}
