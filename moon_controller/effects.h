#pragma once

// Библиотека визуальных эффектов без зависимостей от Arduino/FastLED.
// Один и тот же код выполняется на ESP8266 и в автономных тестах на ПК.

#include <math.h>
#include <stdint.h>

namespace moon {

struct Rgb {
  uint8_t r;
  uint8_t g;
  uint8_t b;
};

// Компактный цвет 0xRRGGBB для EEPROM (3 байта, без выравнивания).
// Присваивается и сравнивается как uint32_t: state.customColor = 0x12ABEF.
struct Rgb24 {
  uint8_t r;
  uint8_t g;
  uint8_t b;

  constexpr Rgb24() : r(0), g(0), b(0) {}
  constexpr Rgb24(uint32_t rgb)
      : r(static_cast<uint8_t>((rgb >> 16) & 0xFF)),
        g(static_cast<uint8_t>((rgb >> 8) & 0xFF)),
        b(static_cast<uint8_t>(rgb & 0xFF)) {}
  Rgb24& operator=(uint32_t rgb) {
    r = static_cast<uint8_t>((rgb >> 16) & 0xFF);
    g = static_cast<uint8_t>((rgb >> 8) & 0xFF);
    b = static_cast<uint8_t>(rgb & 0xFF);
    return *this;
  }
  constexpr operator uint32_t() const {
    return (static_cast<uint32_t>(r) << 16) |
           (static_cast<uint32_t>(g) << 8) | static_cast<uint32_t>(b);
  }
  constexpr Rgb toRgb() const { return Rgb{r, g, b}; }
};

// ВАЖНО: порядок обязан совпадать с modeIds[] в catalog.h и с приложением.
enum ModeId : uint8_t {
  MODE_SOLID = 0,
  MODE_BREATHE,
  MODE_WAVE,
  MODE_COMET,
  MODE_STARS,
  MODE_RAINBOW,
  MODE_FLAME,
  MODE_AURORA,
  MODE_PULSE,
  MODE_ECLIPSE,
  MODE_ORBIT,
  MODE_METEOR,
  MODE_TIDE,
  MODE_CANDLE,
  MODE_PLASMA,
  MODE_CONFETTI,
  MODE_CLOCK,
  MODE_ENUM_END
};

static const uint8_t MAX_PALETTE_STOPS = 7;

struct Palette {
  uint8_t stopCount;
  Rgb stops[MAX_PALETTE_STOPS];
  // Для встроенных палитр позиции равномерные (positioned = 0).
  // У пользовательских градиентов цвета отсортированы по positions[].
  uint8_t positions[MAX_PALETTE_STOPS];
  uint8_t positioned;
};

// Палитры подобраны под рассеянный свет из-за матового PLA и белую луну.
// Цвета совпадают с lib/moon_catalog.dart (граничные точки градиентов).
static const Palette PALETTES[] = {
    // amber — Янтарь
    {3, {{255, 163, 61}, {255, 207, 122}, {255, 243, 209}}},
    // moonlight — Лунный свет
    {3, {{143, 167, 255}, {199, 214, 255}, {244, 240, 230}}},
    // ocean — Океан
    {3, {{11, 79, 156}, {22, 166, 201}, {140, 243, 227}}},
    // sunset — Закат
    {4, {{91, 42, 134}, {229, 72, 109}, {255, 140, 66}, {255, 210, 122}}},
    // aurora — Аврора
    {4, {{11, 110, 79}, {29, 211, 176}, {91, 140, 255}, {186, 108, 255}}},
    // ember — Угли
    {4, {{94, 16, 8}, {194, 42, 12}, {255, 122, 24}, {255, 224, 138}}},
    // sakura — Сакура
    {4, {{138, 43, 112}, {231, 84, 143}, {255, 179, 209}, {255, 240, 245}}},
    // emerald — Изумруд
    {3, {{6, 78, 59}, {16, 185, 129}, {154, 240, 192}}},
    // nebula — Туманность
    {4, {{36, 18, 79}, {122, 44, 245}, {28, 200, 255}, {255, 79, 203}}},
    // ice — Ледник
    {3, {{29, 78, 216}, {56, 189, 248}, {224, 242, 254}}},
    // candy — Карамель
    {4, {{255, 46, 122}, {255, 122, 69}, {255, 228, 94}, {255, 246, 194}}},
    // forest — Лес
    {3, {{18, 59, 42}, {46, 139, 87}, {198, 240, 106}}},
    // lavender — Лаванда
    {4, {{76, 29, 149}, {139, 92, 246}, {216, 180, 254}, {245, 232, 255}}},
    // prism — Призма
    {7,
     {{255, 45, 45},
      {255, 159, 28},
      {255, 233, 74},
      {53, 224, 107},
      {50, 199, 255},
      {75, 107, 255},
      {178, 75, 255}}},
};

static const uint8_t PALETTE_COUNT =
    static_cast<uint8_t>(sizeof(PALETTES) / sizeof(PALETTES[0]));
// Индекс виртуальной палитры "custom" в PALETTE_IDS[] (после встроенных).
static const uint8_t PALETTE_CUSTOM_INDEX = PALETTE_COUNT;
static const uint8_t PALETTE_CUSTOM2_INDEX = PALETTE_COUNT + 1;
static const uint8_t PALETTE_CUSTOM3_INDEX = PALETTE_COUNT + 2;

inline float clamp01(float value) {
  if (value < 0.0f) return 0.0f;
  if (value > 1.0f) return 1.0f;
  return value;
}

inline float frac(float value) { return value - floorf(value); }

inline uint32_t mix32(uint32_t x) {
  x ^= x >> 16;
  x *= 0x7feb352dUL;
  x ^= x >> 15;
  x *= 0x846ca68bUL;
  x ^= x >> 16;
  return x;
}

inline float hash01(uint32_t x) {
  return static_cast<float>(mix32(x) & 0xFFFFU) / 65535.0f;
}

inline float unitSin(float turns) {
  return 0.5f + 0.5f * sinf(6.28318530718f * turns);
}

inline float circularDistance(float a, float b) {
  const float d = fabsf(a - b);
  return d < 1.0f - d ? d : 1.0f - d;
}

inline uint8_t floatToByte(float value) {
  value = clamp01(value);
  return static_cast<uint8_t>(value * 255.0f + 0.5f);
}

inline Rgb rgbScale(const Rgb& c, float k) {
  return {floatToByte(c.r * k / 255.0f), floatToByte(c.g * k / 255.0f),
          floatToByte(c.b * k / 255.0f)};
}

inline Rgb rgbAddScaled(const Rgb& base, const Rgb& add, float k) {
  return {floatToByte((base.r + add.r * k) / 255.0f),
          floatToByte((base.g + add.g * k) / 255.0f),
          floatToByte((base.b + add.b * k) / 255.0f)};
}

// «Свой цвет» — ровно один цвет без градиента. Анимации меняют только
// яркость/прозрачность/искры вокруг этого цвета; «Ровный свет» даёт сплошной
// выбранный RGB по всему кольцу.
inline Palette makeCustomPalette(uint32_t rgb) {
  Palette palette{};
  palette.stopCount = 1;
  palette.positioned = 0;
  palette.stops[0] = Rgb24(rgb).toRgb();
  return palette;
}

// Сортирует опорные цвета по расположению на кольце (0..255).
// Позиция 0 соответствует LED 0, 255 — последнему сектору перед ним.
inline void addPositionedStop(Palette& palette, Rgb color, uint8_t position) {
  uint8_t at = palette.stopCount;
  while (at > 0 && palette.positions[at - 1] > position) {
    palette.positions[at] = palette.positions[at - 1];
    palette.stops[at] = palette.stops[at - 1];
    --at;
  }
  palette.positions[at] = position;
  palette.stops[at] = color;
  palette.stopCount++;
}

inline Palette makeCustom2Palette(uint32_t c1, uint32_t c2, uint8_t p1,
                                  uint8_t p2) {
  Palette palette{};
  palette.positioned = 1;
  addPositionedStop(palette, Rgb24(c1).toRgb(), p1);
  if (p2 != p1) addPositionedStop(palette, Rgb24(c2).toRgb(), p2);
  return palette;
}

inline Palette makeCustom3Palette(uint32_t c1, uint32_t c2, uint32_t c3,
                                  uint8_t p1, uint8_t p2, uint8_t p3) {
  Palette palette{};
  palette.positioned = 1;
  addPositionedStop(palette, Rgb24(c1).toRgb(), p1);
  if (p2 != p1) addPositionedStop(palette, Rgb24(c2).toRgb(), p2);
  if (p3 != p1 && p3 != p2) addPositionedStop(palette, Rgb24(c3).toRgb(), p3);
  return palette;
}

// Палитра ролей для режима часов: цвета в порядке выбора, БЕЗ сортировки по
// позициям. stopCount=1 — один цвет; 2 — фон/стрелки; 3 — фон/час/минута.
inline Palette makeClockPalette(uint32_t c1, uint32_t c2 = 0,
                                uint32_t c3 = 0, uint8_t colorCount = 1) {
  Palette palette{};
  palette.stopCount = colorCount < 1 ? 1 : (colorCount > 3 ? 3 : colorCount);
  palette.positioned = 0;
  palette.stops[0] = Rgb24(c1).toRgb();
  if (palette.stopCount >= 2) palette.stops[1] = Rgb24(c2).toRgb();
  if (palette.stopCount >= 3) palette.stops[2] = Rgb24(c3).toRgb();
  return palette;
}

// Фон часов намеренно тусклее стрелок: 15% от выбранного цвета. Иначе при
// двух-трёх цветах ровный фон перебивает свет стрелок.
constexpr float kClockBackgroundBrightness = 0.15f;

// pos зацикливается: 0.0 и 1.0 — одна и та же точка. Для замкнутого кольца
// последний цвет плавно возвращается к первому, поэтому на стыке LED 81→0 нет
// скачка градиента. Между соседними опорными цветами — smoothstep.
inline Rgb samplePalette(const Palette& palette, float pos) {
  if (palette.stopCount <= 1) return palette.stops[0];
  const float wrapped = frac(pos);
  if (palette.positioned) {
    // Градиент с произвольными позициями цветов (0..255 вокруг кольца).
    // Между каждой парой опорных точек — smoothstep; последний цвет плавно
    // переходит в первый через замыкающий интервал.
    const float x = wrapped * 256.0f;
    const uint8_t n = palette.stopCount;
    for (uint8_t i = 0; i < n; ++i) {
      const uint8_t j = static_cast<uint8_t>((i + 1) % n);
      const uint16_t start = palette.positions[i];
      const uint16_t span =
          static_cast<uint16_t>((palette.positions[j] + 256 - start) & 0xFF);
      if (span == 0) continue;
      float d = x - static_cast<float>(start);
      if (d < 0.0f) d += 256.0f;
      if (d > static_cast<float>(span)) continue;
      const float raw = clamp01(d / static_cast<float>(span));
      const float t = raw * raw * (3.0f - 2.0f * raw);
      const Rgb a = palette.stops[i];
      const Rgb b = palette.stops[j];
      return {static_cast<uint8_t>(a.r + (b.r - a.r) * t + 0.5f),
              static_cast<uint8_t>(a.g + (b.g - a.g) * t + 0.5f),
              static_cast<uint8_t>(a.b + (b.b - a.b) * t + 0.5f)};
    }
    return palette.stops[0];
  }
  const float scaled = wrapped * palette.stopCount;
  int index = static_cast<int>(scaled);
  if (index >= palette.stopCount) index = 0;
  const float raw = scaled - floorf(scaled);
  const float t = raw * raw * (3.0f - 2.0f * raw);
  const Rgb a = palette.stops[index];
  const Rgb b = palette.stops[(index + 1) % palette.stopCount];
  return {static_cast<uint8_t>(a.r + (b.r - a.r) * t + 0.5f),
          static_cast<uint8_t>(a.g + (b.g - a.g) * t + 0.5f),
          static_cast<uint8_t>(a.b + (b.b - a.b) * t + 0.5f)};
}

// Рисует один кадр кольцевой ленты. out должен вмещать count элементов.
// timeMs — произвольное монотонное время; speed 1..100 (50 — обычная скорость).
class EffectRenderer {
 public:
  void render(uint8_t mode, const Palette& palette, uint16_t count,
              uint32_t timeMs, uint8_t speed, Rgb* out,
              uint16_t clockMinuteOfDay = 10 * 60,
              bool clockClockwise = true) const {
    if (count == 0 || out == nullptr) return;
    if (mode == MODE_CLOCK) {
      renderClock(palette, count, clockMinuteOfDay, clockClockwise, out);
      return;
    }
    // 50 -> 1.0x, 100 -> 1.75x, 1 -> 0.265x. Время ускоряется, не замедляется
    // настолько, чтобы анимация казалась сломанной.
    const float t =
        static_cast<float>(timeMs) * 0.001f * (0.25f + 0.015f * speed);
    for (uint16_t i = 0; i < count; ++i) {
      const float p = (static_cast<float>(i) + 0.5f) / count;
      switch (mode) {
        case MODE_SOLID:
          out[i] = samplePalette(palette, p);
          break;
        case MODE_BREATHE:
          out[i] = renderBreathe(palette, p, t);
          break;
        case MODE_WAVE:
          out[i] = renderWave(palette, p, t);
          break;
        case MODE_COMET:
          out[i] = renderComet(palette, p, t);
          break;
        case MODE_STARS:
          out[i] = renderStar(palette, i, count, t);
          break;
        case MODE_RAINBOW:
          out[i] = renderRainbow(palette, p, t);
          break;
        case MODE_FLAME:
          out[i] = renderFlame(palette, i, p, t);
          break;
        case MODE_AURORA:
          out[i] = renderAurora(palette, p, t);
          break;
        case MODE_PULSE:
          out[i] = renderPulse(palette, p, t);
          break;
        case MODE_ECLIPSE:
          out[i] = renderEclipse(palette, p, t);
          break;
        case MODE_ORBIT:
          out[i] = renderOrbit(palette, p, t);
          break;
        case MODE_METEOR:
          out[i] = renderMeteor(palette, i, p, t);
          break;
        case MODE_TIDE:
          out[i] = renderTide(palette, p, t);
          break;
        case MODE_CANDLE:
          out[i] = renderCandle(palette, i, t);
          break;
        case MODE_PLASMA:
          out[i] = renderPlasma(palette, p, t);
          break;
        case MODE_CONFETTI:
          out[i] = renderConfetti(palette, i, t);
          break;
        default:
          out[i] = {0, 0, 0};
          break;
      }
    }
  }

