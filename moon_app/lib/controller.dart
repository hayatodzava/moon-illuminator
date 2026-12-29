import 'dart:async';

import 'package:flutter/foundation.dart';

import 'app_info.dart';
import 'device_store.dart';
import 'discovery.dart';
import 'models.dart';
import 'moon_api.dart';
import 'moon_catalog.dart';

enum ConnectionPhase { starting, connecting, online, offline }

/// Состояние приложения и вся работа с HTTP API светильника.
class MoonController extends ChangeNotifier {
  MoonController({
    MoonApiClient? api,
    DiscoveryService? discovery,
    DeviceStore? store,
    this.pollInterval = const Duration(seconds: 3),
    this.firmwareRestartTimeout = const Duration(seconds: 45),
    this.firmwareRestartPoll = const Duration(seconds: 1),
    this.offlineGrace = const Duration(seconds: 12),
    this.offlineMinimumFailures = 2,
    DateTime Function()? clock,
  }) : _api = api ?? MoonApi(),
       _now = clock ?? DateTime.now,
       _discovery =
           discovery ??
           CompositeDiscoveryService([
             const UdpDiscoveryService(),
             LanScanDiscoveryService(),
           ]),
       _store = store ?? const SharedPrefsDeviceStore();

  final MoonApiClient _api;
  final DiscoveryService _discovery;
  final DeviceStore _store;
  final Duration pollInterval;
  final Duration firmwareRestartTimeout;
  final Duration firmwareRestartPoll;
  final Duration offlineGrace;
  final int offlineMinimumFailures;
  final DateTime Function() _now;

  ConnectionPhase _phase = ConnectionPhase.starting;
  DeviceEndpoint? _endpoint;
  DeviceStatus? _status;
  List<ScheduleCommand> _commands = const [];
  List<DiscoveredDevice> _discovered = const [];
  bool _discovering = false;
  bool _scheduleBusy = false;
  bool _firmwareBusy = false;
  bool _forgettingWifi = false;
  bool _started = false;
  bool _disposed = false;
  bool _tickBusy = false;
  int _pendingStateOps = 0;
  int _connectionAttempt = 0;
  int _statusRevision = 0;
  int _consecutiveFailures = 0;
  DateTime? _degradedSince;
  String? _lastError;
  String? _actionError;
  String? _wifiForgottenMessage;
  DateTime? _lastStatusAt;
  Timer? _pollTimer;
  Future<void> _stateChain = Future<void>.value();

  ConnectionPhase get phase => _phase;
  DeviceEndpoint? get endpoint => _endpoint;
  DeviceStatus? get status => _status;
  List<ScheduleCommand> get commands => _commands;
  List<DiscoveredDevice> get discovered => _discovered;
  bool get discovering => _discovering;
  bool get scheduleBusy => _scheduleBusy;
  bool get firmwareBusy => _firmwareBusy;
  bool get stateBusy => _pendingStateOps > 0;
  String? get lastError => _lastError;
  String? get actionError => _actionError;
  String? get wifiForgottenMessage => _wifiForgottenMessage;
  bool get wifiSetupRequired => _wifiForgottenMessage != null;
  DateTime? get lastStatusAt => _lastStatusAt;
  bool get isOnline => _phase == ConnectionPhase.online;
  /// Идут повторные попытки после единичного сбоя, но UI ещё считается
  /// онлайн (короткий провал связи не должен мигать красным баннером).
  bool get isReconnecting =>
      _phase == ConnectionPhase.online && _consecutiveFailures > 0;

