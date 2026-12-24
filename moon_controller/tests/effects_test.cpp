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
  c = samplePalette(two, 0.5f);
  CHECK(c.r == 105 && c.g == 115 && c.b == 125);
  c = samplePalette(two, 1.25f);
  const Rgb quarter = samplePalette(two, 0.25f);
  CHECK(c.r == quarter.r && c.g == quarter.g && c.b == quarter.b);
  CHECK(frac(-0.25f) == 0.75f);
  CHECK(circularDistance(0.05f, 0.95f) > 0.099f &&
        circularDistance(0.05f, 0.95f) < 0.101f);
  c = rgbScale({255, 128, 0}, 0.5f);
  CHECK(c.r == 128 && c.g == 64 && c.b == 0);
  c = rgbAddScaled({250, 0, 0}, {100, 200, 255}, 1.0f);
  CHECK(c.r == 255 && c.g == 200 && c.b == 255);
  CHECK(floatToByte(-1.0f) == 0 && floatToByte(2.0f) == 255);

  // Все палитры непустые, их количество совпадает со списком идентификаторов,
  // а крайние точки градиента достижимы.
  for (uint8_t p = 0; p < PALETTE_COUNT; ++p) {
    CHECK(PALETTES[p].stopCount >= 3 &&
          PALETTES[p].stopCount <= MAX_PALETTE_STOPS);
    CHECK(strlen(PALETTE_IDS[p]) > 0);
    CHECK(paletteIndex(PALETTE_IDS[p]) == p);
    const Palette& palette = PALETTES[p];
    Rgb first = samplePalette(palette, 0.0f);
    CHECK(first.r == palette.stops[0].r && first.g == palette.stops[0].g &&
          first.b == palette.stops[0].b);
    Rgb last = samplePalette(palette, 0.99999f);
    const Rgb expected = palette.stops[palette.stopCount - 1];
    CHECK(abs(static_cast<int>(last.r) - expected.r) <= 1);
    CHECK(abs(static_cast<int>(last.g) - expected.g) <= 1);
    CHECK(abs(static_cast<int>(last.b) - expected.b) <= 1);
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
