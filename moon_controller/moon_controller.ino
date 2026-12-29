/*
 * Светильник «Луна» на ESP8266 (LOLIN/WEMOS D1 mini Pro, реальный flash 4 МБ).
 * Прошивка 0.1.0.
 *
 * Железо:
 *   D5 (GPIO14) -> DIN ленты WS2812B (GRB), питание ленты от отдельного 5 В;
 *   D7 (GPIO13) -> DATA DS18B20 (4,7 кОм между DATA и 3V3); D6 не используем,
 *                  потому что GPIO12 — strapping-пин загрузки;
 *   GND платы, ленты и блока питания соединены; на питании ленты 470–1000 мкФ.
 *
 * Что умеет:
 *   - 16 анимаций и 14 палитр, яркость/скорость, ограничение тока FastLED;
 *   - термометр DS18B20 и автоматическая тепловая защита;
 *   - Wi-Fi: первичная настройка через собственную точку доступа и веб-форму,
 *     хранение SSID/пароля в EEPROM, возврат точки доступа при долгом отсутствии
 *     сохранённой сети с параллельными повторными попытками подключения;
 *   - NTP (Москва UTC+3), до 24 команд по времени суток с частичным изменением
 *     состояния (не указанные в команде поля не меняются);
 *   - HTTP JSON API, UDP-поиск в локальной сети, mDNS moonlamp.local.
 *
 * Веб-интерфейс управления находится в приложении Flutter (moon_app).
 * Авторизации в домашнем HTTP API нет: не публикуйте его в интернете.
 */

#include <Arduino.h>
#include <EEPROM.h>
#include <ESP8266WiFi.h>
#include <ESP8266WebServer.h>
#include <ESP8266mDNS.h>
#include <DNSServer.h>
#include <WiFiUdp.h>
#include <Updater.h>
#include <ArduinoJson.h>
#include <time.h>
#include <math.h>
#include <string.h>
#include <stddef.h>

#define FASTLED_INTERNAL
#include <FastLED.h>
#include <OneWire.h>
#include <DallasTemperature.h>

#include "config.h"
#include "effects.h"
#include "catalog.h"
#include "schedule_engine.h"
#include "wifi_policy.h"

using moon::Command;
using moon::EffectRenderer;
using moon::LightState;
using moon::ModeId;
using moon::Rgb;