  // Часы на кольце из count диодов. Угол 0° — 12 часов, отсчёт по часовой
  // стрелке (3:00 = 90°, 6:00 = 180°, 9:00 = 270°). LED 0 и LED count-1
  // расположены по сторонам нижнего стыка и вместе указывают на 6 часов.
  // Роли цветов (Palette от makeClockPalette):
  //   1 цвет  — фон выключен, час и минута одним цветом;
  //   2 цвета — фон = stops[0] (тусклый, kClockBackgroundBrightness),
  //             час и минута = stops[1];
  //   3 цвета — фон = stops[0] (тусклый), час = stops[1], минута = stops[2].
  // Если стрелки совпали на одном диоде, минутная показывает свой цвет.
  void renderClock(const Palette& palette, uint16_t count,
                   uint16_t minuteOfDay, bool clockwise, Rgb* out) const {
    if (count == 0 || out == nullptr) return;
    Rgb background{0, 0, 0};
    Rgb hourColor = palette.stops[0];
    Rgb minuteColor = palette.stops[0];
    if (palette.stopCount == 2) {
      background = palette.stops[0];
      hourColor = palette.stops[1];
      minuteColor = palette.stops[1];
    } else if (palette.stopCount >= 3) {
      background = palette.stops[0];
      hourColor = palette.stops[1];
      minuteColor = palette.stops[2];
    }
    const Rgb dimBackground = rgbScale(background, kClockBackgroundBrightness);
    for (uint16_t i = 0; i < count; ++i) out[i] = dimBackground;
    if (minuteOfDay >= 1440) return;  // время ещё не синхронизировано

    const uint16_t minute = minuteOfDay % 60;
    const uint16_t hour = (minuteOfDay / 60) % 12;
    const float hourAngle =
        (static_cast<float>(hour) + static_cast<float>(minute) / 60.0f) * 30.0f;
    const float minuteAngle = static_cast<float>(minute) * 6.0f;
    const float step = 360.0f / static_cast<float>(count);

    auto paintAt = [&](float angleFromTwelve, const Rgb& color) {
      // Точное попадание в нижнюю точку подсвечивает оба крайних диода.
      if (fabsf(angleFromTwelve - 180.0f) < 0.001f) {
        out[0] = color;
        out[count - 1] = color;
        return;
      }
      float delta = angleFromTwelve - 180.0f;
      while (delta < 0.0f) delta += 360.0f;
      while (delta >= 360.0f) delta -= 360.0f;
      if (!clockwise && delta > 0.0f) delta = 360.0f - delta;
      long index = lroundf(delta / step - 0.5f);
      index %= static_cast<long>(count);
      if (index < 0) index += static_cast<long>(count);
      out[index] = color;
    };

    // Сначала часовая, затем минутная: при совпадении минутная важнее.
    paintAt(hourAngle, hourColor);
    paintAt(minuteAngle, minuteColor);
  }

