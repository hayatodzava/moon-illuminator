#pragma once

// Чистая логика «команд по времени» для светильника.
// Команда меняет только выбранные поля; остальные остаются как были.

#include <stdint.h>
#include <string.h>

#include "effects.h"
#include "catalog.h"

namespace moon {

static const uint8_t MAX_COMMANDS = 24;
static const uint8_t ALL_DAYS_MASK = 0x7F;
static const uint16_t MINUTES_PER_DAY = 1440;

enum ChangeBits : uint8_t {
  CHANGE_POWER = 1 << 0,
  CHANGE_MODE = 1 << 1,
  CHANGE_BRIGHTNESS = 1 << 2,
  CHANGE_PALETTE = 1 << 3,
  CHANGE_SPEED = 1 << 4,
  CHANGE_ALL = (1 << 5) - 1,
};

// POD без bool: структура напрямую сохраняется в EEPROM.
struct LightState {
  uint8_t power;       // 0 / 1
  uint8_t brightness;  // 1..100
  uint8_t mode;        // ModeId
  uint8_t palette;     // индекс PALETTES
  uint8_t speed;       // 1..100
};

struct Command {
  uint16_t id;
  uint16_t minuteOfDay;  // 0..1439
  uint8_t daysMask;      // бит 0 — понедельник, ..., бит 6 — воскресенье
  uint8_t enabled;       // 0 / 1
  uint8_t changes;       // ChangeBits
  uint8_t power;
  uint8_t mode;
  uint8_t brightness;
  uint8_t palette;
  uint8_t speed;
};

inline LightState defaultState() {
  LightState s{};
  s.power = 0;
  s.brightness = 55;
  s.mode = 1;  // breathe
  s.palette = 0;  // amber
  s.speed = 50;
  return s;
}

inline bool isValidState(const LightState& s) {
  return s.power <= 1 && s.brightness >= 1 && s.brightness <= 100 &&
         s.mode < MODE_COUNT && s.palette < PALETTE_COUNT && s.speed >= 1 &&
         s.speed <= 100;
}

inline bool statesEqual(const LightState& a, const LightState& b) {
  return a.power == b.power && a.brightness == b.brightness &&
         a.mode == b.mode && a.palette == b.palette && a.speed == b.speed;
}

inline bool isValidCommand(const Command& c) {
  if (c.id == 0 || c.minuteOfDay >= MINUTES_PER_DAY || c.daysMask == 0 ||
      c.daysMask > ALL_DAYS_MASK || c.enabled > 1 ||
      (c.changes & ~CHANGE_ALL) != 0 || c.changes == 0) {
    return false;
  }
  if ((c.changes & CHANGE_POWER) != 0 && c.power > 1) return false;
  if ((c.changes & CHANGE_MODE) != 0 && c.mode >= MODE_COUNT) return false;
  if ((c.changes & CHANGE_BRIGHTNESS) != 0 &&
      (c.brightness < 1 || c.brightness > 100)) {
    return false;
  }
  if ((c.changes & CHANGE_PALETTE) != 0 && c.palette >= PALETTE_COUNT) {
    return false;
  }
  if ((c.changes & CHANGE_SPEED) != 0 &&
      (c.speed < 1 || c.speed > 100)) {
    return false;
  }
  return true;
}

inline void applyCommand(const Command& c, LightState& state) {
  if (!c.enabled) return;
  if ((c.changes & CHANGE_POWER) != 0) state.power = c.power;
  if ((c.changes & CHANGE_MODE) != 0) state.mode = c.mode;
  if ((c.changes & CHANGE_BRIGHTNESS) != 0) state.brightness = c.brightness;
  if ((c.changes & CHANGE_PALETTE) != 0) state.palette = c.palette;
  if ((c.changes & CHANGE_SPEED) != 0) state.speed = c.speed;
}

// Применяет команды, время которых наступило в эту минуту. Команды одного
// времени применяются в порядке их следования в массиве. Возвращает число
// сработавших команд.
inline uint8_t applyCommandsAtMinute(const Command* commands, uint8_t count,
                                     uint8_t weekdayMonday0,
                                     uint16_t minuteOfDay,
                                     LightState& state) {
  uint8_t applied = 0;
  if (weekdayMonday0 > 6 || minuteOfDay >= MINUTES_PER_DAY) return 0;
  for (uint8_t i = 0; i < count && i < MAX_COMMANDS; ++i) {
    const Command& c = commands[i];
    if (!isValidCommand(c) || !c.enabled) continue;
    if (((c.daysMask >> weekdayMonday0) & 1U) == 0) continue;
    if (c.minuteOfDay != minuteOfDay) continue;
    applyCommand(c, state);
    ++applied;
  }
  return applied;
}

}  // namespace moon
