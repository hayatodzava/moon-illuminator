import 'package:flutter_test/flutter_test.dart';
import 'package:moon_app/models.dart';

import 'support/fakes.dart';

void main() {
  test(
    'setCustomColor включает палитру custom и сохраняет точный RGB',
    () async {
      final api = FakeMoonApi(status: makeStatus(palette: 'amber'));
      final controller = await startedController(api: api);
      addTearDown(controller.dispose);
      expect(await controller.setCustomColor(0x12ABEF), isTrue);
      final patch = api.statePatches.single;
      expect(patch.palette, 'custom');
      expect(patch.color, 0x12ABEF);
      expect(controller.status!.palette, 'custom');
      expect(controller.status!.customColor, 0x12ABEF);
      expect(controller.actionError, isNull);
    },
  );

  test('некорректный цвет отклоняется без запроса', () async {
    final api = FakeMoonApi();
    final controller = await startedController(api: api);
    addTearDown(controller.dispose);
    expect(await controller.setCustomColor(-1), isFalse);
    expect(controller.actionError, contains('Цвет'));
    expect(await controller.setCustomColor(0x1000000), isFalse);
    expect(api.statePatches, isEmpty);
  });

  test(
    'setCurrentLimit меняет лимит потребления в лампе и проверяет диапазон',
    () async {
      final api = FakeMoonApi(status: makeStatus(currentLimitMa: 1800));
      final controller = await startedController(api: api);
      addTearDown(controller.dispose);
      expect(await controller.setCurrentLimit(2500), isTrue);
      expect(api.statePatches.last.currentLimitMa, 2500);
      expect(api.statePatches.last.power, isNull);
      expect(controller.status!.currentLimitMa, 2500);
      expect(await controller.setCurrentLimit(100), isTrue);
      expect(controller.status!.currentLimitMa, 100);
      expect(await controller.setCurrentLimit(5000), isTrue);
      expect(controller.status!.currentLimitMa, 5000);
      final calls = api.statePatches.length;
      expect(await controller.setCurrentLimit(99), isFalse);
      expect(controller.actionError, contains('100 до 5000'));
      expect(await controller.setCurrentLimit(5001), isFalse);
      expect(api.statePatches, hasLength(calls));
    },
  );

  test('при нескольких найденных лампах выбирает пользователь, а не первая попавшаяся', () async {
    final api = FakeMoonApi(status: makeStatus(version: '0.3.0'));
    final store = FakeDeviceStore();
    final discovery = FakeDiscoveryService(
      devices: const [
        DiscoveredDevice(
          ip: '192.168.0.115',
          port: 80,
          hostname: 'moonlamp',
          version: '0.3.0',
        ),
        DiscoveredDevice(
          ip: '192.168.0.116',
          port: 80,
          hostname: 'moonlamp',
          version: '0.3.0',
        ),
      ],
    );
    final controller = await startedController(
      api: api,
      store: store,
      discovery: discovery,
    );
    addTearDown(controller.dispose);
    expect(controller.isOnline, isFalse);
    expect(controller.discovered, hasLength(2));
    expect(api.getStatusCalls, 0);
    expect(store.saved, isEmpty);
    expect(controller.lastError, contains('несколько'));
    expect(
      await controller.connectToDiscovered(controller.discovered[1]),
      isTrue,
    );
    expect(controller.isOnline, isTrue);
    expect(controller.endpoint, const DeviceEndpoint('192.168.0.116'));
    expect(store.endpoint, const DeviceEndpoint('192.168.0.116'));
  });

  test('discover(autoConnect:true) подключается к единственной лампе через любой источник', () async {
    final api = FakeMoonApi(status: makeStatus(version: '0.3.0'));
    final store = FakeDeviceStore();
    final discovery = FakeDiscoveryService(
      devices: const [
        DiscoveredDevice(
          ip: '192.168.0.116',
          port: 80,
          hostname: 'moonlamp',
          version: '0.3.0',
        ),
      ],
    );
    final controller = await startedController(
      api: api,
      store: store,
      discovery: discovery,
    );
    addTearDown(controller.dispose);
    expect(controller.isOnline, isTrue);
    expect(controller.endpoint, const DeviceEndpoint('192.168.0.116'));
    expect(store.endpoint, const DeviceEndpoint('192.168.0.116'));
  });
}
