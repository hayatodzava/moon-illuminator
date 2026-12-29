# Прошивка «Луна» v0.5.1 для ESP8266 D1 mini Pro

Управляет 82 WS2812B в замкнутом кольце на D5, читает комнатный DS18B20 на
D7, поднимает Wi‑Fi‑портал, принимает HTTP API, обновляется по Wi‑Fi и хранит
настройки в EEPROM. Версия для OTA: **`0.5.1`**.

## Файлы

| Файл | Назначение |
|---|---|
| `moon_controller.ino` | Прошивка: Wi‑Fi, HTTP, OTA, расписание, EEPROM, вывод LED. |
| `config.h` | Пины, `LED_COUNT=82`, `FIRMWARE_VERSION="0.5.1"`, границы лимита тока, имя/пароль точки, тайминги. |
| `catalog.h` | ID 17 режимов (`clock` добавлен последним) и 17 палитр: 14 встроенных + `custom`, `custom2`, `custom3`. |
| `effects.h` | 17 режимов (16 анимаций + `MODE_CLOCK`), `Rgb24`, `Palette` с позициями, `makeCustomPalette()` (1 цвет), `makeCustom2Palette()`, `makeCustom3Palette()`, `makeClockPalette()` (роли без сортировки), `renderClock()` (фон — `kClockBackgroundBrightness`), циклический `samplePalette()`. |
| `wire_utils.h` | Разбор HEX/беззнаковых значений для Wi‑Fi формы. |
| `wifi_policy.h/.cpp` | Чистая политика первого подключения, fallback точки и забывания сети. |
| `schedule_engine.h` | Ежедневное расписание на 24 часа без дней недели; тестируется на ПК. |
| `tests/` | Host‑тесты эффектов, расписания и Wi‑Fi‑политики (MSVC, запуск `run_tests.cmd`). |

## Сборка и прошивка

Окружение проверки: Arduino CLI 1.4.1, ядро **esp8266 3.1.2**, библиотеки
**FastLED 3.10.10**, **OneWire 2.3.8**, **DallasTemperature 4.1.0**,
**ArduinoJson 7.4.3**.

```powershell
arduino-cli compile --fqbn "esp8266:esp8266:d1_mini:eesz=4M2M" --warnings default moon_controller
.\moon_controller\tests\run_tests.cmd
```

Финальная сборка v0.5.1: RAM 37 548 / 80 192 (46 %), IRAM 61 459 / 65 536
(93 %), flash‑код 372 080 / 1 048 576 (35 %). Бинарник
`moon-controller-0.5.1.bin` — **414 576 байт**, SHA‑256
`89b68ff5d34641ef568ae03d14dc984705b363e04fa67d6474f79568c8b279ce`,
заголовок `0xE9`. Arduino CLI с конфигурацией Arduino IDE дал побайтно тот же
бинарник. `static_assert` проверяет размеры `LightState=18`, `Command=14`,
старая раскладка v3=508, новая `PersistedConfig` v4=**466 байт** ≤512.

В Arduino IDE: открыть `moon_controller.ino`, плата **`LOLIN(WEMOS) D1 R2 & mini`**,
Flash Size **`4MB (FS:2MB OTA:~1019KB)`**, Erase Flash `All Flash Contents`.
Библиотеки установить через Library Manager или в папку `libraries` скетчбука,
указанную в настройках Arduino IDE, затем перезапустить IDE. Если используете
другой скетчбук/CLI, при `FastLED.h: No such file` проверьте, что все четыре
библиотеки лежат в его `libraries`.

**Первая OTA‑версия — только USB:** v0.1.0 не знала `/api/update`. В v0.5.1
обновление возможно из приложения v0.5.1; прошивка отдаёт `/api/status` с
`version` и принимает образ. При несовпадении `real/configured` flash в
Serial — пересобрать с правильным FQBN/Flash Size. На реальной плате
авторами не запускалось, проверены сборка и host‑тесты.

## Пины, кольцо и питание

| Цепь | Пин / подключение |
|---|---|
| WS2812B DIN | **D5 (GPIO14)** через резистор 330–470 Ом; рекомендуем буфер 74HCT125/74AHCT125. |
| WS2812B 5V/GND | Внешний БП 5 В, общий GND с ESP; на ленте 470–1000 мкФ. |
| DS18B20 DATA | **D7 (GPIO13)**, подтяжка 4,7 кОм к 3V3; питание 3V3/GND. |
| DS18B20 корпус | Снаружи — измеряет **температуру комнаты**. |

