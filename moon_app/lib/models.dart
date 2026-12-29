import 'dart:convert';

import 'moon_catalog.dart';

const int kMaxCommands = 24;

/// Минуты от полуночи -> «ЧЧ:ММ».
String formatMinutes(int minuteOfDay) {
  final hours = (minuteOfDay ~/ 60).toString().padLeft(2, '0');
  final minutes = (minuteOfDay % 60).toString().padLeft(2, '0');
  return '$hours:$minutes';
}

/// Шкала расписания с шагом 5 минут. Шаг 0 — 00:00–00:04, шаг 108 — 09:00–09:04,
/// последний шаг 287 — 23:55–23:59. Команда на 20:01 показывается в шаге 20:00.
const int kScheduleStepMinutes = 5;
const int kScheduleStepsPerDay = 1440 ~/ kScheduleStepMinutes;

int scheduleStepForMinute(int minuteOfDay) =>
    (minuteOfDay.clamp(0, 1439)) ~/ kScheduleStepMinutes;

int scheduleStepStartMinute(int step) =>
    step.clamp(0, kScheduleStepsPerDay - 1) * kScheduleStepMinutes;

int scheduleStepEndMinute(int step) {
  final end = scheduleStepStartMinute(step) + kScheduleStepMinutes - 1;
  return end >= 1440 ? 1439 : end;
}

String formatScheduleStepRange(int step) =>
    '${formatMinutes(scheduleStepStartMinute(step))}–${formatMinutes(scheduleStepEndMinute(step))}';

/// Команда ежедневного расписания на 24 часа. Все параметры света, кроме
/// id/времени, необязательные: null означает «не изменять».
class ScheduleCommand {
  const ScheduleCommand({
    required this.id,
    required this.minuteOfDay,
    this.power,
    this.mode,
    this.brightness,
    this.palette,
    this.color,
    this.speed,
  });

  factory ScheduleCommand.fromJson(Map<String, dynamic> json) {
    final id = json['id'];
    final minuteOfDay = json['minuteOfDay'];
    if (id is! int || minuteOfDay is! int) {
      throw const FormatException('Некорректные обязательные поля команды');
    }
    final power = json['power'];
    final mode = json['mode'];
    final brightness = json['brightness'];
    final palette = json['palette'];
    final color = json['color'];
    final speed = json['speed'];
    if ((power != null && power is! bool) ||
        (mode != null && mode is! String) ||
        (brightness != null && brightness is! int) ||
        (palette != null && palette is! String) ||
        (color != null && color is! int) ||
        (speed != null && speed is! int)) {
      throw const FormatException('Некорректные параметры команды');
    }
    return ScheduleCommand(
      id: id,
      minuteOfDay: minuteOfDay,
      power: power as bool?,
      mode: mode as String?,
      brightness: brightness as int?,
      palette: palette as String?,
      color: color as int?,
      speed: speed as int?,
    );
  }

  final int id;

  /// Минуты от полуночи: 0..1439 (09:00 = 540).
  final int minuteOfDay;

  /// true — включить, false — выключить, null — не изменять питание.
  final bool? power;

  /// Идентификатор эффекта (например, breathe), null — не изменять режим.
  final String? mode;

  /// 1..100, null — не изменять яркость.
  final int? brightness;

  /// Идентификатор палитры (например, amber), null — не изменять цвет.
  final String? palette;

  /// 0xRRGGBB для пользовательского цвета; идёт вместе с palette == 'custom'.
  final int? color;

  /// 1..100, null — не изменять скорость анимации.
  final int? speed;

  bool get changesAnything =>
      power != null ||
      mode != null ||
      brightness != null ||
      palette != null ||
      color != null ||
      speed != null;

