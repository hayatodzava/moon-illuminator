import 'package:flutter/material.dart';

/// Эффект прошивки. [id] — строковый идентификатор из API `/api/state`.
class EffectDef {
  const EffectDef(this.id, this.title, this.description, this.icon);

  final String id;
  final String title;
  final String description;
  final IconData icon;
}

/// Палитра. Цвета и их порядок совпадают с stops[] в effects.h прошивки.
class PaletteDef {
  const PaletteDef(this.id, this.title, this.colors, [this.positions]);

  final String id;
  final String title;
  final List<Color> colors;

  /// Для пользовательских градиентов — позиции опорных цветов вокруг кольца
  /// (0..255), уже отсортированные по возрастанию. У встроенных null.
  final List<int>? positions;

  Color get mainColor =>
      positions != null ? colors.first : colors[colors.length > 1 ? 1 : 0];

  Color get lightColor {
    if (positions == null) return colors.last;
    return colors.reduce(
      (a, b) => a.computeLuminance() >= b.computeLuminance() ? a : b,
    );
  }
}

const List<EffectDef> kEffects = [
  EffectDef(
    'solid',
    'Ровный свет',
    'Мягкий градиент палитры по кольцу',
    Icons.circle_rounded,
  ),
  EffectDef(
    'breathe',
    'Дыхание',
    'Луна медленно вдыхает и выдыхает свет',
    Icons.air_rounded,
  ),
  EffectDef(
    'wave',
    'Лунная волна',
    'Перетекающие световые волны',
    Icons.waves_rounded,
  ),
  EffectDef(
    'comet',
    'Комета',
    'Яркая комета облетает луну по кругу',
    Icons.rocket_launch_rounded,
  ),
  EffectDef(
    'stars',
    'Звёздная пыль',
    'Тихое мерцание далёких звёзд',
    Icons.stars_rounded,
  ),
  EffectDef(
    'rainbow',
    'Радужный поток',
    'Цвета плавно текут вдоль ленты',
    Icons.gradient_rounded,
  ),
  EffectDef(
    'flame',
    'Пламя',
    'Тёплые живые языки огня',
    Icons.local_fire_department_rounded,
  ),
  EffectDef(
    'aurora',
    'Полярное сияние',
    'Медленные северные переливы',
    Icons.flare_rounded,
  ),
  EffectDef(
    'pulse',
    'Пульс',
    'Волны расходятся от одного центра',
    Icons.graphic_eq_rounded,
  ),
  EffectDef(
    'eclipse',
    'Затмение',
    'Тёмная тень с сияющим ободком',
    Icons.brightness_3_rounded,
  ),
  EffectDef(
    'orbit',
    'Орбита',
    'Три светила кружат вокруг луны',
    Icons.public_rounded,
  ),
  EffectDef(
    'meteor',
    'Метеориты',
    'Редкие падающие искры',
    Icons.auto_awesome_rounded,
  ),
  EffectDef(
    'tide',
    'Прилив',
    'Плавное дыхание двух оттенков',
    Icons.water_rounded,
  ),
  EffectDef(
    'candle',
    'Свеча',
    'Трепетный тёплый огонёк',
    Icons.wb_sunny_rounded,
  ),
  EffectDef(
    'plasma',
    'Плазма',
    'Живые переплетения цвета',
    Icons.blur_on_rounded,
  ),
  EffectDef(
    'confetti',
    'Конфетти',
    'Вспышки цвета в случайном ритме',
    Icons.celebration_rounded,
  ),
  EffectDef(
    'clock',
    'Часы',
    'Часовая и минутная стрелки на кольце показывают время',
    Icons.access_time_filled_rounded,
  ),
];

