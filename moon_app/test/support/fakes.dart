import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:moon_app/controller.dart';
import 'package:moon_app/device_store.dart';
import 'package:moon_app/discovery.dart';
import 'package:moon_app/models.dart';
import 'package:moon_app/moon_api.dart';
import 'package:moon_app/moon_catalog.dart';
import 'package:moon_app/updater.dart';

const DeviceEndpoint kTestEndpoint = DeviceEndpoint('192.168.1.42');

DeviceStatus makeStatus({
  String version = '0.4.0',
  bool power = true,
  int brightness = 60,
  String mode = 'breathe',
  String palette = 'amber',
  int customColor = 0xFFB86B,
  int gradientColor2 = 0x4D8DFF,
  int gradientColor3 = 0xFF4D8A,
  List<int> gradientPositions = const [0, 128, 192],
  bool clockClockwise = true,
  int currentLimitMa = 1800,
  bool powerLimited = false,
  int speed = 50,
  bool? outputOn,
  int? effectiveBrightness,
  int ledCount = 82,
  double? temperature = 22.6,
  bool temperatureValid = true,
  String thermal = 'normal',
  bool? thermalLimited,
  int? thermalLimitPercent,
  bool connected = true,
  bool portalActive = false,
  bool wifiProvisioned = true,
  String wifiMode = 'home',
  String ip = '192.168.1.42',
  int rssi = -55,
  String apSsid = '',
  bool timeSynced = true,
  int epoch = 1797919200,
  String localTime = '2026-12-22 09:00:00',
  int commandsCount = 0,
}) {
  final limit = thermalLimitPercent ?? (thermal == 'limited' ? 40 : 100);
  final effective = effectiveBrightness ?? ((brightness * limit + 50) ~/ 100);
  return DeviceStatus(
    device: 'moonlamp',
    version: version,
    power: power,
    brightness: brightness,
    mode: mode,
    palette: palette,
    customColor: customColor,
    gradientColor2: gradientColor2,
    gradientColor3: gradientColor3,
    gradientPositions: gradientPositions,
    clockClockwise: clockClockwise,
    currentLimitMa: currentLimitMa,
    powerLimited: powerLimited,
    speed: speed,
    outputOn: outputOn ?? (power && thermal != 'cutoff' && effective > 0),
    effectiveBrightness: effective,
    ledCount: ledCount,
    temperature: temperature,
    temperatureValid: temperatureValid,
    thermal: thermal,
    thermalLimited: thermalLimited ?? thermal != 'normal',
    thermalLimitPercent: limit,
    connected: connected,
    portalActive: portalActive,
    wifiProvisioned: wifiProvisioned,
    wifiMode: wifiMode,
    ip: ip,
    rssi: rssi,
    apSsid: apSsid,
    timeSynced: timeSynced,
    epoch: epoch,
    localTime: localTime,
    timezone: 'Europe/Moscow (UTC+3)',
    commandsCount: commandsCount,
  );
}

Map<String, dynamic> statusJson() {
  return {
    'device': 'moonlamp',
    'version': '0.4.0',
    'power': true,
    'brightness': 60,
    'mode': 'breathe',
    'palette': 'amber',
    'color': 16758891,
    'color2': 0x4D8DFF,
    'color3': 0xFF4D8A,
    'positions': [0, 128, 192],
    'clockClockwise': true,
    'currentLimitMa': 1800,
    'powerLimited': false,
    'speed': 50,
    'outputOn': true,
    'effectiveBrightness': 60,
    'ledCount': 82,
    'temperature': 22.6,
    'temperatureValid': true,
    'temperatureSource': 'room',
    'thermal': 'normal',
    'thermalLimited': false,
    'thermalLimitPercent': 100,
    'connected': true,
    'portalActive': false,
    'wifiProvisioned': true,
    'wifiMode': 'home',
    'ip': '192.168.1.42',
    'rssi': -55,
    'apSsid': '',
    'timeSynced': true,
    'epoch': 1797919200,
    'localTime': '2026-12-22 09:00:00',
    'timezone': 'Europe/Moscow (UTC+3)',
    'commandsCount': 1,
  };
}