  String? get validationError {
    if (id < 1 || id > 65535) return 'Некорректный идентификатор команды.';
    if (minuteOfDay < 0 || minuteOfDay >= 1440) {
      return 'Некорректное время команды.';
    }
    if (!changesAnything) {
      return 'Выберите хотя бы один параметр: команда не должна быть пустой.';
    }
    if (brightness != null && (brightness! < 1 || brightness! > 100)) {
      return 'Яркость должна быть от 1 до 100%.';
    }
    if (speed != null && (speed! < 1 || speed! > 100)) {
      return 'Скорость должна быть от 1 до 100%.';
    }
    if (mode != null && !isKnownEffect(mode!)) {
      return 'Неизвестный режим анимации.';
    }
    if (palette != null && !isKnownPalette(palette!)) {
      return 'Неизвестная палитра.';
    }
    if (color != null && (color! < 0 || color! > 0xFFFFFF)) {
      return 'Цвет должен быть в диапазоне #000000…#FFFFFF.';
    }
    if (color != null && palette != null && palette != kCustomPaletteId) {
      return 'Пользовательский цвет нельзя сочетать со встроенной палитрой.';
    }
    if (palette == kCustomPaletteId && color == null) {
      return 'Для палитры «Свой цвет» выберите цвет.';
    }
    return null;
  }

  bool get isValid => validationError == null;

  String get timeLabel => formatMinutes(minuteOfDay);

  /// Короткие подписи изменяемых полей для карточек и редактора.
  List<String> get changeLabels {
    final labels = <String>[];
    if (power != null) {
      labels.add(power! ? 'Включить свет' : 'Выключить свет');
    }
    if (brightness != null) labels.add('Яркость $brightness%');
    if (mode != null) labels.add(effectFor(mode).title);
    if (palette == kCustomPaletteId) {
      labels.add('Свой цвет ${colorToHex(color ?? kDefaultCustomColor)}');
    } else if (palette != null) {
      labels.add('Палитра «${paletteFor(palette).title}»');
    } else if (color != null) {
      labels.add('Свой цвет ${colorToHex(color!)}');
    }
    if (speed != null) labels.add('Скорость $speed%');
    return labels;
  }

  String get summaryLabel => changeLabels.join(' · ');

  bool appliesAt(int minuteOfDay) => minuteOfDay == this.minuteOfDay;

  Map<String, dynamic> toJson() => {
    'id': id,
    'minuteOfDay': minuteOfDay,
    if (power != null) 'power': power,
    if (mode != null) 'mode': mode,
    if (brightness != null) 'brightness': brightness,
    if (palette != null) 'palette': palette,
    if (color != null) 'color': color,
    if (speed != null) 'speed': speed,
  };

  @override
  bool operator ==(Object other) {
    return other is ScheduleCommand &&
        other.id == id &&
        other.minuteOfDay == minuteOfDay &&
        other.power == power &&
        other.mode == mode &&
        other.brightness == brightness &&
        other.palette == palette &&
        other.color == color &&
        other.speed == speed;
  }

  @override
  int get hashCode => Object.hash(
    id,
    minuteOfDay,
    power,
    mode,
    brightness,
    palette,
    color,
    speed,
  );

  @override
  String toString() =>
      'ScheduleCommand($id, $timeLabel, '
      '${summaryLabel.isEmpty ? 'пусто' : summaryLabel})';
}

/// Частичное изменение состояния света для PUT /api/state.
class LightPatch {
  const LightPatch({
    this.power,
    this.brightness,
    this.mode,
    this.palette,
    this.color,
    this.color2,
    this.color3,
    this.positions,
    this.clockClockwise,
    this.currentLimitMa,
    this.speed,
  });

  final bool? power;
  final int? brightness;
  final String? mode;
  final String? palette;
  final int? color;
  final int? color2;
  final int? color3;
  final List<int>? positions;
  final bool? clockClockwise;
  final int? currentLimitMa;
  final int? speed;

  bool get isEmpty =>
      power == null &&
      brightness == null &&
      mode == null &&
      palette == null &&
      color == null &&
      color2 == null &&
      color3 == null &&
      positions == null &&
      clockClockwise == null &&
      currentLimitMa == null &&
      speed == null;

  Map<String, dynamic> toJson() => {
    if (power != null) 'power': power,
    if (brightness != null) 'brightness': brightness,
    if (mode != null) 'mode': mode,
    if (palette != null) 'palette': palette,
    if (color != null) 'color': color,
    if (color2 != null) 'color2': color2,
    if (color3 != null) 'color3': color3,
    if (positions != null) 'positions': positions,
    if (clockClockwise != null) 'clockClockwise': clockClockwise,
    if (currentLimitMa != null) 'currentLimitMa': currentLimitMa,
    if (speed != null) 'speed': speed,
  };
}