 private:
  static Rgb renderBreathe(const Palette& palette, float p, float t) {
    const float breath = 0.18f + 0.82f * powf(unitSin(t / 6.0f), 1.4f);
    const float drift = 0.035f * sinf(6.28318530718f * t / 12.0f);
    return rgbScale(samplePalette(palette, p + drift), breath);
  }

  static Rgb renderWave(const Palette& palette, float p, float t) {
    const float crest = powf(unitSin(p * 2.0f - t * 0.22f), 2.0f);
    return rgbScale(samplePalette(palette, p - t * 0.07f),
                    0.25f + 0.75f * crest);
  }

  static Rgb renderComet(const Palette& palette, float p, float t) {
    const float head = frac(t * 0.16f);
    const float behind = frac(head - p);
    const float tail = 0.32f;
    if (behind < tail) {
      const float k = 1.0f - behind / tail;
      return rgbScale(samplePalette(palette, k), powf(k, 1.7f));
    }
    return rgbScale(samplePalette(palette, 0.08f), 0.035f);
  }

  static Rgb renderStar(const Palette& palette, uint16_t i, uint16_t count,
                        float t) {
    (void)count;
    const uint32_t seed = static_cast<uint32_t>(i) * 0x9E3779B1UL + 0x51F15U;
    const float h = hash01(seed);
    const float h2 = hash01(seed ^ 0xA5A5A5A5UL);
    const float rate = 0.22f + 0.55f * h2;
    const float twinkle = powf(unitSin(t * rate + h * 7.13f), 5.0f);
    return rgbScale(samplePalette(palette, h), 0.025f + 0.95f * twinkle);
  }