namespace {

const uint32_t STORAGE_MAGIC = 0x4D4F4F4EUL;  // "MOON"
const uint16_t STORAGE_VERSION = 4;

#pragma pack(push, 1)
struct PersistedConfig {
  uint32_t magic;
  uint16_t version;
  char wifiSsid[33];
  char wifiPassword[65];
  LightState state;
  uint16_t currentLimitMa;
  uint8_t commandCount;
  uint8_t reserved;
  Command commands[moon::MAX_COMMANDS];
  uint32_t crc;
};

// Старые раскладки EEPROM (v0.2.0 и совместимая первая версия) только для
// миграции: Wi‑Fi, команды и состояние переносятся без потери настроек.
struct OldLightStateV1 {
  uint8_t power;
  uint8_t brightness;
  uint8_t mode;
  uint8_t palette;
  uint8_t speed;
};
struct OldCommandV1 {
  uint16_t id;
  uint16_t minuteOfDay;
  uint8_t daysMask;
  uint8_t enabled;
  uint8_t changes;
  uint8_t power;
  uint8_t mode;
  uint8_t brightness;
  uint8_t palette;
  uint8_t speed;
};
struct PersistedConfigV1 {
  uint32_t magic;
  uint16_t version;
  char wifiSsid[33];
  char wifiPassword[65];
  OldLightStateV1 state;
  uint8_t commandCount;
  uint8_t reserved;
  OldCommandV1 commands[moon::MAX_COMMANDS];
  uint32_t crc;
};
// Раскладка v0.3.0 (версия 3): LightState 12 байт, Command 16 байт.
struct OldLightStateV3 {
  uint8_t power;
  uint8_t brightness;
  uint8_t mode;
  uint8_t palette;
  uint8_t speed;
  uint8_t reserved[3];
  uint32_t customColor;
};
struct OldCommandV3 {
  uint16_t id;
  uint16_t minuteOfDay;
  uint8_t changes;
  uint8_t power;
  uint8_t mode;
  uint8_t brightness;
  uint8_t palette;
  uint8_t speed;
  uint8_t reserved[2];
  uint32_t customColor;
};
struct PersistedConfigV3 {
  uint32_t magic;
  uint16_t version;
  char wifiSsid[33];
  char wifiPassword[65];
  OldLightStateV3 state;
  uint16_t currentLimitMa;
  uint8_t commandCount;
  uint8_t reserved;
  OldCommandV3 commands[moon::MAX_COMMANDS];
  uint32_t crc;
};
#pragma pack(pop)

static_assert(sizeof(PersistedConfig) <= cfg::EEPROM_BYTES,
              "EEPROM reserves too few bytes");
static_assert(sizeof(PersistedConfigV1) <= cfg::EEPROM_BYTES,
              "old EEPROM layout must fit");
static_assert(sizeof(PersistedConfigV3) == 508,
              "v3 EEPROM layout must match v0.3.0");
static_assert(cfg::LED_COUNT >= 1 && cfg::LED_COUNT <= 96,
              "LED_COUNT must be in 1..96");

ESP8266WebServer server(cfg::HTTP_PORT);
DNSServer dnsServer;
WiFiUDP discoveryUdp;

PersistedConfig config{};
CRGB leds[cfg::LED_COUNT];
Rgb frameBuffer[cfg::LED_COUNT];
EffectRenderer renderer;

OneWire oneWire(cfg::TEMP_PIN);
DallasTemperature sensors(&oneWire);
moon::wifi::Policy wifiPolicy(cfg::WIFI_AP_FALLBACK_MS, cfg::WIFI_RETRY_MS);

bool portalRunning = false;
bool mdnsStarted = false;
bool lastConnected = false;
bool wifiForgetPending = false;
uint32_t wifiForgetAt = 0;

bool temperaturePending = false;
bool temperatureValid = false;
float temperatureC = 0.0f;
uint32_t temperatureRequestedAt = 0;
uint32_t lastTemperatureRequestAt = 0;
uint8_t sensorDeviceCount = 0;
int lastTemperatureLogState = -1;  // -1 — ещё не писали, 0 — ошибка, 1 — ок

bool clockInitialized = false;
int64_t lastMinuteKey = -1;
bool stateSavePending = false;
uint32_t stateSaveAt = 0;

uint32_t lastFrameAt = 0;
bool forceRedraw = true;
bool lastOutputWasOn = false;

enum class OtaState : uint8_t { Idle, Receiving, Success, Failed };
OtaState otaState = OtaState::Idle;
bool otaActive = false;
bool otaRebootScheduled = false;
uint32_t otaRebootAt = 0;
String otaError = "";
uint32_t otaBytesWritten = 0;
uint8_t otaLastLoggedPercent = 101;

// ---------- EEPROM и CRC ----------

uint32_t crc32(const uint8_t* data, size_t length) {
  uint32_t crc = 0xFFFFFFFFUL;
  for (size_t i = 0; i < length; ++i) {
    crc ^= data[i];
    for (uint8_t bit = 0; bit < 8; ++bit) {
      crc = (crc & 1UL) ? ((crc >> 1) ^ 0xEDB88320UL) : (crc >> 1);
    }
  }
  return ~crc;
}

PersistedConfig makeDefaultConfig() {
  PersistedConfig c{};
  c.magic = STORAGE_MAGIC;
  c.version = STORAGE_VERSION;
  c.wifiSsid[0] = '\0';
  c.wifiPassword[0] = '\0';
  c.state = moon::defaultState();
  c.currentLimitMa = cfg::CURRENT_LIMIT_MA;
  c.commandCount = 0;
  c.reserved = 0;
  c.crc = 0;
  return c;
}

bool hasTerminator(const char* text, size_t capacity) {
  for (size_t i = 0; i < capacity; ++i) {
    if (text[i] == '\0') return true;
  }
  return false;
}

bool hasValidContents(const PersistedConfig& c) {
  if (c.commandCount > moon::MAX_COMMANDS) return false;
  if (!hasTerminator(c.wifiSsid, sizeof(c.wifiSsid)) ||
      !hasTerminator(c.wifiPassword, sizeof(c.wifiPassword))) {
    return false;
  }
  if (c.wifiSsid[0] == '\0' && c.wifiPassword[0] != '\0') return false;
  if (c.currentLimitMa < cfg::CURRENT_LIMIT_MIN_MA ||
      c.currentLimitMa > cfg::CURRENT_LIMIT_MAX_MA) {
    return false;
  }
  if (!moon::isValidState(c.state)) return false;
  for (uint8_t i = 0; i < c.commandCount; ++i) {
    if (!moon::isValidCommand(c.commands[i])) return false;
    for (uint8_t j = 0; j < i; ++j) {
      if (c.commands[j].id == c.commands[i].id) return false;
    }
  }
  return true;
}

bool isValidPersisted(const PersistedConfig& c) {
  if (c.magic != STORAGE_MAGIC || c.version != STORAGE_VERSION) return false;
  if (!hasValidContents(c)) return false;
  const uint32_t expected =
      crc32(reinterpret_cast<const uint8_t*>(&c), offsetof(PersistedConfig, crc));
  return expected == c.crc;
}

bool writeCandidate(PersistedConfig& candidate) {
  candidate.magic = STORAGE_MAGIC;
  candidate.version = STORAGE_VERSION;
  candidate.reserved = 0;
  for (uint8_t i = candidate.commandCount; i < moon::MAX_COMMANDS; ++i) {
    memset(&candidate.commands[i], 0, sizeof(Command));
  }
  candidate.crc =
      crc32(reinterpret_cast<const uint8_t*>(&candidate),
            offsetof(PersistedConfig, crc));
  EEPROM.put(0, candidate);
  if (!EEPROM.commit()) {
    Serial.println(F("EEPROM: commit failed (flash/partition problem?)"));
    return false;
  }
  return true;
}

void loadConfig() {
  PersistedConfig stored{};
  EEPROM.get(0, stored);
  if (isValidPersisted(stored)) {
    config = stored;
    Serial.printf("EEPROM: config loaded, Wi-Fi %s, commands %u\n",
                  config.wifiSsid[0] != '\0' ? "saved" : "not configured",
                  config.commandCount);
    return;
  }

  // Миграция v1 (прошивка v0.2.0): сохраняем Wi‑Fi, свет и команды. Дни
  // недели и enabled больше не существуют — все команды становятся ежедневными.
  PersistedConfigV1 old{};
  EEPROM.get(0, old);
  if (old.magic == STORAGE_MAGIC && old.version == 1 &&
      old.commandCount <= moon::MAX_COMMANDS &&
      hasTerminator(old.wifiSsid, sizeof(old.wifiSsid)) &&
      hasTerminator(old.wifiPassword, sizeof(old.wifiPassword)) &&
      !(old.wifiSsid[0] == '\0' && old.wifiPassword[0] != '\0') &&
      old.state.power <= 1 && old.state.brightness >= 1 &&
      old.state.brightness <= 100 && old.state.mode < moon::MODE_COUNT &&
      old.state.palette < moon::PALETTE_COUNT && old.state.speed >= 1 &&
      old.state.speed <= 100) {
    const uint32_t oldCrc =
        crc32(reinterpret_cast<const uint8_t*>(&old),
              offsetof(PersistedConfigV1, crc));
    if (oldCrc == old.crc) {
      PersistedConfig migrated = makeDefaultConfig();
      memcpy(migrated.wifiSsid, old.wifiSsid, sizeof(migrated.wifiSsid));
      memcpy(migrated.wifiPassword, old.wifiPassword,
             sizeof(migrated.wifiPassword));
      migrated.state.power = old.state.power;
      migrated.state.brightness = old.state.brightness;
      migrated.state.mode = old.state.mode;
      migrated.state.palette = old.state.palette;
      migrated.state.speed = old.state.speed;
      migrated.currentLimitMa = cfg::CURRENT_LIMIT_MA;
      migrated.commandCount = old.commandCount;
      for (uint8_t i = 0; i < old.commandCount; ++i) {
        const OldCommandV1& src = old.commands[i];
        Command dst{};
        dst.id = src.id;
        dst.minuteOfDay = src.minuteOfDay;
        dst.changes = src.changes;
        dst.power = src.power;
        dst.mode = src.mode;
        dst.brightness = src.brightness;
        dst.palette = src.palette;
        dst.speed = src.speed;
        dst.customColor = 0;
        migrated.commands[i] = dst;
      }
      if (hasValidContents(migrated)) {
        PersistedConfig committed = migrated;
        if (writeCandidate(committed)) {
          config = committed;
          Serial.printf("EEPROM: migrated v1 -> v4; Wi-Fi %s, commands %u (now daily)\n",
                        config.wifiSsid[0] != '\0' ? "kept" : "empty",
                        config.commandCount);
        } else {
          config = migrated;
          Serial.println(F("EEPROM: v1 read OK but migration write failed; using in RAM"));
        }
        return;
      }
    }
  }

  // Миграция v3 (прошивка v0.3.0): сохраняем Wi‑Fi, свет, лимит и команды.
  // «Свой цвет» становится сплошным, для новых градиентов — умолчания.
  PersistedConfigV3 old3{};
  EEPROM.get(0, old3);
  if (old3.magic == STORAGE_MAGIC && old3.version == 3 &&
      old3.commandCount <= moon::MAX_COMMANDS &&
      hasTerminator(old3.wifiSsid, sizeof(old3.wifiSsid)) &&
      hasTerminator(old3.wifiPassword, sizeof(old3.wifiPassword)) &&
      !(old3.wifiSsid[0] == '\0' && old3.wifiPassword[0] != '\0') &&
      old3.currentLimitMa >= cfg::CURRENT_LIMIT_MIN_MA &&
      old3.currentLimitMa <= cfg::CURRENT_LIMIT_MAX_MA &&
      old3.state.power <= 1 && old3.state.brightness >= 1 &&
      old3.state.brightness <= 100 && old3.state.mode < moon::MODE_COUNT &&
      old3.state.palette < moon::PALETTE_COUNT + 1 &&
      old3.state.speed >= 1 && old3.state.speed <= 100 &&
      old3.state.customColor <= moon::COLOR_MASK) {
    const uint32_t oldCrc =
        crc32(reinterpret_cast<const uint8_t*>(&old3),
              offsetof(PersistedConfigV3, crc));
    if (oldCrc == old3.crc) {
      PersistedConfig migrated = makeDefaultConfig();
      memcpy(migrated.wifiSsid, old3.wifiSsid, sizeof(migrated.wifiSsid));
      memcpy(migrated.wifiPassword, old3.wifiPassword,
             sizeof(migrated.wifiPassword));
      migrated.state.power = old3.state.power;
      migrated.state.brightness = old3.state.brightness;
      migrated.state.mode = old3.state.mode;
      migrated.state.palette = old3.state.palette;
      migrated.state.speed = old3.state.speed;
      migrated.state.customColor = old3.state.customColor;
      migrated.currentLimitMa = old3.currentLimitMa;
      migrated.commandCount = old3.commandCount;
      for (uint8_t i = 0; i < old3.commandCount; ++i) {
        const OldCommandV3& src = old3.commands[i];
        Command dst{};
        dst.id = src.id;
        dst.minuteOfDay = src.minuteOfDay;
        dst.changes = src.changes;
        dst.power = src.power;
        dst.mode = src.mode;
        dst.brightness = src.brightness;
        dst.palette = src.palette;
        dst.speed = src.speed;
        dst.customColor = src.customColor;
        migrated.commands[i] = dst;
      }
      if (hasValidContents(migrated)) {
        PersistedConfig committed = migrated;
        if (writeCandidate(committed)) {
          config = committed;
          Serial.printf("EEPROM: migrated v3 -> v4; Wi-Fi %s, commands %u kept\n",
                        config.wifiSsid[0] != '\0' ? "kept" : "empty",
                        config.commandCount);
        } else {
          config = migrated;
          Serial.println(F("EEPROM: v3 read OK but migration write failed; using in RAM"));
        }
        return;
      }
    }
  }

  config = makeDefaultConfig();
  Serial.println(F("EEPROM: no valid config; starting with empty Wi-Fi and no commands"));
}

bool commitCandidate(PersistedConfig& candidate) {
  if (!writeCandidate(candidate)) return false;
  config = candidate;
  return true;
}

void markStateDirty(uint32_t now) {
  stateSavePending = true;
  stateSaveAt = now + cfg::STATE_SAVE_DELAY_MS;
}

void serviceDeferredSave(uint32_t now) {
  if (!stateSavePending) return;
  if (static_cast<int32_t>(now - stateSaveAt) < 0) return;
  PersistedConfig candidate = config;
  if (writeCandidate(candidate)) {
    config = candidate;
    stateSavePending = false;
    Serial.println(F("EEPROM: state saved after schedule/manual change"));
  } else {
    stateSaveAt = now + 5000;
  }
}

void copyText(char* destination, size_t capacity, const char* source) {
  const size_t length = strlen(source);
  const size_t copyLength = length < capacity - 1 ? length : capacity - 1;
  memcpy(destination, source, copyLength);
  destination[copyLength] = '\0';
}

// ---------- Время ----------

bool clockIsValid(time_t now) { return now >= cfg::VALID_TIME_FROM; }

bool readLocalTime(time_t now, struct tm* local) {
  if (!clockIsValid(now) || local == nullptr) return false;
  localtime_r(&now, local);
  return true;
}

uint16_t minuteOfDay(const struct tm& local) {
  return static_cast<uint16_t>(local.tm_hour * 60 + local.tm_min);
}

// ---------- Wi-Fi, портал и mDNS ----------

void startPortal() {
  Serial.println(F("WiFi: starting setup access point"));
  WiFi.mode(WIFI_AP_STA);
  const IPAddress apIp(192, 168, 4, 1);
  const IPAddress gateway(192, 168, 4, 1);
  const IPAddress netmask(255, 255, 255, 0);
  WiFi.softAPConfig(apIp, gateway, netmask);
  const char* password =
      strlen(cfg::AP_PASSWORD) >= 8 ? cfg::AP_PASSWORD : nullptr;
  if (cfg::AP_PASSWORD[0] != '\0' && password == nullptr) {
    Serial.println(F("WiFi: AP_PASSWORD shorter than 8 chars; AP is open"));
  }
  if (!WiFi.softAP(cfg::AP_SSID, password, cfg::AP_CHANNEL)) {
    Serial.println(F("WiFi: softAP start failed; will retry"));
    return;
  }
  dnsServer.start(53, "*", WiFi.softAPIP());
  portalRunning = true;
  Serial.printf("WiFi: portal SSID '%s', password %s, open http://%s/\n",
                cfg::AP_SSID, password != nullptr ? "is set" : "is empty",
                WiFi.softAPIP().toString().c_str());
}

void stopPortal() {
  if (!portalRunning) return;
  dnsServer.stop();
  WiFi.softAPdisconnect(true);
  portalRunning = false;
  WiFi.mode(WIFI_STA);
  Serial.println(F("WiFi: setup access point stopped"));
}

void startMdns() {
  if (mdnsStarted) return;
  if (MDNS.begin(cfg::MDNS_HOSTNAME)) {
    MDNS.addService("http", "tcp", cfg::HTTP_PORT);
    mdnsStarted = true;
    Serial.printf("mDNS: http://%s.local/\n", cfg::MDNS_HOSTNAME);
  } else {
    Serial.println(F("mDNS: failed to start"));
  }
}

void stopMdns() {
  if (!mdnsStarted) return;
  MDNS.end();
  mdnsStarted = false;
}

void configureWifi() {
  WiFi.persistent(false);
  WiFi.setAutoReconnect(true);
  WiFi.setSleepMode(WIFI_NONE_SLEEP);
  WiFi.hostname(cfg::MDNS_HOSTNAME);
  WiFi.mode(WIFI_STA);
}

void serviceWifi(uint32_t now) {
  if (wifiForgetPending && !otaActive &&
      static_cast<int32_t>(now - wifiForgetAt) >= 0) {
    wifiForgetPending = false;
    PersistedConfig candidate = config;
    memset(candidate.wifiSsid, 0, sizeof(candidate.wifiSsid));
    memset(candidate.wifiPassword, 0, sizeof(candidate.wifiPassword));
    if (commitCandidate(candidate)) {
      Serial.println(F("WiFi: credentials forgotten by app; starting setup AP"));
      stopMdns();
      WiFi.disconnect(false);
      lastConnected = false;
      wifiPolicy.forgetCredentials(now);
    } else {
      Serial.println(F("WiFi: could not erase credentials; keeping current network"));
    }
  }

  const bool hasCredentials = config.wifiSsid[0] != '\0';
  const bool connected = (WiFi.status() == WL_CONNECTED);
  const moon::wifi::Policy::Output output =
      wifiPolicy.update(now, hasCredentials, connected);

  if (output.portalActive != portalRunning) {
    if (output.portalActive) {
      startPortal();
    } else {
      stopPortal();
    }
  }

  if (output.justConnected) {
    Serial.printf("WiFi connected: %s, IP %s, RSSI %d dBm\n",
                  config.wifiSsid, WiFi.localIP().toString().c_str(),
                  static_cast<int>(WiFi.RSSI()));
    configTzTime(cfg::TZ_INFO, cfg::NTP_SERVER_1, cfg::NTP_SERVER_2,
                 cfg::NTP_SERVER_3);
    startMdns();
  } else if (lastConnected && !connected) {
    Serial.println(F("WiFi lost; trying saved network in background"));
    stopMdns();
  }

  if (hasCredentials && output.beginStation) {
    WiFi.begin(config.wifiSsid, config.wifiPassword);
    Serial.println(F("WiFi: station attempt to saved network"));
  }

  lastConnected = connected;
}

// ---------- Датчик температуры в комнате ----------

void requestTemperature(uint32_t now) {
  if (temperaturePending) return;
  sensors.requestTemperatures();
  temperatureRequestedAt = now;
  lastTemperatureRequestAt = now;
  temperaturePending = true;
}

void handleTemperatureReading(float rawC) {
  // DS18B20 при обрыве/отсутствии возвращает -127; рабочий диапазон уже
  // этого. Значения вне -40..100 °C считаем недостоверными.
  const bool valid = rawC > -40.0f && rawC < 100.0f;
  temperatureValid = valid;
  if (valid) temperatureC = rawC;

  const int logState = valid ? 1 : 0;
  if (logState != lastTemperatureLogState) {
    lastTemperatureLogState = logState;
    if (valid) {
      Serial.printf("DS18B20 room: %.2f C\n", rawC);
    } else {
      Serial.printf("DS18B20: no valid reading (raw %.2f C); check D7, 4.7k pull-up, GND\n",
                    rawC);
    }
  }

}

void serviceTemperature(uint32_t now) {
  if (temperaturePending &&
      static_cast<uint32_t>(now - temperatureRequestedAt) >=
          cfg::TEMP_CONVERSION_MS) {
    temperaturePending = false;
    const float raw = sensors.getTempCByIndex(0);
    handleTemperatureReading(raw);
  }
  if (!temperaturePending &&
      static_cast<uint32_t>(now - lastTemperatureRequestAt) >=
          cfg::TEMP_SAMPLE_MS) {
    requestTemperature(now);
  }
}

uint8_t effectiveBrightnessPercent() {
  return config.state.brightness;
}

bool outputIsOn() { return config.state.power != 0 && config.state.brightness > 0; }

// ---------- Расписание ----------

void serviceSchedule() {
  const time_t now = time(nullptr);
  if (!clockIsValid(now)) {
    clockInitialized = false;
    lastMinuteKey = -1;
    return;
  }
  struct tm local{};
  readLocalTime(now, &local);
  const uint16_t minute = minuteOfDay(local);
  const int64_t key = static_cast<int64_t>(now) / 60;

  // Команды — события, а не интервалы: срабатывают в свою минуту и не
  // «догоняют» прошлое после сохранения расписания или перезагрузки.
  // Ручные настройки сохраняются в EEPROM и переживают выключение питания.
  if (!clockInitialized || key != lastMinuteKey) {
    const bool firstSync = !clockInitialized;
    clockInitialized = true;
    lastMinuteKey = key;
    if (firstSync) {
      Serial.println(F("Clock synced; schedule is active"));
    }
    LightState next = config.state;
    const uint8_t applied = moon::applyCommandsAtMinute(
        config.commands, config.commandCount, minute, next);
    if (applied > 0 && !moon::statesEqual(next, config.state)) {
      config.state = next;
      forceRedraw = true;
      markStateDirty(millis());
      Serial.printf("Schedule: applied %u command(s) at %02u:%02u\n", applied,
                    local.tm_hour, local.tm_min);
    }
  }
}

// ---------- Светодиоды ----------

void serviceLeds(uint32_t now) {
  const bool wantOutput = outputIsOn();
  if (!wantOutput) {
    if (lastOutputWasOn || forceRedraw) {
      FastLED.clear(true);
      lastOutputWasOn = false;
      forceRedraw = false;
    }
    return;
  }

  if (!forceRedraw &&
      static_cast<uint32_t>(now - lastFrameAt) < cfg::FRAME_INTERVAL_MS) {
    return;
  }

  const uint8_t effective = effectiveBrightnessPercent();
  moon::Palette customPalette{};
  const moon::Palette* palette = nullptr;
  if (config.state.mode == moon::MODE_CLOCK) {
    // Для часов важны роли цветов в порядке выбора, а не их позиции-градиент.
    if (config.state.palette == moon::PALETTE_CUSTOM_INDEX) {
      customPalette = moon::makeClockPalette(config.state.customColor);
    } else if (config.state.palette == moon::PALETTE_CUSTOM2_INDEX) {
      customPalette = moon::makeClockPalette(
          config.state.customColor, config.state.gradientColor2, 0, 2);
    } else if (config.state.palette == moon::PALETTE_CUSTOM3_INDEX) {
      customPalette = moon::makeClockPalette(
          config.state.customColor, config.state.gradientColor2,
          config.state.gradientColor3, 3);
    }
    palette = config.state.palette < moon::PALETTE_COUNT
                  ? &moon::PALETTES[config.state.palette]
                  : &customPalette;
  } else if (config.state.palette == moon::PALETTE_CUSTOM_INDEX) {
    customPalette = moon::makeCustomPalette(config.state.customColor);
    palette = &customPalette;
  } else if (config.state.palette == moon::PALETTE_CUSTOM2_INDEX) {
    customPalette = moon::makeCustom2Palette(
        config.state.customColor, config.state.gradientColor2,
        config.state.gradientPositions[0], config.state.gradientPositions[1]);
    palette = &customPalette;
  } else if (config.state.palette == moon::PALETTE_CUSTOM3_INDEX) {
    customPalette = moon::makeCustom3Palette(
        config.state.customColor, config.state.gradientColor2,
        config.state.gradientColor3, config.state.gradientPositions[0],
        config.state.gradientPositions[1], config.state.gradientPositions[2]);
    palette = &customPalette;
  } else {
    palette = &moon::PALETTES[config.state.palette];
  }
  uint16_t clockMinute = 0xFFFF;
  if (config.state.mode == moon::MODE_CLOCK) {
    const time_t nowSeconds = time(nullptr);
    struct tm localClock{};
    if (clockIsValid(nowSeconds) && readLocalTime(nowSeconds, &localClock)) {
      clockMinute = static_cast<uint16_t>(localClock.tm_hour * 60 +
                                          localClock.tm_min);
    }
  }
  renderer.render(config.state.mode, *palette, cfg::LED_COUNT, now,
                  config.state.speed, frameBuffer, clockMinute,
                  config.state.clockDirection == 0);
  for (uint16_t i = 0; i < cfg::LED_COUNT; ++i) {
    leds[i] = CRGB(frameBuffer[i].r, frameBuffer[i].g, frameBuffer[i].b);
  }
  const uint16_t scaled = (static_cast<uint16_t>(effective) * 255U + 50U) / 100U;
  FastLED.setBrightness(static_cast<uint8_t>(scaled > 255 ? 255 : scaled));
  FastLED.show();
  lastFrameAt = now;
  lastOutputWasOn = true;
  forceRedraw = false;
}

// ---------- UDP-поиск ----------

void pollDiscovery() {
  const int packetSize = discoveryUdp.parsePacket();
  if (packetSize <= 0) return;
  char packet[40];
  const int length = discoveryUdp.read(packet, sizeof(packet) - 1);
  if (length <= 0) return;
  packet[length] = '\0';
  int trimmed = length;
  while (trimmed > 0 && (packet[trimmed - 1] == '\r' ||
                         packet[trimmed - 1] == '\n' ||
                         packet[trimmed - 1] == ' ')) {
    packet[--trimmed] = '\0';
  }
  if (strcmp(packet, cfg::DISCOVERY_TOKEN) != 0) return;
  if (WiFi.status() != WL_CONNECTED) return;

  const IPAddress ip = WiFi.localIP();
  char reply[192];
  snprintf(reply, sizeof(reply),
           "{\"device\":\"%s\",\"hostname\":\"%s\",\"ip\":%u.%u.%u.%u,"
           "\"port\":%u,\"version\":\"%s\"}",
           cfg::DEVICE_NAME, cfg::MDNS_HOSTNAME, ip[0], ip[1], ip[2], ip[3],
           cfg::HTTP_PORT, cfg::FIRMWARE_VERSION);
  discoveryUdp.beginPacket(discoveryUdp.remoteIP(), discoveryUdp.remotePort());
  discoveryUdp.write(reinterpret_cast<const uint8_t*>(reply), strlen(reply));
  discoveryUdp.endPacket();
}

// ---------- HTTP: общие ответы и портал ----------

const char SETUP_PAGE[] PROGMEM = R"HTML(
<!doctype html>
<html lang="ru"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<title>Луна — настройка Wi-Fi</title>
<style>
:root{color-scheme:dark;--bg:#080c18;--card:#111a2e;--line:#263552;--text:#f4f0e6;--muted:#9aa9c4;--gold:#f4dda6;--err:#ff9d9d}
*{box-sizing:border-box}body{margin:0;min-height:100vh;background:radial-gradient(circle at 50% 8%,#1c2b4d 0,var(--bg) 52%);font-family:system-ui,-apple-system,"Segoe UI",sans-serif;color:var(--text);display:flex;justify-content:center;padding:28px 16px}
main{width:100%;max-width:440px}.moon{width:76px;height:76px;border-radius:50%;margin:8px auto 16px;background:radial-gradient(circle at 35% 30%,#fffbe9,#f4dda6 48%,#c6a15b);box-shadow:0 0 52px #f4dda655,inset -14px -8px 0 #c2a15e44;position:relative;overflow:hidden}
.moon:after{content:"";position:absolute;width:15px;height:15px;border-radius:50%;background:#00000012;top:40px;left:19px;box-shadow:16px -13px 0 3px #00000010,-8px 4px 0 2px #0000000d}
h1{font-size:27px;text-align:center;margin:0 0 6px;letter-spacing:.2px}.lead{text-align:center;color:var(--muted);font-size:14px;line-height:1.5;margin:0 0 22px}
.card{background:var(--card);border:1px solid var(--line);border-radius:22px;padding:20px;box-shadow:0 16px 48px #00000040}
label{display:block;font-size:13px;color:var(--muted);margin:0 0 7px}
input[type=text],input[type=password]{width:100%;height:50px;border-radius:14px;border:1px solid var(--line);background:#0b1222;color:var(--text);padding:0 14px;font-size:16px;outline:none;margin-bottom:16px}
input:focus{border-color:var(--gold);box-shadow:0 0 0 3px #f4dda622}
.row{display:flex;align-items:center;justify-content:space-between;gap:12px;margin-bottom:6px}.row label{margin:0}
button{width:100%;height:52px;border:0;border-radius:15px;background:linear-gradient(135deg,#f7e4b5,#e6bf77);color:#241a08;font-size:16px;font-weight:750;cursor:pointer;margin-top:8px}
.hint{font-size:12px;color:var(--muted);line-height:1.5;margin:16px 3px 0}.switch{font-size:12px;color:var(--muted);display:flex;gap:6px;align-items:center}.switch input{width:16px;height:16px;accent-color:var(--gold)}
.tag{display:inline-block;padding:5px 10px;border-radius:999px;background:#f4dda618;color:var(--gold);font-size:12px;margin-bottom:14px}
</style></head><body><main>
<div class="moon"></div><div style="text-align:center"><span class="tag">MoonLamp-Setup</span></div>
<h1>Настроим луну</h1><p class="lead">Введите домашнюю сеть Wi-Fi <b>2,4 ГГц</b>.<br>Телефон и светильник должны быть в одной сети.</p>
<form class="card" method="post" action="/api/wifi" autocomplete="off">
<label for="ssid">Имя сети</label><input id="ssid" name="ssid" type="text" maxlength="32" required autocapitalize="none" autocomplete="off" spellcheck="false" placeholder="Например, Home24">
<label for="pass">Пароль сети</label><input id="pass" name="password" type="password" maxlength="64" autocomplete="off" placeholder="Для открытой сети оставьте пустым">
<div class="row"><span></span><label class="switch"><input type="checkbox" onclick="document.getElementById('pass').type=this.checked?'text':'password'">Показать пароль</label></div>
<button type="submit">Сохранить и подключиться</button></form>
<p class="hint">Лампа запомнит сеть. Если её нет рядом или пароль неверный, точка доступа останется — можно ввести данные другой сети. Как только подключение пройдёт, точка доступа выключится, а лампа станет доступна приложению в домашней сети.</p>
</main></body></html>
)HTML";

const char WIFI_OK_PAGE[] PROGMEM = R"HTML(
<!doctype html><html lang="ru"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>Луна — подключение</title>
<style>body{margin:0;min-height:100vh;display:grid;place-items:center;background:#080c18;color:#f4f0e6;font-family:system-ui,sans-serif;padding:24px;text-align:center}.card{max-width:420px;background:#111a2e;border:1px solid #263552;border-radius:24px;padding:28px}.dot{width:72px;height:72px;border-radius:50%;margin:0 auto 18px;background:radial-gradient(circle at 35% 30%,#fffbe9,#f4dda6 50%,#c6a15b);box-shadow:0 0 46px #f4dda655}h1{font-size:24px;margin:0 0 12px}p{color:#9aa9c4;line-height:1.55;margin:0}</style></head>
<body><div class="card"><div class="dot"></div><h1>Данные сохранены</h1><p>Луна пытается подключиться к вашей сети. Это может занять до 20–30 секунд. Если подключение пройдёт, точка доступа MoonLamp-Setup исчезнет. Если нет — проверьте имя сети (нужен диапазон 2,4 ГГц) и пароль и отправьте форму ещё раз.</p></div></body></html>
)HTML";

void sendJsonDocument(int status, JsonDocument& doc) {
  String payload;
  serializeJson(doc, payload);
  server.sendHeader("Cache-Control", "no-store");
  server.send(status, "application/json; charset=utf-8", payload);
}

void sendError(int status, const char* code) {
  JsonDocument doc;
  doc["ok"] = false;
  doc["error"] = code;
  sendJsonDocument(status, doc);
}

void sendHtmlMessage(int status, const char* title, const char* message,
                     const char* accent) {
  String page = F("<!doctype html><html lang=\"ru\"><head><meta charset=\"utf-8\"><meta name=\"viewport\" content=\"width=device-width,initial-scale=1\"><title>");
  page += title;
  page += F("</title><style>body{margin:0;min-height:100vh;display:grid;place-items:center;background:#080c18;color:#f4f0e6;font-family:system-ui,sans-serif;padding:24px;text-align:center}.card{max-width:440px;background:#111a2e;border:1px solid #263552;border-radius:24px;padding:26px}h1{font-size:23px;color:");
  page += accent;
  page += F(";margin:0 0 12px}p{color:#b8c3d8;line-height:1.55;margin:0 0 18px}a{color:#f4dda6}</style></head><body><div class=\"card\"><h1>");
  page += title;
  page += F("</h1><p>");
  page += message;
  page += F("</p><a href=\"/setup\">← Вернуться к форме</a></div></body></html>");
  server.send(status, "text/html; charset=utf-8", page);
}

void handleCaptive() {
  if (!portalRunning) {
    sendError(404, "not_found");
    return;
  }
  server.sendHeader("Location", "http://192.168.4.1/setup", true);
  server.send(302, "text/plain", "");
}

void handleSetup() {
  if (!portalRunning) {
    sendError(409, "wifi_setup_not_active");
    return;
  }
  server.sendHeader("Cache-Control", "no-store");
  server.send_P(200, "text/html; charset=utf-8", SETUP_PAGE);
}

void handleWifiPost() {
  if (!portalRunning) {
    sendError(409, "wifi_setup_not_active");
    return;
  }
  if (!server.hasArg("ssid") || !server.hasArg("password")) {
    sendHtmlMessage(400, "Не все поля заполнены",
                    "Введите имя сети и пароль (для открытой сети пароль оставьте пустым).",
                    "#ffb08f");
    return;
  }
  String ssid = server.arg("ssid");
  ssid.trim();
  String password = server.arg("password");
  if (ssid.length() < 1 || ssid.length() > 32) {
    sendHtmlMessage(400, "Проверьте имя сети",
                    "Имя сети должно быть длиной от 1 до 32 символов.",
                    "#ffb08f");
    return;
  }
  if (password.length() > 64 ||
      (password.length() > 0 && password.length() < 8)) {
    sendHtmlMessage(400, "Проверьте пароль",
                    "Пароль WPA2 обычно содержит от 8 до 63 символов. Для открытой сети оставьте поле пустым.",
                    "#ffb08f");
    return;
  }
  PersistedConfig candidate = config;
  memset(candidate.wifiSsid, 0, sizeof(candidate.wifiSsid));
  memset(candidate.wifiPassword, 0, sizeof(candidate.wifiPassword));
  copyText(candidate.wifiSsid, sizeof(candidate.wifiSsid), ssid.c_str());
  copyText(candidate.wifiPassword, sizeof(candidate.wifiPassword),
           password.c_str());
  if (!commitCandidate(candidate)) {
    sendHtmlMessage(500, "Не удалось сохранить",
                    "Встроенная память не приняла запись. Попробуйте ещё раз; если ошибка повторяется, проверьте разметку flash 4 МБ.",
                    "#ff9d9d");
    return;
  }
  wifiPolicy.newCredentials(millis());
  Serial.printf("WiFi: new credentials saved for SSID '%s'; AP stays up while connecting\n",
                config.wifiSsid);
  server.sendHeader("Cache-Control", "no-store");
  server.send_P(200, "text/html; charset=utf-8", WIFI_OK_PAGE);
}

// ---------- HTTP: состояние, эффекты, расписание ----------

const char* modeName(uint8_t mode) {
  return mode < moon::MODE_COUNT ? moon::MODE_IDS[mode] : "";
}

const char* paletteName(uint8_t palette) {
  return palette < moon::PALETTE_ID_COUNT ? moon::PALETTE_IDS[palette] : "";
}

void sendState() {
  const time_t now = time(nullptr);
  const bool timeValid = clockIsValid(now);
  struct tm local{};
  char localTime[20] = "";
  if (timeValid) {
    localtime_r(&now, &local);
    strftime(localTime, sizeof(localTime), "%Y-%m-%d %H:%M:%S", &local);
  }
  const bool connected = (WiFi.status() == WL_CONNECTED);
  String ip = "";
  if (connected) {
    ip = WiFi.localIP().toString();
  } else if (portalRunning) {
    ip = WiFi.softAPIP().toString();
  }

  JsonDocument doc;
  doc["device"] = cfg::DEVICE_NAME;
  doc["version"] = cfg::FIRMWARE_VERSION;
  doc["power"] = config.state.power != 0;
  doc["brightness"] = config.state.brightness;
  doc["mode"] = modeName(config.state.mode);
  doc["palette"] = paletteName(config.state.palette);
  doc["color"] = static_cast<uint32_t>(config.state.customColor);
  doc["color2"] = static_cast<uint32_t>(config.state.gradientColor2);
  doc["color3"] = static_cast<uint32_t>(config.state.gradientColor3);
  JsonArray positions = doc["positions"].to<JsonArray>();
  for (uint8_t i = 0; i < 3; ++i) {
    positions.add(config.state.gradientPositions[i]);
  }
  doc["clockClockwise"] = config.state.clockDirection == 0;
  doc["speed"] = config.state.speed;
  doc["currentLimitMa"] = config.currentLimitMa;
  doc["powerLimited"] = FastLED.isPowerLimited();
  doc["outputOn"] = outputIsOn();
  doc["effectiveBrightness"] = effectiveBrightnessPercent();
  doc["ledCount"] = cfg::LED_COUNT;
  if (temperatureValid) {
    doc["temperature"] = temperatureC;
  } else {
    doc["temperature"] = nullptr;
  }
  doc["temperatureValid"] = temperatureValid;
  doc["temperatureSource"] = "room";
  // Поля thermal* оставлены для совместимости с приложением v0.1.0:
  // комнатный датчик больше не управляет яркостью и не включает термозащиту.
  doc["thermal"] = "normal";
  doc["thermalLimited"] = false;
  doc["thermalLimitPercent"] = 100;
  doc["connected"] = connected;
  doc["portalActive"] = portalRunning;
  doc["wifiProvisioned"] = config.wifiSsid[0] != '\0';
  doc["wifiForgetPending"] = wifiForgetPending;
  doc["wifiMode"] =
      connected ? "home" : (portalRunning ? "setup" : "connecting");
  doc["ip"] = ip;
  doc["rssi"] = connected ? static_cast<int>(WiFi.RSSI()) : 0;
  doc["apSsid"] = portalRunning ? cfg::AP_SSID : "";
  doc["timeSynced"] = timeValid;
  doc["epoch"] = timeValid ? static_cast<uint32_t>(now) : 0;
  doc["localTime"] = localTime;
  doc["timezone"] = cfg::TZ_LABEL;
  doc["commandsCount"] = config.commandCount;
  sendJsonDocument(200, doc);
}

void handleGetState() { sendState(); }

void handleRoot() {
  if (portalRunning) {
    handleSetup();
    return;
  }
  JsonDocument doc;
  doc["device"] = cfg::DEVICE_NAME;
  doc["version"] = cfg::FIRMWARE_VERSION;
  doc["status"] = "/api/status";
  doc["state"] = "/api/state";
  doc["schedule"] = "/api/schedule";
  doc["update"] = "/api/update";
  doc["wifiForget"] = "/api/wifi/forget";
  sendJsonDocument(200, doc);
}

void handleGetCatalog() {
  JsonDocument doc;
  doc["ok"] = true;
  JsonArray modes = doc["modes"].to<JsonArray>();
  for (uint8_t i = 0; i < moon::MODE_COUNT; ++i) modes.add(moon::MODE_IDS[i]);
  JsonArray palettes = doc["palettes"].to<JsonArray>();
  for (uint8_t i = 0; i < moon::PALETTE_ID_COUNT; ++i) {
    palettes.add(moon::PALETTE_IDS[i]);
  }
  sendJsonDocument(200, doc);
}

void handlePutState() {
  if (otaActive) {
    sendError(409, "update_in_progress");
    return;
  }
  if (!server.hasArg("plain")) {
    sendError(400, "missing_body");
    return;
  }
  if (server.arg("plain").length() > cfg::MAX_STATE_REQUEST_BYTES) {
    sendError(413, "payload_too_large");
    return;
  }
  JsonDocument doc;
  const DeserializationError error =
      deserializeJson(doc, server.arg("plain"));
  if (error || !doc.is<JsonObject>()) {
    sendError(400, "invalid_json_object");
    return;
  }
  JsonObject object = doc.as<JsonObject>();
  LightState next = config.state;
  uint8_t fields = 0;
  bool paletteSpecified = false;
  bool colorSpecified = false;
  bool color2Specified = false;
  bool color3Specified = false;
  bool positionsSpecified = false;

  if (!object["power"].isNull()) {
    if (!object["power"].is<bool>()) {
      sendError(400, "invalid_power");
      return;
    }
    next.power = object["power"].as<bool>() ? 1 : 0;
    ++fields;
  }
  if (!object["brightness"].isNull()) {
    if (!object["brightness"].is<int>()) {
      sendError(400, "invalid_brightness");
      return;
    }
    const int value = object["brightness"].as<int>();
    if (value < 1 || value > 100) {
      sendError(400, "brightness_out_of_range");
      return;
    }
    next.brightness = static_cast<uint8_t>(value);
    ++fields;
  }
  if (!object["mode"].isNull()) {
    if (!object["mode"].is<const char*>()) {
      sendError(400, "invalid_mode");
      return;
    }
    const int index = moon::modeIndex(object["mode"].as<const char*>());
    if (index < 0) {
      sendError(400, "unknown_mode");
      return;
    }
    next.mode = static_cast<uint8_t>(index);
    ++fields;
  }
  if (!object["palette"].isNull()) {
    if (!object["palette"].is<const char*>()) {
      sendError(400, "invalid_palette");
      return;
    }
    const int index = moon::paletteIndex(object["palette"].as<const char*>());
    if (index < 0) {
      sendError(400, "unknown_palette");
      return;
    }
    next.palette = static_cast<uint8_t>(index);
    paletteSpecified = true;
    ++fields;
  }
  if (!object["color"].isNull()) {
    if (!object["color"].is<int>()) {
      sendError(400, "invalid_color");
      return;
    }
    const int value = object["color"].as<int>();
    if (value < 0 || static_cast<uint32_t>(value) > moon::COLOR_MASK) {
      sendError(400, "color_out_of_range");
      return;
    }
    next.customColor = static_cast<uint32_t>(value);
    colorSpecified = true;
    ++fields;
  }
  if (!object["color2"].isNull()) {
    if (!object["color2"].is<int>()) {
      sendError(400, "invalid_color2");
      return;
    }
    const int value = object["color2"].as<int>();
    if (value < 0 || static_cast<uint32_t>(value) > moon::COLOR_MASK) {
      sendError(400, "color2_out_of_range");
      return;
    }
    next.gradientColor2 = static_cast<uint32_t>(value);
    color2Specified = true;
    ++fields;
  }
  if (!object["color3"].isNull()) {
    if (!object["color3"].is<int>()) {
      sendError(400, "invalid_color3");
      return;
    }
    const int value = object["color3"].as<int>();
    if (value < 0 || static_cast<uint32_t>(value) > moon::COLOR_MASK) {
      sendError(400, "color3_out_of_range");
      return;
    }
    next.gradientColor3 = static_cast<uint32_t>(value);
    color3Specified = true;
    ++fields;
  }
  if (!object["positions"].isNull()) {
    if (!object["positions"].is<JsonArrayConst>()) {
      sendError(400, "invalid_positions");
      return;
    }
    JsonArrayConst array = object["positions"].as<JsonArrayConst>();
    if (array.size() != 3) {
      sendError(400, "invalid_positions");
      return;
    }
    for (uint8_t i = 0; i < 3; ++i) {
      if (!array[i].is<int>()) {
        sendError(400, "invalid_positions");
        return;
      }
      const int value = array[i].as<int>();
      if (value < 0 || value > 255) {
        sendError(400, "positions_out_of_range");
        return;
      }
      next.gradientPositions[i] = static_cast<uint8_t>(value);
    }
    positionsSpecified = true;
    ++fields;
  }
  // Один color без palette, как и раньше, включает сплошной "custom".
  // Наличие color2/color3 без palette включает соответствующий градиент.
  if (!paletteSpecified && (color2Specified || color3Specified)) {
    next.palette = color3Specified ? moon::PALETTE_CUSTOM3_INDEX
                                   : moon::PALETTE_CUSTOM2_INDEX;
    paletteSpecified = true;
  }
  if (colorSpecified) {
    if (!paletteSpecified) {
      next.palette = moon::PALETTE_CUSTOM_INDEX;
      paletteSpecified = true;
    } else if (next.palette < moon::PALETTE_CUSTOM_INDEX) {
      sendError(400, "color_requires_custom_palette");
      return;
    }
  }
  if (color2Specified &&
      next.palette != moon::PALETTE_CUSTOM2_INDEX &&
      next.palette != moon::PALETTE_CUSTOM3_INDEX) {
    sendError(400, "color2_requires_gradient_palette");
    return;
  }
  if (color3Specified && next.palette != moon::PALETTE_CUSTOM3_INDEX) {
    sendError(400, "color3_requires_custom3_palette");
    return;
  }
  if (positionsSpecified &&
      next.palette != moon::PALETTE_CUSTOM2_INDEX &&
      next.palette != moon::PALETTE_CUSTOM3_INDEX) {
    sendError(400, "positions_require_gradient_palette");
    return;
  }
  if (!object["speed"].isNull()) {
    if (!object["speed"].is<int>()) {
      sendError(400, "invalid_speed");
      return;
    }
    const int value = object["speed"].as<int>();
    if (value < 1 || value > 100) {
      sendError(400, "speed_out_of_range");
      return;
    }
    next.speed = static_cast<uint8_t>(value);
    ++fields;
  }
  if (!object["clockClockwise"].isNull()) {
    if (!object["clockClockwise"].is<bool>()) {
      sendError(400, "invalid_clock_direction");
      return;
    }
    next.clockDirection = object["clockClockwise"].as<bool>() ? 0 : 1;
    ++fields;
  }
  bool currentLimitChanged = false;
  uint16_t nextCurrentLimit = config.currentLimitMa;
  if (!object["currentLimitMa"].isNull()) {
    if (!object["currentLimitMa"].is<int>()) {
      sendError(400, "invalid_current_limit");
      return;
    }
    const int value = object["currentLimitMa"].as<int>();
    if (value < cfg::CURRENT_LIMIT_MIN_MA ||
        value > cfg::CURRENT_LIMIT_MAX_MA) {
      sendError(400, "current_limit_out_of_range");
      return;
    }
    nextCurrentLimit = static_cast<uint16_t>(value);
    currentLimitChanged = true;
    ++fields;
  }
  if (fields == 0) {
    sendError(400, "no_supported_fields");
    return;
  }
  if (!moon::isValidGradientPositions(next.palette, next.gradientPositions)) {
    sendError(400, "duplicate_gradient_positions");
    return;
  }
  if (!moon::isValidState(next)) {
    sendError(400, "invalid_state");
    return;
  }

  PersistedConfig candidate = config;
  candidate.state = next;
  if (currentLimitChanged) candidate.currentLimitMa = nextCurrentLimit;
  if (!commitCandidate(candidate)) {
    sendError(500, "storage_write_failed");
    return;
  }
  stateSavePending = false;
  forceRedraw = true;
  if (currentLimitChanged) {
    FastLED.setMaxPowerInVoltsAndMilliamps(5, config.currentLimitMa);
  }
  Serial.printf("State: power=%u brightness=%u mode=%s palette=%s color=#%06lX speed=%u limit=%umA\n",
                next.power, next.brightness, modeName(next.mode),
                paletteName(next.palette),
                static_cast<unsigned long>(next.customColor), next.speed,
                config.currentLimitMa);
  sendState();
}

void addCommandToArray(JsonArray array, const Command& command) {
  JsonObject item = array.add<JsonObject>();
  item["id"] = command.id;
  item["minuteOfDay"] = command.minuteOfDay;
  // Совместимость с приложением v0.2.0: поля читаются, но дней недели и
  // отключения команд в v0.3.0 больше нет — все команды ежедневные.
  item["daysMask"] = 127;
  item["enabled"] = true;
  if (command.changes & moon::CHANGE_POWER) item["power"] = command.power != 0;
  if (command.changes & moon::CHANGE_MODE) item["mode"] = modeName(command.mode);
  if (command.changes & moon::CHANGE_BRIGHTNESS) {
    item["brightness"] = command.brightness;
  }
  if (command.changes & moon::CHANGE_PALETTE) {
    item["palette"] = paletteName(command.palette);
    if (command.palette == moon::PALETTE_CUSTOM_INDEX) {
      item["color"] = static_cast<uint32_t>(command.customColor);
    }
  }
  if (command.changes & moon::CHANGE_SPEED) item["speed"] = command.speed;
}

void sendSchedule() {
  JsonDocument doc;
  doc["ok"] = true;
  JsonArray array = doc["commands"].to<JsonArray>();
  for (uint8_t i = 0; i < config.commandCount; ++i) {
    addCommandToArray(array, config.commands[i]);
  }
  sendJsonDocument(200, doc);
}

void handleGetSchedule() { sendSchedule(); }

bool parseOptionalBool(JsonObject object, const char* key, uint8_t& out,
                       bool& present, bool& invalid) {
  present = false;
  invalid = false;
  if (object[key].isNull()) return true;
  present = true;
  if (!object[key].is<bool>()) {
    invalid = true;
    return false;
  }
  out = object[key].as<bool>() ? 1 : 0;
  return true;
}

void handlePutSchedule() {
  if (otaActive) {
    sendError(409, "update_in_progress");
    return;
  }
  if (!server.hasArg("plain")) {
    sendError(400, "missing_body");
    return;
  }
  if (server.arg("plain").length() > cfg::MAX_SCHEDULE_REQUEST_BYTES) {
    sendError(413, "payload_too_large");
    return;
  }
  JsonDocument doc;
  const DeserializationError error =
      deserializeJson(doc, server.arg("plain"));
  if (error || !doc.is<JsonObject>() ||
      !doc.as<JsonObject>()["commands"].is<JsonArray>()) {
    sendError(400, "expected_object_with_commands_array");
    return;
  }
  JsonArray incoming = doc["commands"].as<JsonArray>();
  if (incoming.size() > moon::MAX_COMMANDS) {
    sendError(400, "too_many_commands");
    return;
  }

  Command candidate[moon::MAX_COMMANDS];
  memset(candidate, 0, sizeof(candidate));
  uint8_t count = 0;
  for (JsonVariant value : incoming) {
    if (!value.is<JsonObject>()) {
      sendError(400, "command_must_be_object");
      return;
    }
    JsonObject object = value.as<JsonObject>();
    // daysMask/enabled от старых клиентов игнорируются: команды ежедневные.
    if (!object["id"].is<int>() || !object["minuteOfDay"].is<int>()) {
      sendError(400, "invalid_command_required_fields");
      return;
    }
    const int id = object["id"].as<int>();
    const int minute = object["minuteOfDay"].as<int>();
    if (id < 1 || id > 65535 || minute < 0 || minute >= 1440) {
      sendError(400, "command_value_out_of_range");
      return;
    }
    Command c{};
    c.id = static_cast<uint16_t>(id);
    c.minuteOfDay = static_cast<uint16_t>(minute);
    bool paletteSpecified = false;
    bool colorSpecified = false;

    bool present = false;
    bool invalid = false;
    if (!parseOptionalBool(object, "power", c.power, present, invalid)) {
      sendError(400, "invalid_command_power");
      return;
    }
    if (present) c.changes |= moon::CHANGE_POWER;

    if (!object["brightness"].isNull()) {
      if (!object["brightness"].is<int>()) {
        sendError(400, "invalid_command_brightness");
        return;
      }
      const int b = object["brightness"].as<int>();
      if (b < 1 || b > 100) {
        sendError(400, "command_value_out_of_range");
        return;
      }
      c.brightness = static_cast<uint8_t>(b);
      c.changes |= moon::CHANGE_BRIGHTNESS;
    }
    if (!object["speed"].isNull()) {
      if (!object["speed"].is<int>()) {
        sendError(400, "invalid_command_speed");
        return;
      }
      const int s = object["speed"].as<int>();
      if (s < 1 || s > 100) {
        sendError(400, "command_value_out_of_range");
        return;
      }
      c.speed = static_cast<uint8_t>(s);
      c.changes |= moon::CHANGE_SPEED;
    }
    if (!object["mode"].isNull()) {
      if (!object["mode"].is<const char*>()) {
        sendError(400, "invalid_command_mode");
        return;
      }
      const int index = moon::modeIndex(object["mode"].as<const char*>());
      if (index < 0) {
        sendError(400, "unknown_command_mode");
        return;
      }
      c.mode = static_cast<uint8_t>(index);
      c.changes |= moon::CHANGE_MODE;
    }
    if (!object["palette"].isNull()) {
      if (!object["palette"].is<const char*>()) {
        sendError(400, "invalid_command_palette");
        return;
      }
      const int index = moon::paletteIndex(object["palette"].as<const char*>());
      if (index < 0) {
        sendError(400, "unknown_command_palette");
        return;
      }
      c.palette = static_cast<uint8_t>(index);
      paletteSpecified = true;
      c.changes |= moon::CHANGE_PALETTE;
    }
    if (!object["color"].isNull()) {
      if (!object["color"].is<int>()) {
        sendError(400, "invalid_command_color");
        return;
      }
      const int value = object["color"].as<int>();
      if (value < 0 || static_cast<uint32_t>(value) > moon::COLOR_MASK) {
        sendError(400, "command_value_out_of_range");
        return;
      }
      c.customColor = static_cast<uint32_t>(value);
      colorSpecified = true;
    }
    if (colorSpecified) {
      if (paletteSpecified && c.palette != moon::PALETTE_CUSTOM_INDEX) {
        sendError(400, "command_color_requires_custom_palette");
        return;
      }
      c.palette = moon::PALETTE_CUSTOM_INDEX;
      c.changes |= moon::CHANGE_PALETTE;
    } else if (paletteSpecified &&
               c.palette == moon::PALETTE_CUSTOM_INDEX) {
      sendError(400, "command_custom_color_required");
      return;
    }
    if (c.changes == 0) {
      sendError(400, "command_changes_nothing");
      return;
    }
    if (!moon::isValidCommand(c)) {
      sendError(400, "invalid_command");
      return;
    }
    for (uint8_t j = 0; j < count; ++j) {
      if (candidate[j].id == c.id) {
        sendError(400, "duplicate_command_id");
        return;
      }
    }
    candidate[count++] = c;
  }

  PersistedConfig updated = config;
  updated.commandCount = count;
  memset(updated.commands, 0, sizeof(updated.commands));
  for (uint8_t i = 0; i < count; ++i) updated.commands[i] = candidate[i];

  if (!commitCandidate(updated)) {
    sendError(500, "storage_write_failed");
    return;
  }
  stateSavePending = false;
  forceRedraw = true;
  Serial.printf("Schedule: saved %u command(s)\n", config.commandCount);
  sendSchedule();
}

// ---------- Забыть Wi‑Fi и OTA-обновление ----------

void handlePostWifiForget() {
  if (otaActive) {
    sendError(409, "update_in_progress");
    return;
  }
  JsonDocument doc;
  doc["ok"] = true;
  if (config.wifiSsid[0] == '\0') {
    doc["forgetScheduled"] = false;
    doc["alreadyForgotten"] = true;
    sendJsonDocument(200, doc);
    return;
  }
  if (!wifiForgetPending) {
    wifiForgetPending = true;
    wifiForgetAt = millis() + cfg::WIFI_FORGET_DELAY_MS;
    Serial.println(F("WiFi: forget requested by app; will disconnect after HTTP reply"));
  }
  doc["forgetScheduled"] = true;
  doc["delayMs"] = cfg::WIFI_FORGET_DELAY_MS;
  sendJsonDocument(200, doc);
}

void handleUpdateUpload() {
  HTTPUpload& upload = server.upload();
  if (upload.status == UPLOAD_FILE_START) {
    otaState = OtaState::Receiving;
    otaActive = true;
    otaRebootScheduled = false;
    otaBytesWritten = 0;
    otaLastLoggedPercent = 101;
    otaError = "";
    // Гасим ленту немедленно и не обновляем её, пока идёт запись flash.
    FastLED.clear(true);
    lastOutputWasOn = false;
    forceRedraw = true;
    Serial.printf("OTA: receiving '%s'\n", upload.filename.c_str());
    const uint32_t maxSketchSpace =
        (ESP.getFreeSketchSpace() - 0x1000UL) & 0xFFFFF000UL;
    if (maxSketchSpace == 0 || !Update.begin(maxSketchSpace)) {
      otaError = Update.getErrorString();
      otaState = OtaState::Failed;
      otaActive = false;
      Serial.printf("OTA: begin failed: %s\n", otaError.c_str());
      return;
    }
    Update.runAsync(true);
  } else if (upload.status == UPLOAD_FILE_WRITE) {
    if (otaState != OtaState::Receiving) return;
    const size_t written = Update.write(upload.buf, upload.currentSize);
    if (written != upload.currentSize) {
      otaError = Update.getErrorString();
      otaState = OtaState::Failed;
      otaActive = false;
      Serial.printf("OTA: write failed after %lu bytes: %s\n",
                    static_cast<unsigned long>(otaBytesWritten),
                    otaError.c_str());
      Update.end(false);
      return;
    }
    otaBytesWritten += static_cast<uint32_t>(written);
    const uint8_t step = static_cast<uint8_t>(otaBytesWritten / 65536UL);
    if (otaLastLoggedPercent == 101 || step != otaLastLoggedPercent) {
      otaLastLoggedPercent = step;
      Serial.printf("OTA: received %lu bytes\n",
                    static_cast<unsigned long>(otaBytesWritten));
    }
  } else if (upload.status == UPLOAD_FILE_END) {
    if (otaState != OtaState::Receiving) return;
    if (Update.end(true)) {
      otaState = OtaState::Success;
      Serial.printf("OTA: image accepted (%lu bytes); waiting for HTTP reply then reboot\n",
                    static_cast<unsigned long>(otaBytesWritten));
    } else {
      otaError = Update.getErrorString();
      otaState = OtaState::Failed;
      otaActive = false;
      Serial.printf("OTA: finalize failed: %s\n", otaError.c_str());
    }
  } else if (upload.status == UPLOAD_FILE_ABORTED) {
    Serial.println(F("OTA: upload aborted by client"));
    if (otaState == OtaState::Receiving) Update.end(false);
    otaError = "upload_aborted";
    otaState = OtaState::Failed;
    otaActive = false;
    forceRedraw = true;
  }
}

void handleUpdateComplete() {
  if (otaState == OtaState::Success) {
    JsonDocument doc;
    doc["ok"] = true;
    doc["restarting"] = true;
    doc["bytes"] = otaBytesWritten;
    sendJsonDocument(200, doc);
    otaRebootScheduled = true;
    otaRebootAt = millis() + cfg::OTA_REBOOT_DELAY_MS;
    Serial.println(F("OTA: success response sent; rebooting shortly"));
    return;
  }
  JsonDocument doc;
  doc["ok"] = false;
  doc["error"] = otaState == OtaState::Idle ? "no_update_data" : "update_failed";
  doc["detail"] = otaError;
  doc["bytesWritten"] = otaBytesWritten;
  sendJsonDocument(500, doc);
  if (!otaActive) forceRedraw = true;
}

void serviceOta(uint32_t now) {
  if (otaRebootScheduled && static_cast<int32_t>(now - otaRebootAt) >= 0) {
    Serial.println(F("OTA: rebooting into new firmware..."));
    server.stop();
    delay(100);
    ESP.restart();
  }
}

void configureHttpServer() {
  server.on("/", HTTP_GET, handleRoot);
  server.on("/setup", HTTP_GET, handleSetup);
  server.on("/api/wifi", HTTP_POST, handleWifiPost);
  server.on("/api/wifi/forget", HTTP_POST, handlePostWifiForget);
  server.on("/api/status", HTTP_GET, handleGetState);
  server.on("/api/state", HTTP_GET, handleGetState);
  server.on("/api/state", HTTP_PUT, handlePutState);
  server.on("/api/catalog", HTTP_GET, handleGetCatalog);
  server.on("/api/schedule", HTTP_GET, handleGetSchedule);
  server.on("/api/schedule", HTTP_PUT, handlePutSchedule);
  server.on("/api/update", HTTP_POST, handleUpdateComplete, handleUpdateUpload);

  // Адреса проверки интернета у Android, iOS, Windows и Firefox. Пока поднят
  // портал, отвечаем редиректом на локальную форму — телефон откроет её сам.
  const char* captivePaths[] = {
      "/generate_204", "/gen_204", "/hotspot-detect.html",
      "/library/test/success.html", "/connecttest.txt", "/ncsi.txt",
      "/canonical.html", "/success.txt",
  };
  for (const char* path : captivePaths) {
    server.on(path, HTTP_GET, handleCaptive);
  }
  server.onNotFound([]() {
    if (portalRunning && server.method() == HTTP_GET) {
      handleCaptive();
    } else {
      sendError(404, "not_found");
    }
  });
  server.begin();
}

}  // namespace

// ---------- setup / loop ----------

void setup() {
  Serial.begin(115200);
  delay(30);
  Serial.println();
  Serial.printf("moonlamp %s (ESP8266 D1 mini Pro, 4 MB flash layout)\n",
                cfg::FIRMWARE_VERSION);

  const uint32_t realFlash = ESP.getFlashChipRealSize();
  const uint32_t configuredFlash = ESP.getFlashChipSize();
  Serial.printf("Flash: real=%lu bytes, configured=%lu bytes\n",
                static_cast<unsigned long>(realFlash),
                static_cast<unsigned long>(configuredFlash));
  if (realFlash != configuredFlash) {
    Serial.println(F("WARNING: FLASH SIZE MISMATCH! Build with d1_mini:eesz=4M2M; EEPROM/OTA may fail."));
  }

  EEPROM.begin(cfg::EEPROM_BYTES);
  loadConfig();

  FastLED.addLeds<WS2812B, cfg::LED_PIN, GRB>(leds, cfg::LED_COUNT);
  FastLED.setMaxPowerInVoltsAndMilliamps(5, config.currentLimitMa);
  FastLED.clear(true);
  Serial.printf("WS2812B: %u LEDs on D5 (GPIO14), GRB, closed ring bottom seam\n",
                static_cast<unsigned>(cfg::LED_COUNT));
  Serial.printf("Current limit: %u mA (change in app or config.h default)\n",
                static_cast<unsigned>(config.currentLimitMa));

  sensors.begin();
  sensors.setResolution(12);
  sensors.setWaitForConversion(false);
  sensorDeviceCount = sensors.getDeviceCount();
  Serial.printf("DS18B20 room sensor on D7 (GPIO13): found %u device(s); D6/GPIO12 is not used (boot strap)\n",
                static_cast<unsigned>(sensorDeviceCount));
  requestTemperature(millis());

  configureWifi();
  configureHttpServer();
  discoveryUdp.begin(cfg::DISCOVERY_PORT);
  Serial.printf("UDP discovery port %u, token %s\n", cfg::DISCOVERY_PORT,
                cfg::DISCOVERY_TOKEN);
  Serial.println(F("Ready. Setup AP appears immediately without Wi-Fi, or after 30 s without a saved network."));
  Serial.println(F("OTA via app: POST /api/update (multipart field 'firmware'), then automatic reboot."));
}

void loop() {
  const uint32_t now = millis();
  serviceWifi(now);
  if (portalRunning) dnsServer.processNextRequest();
  if (otaActive) {
    // Во время приёма образа не трогаем ленту, расписание и EEPROM: только
    // обслуживаем HTTP-загрузку и ждём отложенную перезагрузку.
    server.handleClient();
    serviceOta(millis());
    delay(1);
    return;
  }
  serviceTemperature(now);
  serviceSchedule();
  serviceDeferredSave(now);
  serviceLeds(now);
  pollDiscovery();
  server.handleClient();
  serviceOta(millis());
  if (mdnsStarted) MDNS.update();
  delay(1);
}
