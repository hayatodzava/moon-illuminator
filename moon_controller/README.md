# Прошивка «Луна» v0.3.0 для ESP8266 D1 mini Pro

Управляет 82 WS2812B в замкнутом кольце на D5, читает комнатный DS18B20 на
D7, поднимает Wi‑Fi‑портал, принимает HTTP API, обновляется по Wi‑Fi и хранит
настройки в EEPROM. Версия для OTA: **`0.3.0`**.

## Файлы

| Файл | Назначение |
|---|---|
| `moon_controller.ino` | Прошивка: Wi‑Fi, HTTP, OTA, расписание, EEPROM, вывод LED. |
| `config.h` | Пины, `LED_COUNT=82`, `FIRMWARE_VERSION="0.3.0"`, границы лимита тока, имя/пароль точки, тайминги. |
| `catalog.h` | ID 16 эффектов и палитр; `PALETTE_IDS` включает виртуальную `custom`. |
| `effects.h` | 16 анимаций, 14 встроенных палитр, `makeCustomPalette()`, циклическая интерполяция градиента. |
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

Финальная сборка v0.3.0: RAM 37 120 / 80 192 (46 %), IRAM 61 459 / 65 536
(93 %), flash‑код 367 588 / 1 048 576 (35 %). Бинарник
`moon-controller-0.3.0.bin` — **409 600 байт**, SHA‑256
`d17949ce6b6a06d89473b52d0fa0c6f4ea7f93d2df86bd61d2772349c64ea2f5`,
заголовок `0xE9`. Arduino CLI с конфигурацией Arduino IDE дал побайтно тот же
бинарник. `static_assert` проверяет, что `PersistedConfig` (508 байт) влезает
в EEPROM 512 байт.

В Arduino IDE: открыть `moon_controller.ino`, плата **`LOLIN(WEMOS) D1 R2 & mini`**,
Flash Size **`4MB (FS:2MB OTA:~1019KB)`**, Erase Flash `All Flash Contents`.
Библиотеки установить через Library Manager или в папку `libraries` скетчбука,
указанную в настройках Arduino IDE, затем перезапустить IDE. Если используете
другой скетчбук/CLI, при `FastLED.h: No such file` проверьте, что все четыре
библиотеки лежат в его `libraries`.

**Первая OTA‑версия — только USB:** v0.1.0 не знала `/api/update`. В v0.3.0
обновление возможно из приложения v0.3.0; прошивка отдаёт `/api/status` с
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

| Константа | v0.3.0 | Смысл |
|---|---|---|
| `FIRMWARE_VERSION` | `"0.3.0"` | `/api/status`, mDNS TXT и OTA. |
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
  `version=0.3.0`. mDNS полезен для имени, но приложение находит лампу также
  активным HTTP‑сканом /24 и UDP‑broadcast.
- `POST /api/wifi/forget`: отвечает `{ok:true,forgetScheduled:true,delayMs:700}`,
  через ~0,7 с стирает SSID/пароль из EEPROM, отключает STA, останавливает
  mDNS и поднимает точку. Приложение предупреждает о повторном первом
  подключении. `409 update_in_progress` во время OTA.
- API без пароля — только доверенная домашняя сеть.

## Расписание и EEPROM

EEPROM‑блок 512 байт. Текущая раскладка `PersistedConfig` версии **3** (magic
`MOON`, CRC32): `wifiSsid[33]`, `wifiPassword[65]`, `LightState` (12 байт),
`currentLimitMa` (uint16), счётчик команд, до 24 `Command` (16 байт), CRC.
`LightState`: `power`, `brightness` 1..100, `mode` 0..15, `palette` 0..14
(14 = `custom`), `speed` 1..100, резервные байты, `customColor` 0xRRGGBB.
`Command`: `id` 1..65535, `minuteOfDay` **0..1439**, маска `changes`, поля
`power`, `mode`, `brightness`, `palette`, `speed`, `customColor`. Дней недели
и `enabled` в структуре нет: каждая валидная команда срабатывает ежедневно.
Валидная команда меняет хотя бы одно поле; для смены цвета `changes` содержит
бит палитры и при `palette == custom` записывается `customColor`. Неизменяемые
параметры сохраняют текущее состояние.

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
- **Миграция v1 → v3:** при чтении старой раскладки v0.2.0 проверяется её CRC
  и поля; Wi‑Fi, `id`, время, `changes`, световые параметры и команды
  переносятся. `daysMask`/`enabled` отбрасываются (все команды ежедневные),
  `customColor` получает умолчание `#FFB86B`, лимит тока — 1800. Новая
  раскладка сразу пишется в EEPROM; при ошибке записи настройки остаются в RAM
  до перезагрузки. Битый/чужой CRC → пустой конфиг с точкой настройки.

## HTTP API

JSON UTF‑8, HTTP/1.1 порт 80. Неизвестные поля игнорируются. Ошибки:
`{"ok":false,"error":"код"}` с кодом 400/404/409/413/500. `Cache-Control: no-store`.
Пока идёт OTA, лента и расписание заморожены, доступны только статус/ошибка
обновления и служебные обработчики; попытки менять состояние/расписание/
забывать сеть во время записи получают `409 update_in_progress`.

### `GET /api/status` (и `GET /api/state`)

```json
{
  "device": "moonlamp", "version": "0.3.0",
  "power": true, "brightness": 70, "mode": "breathe", "palette": "custom",
  "color": 3368652, "speed": 50, "currentLimitMa": 1800, "powerLimited": false,
  "outputOn": true, "effectiveBrightness": 70, "ledCount": 82,
  "temperature": 23.4, "temperatureValid": true, "temperatureSource": "room",
  "thermal": "normal", "thermalLimited": false, "thermalLimitPercent": 100,
  "connected": true, "portalActive": false, "wifiProvisioned": true,
  "wifiMode": "home", "ip": "192.168.1.42", "rssi": -58, "apSsid": "",
  "hostname": "moonlamp", "port": 80, "timeSynced": true, "epoch": 1798123456,
  "localTime": "2026-12-24 20:01:00", "timezone": "Europe/Moscow (UTC+3)",
  "commandsCount": 3, "clockSource": "ntp"
}
```