  static Rgb renderRainbow(const Palette& palette, float p, float t) {
    const float shimmer = 0.82f + 0.18f * unitSin(p * 3.0f + t * 0.3f);
    return rgbScale(samplePalette(palette, p - t * 0.11f), shimmer);
  }

  static Rgb renderFlame(const Palette& palette, uint16_t i, float p,
                         float t) {
    const float h = hash01(static_cast<uint32_t>(i) * 747796405UL + 34U);
    float n = 0.55f;
    n += 0.25f * sinf(6.28318530718f * (t * 0.9f + p * 1.3f + h * 0.3f));
    n += 0.20f * sinf(6.28318530718f * (t * 2.3f + h * 2.1f + p * 3.7f));
    n += 0.10f * sinf(t * 7.3f + h * 20.0f);
    n = clamp01(n);
    return rgbScale(samplePalette(palette, 0.12f + 0.76f * n),
                    0.25f + 0.75f * n * n);
  }

  static Rgb renderAurora(const Palette& palette, float p, float t) {
    const float curtain =
        unitSin(p + 0.12f * sinf(6.28318530718f * (t * 0.08f + p)) +
                t * 0.05f);
    const float ripple =
        unitSin(p * 3.0f - t * 0.16f + 0.3f * unitSin(t * 0.06f + p));
    const float pos = 0.12f + 0.35f * curtain + 0.25f * ripple + t * 0.025f;
    const float intensity =
        0.22f + 0.78f * powf(clamp01(curtain * 0.65f + ripple * 0.35f), 1.8f);
    return rgbScale(samplePalette(palette, pos), intensity);
  }

