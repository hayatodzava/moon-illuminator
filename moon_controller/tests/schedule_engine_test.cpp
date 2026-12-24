#include "../schedule_engine.h"
#include "../catalog.h"
#include "../effects.h"

#include "test_support.h"

#include <string.h>

using namespace moon;

static Command makeCommand(uint16_t id, uint16_t minute, uint8_t days,
                           uint8_t changes) {
  Command c{};
  c.id = id;
  c.minuteOfDay = minute;
  c.daysMask = days;
  c.enabled = 1;
  c.changes = changes;
  // Безопасные допустимые значения для всех потенциально изменяемых полей.
  c.power = 1;
  c.mode = MODE_BREATHE;
  c.brightness = 50;
  c.palette = 2;
  c.speed = 60;
  return c;
}

int main() {
  CHECK(MODE_ENUM_END == MODE_COUNT);
  CHECK(MODE_COUNT == 16);
  CHECK(PALETTE_COUNT == PALETTE_ID_COUNT);
  CHECK(PALETTE_COUNT == 14);
  CHECK(modeIndex("solid") == 0);
  CHECK(modeIndex("confetti") == 15);
  CHECK(modeIndex("no-such-mode") == -1);
  CHECK(paletteIndex("amber") == 0);
  CHECK(paletteIndex("prism") == 13);
  CHECK(paletteIndex("no-such-palette") == -1);

  const LightState defaults = defaultState();
  CHECK(isValidState(defaults));
  CHECK(defaults.power == 0);

  Command c = makeCommand(1, 9 * 60, ALL_DAYS_MASK, CHANGE_BRIGHTNESS);
  CHECK(isValidCommand(c));
  CHECK(modeIndex(MODE_IDS[c.mode]) == c.mode);
  CHECK(paletteIndex(PALETTE_IDS[c.palette]) == c.palette);
  c.changes |= CHANGE_MODE | CHANGE_PALETTE | CHANGE_POWER | CHANGE_SPEED;
  CHECK(isValidCommand(c));
  c.id = 0;
  CHECK(!isValidCommand(c));
  c = makeCommand(1, 1440, ALL_DAYS_MASK, CHANGE_POWER);
  CHECK(!isValidCommand(c));
  c = makeCommand(1, 0, 0, CHANGE_POWER);
  CHECK(!isValidCommand(c));
  c = makeCommand(1, 0, 128, CHANGE_POWER);
  CHECK(!isValidCommand(c));
  c = makeCommand(1, 0, ALL_DAYS_MASK, 0);
  CHECK(!isValidCommand(c));
  c = makeCommand(1, 0, ALL_DAYS_MASK, 0x80);
  CHECK(!isValidCommand(c));
  c = makeCommand(1, 0, ALL_DAYS_MASK, CHANGE_MODE);
  c.mode = MODE_COUNT;
  CHECK(!isValidCommand(c));
  c = makeCommand(1, 0, ALL_DAYS_MASK, CHANGE_PALETTE);
  c.palette = PALETTE_COUNT;
  CHECK(!isValidCommand(c));
  c = makeCommand(1, 0, ALL_DAYS_MASK, CHANGE_BRIGHTNESS);
  c.brightness = 0;
  CHECK(!isValidCommand(c));
  c.brightness = 101;
  CHECK(!isValidCommand(c));
  c = makeCommand(1, 0, ALL_DAYS_MASK, CHANGE_SPEED);
  c.speed = 0;
  CHECK(!isValidCommand(c));
  c.speed = 101;
  CHECK(!isValidCommand(c));
  c = makeCommand(1, 0, ALL_DAYS_MASK, CHANGE_POWER);
  c.power = 2;
  CHECK(!isValidCommand(c));
  c = makeCommand(1, 0, ALL_DAYS_MASK, CHANGE_POWER);
  c.enabled = 2;
  CHECK(!isValidCommand(c));

  // Частичное изменение: только яркость, остальные поля не трогаем.
  LightState state = defaults;
  Command brightnessOnly =
      makeCommand(10, 540, ALL_DAYS_MASK, CHANGE_BRIGHTNESS);
  brightnessOnly.brightness = 17;
  const LightState before = state;
  CHECK(applyCommandsAtMinute(&brightnessOnly, 1, 0, 539, state) == 0);
  CHECK(statesEqual(state, before));
  CHECK(applyCommandsAtMinute(&brightnessOnly, 1, 0, 540, state) == 1);
  CHECK(state.brightness == 17);
  CHECK(state.power == before.power);
  CHECK(state.mode == before.mode);
  CHECK(state.palette == before.palette);
  CHECK(state.speed == before.speed);

  // Выключенная команда и неподходящий день недели игнорируются.
  Command disabled = brightnessOnly;
  disabled.enabled = 0;
  disabled.brightness = 99;
  state = defaults;
  CHECK(applyCommandsAtMinute(&disabled, 1, 0, 540, state) == 0);
  CHECK(state.brightness == defaults.brightness);
  Command tuesdayOnly = makeCommand(11, 540, 1 << 1, CHANGE_BRIGHTNESS);
  tuesdayOnly.brightness = 33;
  state = defaults;
  CHECK(applyCommandsAtMinute(&tuesdayOnly, 1, 0, 540, state) == 0);
  CHECK(applyCommandsAtMinute(&tuesdayOnly, 1, 1, 540, state) == 1);
  CHECK(state.brightness == 33);

  // Несколько команд в одну минуту: порядок массива, последняя побеждает
  // только в затронутых ею полях.
  Command atNineA =
      makeCommand(20, 540, ALL_DAYS_MASK, CHANGE_POWER | CHANGE_BRIGHTNESS);
  atNineA.power = 1;
  atNineA.brightness = 80;
  Command atNineB =
      makeCommand(21, 540, ALL_DAYS_MASK, CHANGE_BRIGHTNESS | CHANGE_MODE);
  atNineB.brightness = 25;
  atNineB.mode = MODE_CANDLE;
  Command commandsForMinute[2] = {atNineA, atNineB};
  state = defaults;
  state.power = 0;
  state.palette = 9;
  state.speed = 12;
  CHECK(applyCommandsAtMinute(commandsForMinute, 2, 0, 540, state) == 2);
  CHECK(state.power == 1);
  CHECK(state.brightness == 25);
  CHECK(state.mode == MODE_CANDLE);
  CHECK(state.palette == 9);
  CHECK(state.speed == 12);

  // Команда может выключить свет, не меняя яркость/режим.
  Command off = makeCommand(40, 1380, ALL_DAYS_MASK, CHANGE_POWER);
  off.power = 0;
  state = defaults;
  state.power = 1;
  CHECK(applyCommandsAtMinute(&off, 1, 0, 1380, state) == 1);
  CHECK(state.power == 0);
  CHECK(state.brightness == defaults.brightness);
  CHECK(state.mode == defaults.mode);

  // Все пять необязательных параметров вместе.
  Command everything = makeCommand(50, 0, 1 << 6, CHANGE_ALL);
  everything.power = 1;
  everything.mode = MODE_CONFETTI;
  everything.brightness = 100;
  everything.palette = 13;
  everything.speed = 1;
  state = defaults;
  CHECK(applyCommandsAtMinute(&everything, 1, 6, 0, state) == 1);
  CHECK(state.power == 1);
  CHECK(state.mode == MODE_CONFETTI);
  CHECK(state.brightness == 100);
  CHECK(state.palette == 13);
  CHECK(state.speed == 1);
  // В воскресенье (6) сработало, в понедельник (0) при маске только Вс — нет.
  state = defaults;
  CHECK(applyCommandsAtMinute(&everything, 1, 0, 0, state) == 0);
  CHECK(statesEqual(state, defaults));

  // Пустой список и неверные входы не меняют состояние.
  state = defaults;
  CHECK(applyCommandsAtMinute(commandsForMinute, 0, 0, 540, state) == 0);
  CHECK(statesEqual(state, defaults));
  CHECK(applyCommandsAtMinute(commandsForMinute, 2, 7, 540, state) == 0);
  CHECK(applyCommandsAtMinute(commandsForMinute, 2, 0, 1440, state) == 0);
  CHECK(statesEqual(state, defaults));

  // Битый элемент пропускается, валидные рядом — применяются.
  Command mixed[2] = {disabled, atNineA};
  mixed[0].enabled = 0;
  state = defaults;
  CHECK(applyCommandsAtMinute(mixed, 2, 0, 540, state) == 1);
  CHECK(state.brightness == 80);
  mixed[0].enabled = 1;
  mixed[0].brightness = 255;
  state = defaults;
  CHECK(applyCommandsAtMinute(mixed, 2, 0, 540, state) == 1);
  CHECK(state.brightness == 80);

  return testSummary("schedule_engine_test");
}
