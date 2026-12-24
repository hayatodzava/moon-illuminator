import 'package:flutter_test/flutter_test.dart';
import 'package:moon_app/controller.dart';
import 'package:moon_app/models.dart';
import 'package:moon_app/moon_api.dart';

import 'support/fakes.dart';

ScheduleCommand _cmd(
  int id,
  int minute, {
  int? brightness,
  String? mode,
  String? palette,
  int? speed,
  bool? power,
  bool enabled = true,
  int daysMask = kAllDaysMask,
}) {
  return ScheduleCommand(
    id: id,
    minuteOfDay: minute,
    daysMask: daysMask,
    enabled: enabled,
    power: power,
    brightness: brightness,
    mode: mode,
    palette: palette,
    speed: speed,
  );
}

void main() {
  test(
    'start подключается к сохранённому адресу и не запускает поиск',
    () async {
      final api = FakeMoonApi(
        commands: [_cmd(2, 720), _cmd(1, 540, brightness: 30)],
      );
      final store = FakeDeviceStore(kTestEndpoint);
      final discovery = FakeDiscoveryService();
      final controller = await startedController(
        api: api,
        store: store,
        discovery: discovery,
      );
      addTearDown(controller.dispose);
      expect(controller.phase, ConnectionPhase.online);
      expect(controller.isOnline, isTrue);
      expect(controller.status!.commandsCount, 2);
      expect(controller.commands.map((c) => c.id), [1, 2]);
      expect(api.getStatusCalls, 1);
      expect(api.getScheduleCalls, 1);
      expect(discovery.calls, 0);
      expect(store.saved, isEmpty);
      expect(controller.stateBusy, isFalse);
      expect(controller.endpoint, kTestEndpoint);
    },
  );

  test(
    'start без сохранённого адреса находит единственную лампу и запоминает её',
    () async {
      final api = FakeMoonApi(commands: [_cmd(1, 540, brightness: 20)]);
      final store = FakeDeviceStore();
      final discovery = FakeDiscoveryService(
        devices: const [
          DiscoveredDevice(
            ip: '192.168.1.50',
            port: 80,
            hostname: 'moonlamp',
            version: '0.2.0',
          ),
        ],
      );
      final controller = await startedController(
        api: api,
        store: store,
        discovery: discovery,
      );
      addTearDown(controller.dispose);
      expect(discovery.calls, 1);
      expect(discovery.timeout, const Duration(milliseconds: 2600));
      expect(controller.phase, ConnectionPhase.online);
      expect(controller.endpoint, const DeviceEndpoint('192.168.1.50'));
      expect(store.endpoint, const DeviceEndpoint('192.168.1.50'));
      expect(store.saved, [const DeviceEndpoint('192.168.1.50')]);
    },
  );

  test(
    'без сети и без найденных устройств переходит в offline с понятной ошибкой',
    () async {
      final api = FakeMoonApi()..offline = true;
      final controller = await startedController(
        api: api,
        store: FakeDeviceStore(kTestEndpoint),
        discovery: FakeDiscoveryService(),
      );
      addTearDown(controller.dispose);
      expect(controller.phase, ConnectionPhase.offline);
      expect(controller.isOnline, isFalse);
      expect(controller.status, isNull);
      expect(controller.lastError, contains('Луна не найдена'));
      expect(controller.commands, isEmpty);
    },
  );

  test(
    'ручное подключение проверяет адрес, подключается и сохраняет endpoint',
    () async {
      final api = FakeMoonApi();
      final store = FakeDeviceStore();
      final controller = MoonController(
        api: api,
        store: store,
        discovery: FakeDiscoveryService(),
        pollInterval: const Duration(hours: 1),
      );
      addTearDown(controller.dispose);
      expect(await controller.connectToManual('плохой адрес'), isFalse);
      expect(controller.lastError, contains('Введите адрес'));
      expect(api.getStatusCalls, 0);
      expect(await controller.connectToManual(' 192.168.4.1 '), isTrue);
      expect(controller.phase, ConnectionPhase.online);
      expect(controller.endpoint, const DeviceEndpoint('192.168.4.1'));
      expect(store.endpoint, const DeviceEndpoint('192.168.4.1'));
      expect(controller.lastError, isNull);
    },
  );

  test(
    'неудачное подключение к другому адресу не рвёт текущую связь',
    () async {
      // Fake API не различает адрес, поэтому используем API, который падает
      // после первого успешного подключения.
      final failingApi = _FailSecondApi();
      final other = MoonController(
        api: failingApi,
        store: FakeDeviceStore(kTestEndpoint),
        discovery: FakeDiscoveryService(),
        pollInterval: const Duration(hours: 1),
      );
      addTearDown(other.dispose);
      await other.start();
      expect(other.isOnline, isTrue);
      final savedStatus = other.status;
      final savedCommands = other.commands;
      expect(await other.connectToManual('192.168.1.99'), isFalse);
      expect(other.endpoint, kTestEndpoint);
      expect(other.status, same(savedStatus));
      expect(other.commands, same(savedCommands));
      expect(other.isOnline, isTrue);
    },
  );

  test(
    'изменения состояния выполняются по очереди и не теряют быстрые нажатия',
    () async {
      final api = FakeMoonApi(
        status: makeStatus(
          power: false,
          brightness: 40,
          mode: 'breathe',
          palette: 'amber',
          speed: 50,
        ),
        delay: const Duration(milliseconds: 15),
      );
      final controller = await startedController(api: api);
      addTearDown(controller.dispose);

      final first = controller.setBrightness(80);
      final second = controller.setPower(true);
      final third = controller.setMode('stars');
      final fourth = controller.setPalette('ocean');
      final fifth = controller.setSpeed(70);
      expect(controller.stateBusy, isTrue);
      final results = await Future.wait([first, second, third, fourth, fifth]);
      expect(results, everyElement(isTrue));
      expect(controller.stateBusy, isFalse);
      expect(api.statePatches, hasLength(5));
      expect(api.statePatches[0].brightness, 80);
      expect(api.statePatches[1].power, isTrue);
      expect(api.statePatches[2].mode, 'stars');
      expect(api.statePatches[3].palette, 'ocean');
      expect(api.statePatches[4].speed, 70);
      final status = controller.status!;
      expect(status.power, isTrue);
      expect(status.brightness, 80);
      expect(status.outputOn, isTrue);
      expect(status.effectiveBrightness, 80);
      expect(status.mode, 'stars');
      expect(status.palette, 'ocean');
      expect(status.speed, 70);
      expect(controller.actionError, isNull);
    },
  );

  test('togglePower инвертирует текущее состояние', () async {
    final api = FakeMoonApi(status: makeStatus(power: true));
    final controller = await startedController(api: api);
    addTearDown(controller.dispose);
    expect(await controller.togglePower(), isTrue);
    expect(controller.status!.power, isFalse);
    expect(controller.status!.outputOn, isFalse);
    expect(await controller.togglePower(), isTrue);
    expect(controller.status!.power, isTrue);
    expect(controller.status!.outputOn, isTrue);
  });

  test(
    'неверные параметры и отсутствие связи отклоняются без запросов',
    () async {
      final api = FakeMoonApi();
      final controller = await startedController(api: api);
      addTearDown(controller.dispose);
      expect(await controller.setBrightness(0), isFalse);
      expect(controller.actionError, contains('Яркость'));
      expect(await controller.setSpeed(101), isFalse);
      expect(controller.actionError, contains('Скорость'));
      expect(await controller.setMode('nope'), isFalse);
      expect(controller.actionError, contains('режим'));
      expect(await controller.setPalette('nope'), isFalse);
      expect(controller.actionError, contains('палитра'));
      expect(await controller.updateState(const LightPatch()), isFalse);
      expect(api.statePatches, isEmpty);
      controller.clearActionError();
      expect(controller.actionError, isNull);

      api.offline = true;
      await controller.refresh();
      expect(controller.phase, ConnectionPhase.offline);
      expect(await controller.setPower(true), isFalse);
      expect(controller.actionError, contains('Нет связи'));
      expect(api.statePatches, isEmpty);
    },
  );

  test('ошибка API при изменении состояния сохраняет статус и показывает actionError', () async {
    final api = FakeMoonApi();
    final controller = await startedController(api: api);
    addTearDown(controller.dispose);
    final oldStatus = controller.status;
    api.offline = true;
    final ok = await controller.setPower(false);
    expect(ok, isFalse);
    expect(controller.status, same(oldStatus));
    expect(controller.actionError, contains('Тестовая ошибка сети'));
    expect(controller.isOnline, isTrue);
  });

  test(
    'refresh теряет связь и восстанавливает её вместе со свежим расписанием',
    () async {
      final api = FakeMoonApi(commands: [_cmd(1, 540, brightness: 20)]);
      final controller = await startedController(api: api);
      addTearDown(controller.dispose);
      expect(await controller.refresh(), isTrue);
      expect(controller.isOnline, isTrue);
      final scheduleCalls = api.getScheduleCalls;

      api.offline = true;
      expect(await controller.refresh(), isFalse);
      expect(controller.phase, ConnectionPhase.offline);
      expect(controller.isOnline, isFalse);
      expect(controller.lastError, contains('Тестовая ошибка сети'));
      expect(controller.status, isNotNull);

      api.offline = false;
      api.commands = [
        _cmd(5, 480, mode: 'candle'),
        _cmd(4, 1380, power: false),
      ];
      final ok = await controller.refresh();
      expect(ok, isTrue);
      expect(controller.phase, ConnectionPhase.online);
      expect(controller.lastError, isNull);
      expect(controller.commands.map((c) => c.id), [5, 4]);
      expect(controller.status!.commandsCount, 2);
      expect(api.getScheduleCalls, scheduleCalls + 1);
    },
  );

  test('повторный start безопасен, dispose закрывает API', () async {
    final api = FakeMoonApi();
    final controller = await startedController(api: api);
    final calls = api.getStatusCalls;
    await controller.start();
    expect(api.getStatusCalls, calls);
    controller.dispose();
    expect(api.closed, isTrue);
  });

  test(
    'upsertCommand добавляет команду, сортирует по времени и обновляет статус',
    () async {
      final api = FakeMoonApi(
        commands: [_cmd(1, 540, brightness: 30), _cmd(2, 720, power: true)],
      );
      final controller = await startedController(api: api);
      addTearDown(controller.dispose);
      expect(controller.nextCommandId(), 3);
      final newCommand = _cmd(3, 600, palette: 'ocean', mode: 'wave');
      expect(await controller.upsertCommand(newCommand), isTrue);
      expect(api.savedSchedules, hasLength(1));
      expect(api.savedSchedules.single.map((c) => c.minuteOfDay), [
        540,
        600,
        720,
      ]);
      expect(api.savedSchedules.single[1], newCommand);
      expect(controller.commands.map((c) => c.id), [1, 3, 2]);
      expect(controller.status!.commandsCount, 3);
      expect(controller.actionError, isNull);
      expect(controller.scheduleBusy, isFalse);
      expect(controller.nextCommandId(), 4);
    },
  );

  test('upsertCommand редактирует существующую команду, включая время и отключение', () async {
    final api = FakeMoonApi(
      commands: [_cmd(1, 540, brightness: 30), _cmd(2, 720, power: true)],
    );
    final controller = await startedController(api: api);
    addTearDown(controller.dispose);
    final edited = _cmd(2, 480, power: false, enabled: false);
    expect(await controller.upsertCommand(edited), isTrue);
    expect(controller.commands.map((c) => c.id), [2, 1]);
    expect(controller.commands.first.enabled, isFalse);
    expect(controller.commands.first.power, isFalse);
    expect(api.savedSchedules.single, hasLength(2));
    expect(api.savedSchedules.single[0], edited);
  });

  test('deleteCommand удаляет команду и отправляет новый список', () async {
    final api = FakeMoonApi(
      commands: [_cmd(1, 540, brightness: 30), _cmd(2, 720, power: true)],
    );
    final controller = await startedController(api: api);
    addTearDown(controller.dispose);
    expect(await controller.deleteCommand(1), isTrue);
    expect(controller.commands.map((c) => c.id), [2]);
    expect(api.savedSchedules.single.map((c) => c.id), [2]);
    expect(controller.status!.commandsCount, 1);
    expect(await controller.deleteCommand(999), isFalse);
    expect(controller.actionError, contains('уже удалена'));
    expect(api.savedSchedules, hasLength(1));
  });

  test('невалидная команда, лимит 24 и ошибка сохранения не меняют локальное расписание', () async {
    final api = FakeMoonApi();
    final controller = await startedController(api: api);
    addTearDown(controller.dispose);
    final empty = _cmd(1, 540);
    expect(await controller.upsertCommand(empty), isFalse);
    expect(controller.actionError, contains('хотя бы один параметр'));
    expect(api.savedSchedules, isEmpty);

    api.commands = [
      for (var i = 1; i <= kMaxCommands; i++) _cmd(i, i * 10, brightness: 50),
    ];
    await controller.refresh();
    expect(controller.commands, hasLength(kMaxCommands));
    expect(controller.nextCommandId(), kMaxCommands + 1);
    expect(
      await controller.upsertCommand(_cmd(99, 600, brightness: 10)),
      isFalse,
    );
    expect(controller.actionError, contains('$kMaxCommands'));
    expect(api.savedSchedules, isEmpty);
    // Редактировать существующую команду при заполненном лимите можно.
    expect(
      await controller.upsertCommand(_cmd(1, 600, brightness: 10)),
      isTrue,
    );
    final before = controller.commands;
    api.offline = true;
    expect(
      await controller.upsertCommand(_cmd(2, 600, brightness: 11)),
      isFalse,
    );
    expect(controller.actionError, contains('Тестовая ошибка сети'));
    expect(controller.commands, same(before));
  });

  test('пустой список команд сохраняется (полная замена)', () async {
    final api = FakeMoonApi(commands: [_cmd(1, 540, brightness: 30)]);
    final controller = await startedController(api: api);
    addTearDown(controller.dispose);
    expect(await controller.deleteCommand(1), isTrue);
    expect(controller.commands, isEmpty);
    expect(api.savedSchedules.single, isEmpty);
    expect(controller.status!.commandsCount, 0);
  });

  test('nextCommandId переиспользует свободный id после 65535', () async {
    final api = FakeMoonApi(commands: [_cmd(65535, 540, power: true)]);
    final controller = await startedController(api: api);
    addTearDown(controller.dispose);
    expect(controller.nextCommandId(), 1);
  });

  test('forgetWifi стирает локальную связь, но оставляет адрес для повторного поиска', () async {
    final api = FakeMoonApi(
      status: makeStatus(wifiProvisioned: true),
      commands: [_cmd(1, 540, brightness: 30)],
    );
    final store = FakeDeviceStore(kTestEndpoint);
    final controller = await startedController(api: api, store: store);
    addTearDown(controller.dispose);
    expect(await controller.forgetWifi(), isTrue);
    expect(api.forgetWifiCalls, 1);
    expect(controller.phase, ConnectionPhase.offline);
    expect(controller.isOnline, isFalse);
    expect(controller.status, isNull);
    expect(controller.commands, isEmpty);
    expect(controller.actionError, isNull);
    expect(controller.wifiSetupRequired, isTrue);
    expect(
      controller.wifiForgottenMessage,
      contains('Лампа создала точку MoonLamp-Setup'),
    );
    expect(controller.lastError, contains('MoonLamp-Setup'));
    expect(controller.lastError, contains('по умолчанию moonlamp'));
    expect(store.endpoint, kTestEndpoint);

    // Пока лампа перезагружается в режим точки доступа, фоновый опрос не
    // должен «оживлять» старую домашнюю связь.
    final statusCalls = api.getStatusCalls;
    expect(await controller.refresh(), isFalse);
    expect(api.getStatusCalls, statusCalls);
    expect(controller.isOnline, isFalse);

    // После повторной настройки Wi-Fi пользователь вручную подключается снова.
    expect(await controller.connectToManual('192.168.1.42'), isTrue);
    expect(controller.isOnline, isTrue);
    expect(controller.wifiSetupRequired, isFalse);
    expect(controller.wifiForgottenMessage, isNull);
    expect(await controller.refresh(), isTrue);
  });

  test(
    'ошибка forgetWifi оставляет лампу онлайн и показывает сообщение',
    () async {
      final api = FakeMoonApi();
      api.forgetFailure = const MoonApiException(
        'Лампа отказалась забыть сеть',
        statusCode: 500,
      );
      final controller = await startedController(api: api);
      addTearDown(controller.dispose);
      expect(await controller.forgetWifi(), isFalse);
      expect(controller.isOnline, isTrue);
      expect(controller.status, isNotNull);
      expect(controller.actionError, contains('отказалась забыть'));
    },
  );

  test('forgetWifi недоступен без связи', () async {
    final api = FakeMoonApi();
    final controller = await startedController(api: api);
    addTearDown(controller.dispose);
    api.offline = true;
    await controller.refresh();
    expect(controller.isOnline, isFalse);
    expect(await controller.forgetWifi(), isFalse);
    expect(controller.actionError, contains('Нет связи'));
    expect(api.forgetWifiCalls, 0);
  });

  List<int> firmwareBytes({int size = 70 * 1024, int magic = 0xE9}) => [
    magic,
    ...List<int>.filled(size - 1, 0x5A),
  ];

  test('installFirmware отправляет файл, ждёт перезагрузку и подтверждает новую версию', () async {
    final api = FakeMoonApi(
      status: makeStatus(version: '0.1.0'),
      commands: [_cmd(1, 540, brightness: 30)],
    )..rebootVersionAfterUpload = '0.2.0';
    final controller = await startedController(
      api: api,
      firmwareRestartTimeout: const Duration(milliseconds: 500),
      firmwareRestartPoll: const Duration(milliseconds: 5),
    );
    addTearDown(controller.dispose);
    final bytes = firmwareBytes();
    final ok = await controller.installFirmware(
      bytes,
      targetVersion: '0.2.0',
      filename: 'moon-controller-0.2.0.bin',
    );
    expect(ok, isTrue);
    expect(api.uploadFirmwareCalls, 1);
    expect(api.uploadedFirmwareBytes, bytes);
    expect(api.uploadedFirmwareName, 'moon-controller-0.2.0.bin');
    expect(controller.status!.version, '0.2.0');
    expect(controller.isOnline, isTrue);
    expect(controller.firmwareBusy, isFalse);
    expect(controller.actionError, isNull);
    expect(controller.commands, hasLength(1));
    expect(controller.status!.commandsCount, 1);
  });

  test(
    'обрыв связи после отправки, но успешная перезагрузка считаются успехом',
    () async {
      final api = FakeMoonApi(status: makeStatus(version: '0.1.0'))
        ..uploadFailure = const MoonApiException('Соединение закрылось')
        ..rebootVersionAfterUpload = '0.2.0';
      final controller = await startedController(
        api: api,
        firmwareRestartTimeout: const Duration(milliseconds: 500),
        firmwareRestartPoll: const Duration(milliseconds: 5),
      );
      addTearDown(controller.dispose);
      expect(
        await controller.installFirmware(
          firmwareBytes(),
          targetVersion: '0.2.0',
        ),
        isTrue,
      );
      expect(controller.status!.version, '0.2.0');
      expect(controller.isOnline, isTrue);
      expect(controller.actionError, isNull);
    },
  );

  test(
    'installFirmware отклоняет маленький файл и неверный заголовок ESP8266',
    () async {
      final api = FakeMoonApi(status: makeStatus(version: '0.1.0'));
      final controller = await startedController(api: api);
      addTearDown(controller.dispose);
      expect(
        await controller.installFirmware(
          List<int>.filled(128, 0xE9),
          targetVersion: '0.2.0',
        ),
        isFalse,
      );
      expect(controller.actionError, contains('Размер'));
      expect(
        await controller.installFirmware(
          firmwareBytes(magic: 0x00),
          targetVersion: '0.2.0',
        ),
        isFalse,
      );
      expect(controller.actionError, contains('заголовок'));
      expect(api.uploadFirmwareCalls, 0);
      expect(controller.status!.version, '0.1.0');
      expect(controller.firmwareBusy, isFalse);
    },
  );

  test('HTTP-ошибка загрузки прошивки сразу возвращает ошибку без ожидания перезагрузки', () async {
    final api = FakeMoonApi(status: makeStatus(version: '0.1.0'))
      ..uploadFailure = const MoonApiException(
        'Луна не смогла принять прошивку.',
        statusCode: 500,
      );
    final controller = await startedController(
      api: api,
      firmwareRestartTimeout: const Duration(milliseconds: 500),
      firmwareRestartPoll: const Duration(milliseconds: 5),
    );
    addTearDown(controller.dispose);
    expect(
      await controller.installFirmware(firmwareBytes(), targetVersion: '0.2.0'),
      isFalse,
    );
    expect(controller.actionError, contains('не смогла принять'));
    expect(controller.status!.version, '0.1.0');
    expect(controller.isOnline, isTrue);
    expect(controller.firmwareBusy, isFalse);
  });

  test('installFirmware сообщает, если новая версия не подтвердилась за отведённое время', () async {
    final api = FakeMoonApi(status: makeStatus(version: '0.1.0'));
    final controller = await startedController(
      api: api,
      firmwareRestartTimeout: const Duration(milliseconds: 40),
      firmwareRestartPoll: const Duration(milliseconds: 5),
    );
    addTearDown(controller.dispose);
    final ok = await controller.installFirmware(
      firmwareBytes(),
      targetVersion: '0.2.0',
    );
    expect(ok, isFalse);
    expect(controller.status!.version, '0.1.0');
    expect(controller.isOnline, isFalse);
    expect(controller.firmwareBusy, isFalse);
    expect(controller.actionError, contains('не подтвердила версию 0.2.0'));
  });

  test('installFirmware и forgetWifi недоступны без связи; изменения света блокируются на время OTA', () async {
    final api = FakeMoonApi(
      status: makeStatus(version: '0.1.0'),
      commands: [_cmd(1, 540, power: true)],
    );
    final controller = await startedController(
      api: api,
      firmwareRestartPoll: const Duration(milliseconds: 5),
    );
    addTearDown(controller.dispose);
    api.offline = true;
    await controller.refresh();
    expect(
      await controller.installFirmware(firmwareBytes(), targetVersion: '0.2.0'),
      isFalse,
    );
    expect(controller.actionError, contains('не в сети'));
    api.offline = false;
    await controller.refresh();
    api.delay = const Duration(milliseconds: 30);
    api.rebootVersionAfterUpload = '0.2.0';
    final upload = controller.installFirmware(
      firmwareBytes(),
      targetVersion: '0.2.0',
    );
    expect(controller.firmwareBusy, isTrue);
    expect(await controller.setPower(false), isFalse);
    expect(controller.actionError, contains('Идёт обновление прошивки'));
    expect(await controller.deleteCommand(1), isFalse);
    expect(await upload, isTrue);
    expect(controller.firmwareBusy, isFalse);
  });
}

/// Первые status/schedule отвечают, а последующие getStatus для нового адреса — нет.
class _FailSecondApi extends FakeMoonApi {
  int _statusCalls = 0;

  @override
  Future<DeviceStatus> getStatus(DeviceEndpoint endpoint) async {
    _statusCalls++;
    if (_statusCalls > 1) throw Exception('offline');
    return super.getStatus(endpoint);
  }
}