class DeviceEndpoint {
  const DeviceEndpoint(this.host, {this.port = 80});

  final String host;
  final int port;

  String get authority => port == 80 ? host : '$host:$port';

  Uri uri(String path) => Uri(
    scheme: 'http',
    host: host,
    port: port == 80 ? null : port,
    path: path,
  );

  static final RegExp _hostnamePattern = RegExp(
    r'^[A-Za-z0-9](?:[A-Za-z0-9-]{0,61}[A-Za-z0-9])?'
    r'(?:\.[A-Za-z0-9](?:[A-Za-z0-9-]{0,61}[A-Za-z0-9])?)*$',
  );
  static final RegExp _digitsPattern = RegExp(r'^[0-9]+$');

  static bool _isValidHost(String host) {
    if (host.isEmpty || host.length > 253) return false;
    final parts = host.split('.');
    if (parts.every(_digitsPattern.hasMatch)) {
      if (parts.length != 4) return false;
      for (final part in parts) {
        final octet = int.tryParse(part);
        if (octet == null || octet < 0 || octet > 255) return false;
      }
      return true;
    }
    return _hostnamePattern.hasMatch(host);
  }

  /// Принимает `192.168.1.42`, `moonlamp.local`, `192.168.4.1`,
  /// `192.168.1.42:8080` или полный `http://...`.
  static DeviceEndpoint? tryParse(String input) {
    var text = input.trim();
    if (text.isEmpty) return null;
    if (!text.contains('://')) text = 'http://$text';
    final uri = Uri.tryParse(text);
    if (uri == null ||
        uri.scheme != 'http' ||
        uri.host.isEmpty ||
        !_isValidHost(uri.host)) {
      return null;
    }
    if (uri.hasPort && (uri.port < 1 || uri.port > 65535)) return null;
    return DeviceEndpoint(uri.host, port: uri.hasPort ? uri.port : 80);
  }

  Map<String, dynamic> toJson() => {'host': host, 'port': port};

  static DeviceEndpoint? fromJson(Object? value) {
    if (value is! Map) return null;
    final host = value['host'];
    final port = value['port'];
    if (host is! String || host.isEmpty || port is! int) return null;
    if (port < 1 || port > 65535) return null;
    return DeviceEndpoint(host, port: port);
  }

  @override
  bool operator ==(Object other) {
    return other is DeviceEndpoint && other.host == host && other.port == port;
  }

  @override
  int get hashCode => Object.hash(host, port);

  @override
  String toString() => authority;
}

class DeviceStatus {
  const DeviceStatus({
    required this.device,
    required this.version,
    required this.power,
    required this.brightness,
    required this.mode,
    required this.palette,
    this.customColor = kDefaultCustomColor,
    this.gradientColor2 = kDefaultGradientColor2,
    this.gradientColor3 = kDefaultGradientColor3,
    this.gradientPositions = kDefaultGradientPositions,
    this.clockClockwise = true,
    this.currentLimitMa = 1800,
    this.powerLimited = false,
    required this.speed,
    required this.outputOn,
    required this.effectiveBrightness,
    required this.ledCount,
    required this.temperatureValid,
    required this.thermal,
    required this.thermalLimited,
    required this.thermalLimitPercent,
    required this.connected,
    required this.portalActive,
    required this.wifiProvisioned,
    required this.wifiMode,
    required this.ip,
    required this.rssi,
    required this.apSsid,
    required this.timeSynced,
    required this.epoch,
    required this.localTime,
    required this.timezone,
    required this.commandsCount,
    this.temperature,
  });