DeviceStatus cloneStatus(
  DeviceStatus s, {
  String? version,
  bool? power,
  int? brightness,
  String? mode,
  String? palette,
  int? customColor,
  int? gradientColor2,
  int? gradientColor3,
  List<int>? gradientPositions,
  bool? clockClockwise,
  int? currentLimitMa,
  bool? powerLimited,
  int? speed,
  bool? outputOn,
  int? effectiveBrightness,
  double? temperature = 22.6,
  bool? temperatureValid,
  String? thermal,
  bool? thermalLimited,
  int? thermalLimitPercent,
  int? commandsCount,
}) {
  return DeviceStatus(
    device: s.device,
    version: version ?? s.version,
    power: power ?? s.power,
    brightness: brightness ?? s.brightness,
    mode: mode ?? s.mode,
    palette: palette ?? s.palette,
    customColor: customColor ?? s.customColor,
    gradientColor2: gradientColor2 ?? s.gradientColor2,
    gradientColor3: gradientColor3 ?? s.gradientColor3,
    gradientPositions: gradientPositions ?? s.gradientPositions,
    clockClockwise: clockClockwise ?? s.clockClockwise,
    currentLimitMa: currentLimitMa ?? s.currentLimitMa,
    powerLimited: powerLimited ?? s.powerLimited,
    speed: speed ?? s.speed,
    outputOn: outputOn ?? s.outputOn,
    effectiveBrightness: effectiveBrightness ?? s.effectiveBrightness,
    ledCount: s.ledCount,
    temperature: temperature ?? s.temperature,
    temperatureValid: temperatureValid ?? s.temperatureValid,
    thermal: thermal ?? s.thermal,
    thermalLimited: thermalLimited ?? s.thermalLimited,
    thermalLimitPercent: thermalLimitPercent ?? s.thermalLimitPercent,
    connected: s.connected,
    portalActive: s.portalActive,
    wifiProvisioned: s.wifiProvisioned,
    wifiMode: s.wifiMode,
    ip: s.ip,
    rssi: s.rssi,
    apSsid: s.apSsid,
    timeSynced: s.timeSynced,
    epoch: s.epoch,
    localTime: s.localTime,
    timezone: s.timezone,
    commandsCount: commandsCount ?? s.commandsCount,
  );
}

class FakeMoonApi implements MoonApiClient {
  FakeMoonApi({
    DeviceStatus? status,
    List<ScheduleCommand>? commands,
    this.delay = Duration.zero,
  }) : status = status ?? makeStatus(),
       commands = List<ScheduleCommand>.of(commands ?? const []) {
    this.status = this.status.withCommandsCount(this.commands.length);
  }

  DeviceStatus status;
  List<ScheduleCommand> commands;
  Duration delay;
  bool offline = false;
  bool closed = false;
  final List<LightPatch> statePatches = [];
  final List<List<ScheduleCommand>> savedSchedules = [];
  int getStatusCalls = 0;
  int getScheduleCalls = 0;
  int forgetWifiCalls = 0;
  int uploadFirmwareCalls = 0;
  List<int>? uploadedFirmwareBytes;
  String? uploadedFirmwareName;
  String? rebootVersionAfterUpload;
  MoonApiException? uploadFailure;
  MoonApiException? forgetFailure;

  Never _fail() => throw const MoonApiException('Тестовая ошибка сети');

  Future<void> _wait() async {
    if (delay > Duration.zero) await Future<void>.delayed(delay);
  }

  @override
  Future<DeviceStatus> getStatus(DeviceEndpoint endpoint) async {
    getStatusCalls++;
    await _wait();
    if (offline || closed) _fail();
    return status;
  }

