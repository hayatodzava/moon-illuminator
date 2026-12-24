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
  const PaletteDef(this.id, this.title, this.colors);

  final String id;
  final String title;
  final List<Color> colors;

  Color get mainColor => colors[colors.length > 1 ? 1 : 0];
  Color get lightColor => colors.last;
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
const int kDefaultCustomColor = 0xFFB86B;

String colorToHex(int rgb) =>
    '#${(rgb & 0xFFFFFF).toRadixString(16).padLeft(6, '0').toUpperCase()}';

Color _scaleColor(Color c, double k) => Color.fromARGB(
  255,
  (c.r * 255.0 * k).round().clamp(0, 255),
  (c.g * 255.0 * k).round().clamp(0, 255),
  (c.b * 255.0 * k).round().clamp(0, 255),
);

Color _lightenColor(Color c, double k) => Color.fromARGB(
  255,
  (c.r * 255.0 + (255.0 - c.r * 255.0) * k).round().clamp(0, 255),
  (c.g * 255.0 + (255.0 - c.g * 255.0) * k).round().clamp(0, 255),
  (c.b * 255.0 + (255.0 - c.b * 255.0) * k).round().clamp(0, 255),
);

/// Пользовательская палитра из цвета пикера. Формула совпадает с
/// `makeCustomPalette()` в effects.h (тёмный → средний → цвет → блик).
PaletteDef customPaletteForRgb(int rgb) {
  final value = rgb & 0xFFFFFF;
  final base = Color.fromARGB(
    255,
    (value >> 16) & 0xFF,
    (value >> 8) & 0xFF,
    value & 0xFF,
  );
  if (value == 0) {
    return const PaletteDef(kCustomPaletteId, 'Свой цвет', [
      Color(0xFF000000),
      Color(0xFF000000),
      Color(0xFF000000),
      Color(0xFF000000),
    ]);
  }
  return PaletteDef(kCustomPaletteId, 'Свой цвет', [
    _scaleColor(base, 0.16),
    _scaleColor(base, 0.52),
    base,
    _lightenColor(base, 0.32),
  ]);
}

EffectDef effectFor(String? id) {
  for (final effect in kEffects) {
    if (effect.id == id) return effect;
  }
  return kEffects[1];
}

PaletteDef paletteFor(String? id) {
  if (id == kCustomPaletteId) return customPaletteForRgb(kDefaultCustomColor);
  for (final palette in kPalettes) {
    if (palette.id == id) return palette;
  }
  return kPalettes.first;
}

bool isKnownEffect(String id) => kEffects.any((effect) => effect.id == id);

bool isKnownPalette(String id) =>
    id == kCustomPaletteId || kPalettes.any((palette) => palette.id == id);

PaletteDef paletteForStatus(String? paletteId, int customColor) {
  if (paletteId == kCustomPaletteId) {
    return customPaletteForRgb(customColor);
  }
  return paletteFor(paletteId);
}

/// Останавливает вертикальный градиент в цветах палитры.
Gradient paletteGradient(PaletteDef palette, {bool horizontal = true}) {
  return LinearGradient(
    begin: horizontal ? Alignment.centerLeft : Alignment.topCenter,
    end: horizontal ? Alignment.centerRight : Alignment.bottomCenter,
    colors: palette.colors,
  );
}