  factory DeviceStatus.fromJson(Map<String, dynamic> json) {
    T require<T>(String key) {
      final value = json[key];
      if (value is! T) {
        throw FormatException('Некорректное поле статуса: $key');
      }
      return value;
    }

    if (json['device'] != 'moonlamp') {
      throw const FormatException('Это не светильник «Луна»');
    }
    final temperatureRaw = json['temperature'];
    final colorRaw = json['color'];
    final int customColor = colorRaw is int
        ? colorRaw & 0xFFFFFF
        : kDefaultCustomColor;
    final color2Raw = json['color2'];
    final int gradientColor2 = color2Raw is int
        ? color2Raw & 0xFFFFFF
        : kDefaultGradientColor2;
    final color3Raw = json['color3'];
    final int gradientColor3 = color3Raw is int
        ? color3Raw & 0xFFFFFF
        : kDefaultGradientColor3;
    List<int> gradientPositions = kDefaultGradientPositions;
    final positionsRaw = json['positions'];
    if (positionsRaw != null) {
      if (positionsRaw is! List ||
          positionsRaw.length != 3 ||
          positionsRaw.any((v) => v is! int || v < 0 || v > 255)) {
        throw const FormatException(
          'Позиции градиента должны быть тремя числами 0..255',
        );
      }
      gradientPositions = List<int>.unmodifiable(positionsRaw.cast<int>());
    }
    final limitRaw = json['currentLimitMa'];
    final int currentLimitMa = limitRaw is num ? limitRaw.toInt() : 1800;
    if (currentLimitMa < 100 || currentLimitMa > 5000) {
      throw const FormatException('Лимит тока вне диапазона 100..5000 мА');
    }
    final int ledCount = require<int>('ledCount');
    final int brightness = require<int>('brightness');
    final int speed = require<int>('speed');
    if (brightness < 1 ||
        brightness > 100 ||
        speed < 1 ||
        speed > 100 ||
        ledCount < 1 ||
        ledCount > 96) {
      throw const FormatException('Параметры света вне допустимого диапазона');
    }
    return DeviceStatus(
      device: require<String>('device'),
      version: require<String>('version'),
      power: require<bool>('power'),
      brightness: brightness,
      mode: require<String>('mode'),
      palette: require<String>('palette'),
      customColor: customColor,
      gradientColor2: gradientColor2,
      gradientColor3: gradientColor3,
      gradientPositions: gradientPositions,
      clockClockwise: json['clockClockwise'] != false,
      currentLimitMa: currentLimitMa,
      powerLimited: json['powerLimited'] == true,
      speed: speed,
      outputOn: require<bool>('outputOn'),
      effectiveBrightness: require<int>('effectiveBrightness'),
      ledCount: ledCount,
      temperature: temperatureRaw is num ? temperatureRaw.toDouble() : null,
      temperatureValid: require<bool>('temperatureValid'),
      thermal: require<String>('thermal'),
      thermalLimited: require<bool>('thermalLimited'),
      thermalLimitPercent: require<int>('thermalLimitPercent'),
      connected: require<bool>('connected'),
      portalActive: require<bool>('portalActive'),
      wifiProvisioned: require<bool>('wifiProvisioned'),
      wifiMode: require<String>('wifiMode'),
      ip: require<String>('ip'),
      rssi: require<int>('rssi'),
      apSsid: require<String>('apSsid'),
      timeSynced: require<bool>('timeSynced'),
      epoch: require<int>('epoch'),
      localTime: require<String>('localTime'),
      timezone: require<String>('timezone'),
      commandsCount: require<int>('commandsCount'),
    );
  }

  final String device;
  final String version;
  final bool power;
  final int brightness;
  final String mode;
  final String palette;
  final int customColor;
  final int gradientColor2;
  final int gradientColor3;
  final List<int> gradientPositions;
  final bool clockClockwise;
  final int currentLimitMa;
  final bool powerLimited;
  final int speed;
  final bool outputOn;
  final int effectiveBrightness;
  final int ledCount;
  final double? temperature;
  final bool temperatureValid;

  /// normal | limited | cutoff
  final String thermal;
  final bool thermalLimited;
  final int thermalLimitPercent;
  final bool connected;
  final bool portalActive;
  final bool wifiProvisioned;

  /// home | setup | connecting
  final String wifiMode;
  final String ip;
  final int rssi;
  final String apSsid;
  final bool timeSynced;
  final int epoch;
  final String localTime;
  final String timezone;
  final int commandsCount;

