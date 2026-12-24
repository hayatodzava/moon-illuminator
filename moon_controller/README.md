# Прошивка «Луна» v0.2.0 для ESP8266 D1 mini Pro

Управление кольцом WS2812B на D5, комнатный DS18B20 на D7, Wi‑Fi-портал и
«забыть сеть», NTP, расписание, HTTP JSON API, UDP-поиск и **OTA-обновление по
Wi‑Fi через приложение**. Плата — та же D1 mini Pro с реальным flash 4 МБ;
сборка `esp8266:esp8266:d1_mini:eesz=4M2M`. Руководство по железу, первому
запуску и приложению — в [`../README.md`](../README.md), порядок релизов — в
[`../RELEASING.md`](../RELEASING.md).

## Файлы

| Файл | Назначение |
|---|---|
| `moon_controller.ino` | Веб-сервер, Wi‑Fi-портал, забывание сети, EEPROM, NTP, расписание, DS18B20, вывод на ленту, OTA. |
| `config.h` | Пины, `LED_COUNT = 82`, лимит тока, имя/пароль точки, тайминги (включая задержки OTA/forget). |
| `effects.h` | 16 анимаций и 14 палитр без зависимостей от Arduino — тестируются на ПК. Каждая считает ленту замкнутым кольцом. |
| `catalog.h` | Строковые ID эффектов и палитр для API. |
| `schedule_engine.h` | Валидация и применение выбранных полей команды в нужную минуту; прошлое не догоняется. |
| `wifi_policy.h` | Чистая политика переподключения, портала, новых и забытых credentials. |
| `tests/` | Автономные тесты C++ и `run_tests.cmd`. |

## Сборка

Проверено с Arduino CLI 1.4.1, ядром ESP8266 3.1.2, ArduinoJson 7.4.3,
FastLED 3.10.10, OneWire 2.3.8, DallasTemperature 4.1.0. OneWire и
DallasTemperature нужны для DS18B20, FastLED — для WS2812B.

```powershell
arduino-cli compile --fqbn "esp8266:esp8266:d1_mini:eesz=4M2M" --warnings all moon/moon_controller
```

Arduino IDE 2.3.8 ищет библиотеки в `libraries` своего скетчбука (путь в
`%USERPROFILE%\.arduinoIDE\arduino-cli.yaml`), который может отличаться от
`Documents\Arduino\libraries`. На этом ПК скетчбук —
`C:\Users\wakeh\Documents\py\esp car project\libraries`; при `FastLED.h: No
such file` установите туда библиотеки или используйте CLI. В Arduino IDE:
плата `LOLIN(WEMOS) D1 R2 & mini`, Flash Size `4MB (FS:2MB OTA:~1019KB)`,
Erase Flash `All Flash Contents`, Serial 115200.

Последняя сборка v0.2.0: RAM 36 652 / 80 192 (45 %), IRAM 61 459 / 65 536
(93 %), flash-код 365 656 / 1 048 576 (34 %); `.ino.bin` 407 312 байт, SHA‑256
`4c596ab14c1ec614cdb92f8e2ac3a29128e9d7e8592145aa7bc6055998c28cf2`.
IRAM почти заполнен FastLED; крупные дополнения могут не влезть. Предупреждения
компилятора были только из FastLED/DallasTemperature. **OTA появилась в
v0.2.0:** прошивка v0.1.0 не имела `/api/update`, поэтому первую v0.2.0 нужно
один раз залить USB; дальше обновления можно ставить из приложения.

При старте Serial (115200) печатает версию, `Flash: real=... configured=...`,
`WS2812B: 82 LEDs on D5 ... closed ring bottom seam`, число найденных DS18B20
на D7, состояние EEPROM и Wi‑Fi. Несовпадение размера flash — повод пересобрать
образ: EEPROM и OTA могут не работать.

## Пины, кольцо и питание

- **D5 (GPIO14) → DIN WS2812B** через резистор 330–470 Ом; желателен
  согласователь 3,3→5 В (74HCT125/74AHCT125). Короткий провод часто работает
  напрямую, но вне гарантий. Не подавать 5 В на GPIO.
- **D7 (GPIO13) → DATA DS18B20**, 4,7 кОм к 3V3, питание 3V3/GND. **D6
  (GPIO12) не используется:** это boot-strap пин, подтянутая линия при сбросе
  может не дать ESP8266 загрузиться. D1/D2 тоже безопасные кандидаты.
- **82 LED замкнуты в кольцо**, начало (LED 0) идёт после нижней точки,
  LED 81 — перед ней. `LED_COUNT = 82`. В `effects.h` позиция
  `p = (i + 0.5) / count` зациклена; «Пульс» симметричен относительно нижней
  точки, комета/орбита/метеоры/волны плавно проходят стык 81→0. Для замкнутого
  кольца специальный зазор не нужен.