  Future<void> start() async {
    if (_started) return;
    _started = true;
    _phase = ConnectionPhase.starting;
    if (pollInterval > Duration.zero) {
      _pollTimer = Timer.periodic(pollInterval, (_) => unawaited(_pollTick()));
    }
    _safeNotify();

    DeviceEndpoint? saved;
    try {
      saved = await _store.load();
    } on Object {
      saved = null;
    }
    if (_disposed) return;

    if (saved != null) {
      _endpoint = saved;
      final connected = await _connectToEndpoint(saved, persist: false);
      if (_disposed) return;
      if (connected) return;
    }

    await discover(autoConnect: true);
    if (_disposed) return;
    if (_phase != ConnectionPhase.online) {
      _phase = ConnectionPhase.offline;
      _lastError ??= _discovered.length > 1
          ? 'Найдено несколько ламп. Выберите нужную по адресу.'
          : 'Луна не найдена. Проверьте, что она подключена к вашей Wi-Fi сети 2,4 ГГц.';
      _safeNotify();
    }
  }

  Future<bool> _connectToEndpoint(
    DeviceEndpoint endpoint, {
    required bool persist,
  }) async {
    final previousEndpoint = _endpoint;
    final previousStatus = _status;
    final previousPhase = _phase;
    final previousCommands = _commands;
    final attempt = ++_connectionAttempt;
    _forgettingWifi = false;
    _endpoint = endpoint;
    _status = null;
    _commands = const [];
    _phase = ConnectionPhase.connecting;
    _lastError = null;
    _actionError = null;
    _statusRevision++;
    _safeNotify();

    try {
      final freshStatus = await _api.getStatus(endpoint);
      final freshCommands = await _api.getSchedule(endpoint);
      if (_disposed || attempt != _connectionAttempt) return false;

      _status = freshStatus.withCommandsCount(freshCommands.length);
      _commands = _sortCommands(freshCommands);
      _phase = ConnectionPhase.online;
      _consecutiveFailures = 0;
      _degradedSince = null;
      _lastError = null;
      _wifiForgottenMessage = null;
      _lastStatusAt = _now();
      _statusRevision++;
      _safeNotify();

      if (persist) {
        try {
          await _store.save(endpoint);
        } on Object {
          // Не запомнить адрес — не повод считать подключение неудачным.
        }
      }
      return true;
    } on Object catch (error) {
      if (_disposed || attempt != _connectionAttempt) return false;
      if (previousEndpoint != null && previousStatus != null) {
        _endpoint = previousEndpoint;
        _status = previousStatus;
        _commands = previousCommands;
        _phase = previousPhase;
      } else {
        _phase = ConnectionPhase.offline;
      }
      _statusRevision++;
      _lastError = _messageFor(error);
      _safeNotify();
      return false;
    }
  }

  Future<bool> connectToManual(String input) async {
    final endpoint = DeviceEndpoint.tryParse(input);
    if (endpoint == null) {
      _lastError = 'Введите адрес вида 192.168.1.42, moonlamp.local или 192.168.4.1 в режиме настройки.';
      _actionError = null;
      _safeNotify();
      return false;
    }
    return _connectToEndpoint(endpoint, persist: true);
  }

  Future<bool> connectToDiscovered(DiscoveredDevice device) {
    return _connectToEndpoint(device.endpoint, persist: true);
  }

  Future<void> discover({bool autoConnect = true}) async {
    if (_discovering || _disposed) return;
    _lastError = null;
    _discovering = true;
    _safeNotify();

    List<DiscoveredDevice> found;
    try {
      found = List<DiscoveredDevice>.unmodifiable(
        await _discovery.discover(timeout: const Duration(milliseconds: 2600)),
      );
    } on Object {
      found = const [];
      _lastError = 'Не удалось выполнить поиск в сети. Проверьте Wi-Fi или введите IP вручную.';
    }
    if (_disposed) return;
    _discovered = found;
    _discovering = false;
    if (autoConnect && found.length > 1 && _phase != ConnectionPhase.online) {
      _lastError = 'Найдено несколько ламп. Выберите нужную по адресу.';
    }
    _safeNotify();

    if (autoConnect && found.length == 1 && _phase != ConnectionPhase.online) {
      await _connectToEndpoint(found.single.endpoint, persist: true);
    }
  }

