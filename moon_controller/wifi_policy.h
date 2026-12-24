#pragma once

#include <stdint.h>

namespace moon {
namespace wifi {

// Чистая политика Wi-Fi без вызовов SDK. Железо по результату update():
//  - portalActive() -> держать SoftAP+DNS-портал;
//  - Output::beginStation -> вызвать WiFi.begin(сохранённые_ssid, пароль).
// Политика продолжает периодически пытаться подключиться к сохранённой сети,
// даже когда портал уже поднят после таймаута.
class Policy {
 public:
  struct Output {
    bool portalActive;
    bool beginStation;
    bool justConnected;
  };

  Policy(uint32_t fallbackMs, uint32_t retryMs)
      : fallbackMs_(fallbackMs),
        retryMs_(retryMs),
        initialized_(false),
        prevHasCredentials_(false),
        prevConnected_(false),
        portalActive_(false),
        forcedPortal_(false),
        outageSince_(0),
        nextStationAttemptAt_(0) {}

  // Вызывается после успешного сохранения новых данных из портальной формы.
  // Оставляем точку доступа включённой, пока новая сеть не подключится.
  void newCredentials(uint32_t now) {
    forcedPortal_ = true;
    portalActive_ = true;
    outageSince_ = now;
    nextStationAttemptAt_ = now;
    prevConnected_ = false;
  }

  // Пользователь забыл сеть из приложения: возвращаемся к пустой памяти и
  // сразу поднимаем точку настройки. STA-попыток больше нет — credentials пусты.
  void forgetCredentials(uint32_t now) {
    forcedPortal_ = true;
    portalActive_ = true;
    outageSince_ = now;
    nextStationAttemptAt_ = now;
    prevConnected_ = false;
  }

  Output update(uint32_t now, bool hasCredentials, bool connected) {
    Output out{};
    if (!initialized_) {
      initialized_ = true;
      outageSince_ = now;
      nextStationAttemptAt_ = now;
    }

    if (!hasCredentials) {
      portalActive_ = true;
      prevHasCredentials_ = false;
      prevConnected_ = false;
      nextStationAttemptAt_ = now;
      out.portalActive = true;
      return out;
    }

    if (!prevHasCredentials_) {
      // Первый запуск с сохранённой сетью (или credentials появились не из
      // портала): portalActive_ уже мог быть true после пустой памяти.
      outageSince_ = now;
      nextStationAttemptAt_ = now;
      if (!forcedPortal_) portalActive_ = false;
      prevHasCredentials_ = true;
    }

    if (connected) {
      if (!prevConnected_) {
        out.justConnected = true;
        forcedPortal_ = false;
      }
      portalActive_ = false;
      prevConnected_ = true;
      outageSince_ = now;
      nextStationAttemptAt_ = now;
    } else {
      if (prevConnected_) {
        // Связь только что потеряна: сначала пробуем восстановить её без
        // навязчивой точки доступа, таймаут отсчитывается заново.
        outageSince_ = now;
        nextStationAttemptAt_ = now;
        prevConnected_ = false;
      }
      if (!forcedPortal_ && static_cast<uint32_t>(now - outageSince_) >=
                                fallbackMs_) {
        portalActive_ = true;
      }
      if (static_cast<int32_t>(now - nextStationAttemptAt_) >= 0) {
        out.beginStation = true;
        nextStationAttemptAt_ = now + retryMs_;
      }
    }

    out.portalActive = portalActive_;
    return out;
  }

  bool portalActive() const { return portalActive_; }

 private:
  uint32_t fallbackMs_;
  uint32_t retryMs_;
  bool initialized_;
  bool prevHasCredentials_;
  bool prevConnected_;
  bool portalActive_;
  bool forcedPortal_;
  uint32_t outageSince_;
  uint32_t nextStationAttemptAt_;
};

}  // namespace wifi
}  // namespace moon