  static Rgb renderPulse(const Palette& palette, float p, float t) {
    const float d = p < 1.0f - p ? p : 1.0f - p;
    const float wave = powf(unitSin(d * 4.0f - t * 0.45f), 3.0f);
    return rgbScale(samplePalette(palette, 0.25f + 0.55f * d + t * 0.035f),
                    0.14f + 0.86f * wave);
  }

  static Rgb renderEclipse(const Palette& palette, float p, float t) {
    const float center = frac(t * 0.075f);
    const float d = circularDistance(p, center);
    const float edge = 0.19f;
    float dark = (d - edge * 0.55f) / (edge * 0.45f);
    dark = clamp01(dark);
    dark = dark * dark * (3.0f - 2.0f * dark);
    const float rimDelta = (d - edge * 0.86f) / 0.035f;
    const float rim = expf(-rimDelta * rimDelta);
    const Rgb base = samplePalette(palette, p + 0.07f + t * 0.02f);
    const Rgb halo = samplePalette(palette, 0.99f);
    return rgbAddScaled(rgbScale(base, 0.08f + 0.72f * dark), halo, rim);
  }

  static Rgb renderOrbit(const Palette& palette, float p, float t) {
    const float c1 = frac(t * 0.17f);
    const float c2 = frac(1.0f - t * 0.125f + 0.31f);
    const float c3 = frac(t * 0.23f + 0.58f);
    const float d1 = circularDistance(p, c1);
    const float d2 = circularDistance(p, c2);
    const float d3 = circularDistance(p, c3);
    const float g1 = expf(-powf(d1 / 0.030f, 2.0f));
    const float g2 = expf(-powf(d2 / 0.034f, 2.0f));
    const float g3 = expf(-powf(d3 / 0.026f, 2.0f));
    const float h1 = expf(-powf(d1 / 0.095f, 2.0f));
    const float h2 = expf(-powf(d2 / 0.100f, 2.0f));
    const float h3 = expf(-powf(d3 / 0.080f, 2.0f));
    Rgb out = rgbScale(samplePalette(palette, 0.08f), 0.045f);
    out = rgbAddScaled(out, samplePalette(palette, 0.99f), g1);
    out = rgbAddScaled(out, samplePalette(palette, 0.96f), g2 * 0.9f);
    out = rgbAddScaled(out, samplePalette(palette, 0.9f), g3 * 0.82f);
    out = rgbAddScaled(out, samplePalette(palette, 0.55f),
                       0.22f * (h1 + h2 + h3));
    return out;
  }