  Future<void> _pollTick() => _refreshNow(forceSchedule: false);

  /// Обновляет статус и расписание. Во время опроса не затирает более свежие
  /// ответы на действия пользователя (защита revision-счётчиком).
  Future<bool> refresh() => _refreshNow(forceSchedule: true);

  Future<bool> _refreshNow({required bool forceSchedule}) async {
    if (_disposed || _firmwareBusy || _forgettingWifi) return false;
    final endpoint = _endpoint;
    if (endpoint == null || _tickBusy) return false;
    if (_phase == ConnectionPhase.starting ||
        _phase == ConnectionPhase.connecting) {
      return false;
    }

    _tickBusy = true;
    try {
      final wasOffline = _phase != ConnectionPhase.online;
      final revisionAtStart = _statusRevision;
      final freshStatus = await _api.getStatus(endpoint);
      if (_disposed || _endpoint != endpoint) return false;
      if (revisionAtStart != _statusRevision) return false;

      List<ScheduleCommand>? freshCommands;
      final needSchedule =
          forceSchedule ||
          wasOffline ||
          freshStatus.commandsCount != _commands.length;
      if (needSchedule && !_scheduleBusy) {
        freshCommands = await _api.getSchedule(endpoint);
        if (_disposed || _endpoint != endpoint) return false;
        if (revisionAtStart != _statusRevision || _scheduleBusy) return false;
      }

      if (freshCommands != null) {
        _commands = _sortCommands(freshCommands);
      }
      _status = freshStatus.withCommandsCount(_commands.length);
      _phase = ConnectionPhase.online;
      _consecutiveFailures = 0;
      _degradedSince = null;
      _lastStatusAt = _now();
      _lastError = null;
      _statusRevision++;
      _safeNotify();
      return true;
    } on Object catch (error) {
      if (_disposed || _endpoint != endpoint) return false;
      if (_phase == ConnectionPhase.online) {
        // Гистерезис: одиночные таймауты/обрывы на 2–8 секунд не переключают
        // интерфейс в офлайн. Показываем последнее состояние и молча
        // опрашиваем дальше; красный статус — только после устойчивой потери.
        final now = _now();
        _degradedSince ??= now;
        _consecutiveFailures++;
        final elapsed = now.difference(_degradedSince!);
        if (_consecutiveFailures >= offlineMinimumFailures &&
            elapsed >= offlineGrace) {
          _phase = ConnectionPhase.offline;
          _lastError = _messageFor(error);
        }
        // Уведомляем и при первом коротком сбое: шапка показывает мягкое
        // «Проверяем связь…», а сами настройки остаются доступными.
        _safeNotify();
      }
      return false;
    } finally {
      _tickBusy = false;
    }
  }