**D6 (GPIO12) не используется:** это strapping‑пин; подтяжка 1‑Wire при
сбросе может не пустить ESP8266 в загрузку. D7 не strapping. `OneWire` не
опрашивает шину во время OTA и старта. 82 LED замкнуты: LED0 после нижней
точки, LED81 перед ней; индексация кольца по модулю. DS18B20 опрашивается
каждые 5 с асинхронно, без `delay`; термозащита удалена — датчик показывает
комнату, а не нагрев ленты. Старые поля `thermal*` в статусе остаются
`normal/false/100` для совместимости с app v0.1.0.

82 белых на максимуме требуют примерно **4,9 А**. Внешний БП — **5 В ≥ 5 А**.
`CURRENT_LIMIT_MA` в `config.h` — только значение по умолчанию **1800 мА**.
Пользователь меняет лимит в приложении (`PUT /api/state` `currentLimitMa`,
100–5000 мА), значение сохраняется в EEPROM и сразу применяется через
`FastLED.setMaxPowerInVoltsAndMilliamps`. FastLED сама снижает яркость, чтобы
уложиться в оценку; `powerLimited` показывает, что ограничитель активен.
Это программная оценка, не замена правильному БП и предохранителю.

## `config.h`

| Константа | v0.5.1 | Смысл |
|---|---|---|
| `FIRMWARE_VERSION` | `"0.5.1"` | `/api/status`, mDNS TXT и OTA. |
| `LED_PIN` / `TEMP_PIN` | D5 / D7 | Лента / 1‑Wire. |
| `LED_COUNT` | 82 | Замкнутое кольцо, стык внизу. |
| `CURRENT_LIMIT_MA` | 1800 | Умолчание лимита, меняется в приложении и хранится в EEPROM. |
| `CURRENT_LIMIT_MIN_MA` / `MAX_MA` | 100 / 5000 | Допустимый диапазон API и ползунка. |
| `WIFI_AP_FALLBACK_MS` / `WIFI_RETRY_MS` | 30000 / 20000 | Подъём точки при недоступной сети / повторные STA‑попытки. |
| `OTA_REBOOT_DELAY_MS` / `WIFI_FORGET_DELAY_MS` | 700 / 700 | Задержка ответа перед перезагрузкой/отключением. |

Остальные тайминги и дефолты точки (`MoonLamp-Setup` / `moonlamp`) — в
`config.h`. Часовой пояс задаётся там же (Москва UTC+3).

## Wi‑Fi, портал, mDNS и забывание

- Без сохранённой сети сразу поднимается AP `MoonLamp-Setup`, пароль
  `moonlamp` (меняется в `config.h`), captive portal и `http://192.168.4.1/setup`.
- Сохранённые SSID/пароль проверяются на корректную запись (видимая строка).
- Нет сети 30 с → AP поднимается, но `WiFi.begin` продолжает попытки каждые
  20 с даже при открытом портале; успешное подключение гасит портал.
- mDNS: `moonlamp.local`, HTTP‑сервис и TXT `device=moonlamp`,
  `version=0.5.1`. mDNS полезен для имени, но приложение находит лампу также
  активным HTTP‑сканом /24 и UDP‑broadcast.
- `POST /api/wifi/forget`: отвечает `{ok:true,forgetScheduled:true,delayMs:700}`,
  через ~0,7 с стирает SSID/пароль из EEPROM, отключает STA, останавливает
  mDNS и поднимает точку. Приложение предупреждает о повторном первом
  подключении. `409 update_in_progress` во время OTA.
- API без пароля — только доверенная домашняя сеть.

## Расписание и EEPROM

EEPROM‑блок 512 байт. Текущая раскладка `PersistedConfig` версии **4** (magic
`MOON`, CRC32), **466 байт**: `wifiSsid[33]`, `wifiPassword[65]`,
`LightState` (18 байт), `currentLimitMa` (uint16), счётчик команд, до 24
`Command` (14 байт), CRC. `LightState` (выравнивание 1, без `#pragma pack`):
`Rgb24 customColor` (3 байта), `Rgb24 gradientColor2` (3), `Rgb24
gradientColor3` (3), `gradientPositions[3]` (0..255), `power`, `brightness`
1..100, `mode` 0..16 (`16 = clock`, часы), `palette` 0..16 (`14 = custom`,
`15 = custom2`, `16 = custom3`), `speed` 1..100, `clockDirection` (0 — по
часовой, 1 — против; раньше здесь был резервный байт, у записей v0.4 он
равен 0). `Rgb24` — три байта R/G/B,
свободно присваивается из `uint32_t` и обратно. Для активного `custom2`
позиции 0 и 1 различны; для `custom3` различны все три.
`Command`: `id` 1..65535, `minuteOfDay` **0..1439**, `Rgb24 customColor`,
маска `changes`, `power`, `mode`, `brightness`, `palette`, `speed`. Дней
недели и `enabled` нет: каждая валидная команда срабатывает ежедневно.
Валидная команда меняет хотя бы одно поле. Снимок сплошного цвета хранится
только для `palette == custom`; `custom2/custom3` лишь переключают палитру,
используя сохранённые в `LightState` цвета и позиции на момент срабатывания.

