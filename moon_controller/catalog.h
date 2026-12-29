#pragma once

#include <stdint.h>
#include <string.h>

namespace moon {

// Порядок совпадает с ModeId в effects.h.
static const char* const MODE_IDS[] = {
    "solid",   "breathe", "wave",   "comet",  "stars",  "rainbow",
    "flame",   "aurora",  "pulse",  "eclipse", "orbit", "meteor",
    "tide",    "candle",  "plasma", "confetti", "clock",
};
static const uint8_t MODE_COUNT =
    static_cast<uint8_t>(sizeof(MODE_IDS) / sizeof(MODE_IDS[0]));

// Первые 14 ID совпадают с PALETTES[] в effects.h. Далее пользовательские:
// custom — сплошной цвет state.customColor; custom2/custom3 — градиенты из
// 2/3 цветов state.customColor/gradientColor2/gradientColor3 с позициями
// state.gradientPositions[0..2].
static const char* const PALETTE_IDS[] = {
    "amber",   "moonlight", "ocean",  "sunset", "aurora",  "ember", "sakura",
    "emerald", "nebula",    "ice",    "candy",  "forest",  "lavender", "prism",
    "custom",  "custom2",   "custom3",
};
static const uint8_t PALETTE_ID_COUNT =
    static_cast<uint8_t>(sizeof(PALETTE_IDS) / sizeof(PALETTE_IDS[0]));

inline int modeIndex(const char* id) {
  for (uint8_t i = 0; i < MODE_COUNT; ++i) {
    if (strcmp(id, MODE_IDS[i]) == 0) return i;
  }
  return -1;
}

inline int paletteIndex(const char* id) {
  for (uint8_t i = 0; i < PALETTE_ID_COUNT; ++i) {
    if (strcmp(id, PALETTE_IDS[i]) == 0) return i;
  }
  return -1;
}

}  // namespace moon
