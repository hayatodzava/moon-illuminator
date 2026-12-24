#pragma once

#include <stddef.h>
#include <time.h>

// Настройки конкретного светильника. После изменения количества светодиодов
// прошейте плату заново и подберите блок питания с запасом по току.

namespace cfg {
constexpr char FIRMWARE_VERSION[] = "0.3.0";

// --- Светодиоды ---
// D5 = GPIO14, безопасный выход, не strapping-пин.
constexpr uint8_t LED_PIN = D5;
// 82 WS2812B в замкнутом кольце: светодиод 0 идёт сразу после нижней точки,
// светодиод 81 — перед ней; последний плавно замыкается на нулевой.
// Эффекты считают ленту кольцом (p = i / LED_COUNT по модулю 1).
constexpr uint16_t LED_COUNT = 82;
// Оценка FastLED для ограничения тока. 1800 мА — консервативный старт для 82 LED:
// на полной белой яркости им нужно до ~4,9 А, поэтому яркость будет снижаться
// ограничителем. Увеличивайте только после подбора внешнего БП 5 В с запасом.
constexpr uint16_t CURRENT_LIMIT_MA = 1800;
// Пользовательский лимит из приложения (хранится в EEPROM, не в командах).
constexpr uint16_t CURRENT_LIMIT_MIN_MA = 100;
constexpr uint16_t CURRENT_LIMIT_MAX_MA = 5000;
constexpr uint8_t LED_BRIGHTNESS_MIN = 1;
constexpr uint8_t LED_BRIGHTNESS_MAX = 100;
constexpr uint32_t FRAME_INTERVAL_MS = 33;  // около 30 кадров/с

// --- Датчик ТЕМПЕРАТУРЫ В КОМНАТЕ DS18B20 (выведен наружу корпуса) ---
// D7 = GPIO13 (безопасный пин). D6/GPIO12 — strapping-пин: подтяжка линии
// данных к 3,3 В может не дать ESP8266 загрузиться. Поэтому D6 не используем.
// Если меняете пин, обновите и README, и схему подключения.
constexpr uint8_t TEMP_PIN = D7;
constexpr uint32_t TEMP_SAMPLE_MS = 5000;
constexpr uint32_t TEMP_CONVERSION_MS = 800;

// Термозащита по комнатному датчику не используется: он измеряет воздух в
// комнате, а не нагрев платы/ленты. Свет работает на запрошенной яркости.

// --- Сеть ---
constexpr char DEVICE_NAME[] = "moonlamp";
constexpr char MDNS_HOSTNAME[] = "moonlamp";
constexpr uint16_t HTTP_PORT = 80;
constexpr uint16_t DISCOVERY_PORT = 4211;
constexpr char DISCOVERY_TOKEN[] = "MOONLAMP_DISCOVER";
// Точка настройки. Это НЕ пароль от домашней сети; её можно сменить здесь.
// Пустой AP_PASSWORD откроет точку доступа без пароля (не рекомендуется).
constexpr char AP_SSID[] = "MoonLamp-Setup";
constexpr char AP_PASSWORD[] = "moonlamp";
constexpr uint8_t AP_CHANNEL = 1;
// Через сколько неудачных попыток поднять точку настройки. Пока она поднята,
// попытки подключиться к сохранённой сети продолжаются каждые RETRY_MS.
constexpr uint32_t WIFI_AP_FALLBACK_MS = 30000;
constexpr uint32_t WIFI_RETRY_MS = 20000;

// --- Время ---
// POSIX TZ для Москвы: UTC+3 круглый год, без перехода на летнее время.
constexpr char TZ_INFO[] = "MSK-3";
constexpr char TZ_LABEL[] = "Europe/Moscow (UTC+3)";
constexpr char NTP_SERVER_1[] = "pool.ntp.org";
constexpr char NTP_SERVER_2[] = "time.google.com";
constexpr char NTP_SERVER_3[] = "time.cloudflare.com";
constexpr time_t VALID_TIME_FROM = 1700000000;

// --- Память ---
constexpr uint16_t EEPROM_BYTES = 512;
constexpr uint32_t STATE_SAVE_DELAY_MS = 2500;
// Задержки перед физическим отключением Wi‑Fi/перезагрузкой, чтобы телефон
// успел получить HTTP-ответ (в миллисекундах).
constexpr uint32_t WIFI_FORGET_DELAY_MS = 700;
constexpr uint32_t OTA_REBOOT_DELAY_MS = 700;
constexpr size_t MAX_STATE_REQUEST_BYTES = 1024;
constexpr size_t MAX_SCHEDULE_REQUEST_BYTES = 6144;
}  // namespace cfg