`color` — всегда сохранённый пользовательский цвет (целое 0xRRGGBB, 0…16777215;
в примере `0x3366CC` = 3368652), даже когда активна встроенная палитра.
`temperature` = `null` и `temperatureValid:false`, если датчик не отвечает;
на яркость это не влияет. `powerLimited` — FastLED снизила последний кадр из‑за
`currentLimitMa`.

### `PUT /api/state`

Одно или несколько полей: `power` (bool), `brightness` (1..100), `mode` (ID),
`palette` (ID, включая `"custom"`), `color` (int 0…0xFFFFFF), `speed` (1..100),
`currentLimitMa` (int 100…5000). Тело ≤ 512 байт.

```json
{"power": true, "brightness": 45, "mode": "stars", "palette": "custom",
 "color": 3368652, "speed": 60, "currentLimitMa": 2500}
```

`color` без `palette` сам включает `"custom"`. `palette:"custom"` без `color`
оставляет ранее сохранённый цвет. Сочетание `color` с встроенной палитрой
отклоняется `color_requires_custom_palette`. После валидации конфигурация
сразу пишется в EEPROM; при ошибке записи — 500 `storage_write_failed`, состояние не
меняется. Возвращает свежий `/api/status`. Ошибки: `missing_body`, 413
`payload_too_large`, `invalid_json_object`, `invalid_power`, `invalid_brightness`,
`brightness_out_of_range`, `invalid_mode`, `unknown_mode`, `invalid_palette`,
`unknown_palette`, `invalid_color`, `color_out_of_range`,
`color_requires_custom_palette`, `invalid_speed`, `speed_out_of_range`,
`invalid_current_limit`, `current_limit_out_of_range`, `no_supported_fields`.

### `GET /api/schedule` и `PUT /api/schedule`

GET: `{"ok":true,"commands":[...]}`. PUT — полная замена:
`{"commands":[{...}, ...]}` (до 24, возможно `[]`). Поля команды: обязательные
`id` (1..65535, уникальный) и `minuteOfDay` (0..1439); необязательные
`power` (bool), `brightness` (1..100), `mode`, `palette`, `color` (int
0…0xFFFFFF), `speed` (1..100). Нужно хотя бы одно изменяемое поле. Команда
со своим цветом: `{"palette":"custom","color":3368652}` или только
`{"color":3368652}`; `palette:"custom"` без `color` в команде запрещена, а
`color` с встроенной палитрой — тоже. Ответ на PUT: `{"ok":true,"commands":[...]}`.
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

`{"ok":true,"modes":["solid", ...16],"palettes":["amber", ...14,"custom"]}`.
ID режимов: `solid`, `breathe`, `wave`, `comet`, `stars`, `rainbow`, `flame`,
`aurora`, `pulse`, `eclipse`, `orbit`, `meteor`, `tide`, `candle`, `plasma`,
`confetti`. Встроенные палитры: `amber`, `moonlight`, `ocean`, `sunset`,
`aurora`, `ember`, `sakura`, `emerald`, `nebula`, `ice`, `candy`, `forest`,
`lavender`, `prism`; `custom` — пользовательская.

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
`{"device":"moonlamp","hostname":"moonlamp","ip":"192.168.1.42","port":80,"version":"0.3.0"}`.
В режиме точки `ip` = `192.168.4.1`. Приложение дополнительно ищет лампу
активным HTTP‑сканом и по `moonlamp.local` — ответ приходит с любым из IP.

## Эффекты, палитры и плавность кольца

`smooth` основан на `EffectRenderer::render(mode, palette, count, now, speed, out)`
без Arduino; рендер детерминирован для одинаковых входов. Подробные формулы
режимов — в `effects.h`; контактный лист — в `../docs/effects.png`, подписи —
`../docs/effect_contact.md`.

Градиент палитры теперь **замкнутый**: `samplePalette()` считает позицию по
модулю 1, между опорными цветами применяет `smoothstep`, а после последнего
цвета плавно возвращает к первому (`stops[(i+1)%N]`). Для обычной палитры из
N цветов цикл состоит из N переходов (последний→первый). Поэтому на стыке
LED81→LED0 нет скачка цвета. Пространственные фазы всех градиентных режимов
целочисленные либо симметричные по кольцу; в «Авроре» и «Затмении» убраны
нецелые множители. `makeCustomPalette(0xRRGGBB)` строит 4 цвета: тёмный (×0.16),
средний (×0.52), исходный и светлый блик (доля 0.32 к белому с округлением);
чёрный цвет даёт четыре чёрные остановки. Та же формула повторится в
приложении для превью. `MODE_SOLID` использует эту циклическую палитру.

## Host‑тесты

`tests/run_tests.cmd` компилирует MSVC C++17 и запускает три набора:
`schedule_engine_test` — **89** проверок (валидация, любая минута 0..1439,
несколько команд в минуту, порядок, частичные изменения, custom цвет, отсутствие
дней, 23:59); `wifi_policy_test` — **79**; `effects_test` — **329** (все режимы,
циклический градиент, smoothstep, отсутствие шва на 82 LED, пользовательская
палитра для всех 16 режимов, границы, 1/2/7/96 LED, заполнение буфера, числа без
NaN/Inf, детерминизм). Итог v0.3.0: **497 проверок, 0 ошибок**. На реальном
ESP8266 прошивка не запускалась.
