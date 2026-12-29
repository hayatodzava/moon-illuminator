import 'package:flutter_test/flutter_test.dart';
import 'package:moon_app/controller.dart';

import 'support/fakes.dart';

void main() {
  group('гистерезис связи', () {
    test('дефолты: 12 секунд и минимум 2 неудачных опроса', () {
      final controller = MoonController(
        api: FakeMoonApi(),
        discovery: FakeDiscoveryService(),
        store: FakeDeviceStore(),
      );
      addTearDown(controller.dispose);
      expect(controller.offlineGrace, const Duration(seconds: 12));
      expect(controller.offlineMinimumFailures, 2);
      expect(controller.isReconnecting, isFalse);
      expect(controller.isOnline, isFalse);
    });

    test(
      'короткий сбой: остаёмся online, показываем мягкий статус, восстановление сбрасывает счётчики',
      () async {
        var now = DateTime(2026, 12, 29, 12);
        final api = FakeMoonApi();
        final controller = await startedController(
          api: api,
          offlineGrace: const Duration(seconds: 12),
          offlineMinimumFailures: 2,
          clock: () => now,
        );
        addTearDown(controller.dispose);
        expect(controller.phase, ConnectionPhase.online);
        expect(controller.isReconnecting, isFalse);
        final statusBefore = controller.status!;

        api.offline = true;
        expect(await controller.refresh(), isFalse);
        // Первый сбой — ещё онлайн, без красного баннера и без блокировки.
        expect(controller.phase, ConnectionPhase.online);
        expect(controller.isOnline, isTrue);
        expect(controller.isReconnecting, isTrue);
        expect(controller.lastError, isNull);
        expect(controller.status, same(statusBefore));

        now = now.add(const Duration(seconds: 3));
        expect(await controller.refresh(), isFalse);
        expect(controller.phase, ConnectionPhase.online);
        expect(controller.isReconnecting, isTrue);

        // 11 секунд с первого сбоя — это ещё «короткий провал».
        now = now.add(const Duration(seconds: 8));
        expect(await controller.refresh(), isFalse);
        expect(controller.phase, ConnectionPhase.online);
        expect(controller.isReconnecting, isTrue);

        api.offline = false;
        expect(await controller.refresh(), isTrue);
        expect(controller.phase, ConnectionPhase.online);
        expect(controller.isReconnecting, isFalse);
        expect(controller.lastError, isNull);

        // Новый сбой после восстановления снова отсчитывает grace с нуля.
        api.offline = true;
        expect(await controller.refresh(), isFalse);
        expect(controller.isReconnecting, isTrue);
        api.offline = false;
        expect(await controller.refresh(), isTrue);
        expect(controller.isReconnecting, isFalse);
      },
    );

    test('устойчивая потеря: offline только когда прошло и 2 сбоя, и grace', () async {
      var now = DateTime(2026, 12, 29, 12);
      final api = FakeMoonApi();
      final controller = await startedController(
        api: api,
        offlineGrace: const Duration(seconds: 12),
        offlineMinimumFailures: 2,
        clock: () => now,
      );
      addTearDown(controller.dispose);

      api.offline = true;
      await controller.refresh(); // сбой 1 в t=0
      expect(controller.phase, ConnectionPhase.online);
      now = now.add(const Duration(seconds: 5));
      await controller.refresh(); // сбой 2 в t=5: сбоев хватает, времени нет
      expect(controller.phase, ConnectionPhase.online);
      expect(controller.isReconnecting, isTrue);
      now = now.add(const Duration(seconds: 6));
      await controller.refresh(); // сбой 3 в t=11: времени ещё нет
      expect(controller.phase, ConnectionPhase.online);
      now = now.add(const Duration(seconds: 1));
      await controller.refresh(); // сбой 4 в t=12: пора
      expect(controller.phase, ConnectionPhase.offline);
      expect(controller.isOnline, isFalse);
      expect(controller.isReconnecting, isFalse);
      expect(controller.lastError, isNotNull);
      // Последний статус не стирается — экран показывает последнее состояние.
      expect(controller.status, isNotNull);

      // Восстановление после offline возвращает online и сбрасывает счётчики.
      api.offline = false;
      expect(await controller.refresh(), isTrue);
      expect(controller.phase, ConnectionPhase.online);
      expect(controller.isReconnecting, isFalse);
      expect(controller.lastError, isNull);
    });

    test('нужен и минимум сбоев: одного сбоя недостаточно даже после grace', () async {
      var now = DateTime(2026, 12, 29, 12);
      final api = FakeMoonApi()..offline = true;
      final controller = await startedController(
        api: api,
        offlineGrace: const Duration(seconds: 5),
        offlineMinimumFailures: 3,
        clock: () => now,
      );
      addTearDown(controller.dispose);
      expect(controller.phase, ConnectionPhase.offline);

      // Поднимаем связь, затем роняем и проверяем порог в 3 сбоя.
      api.offline = false;
      expect(await controller.refresh(), isTrue);
      expect(controller.phase, ConnectionPhase.online);
      api.offline = true;
      await controller.refresh(); // сбой 1 в t=0
      now = now.add(const Duration(seconds: 10));
      await controller.refresh(); // сбой 2: времени много, но сбоев мало
      expect(controller.phase, ConnectionPhase.online);
      await controller.refresh(); // сбой 3 → offline
      expect(controller.phase, ConnectionPhase.offline);
    });

    test('успешный updateState сбрасывает счётчики неудачных опросов', () async {
      var now = DateTime(2026, 12, 29, 12);
      final api = FakeMoonApi();
      final controller = await startedController(
        api: api,
        offlineGrace: const Duration(seconds: 12),
        offlineMinimumFailures: 2,
        clock: () => now,
      );
      addTearDown(controller.dispose);

      api.offline = true;
      await controller.refresh();
      expect(controller.isReconnecting, isTrue);

      api.offline = false;
      expect(await controller.setBrightness(72), isTrue);
      expect(controller.isReconnecting, isFalse);
      expect(controller.phase, ConnectionPhase.online);
      expect(controller.status!.brightness, 72);
      // Следующий сбой снова считается первым.
      api.offline = true;
      await controller.refresh();
      expect(controller.phase, ConnectionPhase.online);
      expect(controller.isReconnecting, isTrue);
      now = now.add(const Duration(seconds: 11));
      await controller.refresh();
      expect(controller.phase, ConnectionPhase.online);
      now = now.add(const Duration(seconds: 1));
      await controller.refresh();
      expect(controller.phase, ConnectionPhase.offline);
    });

    test('явное переподключение сбрасывает счётчики и не оставляет «Проверяем связь»', () async {
      var now = DateTime(2026, 12, 29, 12);
      final api = FakeMoonApi()..offline = true;
      final controller = await startedController(
        api: api,
        offlineGrace: const Duration(seconds: 12),
        offlineMinimumFailures: 2,
        clock: () => now,
      );
      addTearDown(controller.dispose);
      expect(controller.phase, ConnectionPhase.offline);

      api.offline = true;
      // failed manual connect к тому же адресу возвращает offline
      expect(await controller.connectToManual('192.168.1.42'), isFalse);
      expect(controller.phase, ConnectionPhase.offline);

      api.offline = false;
      expect(await controller.connectToManual('192.168.1.42'), isTrue);
      expect(controller.phase, ConnectionPhase.online);
      expect(controller.isReconnecting, isFalse);
      expect(controller.lastError, isNull);
      expect(controller.status, isNotNull);
    });
  });

  group('направление часов', () {
    test('setClockClockwise отправляет только clockClockwise и обновляет статус', () async {
      final api = FakeMoonApi(status: makeStatus(mode: 'clock'));
      final controller = await startedController(api: api);
      addTearDown(controller.dispose);
      expect(controller.status!.mode, 'clock');
      expect(controller.status!.clockClockwise, isTrue);

      expect(await controller.setClockClockwise(false), isTrue);
      final patch = api.statePatches.single;
      expect(patch.clockClockwise, isFalse);
      expect(patch.mode, isNull);
      expect(patch.palette, isNull);
      expect(patch.power, isNull);
      expect(controller.status!.clockClockwise, isFalse);
      expect(controller.status!.mode, 'clock');

      expect(await controller.setClockClockwise(true), isTrue);
      expect(api.statePatches.last.clockClockwise, isTrue);
      expect(controller.status!.clockClockwise, isTrue);
      expect(controller.actionError, isNull);
    });

    test('setMode("clock") отправляет режим часов', () async {
      final api = FakeMoonApi();
      final controller = await startedController(api: api);
      addTearDown(controller.dispose);
      expect(await controller.setMode('clock'), isTrue);
      expect(api.statePatches.single.mode, 'clock');
      expect(controller.status!.mode, 'clock');
      expect(controller.status!.clockClockwise, isTrue);
    });
  });
}
