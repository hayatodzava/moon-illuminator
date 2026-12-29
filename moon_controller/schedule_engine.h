#pragma once

// Чистая логика света и ежедневных команд для светильника.
// Команды повторяются каждый день (только 24 часа, без дней недели).
// Команда меняет только выбранные поля; остальные остаются как были.

#include <stdint.h>
#include <string.h>

#include "effects.h"
#include "catalog.h"

namespace moon {

static const uint8_t MAX_COMMANDS = 24;
static const uint16_t MINUTES_PER_DAY = 1440;
static const uint32_t COLOR_MASK = 0xFFFFFFUL;
static const uint32_t DEFAULT_CUSTOM_COLOR = 0xFFB86BUL;
static const uint32_t DEFAULT_GRADIENT_COLOR2 = 0x4D8DFFUL;
static const uint32_t DEFAULT_GRADIENT_COLOR3 = 0xFF4D8AUL;
// Позиции 0..255 вокруг кольца: 0 — LED 0, 128 — половина кольца.
// По умолчанию двойной градиент: янтарь слева/снизу и синий напротив.
static const uint8_t DEFAULT_GRADIENT_POSITIONS[3] = {0, 128, 192};

// POD, напрямую сохраняется в EEPROM. Размер 18 байт, выравнивание 1:
// все поля — байты/Rgb24, поэтому не требуется #pragma pack. Резервный байт
// держит чётный размер и резерв для будущего без смены раскладки.
struct LightState {
  Rgb24 customColor;        // «Свой цвет» / цвет 1 градиента
  Rgb24 gradientColor2;     // цвет 2 двойного/тройного градиента
  Rgb24 gradientColor3;     // цвет 3 тройного градиента
  uint8_t gradientPositions[3];  // позиции цветов 1/2/3: 0..255, разные
  uint8_t power;            // 0 / 1
  uint8_t brightness;       // 1..100
  uint8_t mode;             // ModeId
  uint8_t palette;          // 0..PALETTE_ID_COUNT-1 (14 custom, 15/16 custom2/3)
  uint8_t speed;            // 1..100
  uint8_t clockDirection;   // 0 — по часовой, 1 — против часовой стрелки
};

// Размер 14 байт, выравнивание 2 (поля id/minuteOfDay). Команда может сохранить
// снимок пользовательского сплошного цвета (palette == custom). Для
// custom2/custom3 команда переключает палитру на уже настроенный в состоянии
// градиент: цвета и позиции берутся из LightState на момент срабатывания.
struct Command {
  uint16_t id;
  uint16_t minuteOfDay;  // 0..1439, любая минута
  Rgb24 customColor;     // снимок цвета для palette == custom
  uint8_t changes;       // ChangeBits
  uint8_t power;
  uint8_t mode;
  uint8_t brightness;
  uint8_t palette;
  uint8_t speed;
};

static_assert(sizeof(LightState) == 18, "LightState EEPROM layout changed");
static_assert(sizeof(Command) == 14, "Command EEPROM layout changed");

enum ChangeBits : uint8_t {
  CHANGE_POWER = 1 << 0,
  CHANGE_MODE = 1 << 1,
  CHANGE_BRIGHTNESS = 1 << 2,
  CHANGE_PALETTE = 1 << 3,
  CHANGE_SPEED = 1 << 4,
  CHANGE_ALL = (1 << 5) - 1,
};

inline LightState defaultState() {
  LightState s{};
  s.customColor = DEFAULT_CUSTOM_COLOR;
  s.gradientColor2 = DEFAULT_GRADIENT_COLOR2;
  s.gradientColor3 = DEFAULT_GRADIENT_COLOR3;
  s.gradientPositions[0] = DEFAULT_GRADIENT_POSITIONS[0];
  s.gradientPositions[1] = DEFAULT_GRADIENT_POSITIONS[1];
  s.gradientPositions[2] = DEFAULT_GRADIENT_POSITIONS[2];
  s.power = 0;
  s.brightness = 55;
  s.mode = MODE_BREATHE;
  s.palette = 0;  // amber
  s.speed = 50;
  s.clockDirection = 0;
  return s;
}

inline uint8_t paletteSlotCount() {
  // В catalog.h PALETTE_IDS: 14 встроенных + custom + custom2 + custom3.
  return PALETTE_ID_COUNT;
}

inline bool isValidGradientPositions(uint8_t palette, const uint8_t* positions) {
  if (palette == PALETTE_CUSTOM2_INDEX) return positions[0] != positions[1];
  if (palette == PALETTE_CUSTOM3_INDEX) {
    return positions[0] != positions[1] && positions[0] != positions[2] &&
           positions[1] != positions[2];
  }
  return true;
}

inline bool isValidState(const LightState& s) {
  return s.power <= 1 && s.brightness >= 1 && s.brightness <= 100 &&
         s.mode < MODE_COUNT && s.palette < paletteSlotCount() &&
         s.speed >= 1 && s.speed <= 100 && s.customColor <= COLOR_MASK &&
         s.gradientColor2 <= COLOR_MASK && s.gradientColor3 <= COLOR_MASK &&
         s.clockDirection <= 1 &&
         isValidGradientPositions(s.palette, s.gradientPositions);
}

inline bool statesEqual(const LightState& a, const LightState& b) {
  return a.power == b.power && a.brightness == b.brightness &&
         a.mode == b.mode && a.palette == b.palette && a.speed == b.speed &&
         a.customColor == b.customColor &&
         a.gradientColor2 == b.gradientColor2 &&
         a.gradientColor3 == b.gradientColor3 &&
         a.clockDirection == b.clockDirection &&
         memcmp(a.gradientPositions, b.gradientPositions, 3) == 0;
}

inline bool isValidCommand(const Command& c) {
  if (c.id == 0 || c.minuteOfDay >= MINUTES_PER_DAY ||
      (c.changes & ~CHANGE_ALL) != 0 || c.changes == 0 ||
      c.customColor > COLOR_MASK) {
    return false;
  }
  if ((c.changes & CHANGE_POWER) != 0 && c.power > 1) return false;
  if ((c.changes & CHANGE_MODE) != 0 && c.mode >= MODE_COUNT) return false;
  if ((c.changes & CHANGE_BRIGHTNESS) != 0 &&
      (c.brightness < 1 || c.brightness > 100)) {
    return false;
  }
  if ((c.changes & CHANGE_PALETTE) != 0 &&
      c.palette >= paletteSlotCount()) {
    return false;
  }
  if ((c.changes & CHANGE_SPEED) != 0 &&
      (c.speed < 1 || c.speed > 100)) {
    return false;
  }
  return true;
}

inline void applyCommand(const Command& c, LightState& state) {
  if ((c.changes & CHANGE_POWER) != 0) state.power = c.power;
  if ((c.changes & CHANGE_MODE) != 0) state.mode = c.mode;
  if ((c.changes & CHANGE_BRIGHTNESS) != 0) state.brightness = c.brightness;
  if ((c.changes & CHANGE_PALETTE) != 0) {
    state.palette = c.palette;
    if (c.palette == PALETTE_CUSTOM_INDEX) state.customColor = c.customColor;
    // custom2/custom3 используют текущие цвета/позиции state.*Palette.
  }
  if ((c.changes & CHANGE_SPEED) != 0) state.speed = c.speed;
}

// Применяет ежедневные команды, время которых наступило в эту минуту.
// Команды одного времени применяются в порядке массива. Возвращает число
// сработавших команд.
inline uint8_t applyCommandsAtMinute(const Command* commands, uint8_t count,
                                     uint16_t minuteOfDay,
                                     LightState& state) {
  uint8_t applied = 0;
  if (minuteOfDay >= MINUTES_PER_DAY) return 0;
  for (uint8_t i = 0; i < count && i < MAX_COMMANDS; ++i) {
    const Command& c = commands[i];
    if (!isValidCommand(c)) continue;
    if (c.minuteOfDay != minuteOfDay) continue;
    applyCommand(c, state);
    ++applied;
  }
  return applied;
}

}  // namespace moon