- Команда — событие ровно в минуту `minuteOfDay` (любую, включая 20:01 и
  23:59); при нескольких командах в минуту применяются в порядке массива.
  Прошедшие минуты не догоняются после перезагрузки/связи; после первой
  синхронизации NTP применяются команды текущей минуты. `PUT /api/schedule`
  не меняет текущий свет. Ручные изменения из приложения действуют до
  следующей команды. Изменения света/расписания сохраняются через ~2,5 с
  после последнего изменения; `PUT /api/schedule` сохраняет всю конфигурацию
  сразу после проверки и не трогает состояние света. После выключения/сброса
  применяется последнее сохранённое состояние — команды при загрузке не
  «догоняются».
- **Миграция v3 → v4 (v0.3.0 → v0.4.0):** читается старая структура
  `PersistedConfigV3` (508 байт), проверяется CRC и поля. Wi‑Fi, лимит тока,
  состояние (`power/brightness/mode/palette/speed/customColor`) и все команды
  переносятся; старый `customColor` становится сплошным `Rgb24`, новые
  градиенты получают умолчания: цвет2 `#4D8DFF`, цвет3 `#FF4D8A`, позиции
  `[0,128,192]`. Затем новая раскладка пишется в EEPROM и проверяется
  `hasValidContents`; при ошибке записи настройки остаются в RAM до
  перезагрузки. В Serial успех: `EEPROM: migrated v3 -> v4`.
- **Миграция v1 → v4 (v0.2.0 → v0.4.0):** Wi‑Fi, свет и команды переносятся,
  `daysMask`/`enabled` отбрасываются (команды ежедневные), `customColor`
  получает `#FFB86B`, лимит — 1800, новые градиенты — умолчания. Битый/чужой
  CRC → пустой конфиг с точкой настройки.
- **Обновление v0.4.0 → v0.5.0 → v0.5.1:** раскладка остаётся **v4** (466 байт),
  миграция не нужна. Прежний резервный байт `LightState` стал
  `clockDirection`: 0 — часы по часовой, 1 — против; у сохранений v0.4 он
  был 0, поэтому после обновления часы идут по часовой. Wi‑Fi, лимит тока,
  свет, цвета и команды сохраняются.

## HTTP API

JSON UTF‑8, HTTP/1.1 порт 80. Неизвестные поля игнорируются. Ошибки:
`{"ok":false,"error":"код"}` с кодом 400/404/409/413/500. `Cache-Control: no-store`.
Пока идёт OTA, лента и расписание заморожены, доступны только статус/ошибка
обновления и служебные обработчики; попытки менять состояние/расписание/
забывать сеть во время записи получают `409 update_in_progress`.

### `GET /api/status` (и `GET /api/state`)

```json
{
  "device": "moonlamp", "version": "0.5.1",
  "power": true, "brightness": 70, "mode": "breathe", "palette": "custom3",
  "color": 3368652, "color2": 2280584, "color3": 16731530,
  "positions": [20, 100, 180],
  "speed": 50, "currentLimitMa": 1800, "powerLimited": false,
  "outputOn": true, "effectiveBrightness": 70, "ledCount": 82,
  "temperature": 23.4, "temperatureValid": true, "temperatureSource": "room",
  "thermal": "normal", "thermalLimited": false, "thermalLimitPercent": 100,
  "connected": true, "portalActive": false, "wifiProvisioned": true,
  "wifiMode": "home", "ip": "192.168.1.42", "rssi": -58, "apSsid": "",
  "hostname": "moonlamp", "port": 80, "timeSynced": true, "epoch": 1798123456,
  "localTime": "2026-12-24 20:01:00", "timezone": "Europe/Moscow (UTC+3)",
  "clockClockwise": true,
  "commandsCount": 3, "clockSource": "ntp"
}
```

