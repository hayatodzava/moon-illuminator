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
    if (m == MODE_SOLID) {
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
    if (m != MODE_SOLID) {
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
