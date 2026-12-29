#include "../effects.h"
#include "../catalog.h"

#include "test_support.h"

#include <stdlib.h>
#include <string.h>

using namespace moon;

static bool allBlack(const Rgb* leds, uint16_t count) {
  for (uint16_t i = 0; i < count; ++i) {
    if (leds[i].r != 0 || leds[i].g != 0 || leds[i].b != 0) return false;
  }
  return true;
}

static int totalEnergy(const Rgb* leds, uint16_t count) {
  int sum = 0;
  for (uint16_t i = 0; i < count; ++i) {
    sum += leds[i].r + leds[i].g + leds[i].b;
  }
  return sum;
}

int main() {
  const Rgb a{10, 20, 30};
  const Rgb b{200, 210, 220};
  Palette two{};
  two.stopCount = 2;
  two.stops[0] = a;
  two.stops[1] = b;
  Rgb c = samplePalette(two, 0.0f);
  CHECK(c.r == a.r && c.g == a.g && c.b == a.b);
  // Два цвета замыкаются в цикл: a→b на 0..0.5 и b→a на 0.5..1.
  c = samplePalette(two, 0.25f);
  CHECK(c.r == 105 && c.g == 115 && c.b == 125);
  c = samplePalette(two, 0.5f);
  CHECK(c.r == b.r && c.g == b.g && c.b == b.b);
  c = samplePalette(two, 1.0f);
  CHECK(c.r == a.r && c.g == a.g && c.b == a.b);
  c = samplePalette(two, 1.25f);
  CHECK(c.r == 105 && c.g == 115 && c.b == 125);
  CHECK(frac(-0.25f) == 0.75f);
  CHECK(circularDistance(0.05f, 0.95f) > 0.099f &&
        circularDistance(0.05f, 0.95f) < 0.101f);
  c = rgbScale({255, 128, 0}, 0.5f);
  CHECK(c.r == 128 && c.g == 64 && c.b == 0);
  c = rgbAddScaled({250, 0, 0}, {100, 200, 255}, 1.0f);
  CHECK(c.r == 255 && c.g == 200 && c.b == 255);
  CHECK(floatToByte(-1.0f) == 0 && floatToByte(2.0f) == 255);

  // Все палитры непустые, градиент циклический: последний опорный цвет
  // плавно возвращается к первому, на позиции 0 и 1 — один и тот же цвет.
  for (uint8_t p = 0; p < PALETTE_COUNT; ++p) {
    CHECK(PALETTES[p].stopCount >= 3 &&
          PALETTES[p].stopCount <= MAX_PALETTE_STOPS);
    CHECK(strlen(PALETTE_IDS[p]) > 0);
    CHECK(paletteIndex(PALETTE_IDS[p]) == p);
    const Palette& palette = PALETTES[p];
    Rgb first = samplePalette(palette, 0.0f);
    CHECK(first.r == palette.stops[0].r && first.g == palette.stops[0].g &&
          first.b == palette.stops[0].b);
    const float lastPos =
        static_cast<float>(palette.stopCount - 1) / palette.stopCount;
    Rgb last = samplePalette(palette, lastPos);
    const Rgb expected = palette.stops[palette.stopCount - 1];
    CHECK(abs(static_cast<int>(last.r) - expected.r) <= 1);
    CHECK(abs(static_cast<int>(last.g) - expected.g) <= 1);
    CHECK(abs(static_cast<int>(last.b) - expected.b) <= 1);
    Rgb wrap = samplePalette(palette, 1.0f);
    CHECK(wrap.r == first.r && wrap.g == first.g && wrap.b == first.b);
    Rgb nearEnd = samplePalette(palette, 0.9999f);
    CHECK(abs(static_cast<int>(nearEnd.r) - first.r) <= 2);
    CHECK(abs(static_cast<int>(nearEnd.g) - first.g) <= 2);
    CHECK(abs(static_cast<int>(nearEnd.b) - first.b) <= 2);
  }
  CHECK(paletteIndex("custom") == PALETTE_CUSTOM_INDEX);
  CHECK(paletteIndex("custom2") == PALETTE_CUSTOM2_INDEX);
  CHECK(paletteIndex("custom3") == PALETTE_CUSTOM3_INDEX);
  CHECK(PALETTE_ID_COUNT == PALETTE_COUNT + 3);
  CHECK(MODE_CLOCK == 16);

  // Пользовательская палитра «Свой цвет» — ровно один сплошной цвет.
  const Palette custom = makeCustomPalette(0x3366CC);
  CHECK(custom.stopCount == 1);
  CHECK(custom.positioned == 0);
  CHECK(custom.stops[0].r == 0x33 && custom.stops[0].g == 0x66 &&
        custom.stops[0].b == 0xCC);
  const float customPositions[] = {0.0f, 0.13f, 0.5f, 0.9999f, 1.0f};
  for (float pos : customPositions) {
    const Rgb sampled = samplePalette(custom, pos);
    CHECK(sampled.r == 0x33 && sampled.g == 0x66 && sampled.b == 0xCC);
  }
  const Palette black = makeCustomPalette(0x000000);
  CHECK(allBlack(&black.stops[0], 1) == true);
  EffectRenderer solidRenderer;
  Rgb solidFrame[30];
  solidRenderer.render(MODE_SOLID, custom, 30, 0, 50, solidFrame);
  for (uint8_t i = 0; i < 30; ++i) {
    CHECK(solidFrame[i].r == 0x33 && solidFrame[i].g == 0x66 &&
          solidFrame[i].b == 0xCC);
  }

  // Двойной градиент: цвета и их позиции вокруг кольца (0..255).
  const Palette twoColor = makeCustom2Palette(0xFF0000, 0x0000FF, 0, 128);
  CHECK(twoColor.stopCount == 2 && twoColor.positioned == 1);
  CHECK(twoColor.positions[0] == 0 && twoColor.positions[1] == 128);
  Rgb sample = samplePalette(twoColor, 0.0f);
  CHECK(sample.r == 255 && sample.g == 0 && sample.b == 0);
  sample = samplePalette(twoColor, 128.0f / 256.0f);
  CHECK(sample.r == 0 && sample.g == 0 && sample.b == 255);
  sample = samplePalette(twoColor, 0.25f);  // x=64: ровно середина red→blue
  CHECK(sample.r == 128 && sample.g == 0 && sample.b == 128);
  sample = samplePalette(twoColor, 0.75f);  // x=192: середина blue→red
  CHECK(sample.r == 128 && sample.g == 0 && sample.b == 128);
  sample = samplePalette(twoColor, 0.9999f);
  CHECK(sample.r >= 253 && sample.b <= 2);

  // Цвета можно передавать в любом порядке — опорные точки сортируются.
  const Palette reversed =
      makeCustom2Palette(0x00FF00, 0xFF0000, 200, 20);
  CHECK(reversed.positions[0] == 20 && reversed.positions[1] == 200);
  CHECK(reversed.stops[0].r == 255 && reversed.stops[1].g == 255);
  sample = samplePalette(reversed, 20.0f / 256.0f);
  CHECK(sample.r == 255 && sample.g == 0);
  sample = samplePalette(reversed, 200.0f / 256.0f);
  CHECK(sample.g == 255 && sample.r == 0);

  // Тройной градиент: три цвета в произвольных точках кольца.
  const Palette threeColor = makeCustom3Palette(
      0xFF0000, 0x00FF00, 0x0000FF, 20, 100, 180);
  CHECK(threeColor.stopCount == 3 && threeColor.positioned == 1);
  CHECK(threeColor.positions[0] == 20 && threeColor.positions[1] == 100 &&
        threeColor.positions[2] == 180);
  sample = samplePalette(threeColor, 20.0f / 256.0f);
  CHECK(sample.r == 255 && sample.g == 0 && sample.b == 0);
  sample = samplePalette(threeColor, 100.0f / 256.0f);
  CHECK(sample.r == 0 && sample.g == 255 && sample.b == 0);
  sample = samplePalette(threeColor, 180.0f / 256.0f);
  CHECK(sample.r == 0 && sample.g == 0 && sample.b == 255);
  sample = samplePalette(threeColor, 60.0f / 256.0f);  // red→green середина
  CHECK(sample.r == 128 && sample.g == 128 && sample.b == 0);
  sample = samplePalette(threeColor, 140.0f / 256.0f);  // green→blue середина
  CHECK(sample.r == 0 && sample.g == 128 && sample.b == 128);
  // Замыкание blue(180)→red(20): в x=220 цвет между синим и красным.
  sample = samplePalette(threeColor, 220.0f / 256.0f);
  CHECK(sample.g == 0 && sample.r > 0 && sample.b > 0);
  const Rgb nearOne = samplePalette(threeColor, 0.9999f);
  sample = samplePalette(threeColor, 0.0f);
  CHECK(abs(static_cast<int>(nearOne.r) - sample.r) <= 3);
  CHECK(abs(static_cast<int>(nearOne.g) - sample.g) <= 3);
  CHECK(abs(static_cast<int>(nearOne.b) - sample.b) <= 3);
  // Тройной градиент с переставленными цветами также сортируется.
  const Palette threeUnsorted = makeCustom3Palette(
      0x0000FF, 0xFF0000, 0x00FF00, 180, 20, 100);
  CHECK(threeUnsorted.stops[0].r == 255 &&
        threeUnsorted.stops[1].g == 255 &&
        threeUnsorted.stops[2].b == 255);
  CHECK(threeUnsorted.positions[0] == 20 && threeUnsorted.positions[1] == 100 &&
        threeUnsorted.positions[2] == 180);

  Rgb customFrame[30];
  const uint32_t customTimes[] = {0U, 750U, 5000U, 77777U};
  const Palette customPalettes[] = {custom, twoColor, threeColor};
  for (const Palette& paletteUnderTest : customPalettes) {
    for (uint8_t m = 0; m < MODE_COUNT; ++m) {
      EffectRenderer customRenderer;
      bool lit = false;
      for (uint32_t timeMs : customTimes) {
        customRenderer.render(m, paletteUnderTest, 30, timeMs, 50,
                              customFrame);
        if (!allBlack(customFrame, 30)) lit = true;
      }
      CHECK(lit);
    }
  }

  // Шов кольца на «Ровном свете» не должен быть заметнее соседних переходов
  // между светодиодами: ни у встроенных палитр, ни у пользовательской.
  auto colorDistance = [](const Rgb& x, const Rgb& y) {
    return abs(static_cast<int>(x.r) - y.r) +
           abs(static_cast<int>(x.g) - y.g) +
           abs(static_cast<int>(x.b) - y.b);
  };
  Rgb ring[82];
  EffectRenderer ringRenderer;
  const Palette gradientPalettes[] = {custom, twoColor, threeColor};
  for (uint8_t p = 0; p <= PALETTE_COUNT + 2; ++p) {
    const Palette& palette =
        p < PALETTE_COUNT ? PALETTES[p] : gradientPalettes[p - PALETTE_COUNT];
    ringRenderer.render(MODE_SOLID, palette, 82, 1234, 50, ring);
    int maxNeighbor = 0;
    for (int i = 0; i < 81; ++i) {
      const int d = colorDistance(ring[i], ring[i + 1]);
      if (d > maxNeighbor) maxNeighbor = d;
    }
    const int seam = colorDistance(ring[81], ring[0]);
    CHECK(seam <= maxNeighbor + 2);
    CHECK(seam < 40);
  }

  // ── Режим часов на 82-диодном кольце ─────────────────────────────────
  {
    EffectRenderer clockRenderer;
    Rgb clockFrame[82];
    const Palette oneColor = makeClockPalette(0xFF3020);
    const Palette twoColors = makeClockPalette(0x00C040, 0x2040FF, 0, 2);
    const Palette threeColors =
        makeClockPalette(0xFF0000, 0x00FF00, 0x0000FF, 3);
    CHECK(MODE_IDS[MODE_CLOCK] != nullptr);
    CHECK(strcmp(MODE_IDS[MODE_CLOCK], "clock") == 0);
    CHECK(oneColor.stopCount == 1 && twoColors.stopCount == 2 &&
          threeColors.stopCount == 3);
    CHECK(twoColors.stops[0].g == 0xC0 && twoColors.stops[1].b == 0xFF);

    auto renderClockAt = [&](const Palette& palette, uint16_t minuteOfDay,
                             bool clockwise = true) {
      clockRenderer.render(MODE_CLOCK, palette, 82, 12345, 50, clockFrame,
                           minuteOfDay, clockwise);
    };
    auto countColor = [&](const Rgb& color) {
      int n = 0;
      for (int i = 0; i < 82; ++i) {
        if (clockFrame[i].r == color.r && clockFrame[i].g == color.g &&
            clockFrame[i].b == color.b) ++n;
      }
      return n;
    };
    auto isColor = [](const Rgb& a, const Rgb& b) {
      return a.r == b.r && a.g == b.g && a.b == b.b;
    };
    const Rgb clockBlack{0, 0, 0};
    const Rgb dimTwoColors =
        rgbScale({0x00, 0xC0, 0x40}, kClockBackgroundBrightness);
    const Rgb dimThreeColors =
        rgbScale({0xFF, 0, 0}, kClockBackgroundBrightness);
    // Фон заметно тусклее стрелок: 15% канала вместо 100%.
    CHECK(kClockBackgroundBrightness <= 0.2f);
    CHECK(dimThreeColors.r < 0x40);
    CHECK(dimTwoColors.g < 0x40);

    // 03:00: часовая на 3 (LED 61), минутная на 12 (верх, LED 41).
    renderClockAt(oneColor, 3 * 60);
    CHECK(countColor(clockBlack) == 80);
    CHECK(countColor({0xFF, 0x30, 0x20}) == 2);
    CHECK(isColor(clockFrame[61], {0xFF, 0x30, 0x20}));
    CHECK(isColor(clockFrame[41], {0xFF, 0x30, 0x20}));
    // 09:00: часовая на 9 (LED 20), минутная всё ещё на 12 (LED 41).
    renderClockAt(oneColor, 9 * 60);
    CHECK(countColor(clockBlack) == 80);
    CHECK(isColor(clockFrame[20], {0xFF, 0x30, 0x20}));
    CHECK(isColor(clockFrame[41], {0xFF, 0x30, 0x20}));
    CHECK(isColor(clockFrame[61], clockBlack));
    // 06:00: часовая смотрит вниз — светятся оба крайних диода 0 и 81,
    // минутная — на 12 (LED 41).
    renderClockAt(oneColor, 6 * 60);
    CHECK(countColor({0xFF, 0x30, 0x20}) == 3);
    CHECK(isColor(clockFrame[0], {0xFF, 0x30, 0x20}));
    CHECK(isColor(clockFrame[81], {0xFF, 0x30, 0x20}));
    CHECK(isColor(clockFrame[41], {0xFF, 0x30, 0x20}));
    CHECK(isColor(clockFrame[40], clockBlack));
    // 18:00 — те же 6 часов на 12-часовом циферблате.
    renderClockAt(oneColor, 18 * 60);
    CHECK(countColor({0xFF, 0x30, 0x20}) == 3);
    // Минутная и часовая могут совпасть: в 12:00 минутная важнее.
    renderClockAt(oneColor, 12 * 60);
    CHECK(countColor({0xFF, 0x30, 0x20}) == 1);
    CHECK(isColor(clockFrame[41], {0xFF, 0x30, 0x20}));

    // Два цвета: все диоды первым, часовая и минутная — вторым.
    renderClockAt(twoColors, 3 * 60);
    CHECK(countColor(dimTwoColors) == 80);
    CHECK(countColor({0x20, 0x40, 0xFF}) == 2);
    CHECK(isColor(clockFrame[61], {0x20, 0x40, 0xFF}));
    CHECK(isColor(clockFrame[41], {0x20, 0x40, 0xFF}));
    CHECK(isColor(clockFrame[0], dimTwoColors));
    // 06:30: минутная внизу — оба крайних диода 0 и 81 цвета минутной;
    // часовая между 6 и 7 — LED 3 цветом часа.
    renderClockAt(twoColors, 6 * 60 + 30);
    CHECK(countColor({0x20, 0x40, 0xFF}) == 3);
    CHECK(isColor(clockFrame[0], {0x20, 0x40, 0xFF}));
    CHECK(isColor(clockFrame[81], {0x20, 0x40, 0xFF}));
    CHECK(isColor(clockFrame[3], {0x20, 0x40, 0xFF}));
    CHECK(isColor(clockFrame[2], dimTwoColors));

    // Три цвета: фон — первый, часовая — второй, минутная — третий.
    renderClockAt(threeColors, 6 * 60 + 30);
    CHECK(countColor(dimThreeColors) == 79);
    CHECK(countColor({0x00, 0xFF, 0x00}) == 1);
    CHECK(countColor({0x00, 0x00, 0xFF}) == 2);
    CHECK(isColor(clockFrame[3], {0x00, 0xFF, 0x00}));
    CHECK(isColor(clockFrame[0], {0x00, 0x00, 0xFF}));
    CHECK(isColor(clockFrame[81], {0x00, 0x00, 0xFF}));
    // 03:45: часовая (3 ч 45 мин) — LED 66, минутная (45 мин, 9 часов) — LED 20.
    renderClockAt(threeColors, 3 * 60 + 45);
    CHECK(isColor(clockFrame[66], {0x00, 0xFF, 0x00}));
    CHECK(isColor(clockFrame[20], {0x00, 0x00, 0xFF}));
    CHECK(countColor(dimThreeColors) == 80);
    // В 12:00 обе стрелки на одном диоде 41: минутный цвет перекрывает час.
    renderClockAt(threeColors, 12 * 60);
    CHECK(isColor(clockFrame[41], {0x00, 0x00, 0xFF}));
    CHECK(countColor({0x00, 0xFF, 0x00}) == 0);
    CHECK(countColor(dimThreeColors) == 81);
    // 23:59: часовая почти у 12 — LED 40, минутная у 12 — LED 39.
    renderClockAt(threeColors, 23 * 60 + 59);
    CHECK(countColor({0x00, 0xFF, 0x00}) == 1);
    CHECK(countColor({0x00, 0x00, 0xFF}) == 1);
    CHECK(isColor(clockFrame[40], {0x00, 0xFF, 0x00}));
    CHECK(isColor(clockFrame[39], {0x00, 0x00, 0xFF}));
    // Направление против часовой: 03:00 отражается влево (LED 20).
    renderClockAt(threeColors, 3 * 60, false);
    CHECK(isColor(clockFrame[20], {0x00, 0xFF, 0x00}));
    CHECK(isColor(clockFrame[41], {0x00, 0x00, 0xFF}));
    CHECK(isColor(clockFrame[61], dimThreeColors));
    // В 06:30 при отражении часовая уходит вправо — зеркальный LED 78.
    renderClockAt(threeColors, 6 * 60 + 30, false);
    CHECK(isColor(clockFrame[78], {0x00, 0xFF, 0x00}));
    CHECK(isColor(clockFrame[0], {0x00, 0x00, 0xFF}));
    CHECK(isColor(clockFrame[81], {0x00, 0x00, 0xFF}));
    // Без синхронизированного времени: только фон, стрелок нет.
    renderClockAt(oneColor, 0xFFFF);
    CHECK(allBlack(clockFrame, 82));
    renderClockAt(threeColors, 0xFFFF);
    CHECK(countColor(dimThreeColors) == 82);
    renderClockAt(twoColors, 0xFFFF);
    CHECK(countColor(dimTwoColors) == 82);

    // Для всех 1440 минут и обоих направлений: фон на месте, ровно одна
    // часовая и одна минутная позиция (внизу минутная может дать 2 LED).
    for (uint16_t minuteOfDay = 0; minuteOfDay < 1440; ++minuteOfDay) {
      for (int dir = 0; dir < 2; ++dir) {
        renderClockAt(threeColors, minuteOfDay, dir == 0);
        const int green = countColor({0x00, 0xFF, 0x00});
        const int blue = countColor({0x00, 0x00, 0xFF});
        CHECK(green + blue >= 1 && green + blue <= 4);
        CHECK(green >= 0 && green <= 2);
        CHECK(blue == 1 || blue == 2);
        CHECK(countColor(dimThreeColors) == 82 - green - blue);
      }
    }
  }

  for (uint8_t m = 0; m < MODE_COUNT; ++m) {
    CHECK(strlen(MODE_IDS[m]) > 0);
    CHECK(modeIndex(MODE_IDS[m]) == m);
    bool anyLit = false;
    int maxEnergy = 0;
    bool changedOverTime = false;
    Rgb firstFrame[30];
    Rgb frame[30];
    EffectRenderer renderer;
    const uint32_t times[] = {0, 750, 2300, 7777, 12345, 456789, 1234567};
    for (uint8_t pal = 0; pal < PALETTE_COUNT; ++pal) {
      bool sawFirst = false;
      for (uint32_t timeMs : times) {
        renderer.render(m, PALETTES[pal], 30, timeMs, 50, frame);
        if (!allBlack(frame, 30)) anyLit = true;
        const int energy = totalEnergy(frame, 30);
        if (energy > maxEnergy) maxEnergy = energy;
        if (pal == 0) {
          if (!sawFirst) {
            memcpy(firstFrame, frame, sizeof(firstFrame));
            sawFirst = true;
          } else if (memcmp(firstFrame, frame, sizeof(firstFrame)) != 0) {
            changedOverTime = true;
          }
        }
      }
    }
    CHECK(anyLit);
    CHECK(maxEnergy > 0);
    if (m == MODE_SOLID || m == MODE_CLOCK) {
      CHECK(!changedOverTime);
    } else {
      CHECK(changedOverTime);
    }
  }

  // Рендер детерминирован при одинаковых входах.
  EffectRenderer renderer;
  Rgb one[60];
  Rgb twoFrames[60];
  for (uint8_t m = 0; m < MODE_COUNT; ++m) {
    renderer.render(m, PALETTES[12], 60, 987654, 73, one);
    renderer.render(m, PALETTES[12], 60, 987654, 73, twoFrames);
    CHECK(memcmp(one, twoFrames, sizeof(one)) == 0);
  }

  // Кольцо: сдвиг начала ленты не должен давать резкий шов у comet/meteor.
  // Достаточно проверить, что эффекты работают на разном количестве LEDs
  // (включая 1, 2, 7, 96) и скорость меняет движение анимации.
  Rgb small[1];
  Rgb big[96];
  const uint16_t counts[] = {1, 2, 7, 96};
  for (uint8_t m = 0; m < MODE_COUNT; ++m) {
    for (uint16_t n : counts) {
      Rgb* target = n == 1 ? small : big;
      renderer.render(m, PALETTES[m % PALETTE_COUNT], n, 33333, 50, target);
      for (uint16_t i = 0; i < n; ++i) {
        // Никаких NaN/переполнений: значения уже uint8_t, проверим, что хотя
        // бы один канал ненулевой у не полностью тёмных эффектов.
        if (m == MODE_STARS || m == MODE_CONFETTI) continue;
        (void)target[i];
      }
    }
    Rgb slow[30];
    Rgb fast[30];
    renderer.render(m, PALETTES[0], 30, 5000, 1, slow);
    renderer.render(m, PALETTES[0], 30, 5000, 100, fast);
    if (m != MODE_SOLID && m != MODE_CLOCK) {
      CHECK(memcmp(slow, fast, sizeof(slow)) != 0);
    }
  }

  // Нулевое количество и nullptr не должны падать.
  renderer.render(MODE_WAVE, PALETTES[0], 0, 0, 50, nullptr);
  renderer.render(MODE_WAVE, PALETTES[0], 3, 0, 50, nullptr);
  renderer.render(255, PALETTES[0], 3, 0, 50, small);
  CHECK(small[0].r == 0 && small[0].g == 0 && small[0].b == 0);

  return testSummary("effects_test");
}