  Future<bool> updateState(LightPatch patch) {
    if (_firmwareBusy) {
      _actionError = 'Идёт обновление прошивки. Дождитесь перезагрузки лампы.';
      _safeNotify();
      return Future<bool>.value(false);
    }
    if (patch.isEmpty) {
      _actionError = 'Нет параметров для изменения.';
      _safeNotify();
      return Future<bool>.value(false);
    }
    if (patch.brightness != null &&
        (patch.brightness! < 1 || patch.brightness! > 100)) {
      _actionError = 'Яркость должна быть от 1 до 100%.';
      _safeNotify();
      return Future<bool>.value(false);
    }
    if (patch.speed != null && (patch.speed! < 1 || patch.speed! > 100)) {
      _actionError = 'Скорость должна быть от 1 до 100%.';
      _safeNotify();
      return Future<bool>.value(false);
    }
    if (patch.mode != null && !isKnownEffect(patch.mode!)) {
      _actionError = 'Неизвестный режим анимации.';
      _safeNotify();
      return Future<bool>.value(false);
    }
    if (patch.palette != null && !isKnownPalette(patch.palette!)) {
      _actionError = 'Неизвестная палитра.';
      _safeNotify();
      return Future<bool>.value(false);
    }
    if (patch.color != null && (patch.color! < 0 || patch.color! > 0xFFFFFF)) {
      _actionError = 'Цвет должен быть в диапазоне #000000…#FFFFFF.';
      _safeNotify();
      return Future<bool>.value(false);
    }
    if ((patch.color2 != null &&
            (patch.color2! < 0 || patch.color2! > 0xFFFFFF)) ||
        (patch.color3 != null &&
            (patch.color3! < 0 || patch.color3! > 0xFFFFFF))) {
      _actionError = 'Цвет градиента должен быть в диапазоне #000000…#FFFFFF.';
      _safeNotify();
      return Future<bool>.value(false);
    }
    if (patch.positions != null &&
        (patch.positions!.length != 3 ||
            patch.positions!.any((p) => p < 0 || p > 255))) {
      _actionError = 'Позиции градиента должны быть числами 0..255.';
      _safeNotify();
      return Future<bool>.value(false);
    }
    if (patch.currentLimitMa != null &&
        (patch.currentLimitMa! < 100 || patch.currentLimitMa! > 5000)) {
      _actionError = 'Лимит тока должен быть от 100 до 5000 мА.';
      _safeNotify();
      return Future<bool>.value(false);
    }
    final endpoint = _endpoint;
    if (endpoint == null || _phase != ConnectionPhase.online) {
      _actionError = 'Нет связи с Луной. Проверьте Wi-Fi сеть.';
      _safeNotify();
      return Future<bool>.value(false);
    }

    _actionError = null;
    final previous = _stateChain;
    final completer = Completer<bool>();
    _pendingStateOps++;
    _stateChain = () async {
      await previous;
      bool ok = false;
      if (!_disposed &&
          _endpoint == endpoint &&
          _phase == ConnectionPhase.online) {
        ok = await _sendStatePatch(endpoint, patch);
      } else if (!_disposed) {
        _actionError = 'Нет связи с Луной. Изменение не отправлено.';
        _safeNotify();
      }
      if (!completer.isCompleted) completer.complete(ok);
      if (!_disposed) {
        _pendingStateOps--;
        _safeNotify();
      }
    }();
    return completer.future;
  }

  Future<bool> _sendStatePatch(
    DeviceEndpoint endpoint,
    LightPatch patch,
  ) async {
    try {
      final fresh = await _api.updateState(endpoint, patch);
      if (_disposed || _endpoint != endpoint) return false;
      _status = fresh.withCommandsCount(_commands.length);
      _phase = ConnectionPhase.online;
      _consecutiveFailures = 0;
      _degradedSince = null;
      _lastStatusAt = _now();
      _lastError = null;
      _actionError = null;
      _statusRevision++;
      _safeNotify();
      return true;
    } on Object catch (error) {
      if (!_disposed && _endpoint == endpoint) {
        _actionError = _messageFor(error);
        _safeNotify();
      }
      return false;
    }
  }

  Future<bool> setPower(bool on) => updateState(LightPatch(power: on));
  Future<bool> setBrightness(int percent) =>
      updateState(LightPatch(brightness: percent));
  Future<bool> setSpeed(int percent) => updateState(LightPatch(speed: percent));
  Future<bool> setMode(String mode) => updateState(LightPatch(mode: mode));
  Future<bool> setPalette(String palette) =>
      updateState(LightPatch(palette: palette));
  Future<bool> setCustomColor(int rgb) {
    if (rgb < 0 || rgb > 0xFFFFFF) {
      _actionError = 'Цвет должен быть в диапазоне #000000…#FFFFFF.';
      _safeNotify();
      return Future<bool>.value(false);
    }
    return updateState(LightPatch(palette: kCustomPaletteId, color: rgb));
  }

