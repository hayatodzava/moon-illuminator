#pragma once

// Чистая логика «команд по времени» для светильника.
// Команды повторяются ежедневно (только 24 часа, без дней недели).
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

enum ChangeBits : uint8_t {
  CHANGE_POWER = 1 << 0,
  CHANGE_MODE = 1 << 1,
  CHANGE_BRIGHTNESS = 1 << 2,
  CHANGE_PALETTE = 1 << 3,
  CHANGE_SPEED = 1 << 4,
  CHANGE_ALL = (1 << 5) - 1,
};

// POD с явными резервными байтами: структура напрямую сохраняется в EEPROM.
// Размер 12 байт. При изменении раскладки обязательно поднимать версию EEPROM
// и писать миграцию старых данных, чтобы не потерять Wi‑Fi и расписание.
struct LightState {
  uint8_t power;       // 0 / 1
  uint8_t brightness;  // 1..100
  uint8_t mode;        // ModeId
  uint8_t palette;     // 0..PALETTE_COUNT-1 или PALETTE_CUSTOM_INDEX
  uint8_t speed;       // 1..100
  uint8_t reserved[3];
  uint32_t customColor;  // 0xRRGGBB для палитры "custom"
};

// Размер 16 байт. Поля дней недели и enabled удалены в v0.3.0:
// все команды действуют ежедневно и всегда активны.
struct Command {
  uint16_t id;
  uint16_t minuteOfDay;  // 0..1439, любая минута
  uint8_t changes;       // ChangeBits
  uint8_t power;
  uint8_t mode;
  uint8_t brightness;
  uint8_t palette;
  uint8_t speed;
  uint8_t reserved[2];
  uint32_t customColor;  // используется, если changes включает PALETTE и palette=custom
};

inline LightState defaultState() {
  LightState s{};
  s.power = 0;
  s.brightness = 55;
  s.mode = 1;  // breathe
  s.palette = 0;  // amber
  s.speed = 50;
  s.customColor = DEFAULT_CUSTOM_COLOR;
  return s;
}

inline uint8_t paletteSlotCount() {
  // В catalog.h PALETTE_IDS содержит 14 встроенных палитр + "custom".
  return PALETTE_ID_COUNT;
}

inline bool isValidState(const LightState& s) {
  return s.power <= 1 && s.brightness >= 1 && s.brightness <= 100 &&
         s.mode < MODE_COUNT && s.palette < paletteSlotCount() &&
         s.speed >= 1 && s.speed <= 100 && s.customColor <= COLOR_MASK;
}

inline bool statesEqual(const LightState& a, const LightState& b) {
  return a.power == b.power && a.brightness == b.brightness &&
         a.mode == b.mode && a.palette == b.palette && a.speed == b.speed &&
         a.customColor == b.customColor;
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