`color`, `color2`, `color3` — сохранённые пользовательские цвета (целые
0xRRGGBB, 0…16777215; в примере `color=0x3366CC`, `color2=0x22CC88`,
`color3=0xFF4D8A`), даже когда активна встроенная палитра или один цвет.
`positions` — [3] чисел 0..255 вокруг кольца: 0 — LED 0 сразу после нижнего
стыка, далее по ленте. Для `custom2` используются первые две позиции, для
`custom3` — все три; у активного градиента занимающие места должны быть
различны. `palette:"custom"` — сплошной `color`, без градиента.
`clockClockwise` — направление стрелок в режиме `clock`: `true` — по часовой
стрелке (по умолчанию), `false` — против. Время для стрелок берётся из
`localTime`/NTP на лампе; пока время не синхронизировано, светится только фон.
`temperature` = `null` и `temperatureValid:false`, если датчик не отвечает;
на яркость это не влияет. `powerLimited` — FastLED снизила последний кадр из‑за
`currentLimitMa`.

### `PUT /api/state`

Одно или несколько полей: `power` (bool), `brightness` (1..100), `mode` (ID),
`palette` (ID, включая `"custom"`, `"custom2"`, `"custom3"`), `color`, `color2`,
`color3` (int 0…0xFFFFFF), `positions` (массив ровно из 3 целых 0..255),
`speed` (1..100), `currentLimitMa` (int 100…5000), `clockClockwise` (bool).
Тело ≤ 512 байт.

```json
{"power": true, "brightness": 45, "mode": "stars", "palette": "custom3",
 "color": 3368652, "color2": 2280584, "color3": 16731530,
 "positions": [20, 100, 180], "speed": 60, "currentLimitMa": 2500,
 "clockClockwise": true}
```

`color` без `palette` включает сплошной `"custom"`; `color2` без `palette`
включает `"custom2"`, `color3` без `palette` — `"custom3"`. `palette:"custom"`,
`"custom2"`, `"custom3"` без цветов/позиций включают ранее сохранённые
данные. `color2` разрешён только для `custom2/custom3`, `color3` и
`positions` только для соответствующих градиентов; сочетание с встроенной
палитрой или одиночным `custom` отклоняется (`color_requires_custom_palette`,
`color2_requires_gradient_palette`, `color3_requires_custom3_palette`,
`positions_require_gradient_palette`). Одинаковые позиции активного градиента
дают `duplicate_gradient_positions`. После валидации конфигурация
сразу пишется в EEPROM; при ошибке записи — 500 `storage_write_failed`, состояние не
меняется. Возвращает свежий `/api/status`. Ошибки: `missing_body`, 413
`payload_too_large`, `invalid_json_object`, `invalid_power`, `invalid_brightness`,
`brightness_out_of_range`, `invalid_mode`, `unknown_mode`, `invalid_palette`,
`unknown_palette`, `invalid_color`, `color_out_of_range`,
`color_requires_custom_palette`, `invalid_color2`, `color2_out_of_range`,
`invalid_color3`, `color3_out_of_range`, `invalid_positions`,
`positions_out_of_range`, перечисленные выше `*_requires_*`,
`duplicate_gradient_positions`, `invalid_speed`, `speed_out_of_range`,
`invalid_current_limit`, `current_limit_out_of_range`, `no_supported_fields`.
Для `clockClockwise` неверный тип (не bool) даёт `invalid_clock_direction`.
Режим часов включается `mode:"clock"`; у прошивки v0.4.0 он вернёт
`unknown_mode`.

### `GET /api/schedule` и `PUT /api/schedule`

GET: `{"ok":true,"commands":[...]}`. PUT — полная замена:
`{"commands":[{...}, ...]}` (до 24, возможно `[]`). Поля команды: обязательные
`id` (1..65535, уникальный) и `minuteOfDay` (0..1439); необязательные
`power` (bool), `brightness` (1..100), `mode`, `palette`, `color` (int
0…0xFFFFFF), `speed` (1..100). Нужно хотя бы одно изменяемое поле. Команда
со своим цветом: `{"palette":"custom","color":3368652}` или только
`{"color":3368652}`; `palette:"custom"` без `color` в команде запрещена, а
`color` с встроенной палитрой — тоже. Палитры `custom2`/`custom3` в команде
указываются без `color`: `{"palette":"custom2"}` включает текущий сохранённый
в лампе градиент (цвета/позиции в команде не хранятся и не принимаются).
Ответ на PUT: `{"ok":true,"commands":[...]}`.
В GET/PUT каждая команда дополняется `"daysMask":127,
"enabled":true` **только для совместимости со старым приложением**; при
разборе эти поля игнорируются. Ошибки: `missing_body`, 413 `payload_too_large`,
`expected_object_with_commands_array`, `too_many_commands`, `command_must_be_object`,
`invalid_command_required_fields`, `command_value_out_of_range`,
`invalid_command_power`, `invalid_command_brightness`, `invalid_command_speed`,
`invalid_command_mode`, `unknown_command_mode`, `invalid_command_palette`,
`unknown_command_palette`, `invalid_command_color`,
`command_color_requires_custom_palette`, `command_custom_color_required`,
`command_changes_nothing`, `invalid_command`, `duplicate_command_id`, 500
`storage_write_failed`. Во время OTA PUT состояния, расписания и забывание Wi‑Fi
отвечают 409 `update_in_progress`.