  @override
  Future<DeviceStatus> updateState(
    DeviceEndpoint endpoint,
    LightPatch patch,
  ) async {
    statePatches.add(patch);
    if (delay > Duration.zero) {
      // Первый запрос в очереди можно искусственно задержать, чтобы проверить
      // последовательную отправку нескольких изменений.
      await Future<void>.delayed(delay * statePatches.length);
    }
    if (offline || closed) _fail();
    final newPower = patch.power ?? status.power;
    final newBrightness = patch.brightness ?? status.brightness;
    final newMode = patch.mode ?? status.mode;
    final newPalette = patch.palette ?? status.palette;
    final newCustomColor = patch.color ?? status.customColor;
    final newGradientColor2 = patch.color2 ?? status.gradientColor2;
    final newGradientColor3 = patch.color3 ?? status.gradientColor3;
    final newGradientPositions = patch.positions ?? status.gradientPositions;
    final newClockClockwise = patch.clockClockwise ?? status.clockClockwise;
    final newCurrentLimit = patch.currentLimitMa ?? status.currentLimitMa;
    final effectivePalette = patch.palette != null
        ? patch.palette!
        : patch.color3 != null
        ? kCustom3PaletteId
        : patch.color2 != null
        ? kCustom2PaletteId
        : patch.color != null
        ? kCustomPaletteId
        : newPalette;
    final newSpeed = patch.speed ?? status.speed;
    final effective = (newBrightness * status.thermalLimitPercent + 50) ~/ 100;
    status = cloneStatus(
      status,
      power: newPower,
      brightness: newBrightness,
      mode: newMode,
      palette: effectivePalette,
      customColor: newCustomColor,
      gradientColor2: newGradientColor2,
      gradientColor3: newGradientColor3,
      gradientPositions: newGradientPositions,
      clockClockwise: newClockClockwise,
      currentLimitMa: newCurrentLimit,
      speed: newSpeed,
      effectiveBrightness: effective,
      outputOn: newPower && status.thermal != 'cutoff' && effective > 0,
    );
    return status;
  }

  @override
  Future<List<ScheduleCommand>> getSchedule(DeviceEndpoint endpoint) async {
    getScheduleCalls++;
    await _wait();
    if (offline || closed) _fail();
    return List<ScheduleCommand>.of(commands);
  }

  @override
  Future<List<ScheduleCommand>> putSchedule(
    DeviceEndpoint endpoint,
    List<ScheduleCommand> incoming,
  ) async {
    savedSchedules.add(List<ScheduleCommand>.of(incoming));
    await _wait();
    if (offline || closed) _fail();
    commands = List<ScheduleCommand>.of(incoming);
    status = status.withCommandsCount(commands.length);
    return List<ScheduleCommand>.of(commands);
  }

  @override
  Future<void> forgetWifi(DeviceEndpoint endpoint) async {
    forgetWifiCalls++;
    await _wait();
    if (offline || closed) _fail();
    if (forgetFailure != null) throw forgetFailure!;
  }

  @override
  Future<void> uploadFirmware(
    DeviceEndpoint endpoint,
    List<int> bytes, {
    String filename = 'moon-controller.bin',
  }) async {
    uploadFirmwareCalls++;
    uploadedFirmwareBytes = List<int>.of(bytes);
    uploadedFirmwareName = filename;
    if (delay > Duration.zero) await _wait();
    if (uploadFailure != null) {
      if (uploadFailure!.statusCode == null &&
          rebootVersionAfterUpload != null) {
        status = cloneStatus(status, version: rebootVersionAfterUpload);
      }
      throw uploadFailure!;
    }
    if (offline || closed) _fail();
    final nextVersion = rebootVersionAfterUpload;
    if (nextVersion != null) {
      status = cloneStatus(status, version: nextVersion);
    }
  }

  @override
  void close() {
    closed = true;
  }
}

class FakeDeviceStore implements DeviceStore {
  FakeDeviceStore([this.endpoint]);

  DeviceEndpoint? endpoint;
  final List<DeviceEndpoint> saved = [];

  @override
  Future<DeviceEndpoint?> load() async => endpoint;

  @override
  Future<void> save(DeviceEndpoint endpoint) async {
    this.endpoint = endpoint;
    saved.add(endpoint);
  }
}

class FakeDiscoveryService implements DiscoveryService {
  FakeDiscoveryService({List<DiscoveredDevice>? devices})
    : devices = devices ?? const [];