const List<PaletteDef> kPalettes = [
  PaletteDef('amber', 'Янтарь', [
    Color(0xFFFFA33D),
    Color(0xFFFFCF7A),
    Color(0xFFFFF3D1),
  ]),
  PaletteDef('moonlight', 'Лунный свет', [
    Color(0xFF8FA7FF),
    Color(0xFFC7D6FF),
    Color(0xFFF4F0E6),
  ]),
  PaletteDef('ocean', 'Океан', [
    Color(0xFF0B4F9C),
    Color(0xFF16A6C9),
    Color(0xFF8CF3E3),
  ]),
  PaletteDef('sunset', 'Закат', [
    Color(0xFF5B2A86),
    Color(0xFFE5486D),
    Color(0xFFFF8C42),
    Color(0xFFFFD27A),
  ]),
  PaletteDef('aurora', 'Аврора', [
    Color(0xFF0B6E4F),
    Color(0xFF1DD3B0),
    Color(0xFF5B8CFF),
    Color(0xFFBA6CFF),
  ]),
  PaletteDef('ember', 'Угли', [
    Color(0xFF5E1008),
    Color(0xFFC22A0C),
    Color(0xFFFF7A18),
    Color(0xFFFFE08A),
  ]),
  PaletteDef('sakura', 'Сакура', [
    Color(0xFF8A2B70),
    Color(0xFFE7548F),
    Color(0xFFFFB3D1),
    Color(0xFFFFF0F5),
  ]),
  PaletteDef('emerald', 'Изумруд', [
    Color(0xFF064E3B),
    Color(0xFF10B981),
    Color(0xFF9AF0C0),
  ]),
  PaletteDef('nebula', 'Туманность', [
    Color(0xFF24124F),
    Color(0xFF7A2CF5),
    Color(0xFF1CC8FF),
    Color(0xFFFF4FCB),
  ]),
  PaletteDef('ice', 'Ледник', [
    Color(0xFF1D4ED8),
    Color(0xFF38BDF8),
    Color(0xFFE0F2FE),
  ]),
  PaletteDef('candy', 'Карамель', [
    Color(0xFFFF2E7A),
    Color(0xFFFF7A45),
    Color(0xFFFFE45E),
    Color(0xFFFFF6C2),
  ]),
  PaletteDef('forest', 'Лес', [
    Color(0xFF123B2A),
    Color(0xFF2E8B57),
    Color(0xFFC6F06A),
  ]),
  PaletteDef('lavender', 'Лаванда', [
    Color(0xFF4C1D95),
    Color(0xFF8B5CF6),
    Color(0xFFD8B4FE),
    Color(0xFFF5E8FF),
  ]),
  PaletteDef('prism', 'Призма', [
    Color(0xFFFF2D2D),
    Color(0xFFFF9F1C),
    Color(0xFFFFE94A),
    Color(0xFF35E06B),
    Color(0xFF32C7FF),
    Color(0xFF4B6BFF),
    Color(0xFFB24BFF),
  ]),
];

const String kCustomPaletteId = 'custom';
const String kCustom2PaletteId = 'custom2';
const String kCustom3PaletteId = 'custom3';
const List<String> kCustomPaletteIds = [
  kCustomPaletteId,
  kCustom2PaletteId,
  kCustom3PaletteId,
];
const int kDefaultCustomColor = 0xFFB86B;
const int kDefaultGradientColor2 = 0x4D8DFF;
const int kDefaultGradientColor3 = 0xFF4D8A;
const List<int> kDefaultGradientPositions = [0, 128, 192];

String colorToHex(int rgb) =>
    '#${(rgb & 0xFFFFFF).toRadixString(16).padLeft(6, '0').toUpperCase()}';

/// Позиция 0..255 вокруг кольца в градусах для подписи слайдера.
String gradientPositionDegrees(int position) =>
    '${(position.clamp(0, 255) * 360 / 256).round()}°';

Color _colorFromRgb(int rgb) =>
    Color.fromARGB(255, (rgb >> 16) & 0xFF, (rgb >> 8) & 0xFF, rgb & 0xFF);

int _lerpByte(int a, int b, double t) =>
    (a + (b - a) * t + 0.5).floor().clamp(0, 255);

/// «Свой цвет» — ровно один сплошной цвет, без градиента и блика.
PaletteDef customPaletteForRgb(int rgb) =>
    PaletteDef(kCustomPaletteId, 'Свой цвет', [_colorFromRgb(rgb & 0xFFFFFF)]);

/// Строит пользовательскую палитру из 2/3 цветов с позициями 0..255.
/// Опорные точки сортируются по позиции; одинаковые позиции недопустимы.
PaletteDef _positionedPalette(
  String id,
  String title,
  List<int> colors,
  List<int> positions,
) {
  final stops = <({int position, Color color})>[];
  for (var i = 0; i < colors.length; i++) {
    final p = positions[i].clamp(0, 255).toInt();
    if (stops.any((s) => s.position == p)) continue;
    stops.add((position: p, color: _colorFromRgb(colors[i] & 0xFFFFFF)));
  }
  stops.sort((a, b) => a.position.compareTo(b.position));
  return PaletteDef(
    id,
    title,
    [for (final s in stops) s.color],
    [for (final s in stops) s.position],
  );
}