### `GET /api/catalog`

`{"ok":true,"modes":["solid", ...17],"palettes":["amber", ...14,"custom","custom2","custom3"]}`.
ID режимов: `solid`, `breathe`, `wave`, `comet`, `stars`, `rainbow`, `flame`,
`aurora`, `pulse`, `eclipse`, `orbit`, `meteor`, `tide`, `candle`, `plasma`,
`confetti`, `clock`. Встроенные палитры: `amber`, `moonlight`, `ocean`, `sunset`,
`aurora`, `ember`, `sakura`, `emerald`, `nebula`, `ice`, `candy`, `forest`,
`lavender`, `prism`; `custom` — сплошной цвет, `custom2`/`custom3` — свои
градиенты из 2/3 цветов.

### `POST /api/wifi/forget` — см. Wi‑Fi выше.

### `POST /api/update` — OTA

`multipart/form-data`, поле `firmware`, только один файл образа `.bin`.
Ориентируется на 409 `update_in_progress` (уже идёт запись). На старте
обработчика свет гасится, `Update.begin((freeSketchSpace - 0x1000) &
0xFFFFF000)`, `Update.runAsync(true)`, потоково `Update.write`. Успех —
`{ok:true,restarting:true,bytes:N}`, затем `ESP.restart()` через ~0,7 с.
Ошибка — 500 `{"ok":false,"error":"update_failed","detail":"...","bytesWritten":N}`
(без данных — `no_update_data`); свет возвращается, конфиг не затирается.
Отдельного GET `/api/update` нет. Повторный POST во время активной загрузки
отклоняется `409 update_in_progress`.
После перезагрузки приложение ждёт `/api/status` с новой версией. Кнопки
«откатить» нет. Первая OTA‑версия ставится по USB из‑за v0.1.0.

### UDP‑поиск

Порт **4211**, broadcast на `255.255.255.255` и адрес .255 каждой IPv4‑сети;
токен `MOONLAMP_DISCOVER`. Лампа отвечает JSON:
`{"device":"moonlamp","hostname":"moonlamp","ip":"192.168.1.42","port":80,"version":"0.5.1"}`.
В режиме точки `ip` = `192.168.4.1`. Приложение дополнительно ищет лампу
активным HTTP‑сканом и по `moonlamp.local` — ответ приходит с любым из IP.

## Эффекты, палитры и плавность кольца

`smooth` основан на
`EffectRenderer::render(mode, palette, count, now, speed, out, clockMinuteOfDay, clockClockwise)`
без Arduino; рендер детерминирован для одинаковых входов. Подробные формулы
режимов — в `effects.h`; контактный лист — в `../docs/effects_preview.png`
(лист относится к 16 анимациям; часы описаны ниже).

Градиент палитры теперь **замкнутый**: `samplePalette()` считает позицию по
модулю 1, между опорными цветами применяет `smoothstep`, а после последнего
цвета плавно возвращает к первому (`stops[(i+1)%N]`). Для обычной палитры из
N цветов цикл состоит из N переходов (последний→первый). Поэтому на стыке
LED81→LED0 нет скачка цвета. Пространственные фазы всех градиентных режимов
целочисленные либо симметричные по кольцу; в «Авроре» и «Затмении» убраны
нецелые множители. `makeCustomPalette(0xRRGGBB)` возвращает **одну остановку**
ровно выбранного RGB (`stopCount=1`): «Свой цвет» сплошной, анимации меняют
только яркость/искры вокруг него, `MODE_SOLID` даёт одинаковый цвет на всех
LED. `makeCustom2Palette(c1,c2,p1,p2)` и `makeCustom3Palette(c1,c2,c3,p1,p2,p3)`
создают `Palette` с `positioned=1`: опорные точки сортируются по позициям
0..255, `samplePalette()` идёт по кольцу `x=frac(pos)*256`, находит нужный
интервал и применяет smoothstep; за последней точкой плавно переходит к первой
через замыкающий интервал. Одинаковые позиции недопустимы для активного
градиента. Приложение повторяет алгоритм в `samplePaletteDef` для превью
(33 цветных сэмпла) и цвета маркеров расписания.