  static Rgb renderMeteor(const Palette& palette, uint16_t i, float p,
                          float t) {
    const float star = hash01(static_cast<uint32_t>(i) * 2654435761UL + 77U);
    Rgb out =
        rgbScale(samplePalette(palette, 0.15f + 0.7f * star),
                 0.018f + 0.055f * unitSin(t * 0.4f + star * 5.0f));
    for (int k = 0; k < 2; ++k) {
      const float offset = k == 0 ? 0.0f : 0.47f;
      const float phase = t * (k == 0 ? 0.19f : 0.15f) + offset;
      const float cycle = floorf(phase);
      const float local = phase - cycle;
      const float active = 0.28f;
      if (local >= active) continue;
      const float u = local / active;
      const float start = hash01(static_cast<uint32_t>(cycle) * 31U +
                                 static_cast<uint32_t>(k) * 977U);
      const float head = frac(start * 0.62f + u * 0.32f + 0.06f);
      const float behind = frac(head - p);
      const float tail = 0.22f;
      if (behind < tail) {
        const float k2 = 1.0f - behind / tail;
        out = rgbAddScaled(
            out, samplePalette(palette, 1.0f - behind / tail * 0.62f),
            k2 * k2);
      }
    }
    return out;
  }

  static Rgb renderTide(const Palette& palette, float p, float t) {
    const float a = unitSin(p - t * 0.11f);
    const float b = unitSin(p * 2.0f + t * 0.07f + 0.27f);
    const float v = clamp01(0.65f * a + 0.35f * b);
    const float intensity = 0.32f + 0.68f * powf(v, 1.3f);
    return rgbScale(samplePalette(palette, 0.08f + 0.84f * v), intensity);
  }