- **Питание ленты — отдельный 5 В БП**, GND блока/ленты/ESP общий, электролит
  470–1000 мкФ. На белом 82×60 мА ≈ **4,9 А**. Рекомендуется 5 В ≥ 5 А (лучше
  5–6 А), толстые провода; USB платы для ленты не подходит. `CURRENT_LIMIT_MA =
  1800` — консервативный программный предел FastLED; на белом яркость будет
  ограничена (~1,8 А). Увеличивать только под реальный БП и предохранитель.
- DS18B20 вынесен **наружу** и измеряет комнату; он не связан с нагревом
  ленты. Термозащита удалена: `outputOn = power`, яркость равна запрошенной.

## `config.h`

| Константа | Значение v0.2.0 | Смысл |
|---|---:|---|
| `FIRMWARE_VERSION` | `0.2.0` | Версия для `/api/status` и проверки обновлений. |
| `LED_PIN` / `TEMP_PIN` | D5 / D7 | Лента / 1‑Wire. |
| `LED_COUNT` | 82 | Замкнутое кольцо; допустимо 1..96 (`static_assert`). |
| `CURRENT_LIMIT_MA` | 1800 | Оценка тока FastLED для 5 В. |
| `FRAME_INTERVAL_MS` | 33 | Около 30 кадров/с. |
| `TEMP_SAMPLE_MS` / `TEMP_CONVERSION_MS` | 5000 / 800 | Асинхронный опрос DS18B20 (12 бит). |
| `AP_SSID` / `AP_PASSWORD` | `MoonLamp-Setup` / `moonlamp` | Точка настройки; пароль ≥ 8 символов, пустой — открытая. |
| `WIFI_AP_FALLBACK_MS` / `WIFI_RETRY_MS` | 30000 / 20000 | Когда поднять портал и как часто пытаться STA. |
| `WIFI_FORGET_DELAY_MS` | 700 | Пауза перед отключением сети, чтобы телефон получил ответ. |
| `OTA_REBOOT_DELAY_MS` | 700 | Пауза после ответа перед `ESP.restart()`. |
| `STATE_SAVE_DELAY_MS` | 2500 | Отложенная запись состояния после расписания. |
| `EEPROM_BYTES` | 512 | Размер эмуляции EEPROM. |

NTP: Москва UTC+3 (`MSK-3`), серверы `pool.ntp.org`, `time.google.com`,
`time.cloudflare.com`; время до 2023‑11‑14 считается несинхронизированным.
После NTP расписание идёт по внутренним часам ESP и без Wi‑Fi.

## Wi‑Fi, портал и забывание сети

Логика — в `wifi_policy.h` (проверки). Состояния:

1. **EEPROM пуста** → сразу `WIFI_AP_STA`, `MoonLamp-Setup`, DNS отдаёт
   `192.168.4.1` на любые имена, `/setup` — форма, captive-адреса редиректятся.
2. **Есть сохранённая сеть** → 30 с пробуем только STA, `WiFi.begin` каждые
   20 с. Нет связи — поднимаем ту же точку, **но `WiFi.begin` продолжает
   вызываться каждые 20 с**, пока портал открыт. Сеть ответила — портал
   гасится, идут NTP и mDNS `moonlamp.local`.
3. **Пропала связь с работающим роутером** → счётчик 30 с сбрасывается:
   сначала 30 с без портала (короткий сбой не показывает точку), затем портал
   и параллельные попытки STA.
4. **Форма новой сети** → SSID/пароль в EEPROM, портал не выключается до
   успешного подключения (при неверном пароле можно исправить).
5. **`POST /api/wifi/forget`** → в ответ `{"ok":true,"forgetScheduled":true,
   "delayMs":700}`, через ~0,7 с SSID/пароль стираются из EEPROM (с проверкой
   commit), `WiFi.disconnect(false)`, останавливается mDNS, политика сразу
   включает портал. STA-попыток к старой сети больше нет. Если creds уже пусты:
   `alreadyForgotten: true`. Во время OTA возвращается `409 update_in_progress`.
   Приложение после этого теряет связь и обязано предупредить о повторном
   первом подключении.

SSID/пароль хранятся в EEPROM открытым текстом. `secrets.h` не нужен. Пароль
точки настройки (`moonlamp` по умолчанию) — не пароль домашней сети и виден в
исходнике. API, включая `/api/wifi/forget` и `/api/update`, без авторизации.

## Расписание и EEPROM

