import 'dart:io';

import 'package:flutter/services.dart';

bool _fontsLoaded = false;

/// В widget-тестах Flutter по умолчанию подставляет Ahem (квадратные глифы).
/// Загружаем настоящие Roboto из бандла приложения, чтобы проверять вёрстку
/// с реальными ширинами кириллицы. Для golden-снимков это тоже обязательно.
Future<void> loadMoonFonts() async {
  if (_fontsLoaded) return;
  final loader = FontLoader('MoonSans');
  for (final name in [
    'Roboto-Regular.ttf',
    'Roboto-Medium.ttf',
    'Roboto-Bold.ttf',
  ]) {
    final bytes = await File('assets/fonts/$name').readAsBytes();
    loader.addFont(Future<ByteData>.value(ByteData.sublistView(bytes)));
  }
  await loader.load();

  // Иконки Material подключаем из ресурса Flutter; без них в тестах вместо
  // пиктограмм рисуются квадраты, что мешает проверять скриншоты.
  try {
    final icons = FontLoader('MaterialIcons');
    icons.addFont(rootBundle.load('fonts/MaterialIcons-Regular.otf'));
    await icons.load();
  } on Object {
    // Для обычных widget-тестов иконки не критичны.
  }
  _fontsLoaded = true;
}