  /// Сохраняет и включает свой градиент. [colors] — 2 или 3 цвета 0xRRGGBB,
  /// [positions] — три позиции 0..255 вокруг кольца (для double нужны первые
  /// две различные, третья сохраняется для будущего тройного).
  Future<bool> setCustomGradient({
    required String palette,
    required List<int> colors,
    required List<int> positions,
  }) {
    if (palette != kCustom2PaletteId && palette != kCustom3PaletteId) {
      _actionError = 'Неизвестный пользовательский градиент.';
      _safeNotify();
      return Future<bool>.value(false);
    }
    final count = palette == kCustom2PaletteId ? 2 : 3;
    if (colors.length != count || colors.any((c) => c < 0 || c > 0xFFFFFF)) {
      _actionError = 'Проверьте цвета градиента.';
      _safeNotify();
      return Future<bool>.value(false);
    }
    if (positions.length != 3 || positions.any((p) => p < 0 || p > 255)) {
      _actionError = 'Позиции градиента должны быть числами 0..255.';
      _safeNotify();
      return Future<bool>.value(false);
    }
    final used = positions.take(count).toList();
    if (used.toSet().length != count) {
      _actionError =
          'Расположение цветов не должно совпадать: выберите разные позиции.';
      _safeNotify();
      return Future<bool>.value(false);
    }
    return updateState(
      LightPatch(
        palette: palette,
        color: colors[0],
        color2: colors[1],
        color3: count == 3 ? colors[2] : null,
        positions: List<int>.unmodifiable(positions),
      ),
    );
  }

  Future<bool> setCurrentLimit(int milliamps) =>
      updateState(LightPatch(currentLimitMa: milliamps));

  Future<bool> setClockClockwise(bool clockwise) =>
      updateState(LightPatch(clockClockwise: clockwise));

  Future<bool> togglePower() {
    final current = _status;
    if (current == null) {
      _actionError = 'Статус светильника ещё не получен.';
      _safeNotify();
      return Future<bool>.value(false);
    }
    return setPower(!current.power);
  }

  /// Стирает Wi‑Fi из памяти лампы. Через ~0,7 с после ответа она поднимет
  /// MoonLamp-Setup и отключит домашнюю сеть; приложению понадобится заново
  /// найти её после первого подключения.
  Future<bool> forgetWifi() async {
    if (_firmwareBusy) {
      _actionError =
          'Идёт обновление прошивки. Сначала дождитесь перезагрузки.';
      _safeNotify();
      return false;
    }
    if (scheduleBusy || stateBusy) {
      _actionError = 'Дождитесь сохранения текущего изменения.';
      _safeNotify();
      return false;
    }
    final endpoint = _endpoint;
    if (endpoint == null || _phase != ConnectionPhase.online) {
      _actionError = 'Нет связи с Луной. Проверьте Wi‑Fi сеть.';
      _safeNotify();
      return false;
    }
    _actionError = null;
    try {
      await _api.forgetWifi(endpoint);
      if (_disposed || _endpoint != endpoint) return false;
      _forgettingWifi = true;
      _connectionAttempt++;
      _status = null;
      _commands = const [];
      _phase = ConnectionPhase.offline;
      _statusRevision++;
      const message =
          'Wi‑Fi забыт. Лампа создала точку MoonLamp-Setup (пароль по умолчанию moonlamp). Подключитесь к ней, откройте http://192.168.4.1/setup и заново настройте домашнюю сеть, затем найдите луну в приложении.';
      _wifiForgottenMessage = message;
      _lastError = message;
      _actionError = null;
      _safeNotify();
      return true;
    } on Object catch (error) {
      if (!_disposed) {
        _actionError = _messageFor(error);
        _safeNotify();
      }
      return false;
    }
  }