  static Rgb renderCandle(const Palette& palette, uint16_t i, float t) {
    const float h = hash01(static_cast<uint32_t>(i) * 2654435761UL + 5U);
    float wobble = 0.5f;
    wobble += 0.22f * sinf(t * 9.7f);
    wobble += 0.14f * sinf(t * 15.3f + 1.7f);
    wobble += 0.09f * sinf(t * 23.1f + 0.4f);
    wobble += 0.05f * sinf(t * 37.0f);
    wobble = clamp01(wobble);
    const float local = 0.5f + 0.5f * sinf(6.28318530718f *
                                          (t * 0.35f * (0.5f + h) + h) + h * 3.0f);
    const float pos = 0.30f + 0.45f * wobble + 0.04f * local;
    const float intensity = 0.30f + 0.70f * (0.45f + 0.55f * wobble);
    return rgbScale(samplePalette(palette, pos), intensity);
  }

  static Rgb renderPlasma(const Palette& palette, float p, float t) {
    float v = sinf(6.28318530718f * (p * 3.0f + t * 0.13f));
    v += 0.62f * sinf(6.28318530718f * (p * 5.0f - t * 0.19f + 0.3f));
    v += 0.40f * sinf(6.28318530718f * (p * 2.0f + t * 0.07f + 0.6f));
    const float n = clamp01(0.5f + v / 4.0f);
    const float intensity = 0.55f + 0.45f * unitSin(p * 4.0f - t * 0.09f + n);
    return rgbScale(samplePalette(palette, n + t * 0.018f), intensity);
  }

  static Rgb renderConfetti(const Palette& palette, uint16_t i, float t) {
    const uint32_t seed = static_cast<uint32_t>(i) * 1597334677UL + 91U;
    const float h = hash01(seed);
    const float rate = 0.35f + 0.55f * hash01(seed ^ 0x5BD1E995UL);
    const float flow = t * rate + h * 5.0f;
    const int cycle = static_cast<int>(floorf(flow));
    const float f = flow - floorf(flow);
    float burst = 0.0f;
    if (f < 0.28f) {
      const float k = 1.0f - f / 0.28f;
      burst = k * k;
    }
    const float hue =
        hash01(seed + static_cast<uint32_t>(cycle) * 2891336453UL + 0x9E37U);
    return rgbScale(samplePalette(palette, hue), 0.035f + 0.965f * burst);
  }
};

}  // namespace moon