  /// Активная палитра для превью с учётом сплошного цвета и 2/3-градиентов.
  PaletteDef get activePalette => paletteForStatus(
    palette,
    customColor,
    color2: gradientColor2,
    color3: gradientColor3,
    positions: gradientPositions,
  );

  /// Ролевые цвета для режима часов: фон / час / минута в порядке выбора.
  PaletteDef get clockPalette => clockRolePalette(
    palette,
    customColor,
    color2: gradientColor2,
    color3: gradientColor3,
  );

  DeviceStatus withCommandsCount(int count) {
    return DeviceStatus(
      device: device,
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
      outputOn: outputOn,
      effectiveBrightness: effectiveBrightness,
      ledCount: ledCount,
      temperature: temperature,
      temperatureValid: temperatureValid,
      thermal: thermal,
      thermalLimited: thermalLimited,
      thermalLimitPercent: thermalLimitPercent,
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
      timezone: timezone,
      commandsCount: count,
    );
  }

  String get clockLabel {
    if (localTime.length < 16) return '--:--';
    return localTime.substring(11, 16);
  }

  int? get currentMinuteOfDay {
    if (!timeSynced || localTime.length < 16) return null;
    final hour = int.tryParse(localTime.substring(11, 13));
    final minute = int.tryParse(localTime.substring(14, 16));
    if (hour == null ||
        minute == null ||
        hour < 0 ||
        hour > 23 ||
        minute < 0 ||
        minute > 59) {
      return null;
    }
    return hour * 60 + minute;
  }

  String get dateLabel {
    if (localTime.length < 10) return '';
    final parts = localTime.substring(0, 10).split('-');
    if (parts.length != 3) return localTime.substring(0, 10);
    return '${parts[2]}.${parts[1]}.${parts[0]}';
  }

  String get temperatureLabel {
    if (!temperatureValid || temperature == null) return 'Нет данных';
    return '${temperature!.toStringAsFixed(1).replaceAll('.', ',')} °C';
  }

  String get temperatureShort {
    if (!temperatureValid || temperature == null) return '—';
    return '${temperature!.toStringAsFixed(1).replaceAll('.', ',')}°';
  }

  String get signalLabel {
    if (!connected) return 'Нет домашней сети';
    if (rssi >= -60) return 'Отличный сигнал';
    if (rssi >= -70) return 'Хороший сигнал';
    if (rssi >= -80) return 'Слабый сигнал';
    return 'Очень слабый сигнал';
  }

  String get connectionLabel {
    if (portalActive) return 'Точка настройки';
    if (connected) return 'В сети';
    return 'Подключение…';
  }

  bool get thermalCutoff => thermal == 'cutoff';
}

/// Устройство, найденное через UDP-широковещательный запрос.
class DiscoveredDevice {
  const DiscoveredDevice({
    required this.ip,
    required this.port,
    required this.hostname,
    required this.version,
  });

  factory DiscoveredDevice.fromJson(Map<String, dynamic> json) {
    if (json['device'] != 'moonlamp') {
      throw const FormatException('Это не светильник «Луна»');
    }
    final ip = json['ip'];
    final port = json['port'];
    final hostname = json['hostname'];
    final version = json['version'];
    if (ip is! String || ip.isEmpty || port is! int) {
      throw const FormatException('Некорректный ответ поиска');
    }
    if (port < 1 || port > 65535) {
      throw const FormatException('Некорректный порт устройства');
    }
    return DiscoveredDevice(
      ip: ip,
      port: port,
      hostname: hostname is String ? hostname : 'moonlamp',
      version: version is String ? version : '',
    );
  }

  final String ip;
  final int port;
  final String hostname;
  final String version;

  DeviceEndpoint get endpoint => DeviceEndpoint(ip, port: port);

  static DiscoveredDevice? tryParsePacket(List<int> bytes) {
    try {
      final decoded = jsonDecode(utf8.decode(bytes));
      if (decoded is! Map<String, dynamic>) return null;
      return DiscoveredDevice.fromJson(decoded);
    } on Object {
      return null;
    }
  }
}