  /// Загружает бинарник прошивки в лампу через `/api/update` и ждёт, пока она
  /// перезагрузится и начнёт отвечать с версией [targetVersion] или новее.
  Future<bool> installFirmware(
    List<int> bytes, {
    required String targetVersion,
    String filename = 'moon-controller.bin',
  }) async {
    if (_firmwareBusy) return false;
    final endpoint = _endpoint;
    if (endpoint == null || _phase != ConnectionPhase.online) {
      _actionError = 'Лампа не в сети — прошивку нельзя загрузить.';
      _safeNotify();
      return false;
    }
    if (scheduleBusy || stateBusy) {
      _actionError = 'Дождитесь сохранения текущего изменения.';
      _safeNotify();
      return false;
    }
    if (bytes.length < 64 * 1024 || bytes.length > 1048576) {
      _actionError = 'Размер файла не похож на прошивку для этой платы.';
      _safeNotify();
      return false;
    }
    if (bytes.first != 0xE9) {
      _actionError = 'Файл не является прошивкой ESP8266 (неверный заголовок).';
      _safeNotify();
      return false;
    }

    _firmwareBusy = true;
    _actionError = null;
    _safeNotify();

    bool mayBeRebooting = false;
    try {
      await _api.uploadFirmware(endpoint, bytes, filename: filename);
      mayBeRebooting = true;
    } on MoonApiException catch (error) {
      if (_disposed || _endpoint != endpoint) return false;
      if (error.statusCode != null) {
        _actionError = error.message;
        _firmwareBusy = false;
        _safeNotify();
        return false;
      }
      // Обрыв соединения после отправки часто означает, что плата уже
      // перезагружается. Это подтвердит опрос версии ниже.
      mayBeRebooting = true;
    } on Object catch (error) {
      if (!_disposed && _endpoint == endpoint) {
        _actionError = _messageFor(error);
        _firmwareBusy = false;
        _safeNotify();
      }
      return false;
    }
    if (!mayBeRebooting || _disposed || _endpoint != endpoint) {
      _firmwareBusy = false;
      _safeNotify();
      return false;
    }

    _phase = ConnectionPhase.connecting;
    _lastError = null;
    _safeNotify();
    final deadline = DateTime.now().add(firmwareRestartTimeout);
    while (!_disposed &&
        _endpoint == endpoint &&
        DateTime.now().isBefore(deadline)) {
      try {
        final fresh = await _api.getStatus(endpoint);
        if (_disposed || _endpoint != endpoint) return false;
        if (compareVersions(fresh.version, targetVersion) >= 0) {
          _status = fresh.withCommandsCount(_commands.length);
          _phase = ConnectionPhase.online;
          _lastError = null;
          _actionError = null;
          _lastStatusAt = DateTime.now();
          _statusRevision++;
          try {
            final freshCommands = await _api.getSchedule(endpoint);
            if (!_disposed && _endpoint == endpoint) {
              _commands = _sortCommands(freshCommands);
              _status = _status!.withCommandsCount(_commands.length);
            }
          } on Object {
            // Версия уже подтверждена; расписание обновится следующим опросом.
          }
          _firmwareBusy = false;
          _safeNotify();
          return true;
        }
      } on Object {
        // Плата перезагружается и временно не отвечает — это ожидаемо.
      }
      if (firmwareRestartPoll > Duration.zero) {
        await Future<void>.delayed(firmwareRestartPoll);
      } else {
        await Future<void>.delayed(Duration.zero);
      }
    }
    if (!_disposed && _endpoint == endpoint) {
      _firmwareBusy = false;
      _phase = ConnectionPhase.offline;
      _lastError =
          'Луна не подтвердила версию $targetVersion после обновления. Проверьте питание и нажмите «Найти луну в сети» или перезапустите приложение.';
      _actionError = _lastError;
      _statusRevision++;
      _safeNotify();
    }
    return false;
  }

  int nextCommandId() {
    final used = _commands.map((command) => command.id).toSet();
    var maximum = 0;
    for (final command in _commands) {
      if (command.id > maximum) maximum = command.id;
    }
    if (maximum < 65535) return maximum + 1;
    for (var candidate = 1; candidate <= 65535; candidate++) {
      if (!used.contains(candidate)) return candidate;
    }
    return 1;
  }