### Режим «Часы» (`MODE_CLOCK`, 17-й)

`renderClock(palette, count, minuteOfDay, clockwise, out)` рисует стрелки на
кольце из `count` диодов. Угол 0° — 12 часов, отсчёт по часовой стрелке
(3:00 — 90°, 6:00 — 180°, 9:00 — 270°). LED 0 и LED `count-1` находятся по
сторонам нижнего стыка; позиция LED `i` — `(i+0.5)·360/count` от низа по
часовой стрелке. Часовая стрелка: `(час%12 + минута/60)·30°`, минутная:
`минута·6°`. Номер LED — `lround(Δ/шаг − 0.5)` от низа (положительное
направление — по часовой; при `clockwise=false` зеркалируется). Точное
попадание вниз (угол 180°, например 6:00 или 18:00) зажигает оба крайних
диода 0 и 81. Сначала рисуется часовая, затем минутная — при совпадении
минутный цвет важнее.

Роли цветов (`makeClockPalette(c1,c2,c3,colorCount)` строит `Palette` **без
сортировки** по позициям; при рендере `stopCount` важен):

- `stopCount == 1` — фон чёрный, час и минута цветом `stops[0]`;
- `stopCount == 2` — фон `stops[0]` (приглушённый), обе стрелки `stops[1]`;
- `stopCount >= 3` — фон `stops[0]` (приглушённый), час `stops[1]`,
  минута `stops[2]`.

Фон намеренно тусклее стрелок: `kClockBackgroundBrightness = 0.15f`, каждый
фоновый диод получает `rgbScale(background, 0.15)` (каналы округляются к
ближайшему: `0xFF0000` → `0x260000`). Стрелки рисуются полным цветом
`stops[1]`/`stops[2]`, поэтому при двух-трёх цветах ровный фон не перебивает
их. У `stopCount == 1` фон чёрный и остаётся чёрным.

Пользовательские палитры: `custom` → один цвет; `custom2` → цвет 1 и цвет 2;
`custom3` → цвет 1, цвет 2, цвет 3 (в порядке выбора, а не по сохранённым
позициям градиента). Встроенные палитры передаются в `renderClock` как есть:
берутся их первые остановки. При несинхронизированном времени
(`clockMinuteOfDay == 0xFFFF`, любое значение `>= 1440`) все LED получают
фон. Направление приходит из `state.clockDirection` (0 — по часовой,
1 — против). В `serviceLeds` для `MODE_CLOCK` локальное время читается из
NTP (`clockIsValid` + `readLocalTime`), иначе передаётся `0xFFFF`.
Приложение повторяет эту логику в `clockRolePalette()`,
`clockLedIndexForAngle()`, `clockLedFrame()` и `clockDimBackground()`
(фон 15 %).

## Host‑тесты

`tests/run_tests.cmd` компилирует MSVC C++17 и запускает три набора:
`schedule_engine_test` — **127** проверок (валидация, любая минута 0..1439,
несколько команд в минуту, порядок, частичные изменения, сплошной custom,
переключение custom2/custom3, позиции/дубли, отсутствие дней, 23:59, режим
`clock`, `clockDirection` по умолчанию 0 и сравнение в `statesEqual`);
`wifi_policy_test` — **79**; `effects_test` — **12 013** (все режимы,
сплошной цвет на всех LED, двойной/тройной градиент с произвольными
позициями, сортировка/замыкание/smoothstep, отсутствие шва на 82 LED,
границы, 1/2/7/96 LED, заполнение буфера, числа без NaN/Inf, детерминизм;
часы: 82 LED, один/два/три цвета, 3:00, 9:00, 6:00, 18:00, 6:30, 3:45,
23:59, 12:00, направление по/против, `0xFFFF` — только фон, перебор всех
1440 минут × 2 направления; фон часов — 15 % от цвета, стрелки не
приглушаются). Итог v0.5.1: **12 219 проверок, 0 ошибок**.
На реальном ESP8266 прошивка не запускалась.