EEPROM-блок 512 байт: `PersistedConfig` (magic `MOON`, версия 1, CRC32) —
Wi‑Fi SSID до 32 и пароль до 64, состояние света (`power`, `brightness` 1..100,
`mode`, `palette`, `speed` 1..100), до 24 команд, счётчик. Загрузка проверяет
CRC, строки, диапазоны, уникальность id; повреждённый блок заменяется
безопасным (Wi‑Fi пуст → портал, свет выкл., команд 0). Запись кандидата в
EEPROM идёт до публикации в RAM; ошибка commit → HTTP 500, действующие
настройки не меняются.

`Command` (12 байт): `id` 1..65535, `minuteOfDay` 0..1439, `daysMask` 1..127
(бит 0 — понедельник), `enabled`, маска `changes`, поля `power`, `mode`,
`brightness`, `palette`, `speed`. Валидная команда меняет хотя бы одно поле.

**Команды — события, не интервалы.** `applyCommandsAtMinute()` вызывается при
смене локальной минуты и один раз при первой синхронизации NTP. Меняет только
поля из `changes`; время/день проверяются движком. Прошедшие команды не
проигрываются: команда на 09:00, сохранённая в 10:00, сработает в следующий
подходящий день; после перезагрузки/выхода из offline применяется последнее
сохранённое состояние и команды текущей минуты при первой синхронизации.
Срабатывание расписания пишется в EEPROM через 2,5 с; при пропаже питания в
это окно останется предыдущее сохранённое состояние. `PUT /api/schedule` не
меняет текущий свет. `PUT /api/state` сохраняется сразу и действует до
следующей команды.

## HTTP API

Порт **80**, JSON UTF‑8, без авторизации. Ошибки — `{"ok":false,"error":"код"}`
с 4xx/5xx; приложение переводит коды в русские сообщения.

### `GET /api/status` (и `GET /api/state`)

```json
{
  "device": "moonlamp", "version": "0.2.0",
  "power": true, "brightness": 70, "mode": "breathe", "palette": "amber",
  "speed": 50, "outputOn": true, "effectiveBrightness": 70, "ledCount": 82,
  "temperature": 22.6, "temperatureValid": true, "temperatureSource": "room",
  "thermal": "normal", "thermalLimited": false, "thermalLimitPercent": 100,
  "connected": true, "portalActive": false, "wifiProvisioned": true,
  "wifiForgetPending": false, "wifiMode": "home",
  "ip": "192.168.1.42", "rssi": -55, "apSsid": "",
  "timeSynced": true, "epoch": 1797919200,
  "localTime": "2026-12-22 09:00:00", "timezone": "Europe/Moscow (UTC+3)",
  "commandsCount": 2
}
```

`temperature` — температура **комнаты** (DS18B20 снаружи) или `null`;
`temperatureValid` — успех последнего чтения. `power` — желаемое питание,
`outputOn` теперь просто `power` (термозащиты нет), `effectiveBrightness =
brightness`. `thermal*` оставлены для совместимости с v0.1.0 и всегда
`normal/false/100`. `wifiMode`: `home` / `setup` / `connecting`; если STA нет,
но портал активен, `ip = 192.168.4.1`, `connected=false`. `wifiForgetPending` —
запрос забыть Wi‑Fi уже принят и сработает через <1 с.

### `PUT /api/state`

JSON-объект с одним или несколькими полями: `power` (bool), `brightness`
(1..100), `mode` (ID), `palette` (ID), `speed` (1..100). Неизвестные поля
игнорируются, переданные проверяются до изменения, нужен хотя бы один
известный параметр. Возвращает свежий статус.

```json
{"power": true, "brightness": 45, "mode": "stars", "palette": "ocean", "speed": 60}
```

Ошибки: `missing_body`, `invalid_json_object`, `invalid_power`,
`invalid_brightness`, `brightness_out_of_range`, `invalid_mode`,
`unknown_mode`, `invalid_palette`, `unknown_palette`, `invalid_speed`,
`speed_out_of_range`, `no_supported_fields`, `storage_write_failed`.

### `GET /api/schedule` и `PUT /api/schedule`

Ответ GET: `{"ok":true,"commands":[...]}`. Команда:

```json
{"id":1, "minuteOfDay":540, "daysMask":127, "enabled":true,
 "brightness":35, "mode":"breathe", "palette":"ocean", "speed":40}
```