  Future<bool> upsertCommand(ScheduleCommand command) async {
    final validation = command.validationError;
    if (validation != null) {
      _actionError = validation;
      _safeNotify();
      return false;
    }
    final index = _commands.indexWhere((item) => item.id == command.id);
    if (index == -1 && _commands.length >= kMaxCommands) {
      _actionError = 'Можно сохранить не больше $kMaxCommands команд.';
      _safeNotify();
      return false;
    }
    final next = List<ScheduleCommand>.of(_commands);
    if (index == -1) {
      next.add(command);
    } else {
      next[index] = command;
    }
    next.sort(_compareCommands);
    return _saveCommands(next);
  }

  Future<bool> deleteCommand(int id) async {
    final index = _commands.indexWhere((command) => command.id == id);
    if (index == -1) {
      _actionError = 'Команда уже удалена.';
      _safeNotify();
      return false;
    }
    final next = List<ScheduleCommand>.of(_commands)..removeAt(index);
    return _saveCommands(next);
  }

  Future<bool> _saveCommands(List<ScheduleCommand> next) async {
    if (_firmwareBusy) {
      _actionError = 'Идёт обновление прошивки. Расписание пока менять нельзя.';
      _safeNotify();
      return false;
    }
    if (_scheduleBusy) {
      _actionError = 'Предыдущее изменение расписания ещё сохраняется.';
      _safeNotify();
      return false;
    }
    final endpoint = _endpoint;
    if (endpoint == null || _phase != ConnectionPhase.online) {
      _actionError = 'Нет связи с Луной. Расписание можно менять только при подключении к светильнику.';
      _safeNotify();
      return false;
    }
    for (final command in next) {
      final validation = command.validationError;
      if (validation != null) {
        _actionError = validation;
        _safeNotify();
        return false;
      }
    }
    if (next.length > kMaxCommands) {
      _actionError = 'Можно сохранить не больше $kMaxCommands команд.';
      _safeNotify();
      return false;
    }

    _scheduleBusy = true;
    _actionError = null;
    _safeNotify();
    try {
      final saved = await _api.putSchedule(endpoint, next);
      if (_disposed || _endpoint != endpoint) return false;
      _commands = _sortCommands(saved);
      if (_status != null) {
        _status = _status!.withCommandsCount(_commands.length);
        _statusRevision++;
      }
      _phase = ConnectionPhase.online;
      _lastError = null;
      _lastStatusAt = DateTime.now();
      _safeNotify();
      return true;
    } on Object catch (error) {
      if (!_disposed && _endpoint == endpoint) {
        _actionError = _messageFor(error);
        _safeNotify();
      }
      return false;
    } finally {
      _scheduleBusy = false;
      if (!_disposed) _safeNotify();
    }
  }

  static int _compareCommands(ScheduleCommand a, ScheduleCommand b) {
    final byTime = a.minuteOfDay.compareTo(b.minuteOfDay);
    if (byTime != 0) return byTime;
    return a.id.compareTo(b.id);
  }

  static List<ScheduleCommand> _sortCommands(List<ScheduleCommand> incoming) {
    final sorted = List<ScheduleCommand>.of(incoming)..sort(_compareCommands);
    return List<ScheduleCommand>.unmodifiable(sorted);
  }

  void clearActionError() {
    if (_actionError == null) return;
    _actionError = null;
    _safeNotify();
  }

  String _messageFor(Object error) {
    if (error is MoonApiException) return error.message;
    if (error is FormatException) {
      return 'Луна прислала ответ в неожиданном формате. Проверьте версию прошивки.';
    }
    return 'Не удалось связаться с Луной. Проверьте, что телефон в той же Wi-Fi сети.';
  }

  void _safeNotify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _pollTimer?.cancel();
    _api.close();
    _discovery.close();
    super.dispose();
  }
}