PaletteDef customGradientPalette({
  required String id,
  int color1 = kDefaultCustomColor,
  int color2 = kDefaultGradientColor2,
  int color3 = kDefaultGradientColor3,
  List<int> positions = kDefaultGradientPositions,
}) {
  if (id == kCustom2PaletteId) {
    return _positionedPalette(kCustom2PaletteId, 'Свой двойной градиент', [
      color1,
      color2,
    ], positions);
  }
  return _positionedPalette(kCustom3PaletteId, 'Свой тройной градиент', [
    color1,
    color2,
    color3,
  ], positions);
}

/// Точная копия `samplePalette()` из effects.h: smoothstep, замыкание
/// последнего цвета в первый и произвольные позиции у пользовательских
/// градиентов. Используется для цветных превью карточек.
Color samplePaletteDef(PaletteDef palette, double pos) {
  if (palette.colors.length <= 1) return palette.colors.first;
  final wrapped = pos - pos.floorToDouble();
  final positions = palette.positions;
  if (positions != null && positions.length == palette.colors.length) {
    final x = wrapped * 256.0;
    final n = palette.colors.length;
    for (var i = 0; i < n; i++) {
      final j = (i + 1) % n;
      final start = positions[i];
      final span = (positions[j] + 256 - start) & 0xFF;
      if (span == 0) continue;
      var d = x - start;
      if (d < 0) d += 256.0;
      if (d > span) continue;
      final raw = (d / span).clamp(0.0, 1.0).toDouble();
      final t = raw * raw * (3.0 - 2.0 * raw);
      final a = palette.colors[i];
      final b = palette.colors[j];
      return Color.fromARGB(
        255,
        _lerpByte((a.r * 255).round(), (b.r * 255).round(), t),
        _lerpByte((a.g * 255).round(), (b.g * 255).round(), t),
        _lerpByte((a.b * 255).round(), (b.b * 255).round(), t),
      );
    }
    return palette.colors.first;
  }
  final n = palette.colors.length;
  final scaled = wrapped * n;
  var index = scaled.floor();
  if (index >= n) index = 0;
  final raw = scaled - scaled.floorToDouble();
  final t = raw * raw * (3.0 - 2.0 * raw);
  final a = palette.colors[index];
  final b = palette.colors[(index + 1) % n];
  return Color.fromARGB(
    255,
    _lerpByte((a.r * 255).round(), (b.r * 255).round(), t),
    _lerpByte((a.g * 255).round(), (b.g * 255).round(), t),
    _lerpByte((a.b * 255).round(), (b.b * 255).round(), t),
  );
}

EffectDef effectFor(String? id) {
  for (final effect in kEffects) {
    if (effect.id == id) return effect;
  }
  return kEffects[1];
}

PaletteDef paletteFor(String? id) {
  if (kCustomPaletteIds.contains(id)) {
    return paletteForStatus(id, kDefaultCustomColor);
  }
  for (final palette in kPalettes) {
    if (palette.id == id) return palette;
  }
  return kPalettes.first;
}

bool isKnownEffect(String id) => kEffects.any((effect) => effect.id == id);

bool isKnownPalette(String id) =>
    kCustomPaletteIds.contains(id) ||
    kPalettes.any((palette) => palette.id == id);

PaletteDef paletteForStatus(
  String? paletteId,
  int customColor, {
  int color2 = kDefaultGradientColor2,
  int color3 = kDefaultGradientColor3,
  List<int> positions = kDefaultGradientPositions,
}) {
  if (paletteId == kCustomPaletteId) {
    return customPaletteForRgb(customColor);
  }
  if (paletteId == kCustom2PaletteId || paletteId == kCustom3PaletteId) {
    return customGradientPalette(
      id: paletteId!,
      color1: customColor,
      color2: color2,
      color3: color3,
      positions: positions,
    );
  }
  return paletteFor(paletteId);
}

/// Ролевые цвета часов в порядке выбора (без сортировки по позициям):
/// 1 цвет — час и минута им же; 2 — [фон, стрелки]; 3 — [фон, час, минута].
PaletteDef clockRolePalette(
  String? paletteId,
  int customColor, {
  int color2 = kDefaultGradientColor2,
  int color3 = kDefaultGradientColor3,
}) {
  if (paletteId == kCustomPaletteId) return customPaletteForRgb(customColor);
  if (paletteId == kCustom2PaletteId) {
    return PaletteDef(kCustom2PaletteId, 'Свой двойной градиент', [
      _colorFromRgb(customColor & 0xFFFFFF),
      _colorFromRgb(color2 & 0xFFFFFF),
    ]);
  }
  if (paletteId == kCustom3PaletteId) {
    return PaletteDef(kCustom3PaletteId, 'Свой тройной градиент', [
      _colorFromRgb(customColor & 0xFFFFFF),
      _colorFromRgb(color2 & 0xFFFFFF),
      _colorFromRgb(color3 & 0xFFFFFF),
    ]);
  }
  return paletteFor(paletteId);
}