  List<DiscoveredDevice> devices;
  int calls = 0;
  Duration timeout = Duration.zero;

  @override
  Future<List<DiscoveredDevice>> discover({
    Duration timeout = const Duration(milliseconds: 2600),
  }) async {
    calls++;
    this.timeout = timeout;
    return List<DiscoveredDevice>.of(devices);
  }

  @override
  void close() {}
}

Future<MoonController> startedController({
  FakeMoonApi? api,
  FakeDeviceStore? store,
  FakeDiscoveryService? discovery,
  Duration firmwareRestartTimeout = const Duration(seconds: 45),
  Duration firmwareRestartPoll = const Duration(seconds: 1),
  Duration offlineGrace = Duration.zero,
  int offlineMinimumFailures = 1,
  DateTime Function()? clock,
}) async {
  final controller = MoonController(
    api: api ?? FakeMoonApi(),
    store: store ?? FakeDeviceStore(kTestEndpoint),
    discovery: discovery ?? FakeDiscoveryService(),
    pollInterval: Duration.zero,
    firmwareRestartTimeout: firmwareRestartTimeout,
    firmwareRestartPoll: firmwareRestartPoll,
    offlineGrace: offlineGrace,
    offlineMinimumFailures: offlineMinimumFailures,
    clock: clock,
  );
  await controller.start();
  return controller;
}

class FakeUpdateFeed implements UpdateFeed {
  FakeUpdateFeed({this.catalog, this.error, this.firmwareBytes});

  UpdateCatalog? catalog;
  UpdateException? error;
  Uint8List? firmwareBytes;
  bool closed = false;
  int fetchCalls = 0;
  int downloadCalls = 0;
  bool corruptHash = false;

  @override
  Future<UpdateCatalog> fetchLatest() async {
    fetchCalls++;
    if (error != null) throw error!;
    return catalog!;
  }

  @override
  Future<Uint8List> downloadFirmware(
    FirmwareReleaseInfo firmware, {
    void Function(int received, int? total)? onProgress,
  }) async {
    downloadCalls++;
    final bytes = Uint8List.fromList(firmwareBytes ?? const []);
    if (corruptHash && bytes.length > 10) bytes[10] ^= 0xFF;
    onProgress?.call(bytes.length ~/ 2, bytes.length);
    onProgress?.call(bytes.length, bytes.length);
    return bytes;
  }

  @override
  void close() {
    closed = true;
  }
}

UpdateCatalog makeUpdateCatalog({
  String appVersion = '0.6.0',
  String firmwareVersion = '0.5.0',
  required Uint8List firmware,
}) {
  return UpdateCatalog(
    tag: 'v$appVersion',
    releaseUrl:
        'https://github.com/hayatodzava/moon-illuminator/releases/tag/v$appVersion',
    releaseNotes: 'Новая версия',
    publishedAt: DateTime.utc(2026, 12, 25),
    app: AppReleaseInfo(
      version: appVersion,
      assetName: 'moon-app-$appVersion.apk',
      apkUrl:
          'https://github.com/hayatodzava/moon-illuminator/releases/download/v$appVersion/moon-app-$appVersion.apk',
      size: 54321000,
      releaseUrl:
          'https://github.com/hayatodzava/moon-illuminator/releases/tag/v$appVersion',
      notes: 'Новая версия приложения',
    ),
    firmware: FirmwareReleaseInfo(
      version: firmwareVersion,
      fileName: 'moon-controller-$firmwareVersion.bin',
      downloadUrl:
          'https://github.com/hayatodzava/moon-illuminator/releases/download/v$appVersion/moon-controller-$firmwareVersion.bin',
      size: firmware.length,
      sha256: sha256.convert(firmware).toString(),
      notes: '82 светодиода и обновление по воздуху',
    ),
  );
}

Uint8List makeFirmwareBytes({int size = 72 * 1024, int magic = 0xE9}) {
  final bytes = Uint8List(size);
  bytes[0] = magic;
  for (var i = 1; i < size; i++) {
    bytes[i] = i & 0xFF;
  }
  return bytes;
}
