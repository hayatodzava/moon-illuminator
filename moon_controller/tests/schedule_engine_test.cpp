#include "../schedule_engine.h"
#include "../catalog.h"
#include "../effects.h"

#include "test_support.h"

#include <string.h>

using namespace moon;

static Command makeCommand(uint16_t id, uint16_t minute, uint8_t changes) {
  Command c{};
  c.id = id;
  c.minuteOfDay = minute;
  c.changes = changes;
  // Безопасные допустимые значения для всех потенциально изменяемых полей.
  c.power = 1;
  c.mode = MODE_BREATHE;
  c.brightness = 50;
  c.palette = 2;
  c.speed = 60;
  c.customColor = 0x123456;
  return c;
}

int main() {
  CHECK(MODE_ENUM_END == MODE_COUNT);
  CHECK(MODE_COUNT == 17);
  CHECK(PALETTE_COUNT == 14);
  CHECK(PALETTE_ID_COUNT == PALETTE_COUNT + 3);
  CHECK(PALETTE_CUSTOM_INDEX == PALETTE_COUNT);
  CHECK(PALETTE_CUSTOM2_INDEX == PALETTE_COUNT + 1);
  CHECK(PALETTE_CUSTOM3_INDEX == PALETTE_COUNT + 2);
  CHECK(modeIndex("solid") == 0);
  CHECK(modeIndex("confetti") == 15);
  CHECK(modeIndex("clock") == MODE_CLOCK);
  CHECK(modeIndex("clock") == 16);
  CHECK(modeIndex("no-such-mode") == -1);
  CHECK(paletteIndex("amber") == 0);
  CHECK(paletteIndex("prism") == 13);
  CHECK(paletteIndex("custom") == PALETTE_CUSTOM_INDEX);
  CHECK(paletteIndex("custom2") == PALETTE_CUSTOM2_INDEX);
  CHECK(paletteIndex("custom3") == PALETTE_CUSTOM3_INDEX);
  CHECK(paletteIndex("no-such-palette") == -1);
  CHECK(sizeof(LightState) == 18);
  CHECK(sizeof(Command) == 14);

  const LightState defaults = defaultState();
  CHECK(isValidState(defaults));
  CHECK(defaults.power == 0);
  CHECK(defaults.customColor == DEFAULT_CUSTOM_COLOR);
  CHECK(defaults.gradientColor2 == DEFAULT_GRADIENT_COLOR2);
  CHECK(defaults.gradientColor3 == DEFAULT_GRADIENT_COLOR3);
  CHECK(defaults.gradientPositions[0] == 0);
  CHECK(defaults.gradientPositions[1] == 128);
  CHECK(defaults.gradientPositions[2] == 192);
  CHECK(defaults.clockDirection == 0);
  LightState counterClockwise = defaults;
  counterClockwise.clockDirection = 1;
  CHECK(isValidState(counterClockwise));
  CHECK(!statesEqual(defaults, counterClockwise));
  counterClockwise.clockDirection = 2;
  CHECK(!isValidState(counterClockwise));
  LightState clockMode = defaults;
  clockMode.mode = MODE_CLOCK;
  CHECK(isValidState(clockMode));

  Command c = makeCommand(1, 9 * 60, CHANGE_BRIGHTNESS);
  CHECK(isValidCommand(c));
  c.changes |= CHANGE_MODE | CHANGE_PALETTE | CHANGE_POWER | CHANGE_SPEED;
  CHECK(isValidCommand(c));
  c.id = 0;
  CHECK(!isValidCommand(c));
  c = makeCommand(1, 1440, CHANGE_POWER);
  CHECK(!isValidCommand(c));
  c = makeCommand(1, 1321, CHANGE_POWER);  // 22:01 — любая минута допустима
  CHECK(isValidCommand(c));
  c = makeCommand(1, 0, 0);
  CHECK(!isValidCommand(c));
  c = makeCommand(1, 0, 0x80);
  CHECK(!isValidCommand(c));
  c = makeCommand(1, 0, CHANGE_MODE);
  c.mode = MODE_COUNT;
  CHECK(!isValidCommand(c));
  c = makeCommand(1, 0, CHANGE_PALETTE);
  c.palette = PALETTE_ID_COUNT;
  CHECK(!isValidCommand(c));
  c.palette = PALETTE_CUSTOM_INDEX;
  c.customColor = 0xABCDEF;
  CHECK(isValidCommand(c));
  CHECK(static_cast<uint32_t>(c.customColor) == 0xABCDEF);
  c.palette = PALETTE_CUSTOM2_INDEX;
  CHECK(isValidCommand(c));
  c.palette = PALETTE_CUSTOM3_INDEX;
  CHECK(isValidCommand(c));
  c = makeCommand(1, 0, CHANGE_BRIGHTNESS);
  c.brightness = 0;
  CHECK(!isValidCommand(c));
  c.brightness = 101;
  CHECK(!isValidCommand(c));
  c = makeCommand(1, 0, CHANGE_SPEED);
  c.speed = 0;
  CHECK(!isValidCommand(c));
  c.speed = 101;
  CHECK(!isValidCommand(c));
  c = makeCommand(1, 0, CHANGE_POWER);
  c.power = 2;
  CHECK(!isValidCommand(c));

  // Частичное изменение: только яркость, остальные поля не трогаем.
  LightState state = defaults;
  Command brightnessOnly = makeCommand(10, 540, CHANGE_BRIGHTNESS);
  brightnessOnly.brightness = 17;
  const LightState before = state;
  CHECK(applyCommandsAtMinute(&brightnessOnly, 1, 539, state) == 0);
  CHECK(statesEqual(state, before));
  CHECK(applyCommandsAtMinute(&brightnessOnly, 1, 540, state) == 1);
  CHECK(state.brightness == 17);
  CHECK(state.power == before.power);
  CHECK(state.mode == before.mode);
  CHECK(state.palette == before.palette);
  CHECK(state.speed == before.speed);
  CHECK(state.customColor == before.customColor);

  // Ежедневно: одна и та же команда срабатывает в любой день, включая выходные.
  state = defaults;
  CHECK(applyCommandsAtMinute(&brightnessOnly, 1, 540, state) == 1);
  state = defaults;
  CHECK(applyCommandsAtMinute(&brightnessOnly, 1, 540, state) == 1);
  CHECK(state.brightness == 17);

  // Команда на 20:01 — ровно в 20:01; в 20:00 и 20:02 не срабатывает.
  Command at2001 = makeCommand(11, 20 * 60 + 1, CHANGE_BRIGHTNESS);
  at2001.brightness = 33;
  state = defaults;
  CHECK(applyCommandsAtMinute(&at2001, 1, 20 * 60, state) == 0);
  CHECK(applyCommandsAtMinute(&at2001, 1, 20 * 60 + 1, state) == 1);
  CHECK(state.brightness == 33);
  state = defaults;
  CHECK(applyCommandsAtMinute(&at2001, 1, 20 * 60 + 2, state) == 0);
  state = defaults;
  CHECK(applyCommandsAtMinute(&at2001, 1, 23 * 60 + 59, state) == 0);
  // Команда на 23:59 тоже допустима.
  Command at2359 = makeCommand(12, 23 * 60 + 59, CHANGE_POWER);
  at2359.power = 1;
  state = defaults;
  CHECK(applyCommandsAtMinute(&at2359, 1, 1439, state) == 1);
  CHECK(state.power == 1);

  // Несколько команд в одну минуту: порядок массива, последняя побеждает
  // только в затронутых ею полях.
  Command atNineA =
      makeCommand(20, 540, CHANGE_POWER | CHANGE_BRIGHTNESS);
  atNineA.power = 1;
  atNineA.brightness = 80;
  Command atNineB = makeCommand(21, 540, CHANGE_BRIGHTNESS | CHANGE_MODE);
  atNineB.brightness = 25;
  atNineB.mode = MODE_CANDLE;
  Command commandsForMinute[2] = {atNineA, atNineB};
  state = defaults;
  state.power = 0;
  state.palette = 9;
  state.speed = 12;
  CHECK(applyCommandsAtMinute(commandsForMinute, 2, 540, state) == 2);
  CHECK(state.power == 1);
  CHECK(state.brightness == 25);
  CHECK(state.mode == MODE_CANDLE);
  CHECK(state.palette == 9);
  CHECK(state.speed == 12);

  // Команда может выключить свет, не меняя яркость/режим.
  Command off = makeCommand(40, 1380, CHANGE_POWER);
  off.power = 0;
  state = defaults;
  state.power = 1;
  CHECK(applyCommandsAtMinute(&off, 1, 1380, state) == 1);
  CHECK(state.power == 0);
  CHECK(state.brightness == defaults.brightness);
  CHECK(state.mode == defaults.mode);

  // Все пять необязательных параметров вместе.
  Command everything = makeCommand(50, 0, CHANGE_ALL);
  everything.power = 1;
  everything.mode = MODE_CONFETTI;
  everything.brightness = 100;
  everything.palette = 13;
  everything.speed = 1;
  state = defaults;
  CHECK(applyCommandsAtMinute(&everything, 1, 0, state) == 1);
  CHECK(state.power == 1);
  CHECK(state.mode == MODE_CONFETTI);
  CHECK(state.brightness == 100);
  CHECK(state.palette == 13);
  CHECK(state.speed == 1);

  // Произвольный цвет в команде.
  Command customColor = makeCommand(51, 61, CHANGE_PALETTE);
  customColor.palette = PALETTE_CUSTOM_INDEX;
  customColor.customColor = 0x12ABEF;
  state = defaults;
  CHECK(applyCommandsAtMinute(&customColor, 1, 61, state) == 1);
  CHECK(state.palette == PALETTE_CUSTOM_INDEX);
  CHECK(state.customColor == 0x12ABEF);
  CHECK(state.mode == defaults.mode);
  CHECK(state.power == defaults.power);

  // Встроенная палитра не затирает сохранённый пользовательский цвет.
  Command builtIn = makeCommand(52, 62, CHANGE_PALETTE);
  builtIn.palette = 3;
  builtIn.customColor = 0xABCDEF;
  state = defaults;
  CHECK(applyCommandsAtMinute(&builtIn, 1, 62, state) == 1);
  CHECK(state.palette == 3);
  CHECK(state.customColor == defaults.customColor);

  // Смена только цвета: палитра становится custom, остальное не меняется.
  Command onlyColor = makeCommand(53, 63, CHANGE_PALETTE);
  onlyColor.palette = PALETTE_CUSTOM_INDEX;
  onlyColor.customColor = 0x000000;
  state = defaults;
  CHECK(applyCommandsAtMinute(&onlyColor, 1, 63, state) == 1);
  CHECK(state.palette == PALETTE_CUSTOM_INDEX);
  CHECK(state.customColor == 0);
  CHECK(state.mode == defaults.mode);

  // Пустой список и неверные входы не меняют состояние.
  state = defaults;
  CHECK(applyCommandsAtMinute(commandsForMinute, 0, 540, state) == 0);
  CHECK(statesEqual(state, defaults));
  CHECK(applyCommandsAtMinute(commandsForMinute, 2, 1440, state) == 0);
  CHECK(statesEqual(state, defaults));
  // Битый элемент пропускается, валидный рядом применяется.
  Command invalid = makeCommand(60, 540, CHANGE_BRIGHTNESS);
  invalid.brightness = 255;
  Command mixed[2] = {invalid, atNineA};
  state = defaults;
  CHECK(applyCommandsAtMinute(mixed, 2, 540, state) == 1);
  CHECK(state.brightness == 80);

  // Состояние с пользовательским цветом валидно, с лишним битом — нет.
  state = defaults;
  state.palette = PALETTE_CUSTOM_INDEX;
  state.customColor = 0xFF00AA;
  CHECK(isValidState(state));
  state = defaults;
  state.palette = PALETTE_ID_COUNT;
  CHECK(!isValidState(state));

  // Двойной/тройной градиент: валидные позиции и переключение командой
  // на уже сохранённые цвета/позиции состояния.
  state = defaults;
  state.palette = PALETTE_CUSTOM2_INDEX;
  state.customColor = 0xFF2010;
  state.gradientColor2 = 0x1040FF;
  state.gradientPositions[0] = 10;
  state.gradientPositions[1] = 140;
  CHECK(isValidState(state));
  state.gradientPositions[1] = 10;
  CHECK(!isValidState(state));
  state.gradientPositions[1] = 140;
  state.palette = PALETTE_CUSTOM3_INDEX;
  state.gradientColor3 = 0x20C060;
  state.gradientPositions[2] = 220;
  CHECK(isValidState(state));
  state.gradientPositions[2] = 140;
  CHECK(!isValidState(state));
  state.gradientPositions[2] = 10;
  CHECK(!isValidState(state));

  Command toDouble = makeCommand(70, 700, CHANGE_PALETTE);
  toDouble.palette = PALETTE_CUSTOM2_INDEX;
  state = defaults;
  state.customColor = 0xFF2010;
  state.gradientColor2 = 0x1040FF;
  state.gradientPositions[0] = 10;
  state.gradientPositions[1] = 140;
  state.palette = 2;
  CHECK(applyCommandsAtMinute(&toDouble, 1, 700, state) == 1);
  CHECK(state.palette == PALETTE_CUSTOM2_INDEX);
  CHECK(state.customColor == 0xFF2010);
  CHECK(state.gradientColor2 == 0x1040FF);
  CHECK(state.gradientPositions[0] == 10 && state.gradientPositions[1] == 140);

  Command toTriple = makeCommand(71, 701, CHANGE_PALETTE);
  toTriple.palette = PALETTE_CUSTOM3_INDEX;
  toTriple.customColor = 0x000000;  // не должен затирать цвета градиента
  CHECK(applyCommandsAtMinute(&toTriple, 1, 701, state) == 1);
  CHECK(state.palette == PALETTE_CUSTOM3_INDEX);
  CHECK(state.customColor == 0xFF2010);
  CHECK(state.gradientColor2 == 0x1040FF);
  CHECK(state.gradientColor3 == DEFAULT_GRADIENT_COLOR3);
  CHECK(state.gradientPositions[2] == 192);

  // Снимок сплошного цвета в команде по-прежнему применяется только к custom.
  Command solidColor = makeCommand(72, 702, CHANGE_PALETTE);
  solidColor.palette = PALETTE_CUSTOM_INDEX;
  solidColor.customColor = 0x12ABEF;
  CHECK(applyCommandsAtMinute(&solidColor, 1, 702, state) == 1);
  CHECK(state.palette == PALETTE_CUSTOM_INDEX);
  CHECK(state.customColor == 0x12ABEF);
  CHECK(state.gradientColor2 == 0x1040FF);
  CHECK(state.gradientPositions[0] == 10);

  return testSummary("schedule_engine_test");
}