/// Номер диода (0..count-1), ближайшего к направлению стрелки.
/// Угол от 12 часов по часовой стрелке; 6:00 = 180° — нижний стык.
/// В самом низу нужно подсветить оба крайних диода, это делает clockLedFrame.
int clockLedIndexForAngle(
  double angleFromTwelve,
  bool clockwise, {
  int count = 82,
}) {
  var delta = angleFromTwelve - 180.0;
  while (delta < 0) {
    delta += 360.0;
  }
  while (delta >= 360.0) {
    delta -= 360.0;
  }
  if (!clockwise && delta > 0) delta = 360.0 - delta;
  final step = 360.0 / count;
  var index = (delta / step - 0.5).round() % count;
  if (index < 0) index += count;
  return index;
}

/// Полный кадр часов из count диодов для превью луны и тестов.
/// [minuteOfDay] == null — время не синхронизировано (только фон).
/// Фон приглушается до [kClockBackgroundDim] от выбранного цвета — как в
/// прошивке (`kClockBackgroundBrightness`), чтобы не перебивать стрелки.
List<Color> clockLedFrame(
  PaletteDef roles, {
  int? minuteOfDay,
  bool clockwise = true,
  int count = 82,
}) {
  Color background = const Color(0xFF000000);
  Color hourColor = roles.colors.first;
  Color minuteColor = roles.colors.first;
  if (roles.colors.length == 2) {
    background = roles.colors[0];
    hourColor = roles.colors[1];
    minuteColor = roles.colors[1];
  } else if (roles.colors.length >= 3) {
    background = roles.colors[0];
    hourColor = roles.colors[1];
    minuteColor = roles.colors[2];
  }
  final frame = List<Color>.filled(
    count,
    clockDimBackground(background),
    growable: false,
  );
  if (minuteOfDay == null || minuteOfDay < 0 || minuteOfDay >= 1440) {
    return frame;
  }
  final minute = minuteOfDay % 60;
  final hour = (minuteOfDay ~/ 60) % 12;
  final hourAngle = (hour + minute / 60.0) * 30.0;
  final minuteAngle = minute * 6.0;

  void paint(double angle, Color color) {
    if ((angle - 180.0).abs() < 0.001) {
      frame[0] = color;
      frame[count - 1] = color;
      return;
    }
    frame[clockLedIndexForAngle(angle, clockwise, count: count)] = color;
  }

  paint(hourAngle, hourColor);
  paint(minuteAngle, minuteColor);
  return frame;
}

/// Фон часов тусклее стрелок: 15% от выбранного цвета (как в прошивке,
/// `kClockBackgroundBrightness`). Чёрный фон остаётся чёрным.
const double kClockBackgroundDim = 0.15;

/// Приглушает цвет фона часов так же, как прошивка: round(канал · 0.15).
Color clockDimBackground(Color color) {
  int dim(double channel) =>
      (channel * 255.0 * kClockBackgroundDim).round().clamp(0, 255);
  return Color.fromARGB(255, dim(color.r), dim(color.g), dim(color.b));
}

/// Номера LED, занятых стрелками (часовая и минутная), для отрисовки превью.
Set<int> clockHandLedIndices({
  int? minuteOfDay,
  bool clockwise = true,
  int count = 82,
}) {
  final result = <int>{};
  if (minuteOfDay == null ||
      minuteOfDay < 0 ||
      minuteOfDay >= 1440 ||
      count <= 0) {
    return result;
  }
  final minute = minuteOfDay % 60;
  final hour = (minuteOfDay ~/ 60) % 12;
  void add(double angle) {
    if ((angle - 180.0).abs() < 0.001) {
      result.add(0);
      result.add(count - 1);
      return;
    }
    result.add(clockLedIndexForAngle(angle, clockwise, count: count));
  }

  add((hour + minute / 60.0) * 30.0);
  add(minute * 6.0);
  return result;
}

/// Градиент из 33 сэмплов той же функции, что и прошивка. Один цвет даёт
/// сплошную плашку; 2/3 цвета учитывают позиции вокруг кольца.
Gradient paletteGradient(PaletteDef palette, {bool horizontal = true}) {
  final colors = List<Color>.generate(
    33,
    (i) => samplePaletteDef(palette, i / 32.0),
    growable: false,
  );
  return LinearGradient(
    begin: horizontal ? Alignment.centerLeft : Alignment.topCenter,
    end: horizontal ? Alignment.centerRight : Alignment.bottomCenter,
    colors: colors,
  );
}
