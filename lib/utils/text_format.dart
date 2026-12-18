/// Прибирає зайві пробіли й порожні рядки з відповіді моделі.
String normalizeModelText(String text) {
  return text
      .replaceAll('\r\n', '\n')
      // пробіли й таби в кінці рядків
      .replaceAll(RegExp(r'[ \t]+\n'), '\n')
      // три й більше переносів стискаємо до одного порожнього рядка
      .replaceAll(RegExp(r'\n{3,}'), '\n\n')
      .trim();
}