Отсутствующее необязательное поле = «не изменять». `brightness`/`speed` —
целые 1..100, `power` — bool, `mode`/`palette` — строковые ID. PUT принимает
`{"commands":[...]}` 0..24 и полностью заменяет список. `id` уникальны;
порядок массива сохраняется, команды одной минуты применяются в этом порядке.
Коды ошибок: `missing_body`, `invalid_json_object`, `payload_too_large`,
`expected_object_with_commands_array`, `too_many_commands`,
`command_must_be_object`, `invalid_command_required_fields`,
`command_value_out_of_range`, `invalid_command_power`,
`invalid_command_brightness`, `invalid_command_speed`, `invalid_command_mode`,
`unknown_command_mode`, `invalid_command_palette`, `unknown_command_palette`,
`command_changes_nothing`, `invalid_command`, `duplicate_command_id`,
`storage_write_failed`.

### `GET /api/catalog`

`{"ok":true,"modes":["solid", ...16],"palettes":["amber", ...14]}`.
`GET /` отдаёт ссылки на API (или HTML-форму при активном портале).

### `POST /api/wifi/forget`

Без тела. Успех: `{"ok":true,"forgetScheduled":true,"delayMs":700}` (или
`alreadyForgotten:true`). Через `WIFI_FORGET_DELAY_MS` отключает STA, стирает
SSID/пароль, поднимает портал. `409 update_in_progress` во время OTA.

### `POST /api/update` — OTA

`multipart/form-data`, часть (поле) **`firmware`**, имя `.bin` — любое.
Обработчик потоковый: каждый чанк идёт в `Update.write`; лента немедленно
гаснет, расписание/EEPROM не трогаются, `otaActive` блокирует забывание Wi‑Fi и
обычную отрисовку. `Update.begin(maxSketchSpace)` и `Update.runAsync(true)`,
по завершении `Update.end(true)`. Успешный ответ:

```json
{"ok":true,"restarting":true,"bytes":407312}
```

Затем через `OTA_REBOOT_DELAY_MS` (~0,7 с) `ESP.restart()`. Ошибка (неверный
образ, обрыв, слишком большой файл):

```json
{"ok":false,"error":"update_failed","detail":"...","bytesWritten":12345}
```

`error` также `no_update_data` (пустой запрос). HTTP 500; после ошибки свет
возвращается автоматически. При обрыве питания во время записи возможна порча
образа — тогда снова USB. **Один раз v0.2.0 нужно прошить USB**, потому что
v0.1.0 отвечает 404 на `/api/update`; так же и приложению v0.2.0 нужна
ручная первая установка. Эндпоинт не имеет пароля, как и весь API.

### UDP-поиск

Broadcast `255.255.255.255:4211` (и /24 broadcast интерфейсов), ASCII
`MOONLAMP_DISCOVER`; подключённая STA лампа отвечает
`{"device":"moonlamp","hostname":"moonlamp","ip":"192.168.1.42","port":80,"version":"0.2.0"}`.

## Эффекты и палитры

Режимы: `solid`, `breathe`, `wave`, `comet`, `stars`, `rainbow`, `flame`,
`aurora`, `pulse`, `eclipse`, `orbit`, `meteor`, `tide`, `candle`, `plasma`,
`confetti`. Палитры: `amber`, `moonlight`, `ocean`, `sunset`, `aurora`,
`ember`, `sakura`, `emerald`, `nebula`, `ice`, `candy`, `forest`, `lavender`,
`prism`. `EffectRenderer::render()` не зависит от Arduino, принимает `timeMs`,
`speed`, число LED, пишет RGB. Кольцо зациклено; «Пульс» симметричен от LED 0
в нижней точке. Контактный лист — `../docs/effects_preview.png`. Тесты
проверяют все 16×14 комбинаций на временах, скорость, детерминизм и размеры
1/2/7/96 LED; «solid» статичен. Реальную цветопередачу и нагрев ленты нужно
проверить на железе.

## Тесты

```powershell
.\moon\moon_controller\tests\run_tests.cmd
```

Скрипт находит Visual Studio через `vswhere.exe`, вызывает `vcvars64.bat`,
компилирует `tests/*.cpp` с `/W4 /std:c++17 /utf-8`.

- `schedule_engine_test` — **70** проверок: валидация, границы, частичное
  применение, несколько команд в минуту, дни/выходные, выключенные/битые.
- `wifi_policy_test` — **79**: портал без сети, таймауты, STA-попытки при
  активном портале, новая сеть, возврат роутера, обёртка `millis()`, забывание
  сети и повторная настройка.
- `effects_test` — **218**: все режимы и палитры, границы, 1/2/7/96 LED,
  скорость, детерминизм, `nullptr`/0.

Итог v0.2.0: **367 проверок, 0 ошибок**. Тест `thermal_guard_test` удалён
вместе с термозащитой. На физической плате прошивка не проверялась.
