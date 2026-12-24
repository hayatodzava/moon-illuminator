#include "../wifi_policy.h"

#include "test_support.h"

using moon::wifi::Policy;

int main() {
  const uint32_t FALLBACK = 30000;
  const uint32_t RETRY = 20000;

  // 1. Пустая память: сразу портал, к сети не подключаемся.
  {
    Policy p(FALLBACK, RETRY);
    auto o = p.update(0, false, false);
    CHECK(o.portalActive);
    CHECK(!o.beginStation);
    CHECK(!o.justConnected);
    o = p.update(100000, false, false);
    CHECK(o.portalActive);
    CHECK(!o.beginStation);
    CHECK(p.portalActive());
  }

  // 2. Первый запуск с сохранённой сетью: без портала пробуем 30 секунд.
  {
    Policy p(FALLBACK, RETRY);
    auto o = p.update(1000, true, false);
    CHECK(!o.portalActive);
    CHECK(o.beginStation);
    o = p.update(5000, true, false);
    CHECK(!o.portalActive);
    CHECK(!o.beginStation);
    o = p.update(21000, true, false);
    CHECK(!o.portalActive);
    CHECK(o.beginStation);  // прошло 20 секунд с первой попытки
    o = p.update(30999, true, false);
    CHECK(!o.portalActive);
    CHECK(!o.beginStation);
    o = p.update(31000, true, false);
    CHECK(o.portalActive);
    CHECK(!o.beginStation);
    // Поднятый портал не отменяет повторные попытки STA.
    o = p.update(41000, true, false);
    CHECK(o.portalActive);
    CHECK(o.beginStation);
    o = p.update(60000, true, false);
    CHECK(o.portalActive);
    CHECK(!o.beginStation);
    o = p.update(61000, true, false);
    CHECK(o.portalActive);
    CHECK(o.beginStation);
    // Роутер вернулся: подключились, портал выключаем.
    o = p.update(62000, true, true);
    CHECK(!o.portalActive);
    CHECK(o.justConnected);
    CHECK(!o.beginStation);
    CHECK(!p.portalActive());
    o = p.update(63000, true, true);
    CHECK(!o.justConnected);
    CHECK(!o.beginStation);
    CHECK(!o.portalActive);
  }

  // 3. Новая сеть из формы: портал держим до успешного подключения, даже если
  // первая попытка не удалась; beginStation вызывается сразу и потом по таймеру.
  {
    Policy p(FALLBACK, RETRY);
    p.update(0, false, false);
    p.newCredentials(500);
    auto o = p.update(500, true, false);
    CHECK(o.portalActive);
    CHECK(o.beginStation);
    o = p.update(6000, true, false);
    CHECK(o.portalActive);
    CHECK(!o.beginStation);
    o = p.update(20500, true, false);
    CHECK(o.portalActive);
    CHECK(o.beginStation);
    o = p.update(100000, true, false);
    CHECK(o.portalActive);
    CHECK(o.beginStation);
    o = p.update(101000, true, true);
    CHECK(!o.portalActive);
    CHECK(o.justConnected);
    o = p.update(200000, true, true);
    CHECK(!o.portalActive);
    CHECK(o.justConnected == false);
  }

  // 4. Потеря связи с работающим роутером: сразу попытка, портал только
  // после таймаута; короткий сбой не показывает точку доступа.
  {
    Policy p(FALLBACK, RETRY);
    p.update(1000, true, true);
    auto o = p.update(2000, true, false);
    CHECK(!o.portalActive);
    CHECK(o.beginStation);
    o = p.update(12000, true, false);
    CHECK(!o.portalActive);
    CHECK(!o.beginStation);
    // Связь вернулась до таймаута.
    o = p.update(15000, true, true);
    CHECK(!o.portalActive);
    CHECK(o.justConnected);
    // Снова теряем и теперь ждём весь таймаут.
    o = p.update(20000, true, false);
    CHECK(!o.portalActive);
    CHECK(o.beginStation);
    o = p.update(40000, true, false);
    CHECK(!o.portalActive);
    CHECK(o.beginStation);
    o = p.update(50000, true, false);
    CHECK(o.portalActive);
    CHECK(!o.beginStation);
    o = p.update(60000, true, false);
    CHECK(o.portalActive);
    CHECK(o.beginStation);
    o = p.update(61000, true, true);
    CHECK(!o.portalActive);
    CHECK(o.justConnected);
  }

  // 5. Появление сохранённой сети на чистом устройстве (не через форму):
  // портал должен уйти через таймаут, а не остаться навсегда.
  {
    Policy p(FALLBACK, RETRY);
    auto o = p.update(0, false, false);
    CHECK(o.portalActive);
    o = p.update(1000, true, false);
    CHECK(!o.portalActive);
    CHECK(o.beginStation);
    CHECK(p.update(31000, true, false).portalActive);
  }

  // 6. Переполнение 32-битного millis (обёртка через ноль) не ломает таймеры.
  {
    Policy p(FALLBACK, RETRY);
    const uint32_t start = 0xFFFFFF00UL;
    auto o = p.update(start, true, false);
    CHECK(!o.portalActive);
    CHECK(o.beginStation);
    o = p.update(start + 10000UL, true, false);
    CHECK(!o.portalActive);
    CHECK(!o.beginStation);
    o = p.update(start + 20000UL, true, false);
    CHECK(!o.portalActive);
    CHECK(o.beginStation);
    o = p.update(start + 30000UL, true, false);
    CHECK(o.portalActive);
    CHECK(!o.beginStation);
  }

  // 7. «Забыть сеть» из приложения: сразу портал, STA-попыток больше нет.
  {
    Policy p(FALLBACK, RETRY);
    p.update(1000, true, true);
    p.forgetCredentials(2000);
    CHECK(p.portalActive());
    auto o = p.update(2000, false, false);
    CHECK(o.portalActive);
    CHECK(!o.beginStation);
    CHECK(!o.justConnected);
    o = p.update(100000, false, false);
    CHECK(o.portalActive);
    CHECK(!o.beginStation);
    // Новая сеть из формы снова запускает немедленную попытку STA.
    p.newCredentials(101000);
    o = p.update(101000, true, false);
    CHECK(o.portalActive);
    CHECK(o.beginStation);
    o = p.update(110000, true, true);
    CHECK(!o.portalActive);
    CHECK(o.justConnected);
  }

  return testSummary("wifi_policy_test");
}
