import 'package:flutter_test/flutter_test.dart';
import 'package:gemini_chat_app/utils/text_format.dart';

void main() {
  test('обрізає пробіли й стискає зайві порожні рядки', () {
    const raw = '  \n Перший рядок   \r\n\n\n\nДругий\t\n\n\n';
    expect(normalizeModelText(raw), 'Перший рядок\n\nДругий');
  });

  test('звичайні переноси лишаються', () {
    expect(normalizeModelText('a\nb\n\nc'), 'a\nb\n\nc');
  });

  test('прибирає Markdown: зірочки жирного й маркери списку', () {
    const raw = '**Flutter** — це:\n* швидко\n- зручно\n  * кросплатформно';
    expect(
      normalizeModelText(raw),
      'Flutter — це:\n• швидко\n• зручно\n• кросплатформно',
    );
  });

  test('дефіс усередині рядка не чіпаємо', () {
    expect(normalizeModelText('віджет-тест і 5 - 3'), 'віджет-тест і 5 - 3');
  });
}
