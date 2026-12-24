import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import 'models.dart';

class MoonApiException implements Exception {
  const MoonApiException(this.message, {this.statusCode});

  final String message;
  final int? statusCode;

  @override
  String toString() => message;
}

abstract interface class MoonApiClient {
  Future<DeviceStatus> getStatus(DeviceEndpoint endpoint);

  Future<DeviceStatus> updateState(DeviceEndpoint endpoint, LightPatch patch);

  Future<List<ScheduleCommand>> getSchedule(DeviceEndpoint endpoint);

  Future<List<ScheduleCommand>> putSchedule(
    DeviceEndpoint endpoint,
    List<ScheduleCommand> commands,
  );

  Future<void> forgetWifi(DeviceEndpoint endpoint);

  Future<void> uploadFirmware(
    DeviceEndpoint endpoint,
    List<int> bytes, {
    String filename = 'moon-controller.bin',
  });

  void close();
}

class MoonApi implements MoonApiClient {
  MoonApi({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;
  static const Duration _timeout = Duration(seconds: 4);
  static const Map<String, String> _jsonHeaders = {
    'Content-Type': 'application/json; charset=utf-8',
  };

  @override
  Future<DeviceStatus> getStatus(DeviceEndpoint endpoint) async {
    final response = await _guard(
      () => _client.get(endpoint.uri('/api/status')),
    );
    return _parseStatus(_decodeObject(response));
  }

  @override
  Future<DeviceStatus> updateState(
    DeviceEndpoint endpoint,
    LightPatch patch,
  ) async {
    final response = await _guard(
      () => _client.put(
        endpoint.uri('/api/state'),
        headers: _jsonHeaders,
        body: jsonEncode(patch.toJson()),
      ),
    );
    return _parseStatus(_decodeObject(response));
  }

  @override
  Future<List<ScheduleCommand>> getSchedule(DeviceEndpoint endpoint) async {
    final response = await _guard(
      () => _client.get(endpoint.uri('/api/schedule')),
    );
    return _parseCommands(_decodeObject(response));
  }

  @override
  Future<List<ScheduleCommand>> putSchedule(
    DeviceEndpoint endpoint,
    List<ScheduleCommand> commands,
  ) async {
    final response = await _guard(
      () => _client.put(
        endpoint.uri('/api/schedule'),
        headers: _jsonHeaders,
        body: jsonEncode({
          'commands': commands.map((command) => command.toJson()).toList(),
        }),
      ),
    );
    return _parseCommands(_decodeObject(response));
  }

  @override
  Future<void> forgetWifi(DeviceEndpoint endpoint) async {
    final response = await _guard(
      () => _client.post(
        endpoint.uri('/api/wifi/forget'),
        headers: _jsonHeaders,
        body: '{}',
      ),
    );
    final Map<String, dynamic> decoded;
    try {
      decoded = _decodeObject(response);
    } on MoonApiException catch (error) {
      if (error.statusCode == 404) {
        throw const MoonApiException(
          'Эта прошивка лампы пока не умеет забывать Wi‑Fi. Один раз обновите прошивку по USB до v0.2.0.',
          statusCode: 404,
        );
      }
      rethrow;
    }
    if (decoded['ok'] != true) {
      throw const MoonApiException('Луна не подтвердила сброс Wi‑Fi.');
    }
  }

  @override
  Future<void> uploadFirmware(
    DeviceEndpoint endpoint,
    List<int> bytes, {
    String filename = 'moon-controller.bin',
  }) async {
    final request = http.MultipartRequest('POST', endpoint.uri('/api/update'));
    request.files.add(
      http.MultipartFile.fromBytes('firmware', bytes, filename: filename),
    );
    http.StreamedResponse streamed;
    try {
      streamed = await _client
          .send(request)
          .timeout(const Duration(seconds: 60));
    } on TimeoutException {
      throw const MoonApiException(
        'Луна не приняла прошивку вовремя. Не выключайте питание и проверьте статус.',
      );
    } on SocketException {
      // Соединение могло оборваться уже после успешной записи и перезагрузки.
      throw const MoonApiException(
        'Связь с Луной прервалась во время загрузки прошивки. Проверяем, не перезагружается ли она.',
      );
    } on http.ClientException {
      throw const MoonApiException(
        'Соединение с Луной закрылось во время загрузки прошивки. Проверяем, не перезагружается ли она.',
      );
    }

    http.Response response;
    try {
      response = await http.Response.fromStream(streamed)
          .timeout(const Duration(seconds: 10));
    } on Object {
      throw const MoonApiException(
        'Связь с Луной прервалась после отправки прошивки. Проверяем перезагрузку.',
      );
    }
    final Map<String, dynamic> decoded;
    try {
      decoded = _decodeObject(response);
    } on MoonApiException catch (error) {
      if (error.statusCode == 404) {
        throw const MoonApiException(
          'В лампе старая прошивка без OTA. Один раз обновите её по USB до v0.2.0 — после этого заработают обновления из приложения.',
          statusCode: 404,
        );
      }
      rethrow;
    }
    if (decoded['ok'] != true) {
      throw const MoonApiException('Луна не приняла прошивку.');
    }
  }

  Future<http.Response> _guard(Future<http.Response> Function() request) async {
    try {
      return await request().timeout(_timeout);
    } on TimeoutException {
      throw const MoonApiException(
        'Луна не ответила вовремя. Проверьте Wi-Fi и адрес светильника.',
      );
    } on SocketException {
      throw const MoonApiException(
        'Нет связи с Луной. Телефон и светильник должны быть в одной Wi-Fi сети.',
      );
    } on http.ClientException {
      throw const MoonApiException(
        'Нет связи с Луной. Проверьте, что светильник включён и находится в вашей Wi-Fi сети.',
      );
    }
  }

  Map<String, dynamic> _decodeObject(http.Response response) {
    dynamic decoded;
    try {
      decoded = jsonDecode(utf8.decode(response.bodyBytes));
    } on Object {
      throw MoonApiException(
        'Луна прислала некорректный ответ (HTTP ${response.statusCode}).',
        statusCode: response.statusCode,
      );
    }
    if (decoded is! Map<String, dynamic>) {
      throw MoonApiException(
        'Луна прислала ответ неожиданного формата (HTTP ${response.statusCode}).',
        statusCode: response.statusCode,
      );
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw MoonApiException(
        _serverErrorMessage(decoded['error'], response.statusCode),
        statusCode: response.statusCode,
      );
    }
    return decoded;
  }

  DeviceStatus _parseStatus(Map<String, dynamic> json) {
    try {
      return DeviceStatus.fromJson(json);
    } on FormatException catch (error) {
      throw MoonApiException(
        'Ответ светильника не похож на данные этой прошивки (${error.message}).',
      );
    }
  }

  List<ScheduleCommand> _parseCommands(Map<String, dynamic> json) {
    final raw = json['commands'];
    if (raw is! List) {
      throw const MoonApiException('В ответе Луны нет списка команд.');
    }
    try {
      return raw
          .map((item) => ScheduleCommand.fromJson(item as Map<String, dynamic>))
          .toList(growable: false);
    } on Object {
      throw const MoonApiException(
        'Луна прислала команды расписания в неизвестном формате.',
      );
    }
  }

  String _serverErrorMessage(Object? code, int statusCode) {
    switch (code) {
      case 'storage_write_failed':
        return 'Луна не смогла сохранить настройки во встроенной памяти.';
      case 'too_many_commands':
        return 'Слишком много команд: максимум $kMaxCommands.';
      case 'command_changes_nothing':
        return 'Команда не меняет ни одного параметра.';
      case 'duplicate_command_id':
        return 'В расписании уже есть команда с таким идентификатором.';
      case 'unknown_mode':
      case 'unknown_palette':
      case 'unknown_command_mode':
      case 'unknown_command_palette':
        return 'Прошивка не знает такой режим или палитру. Проверьте версию приложения и прошивки.';
      case 'invalid_power':
      case 'invalid_palette':
      case 'invalid_color':
      case 'color_out_of_range':
      case 'color_requires_custom_palette':
      case 'invalid_color2':
      case 'color2_out_of_range':
      case 'invalid_color3':
      case 'color3_out_of_range':
      case 'color2_requires_gradient_palette':
      case 'color3_requires_custom3_palette':
      case 'invalid_command_color':
      case 'command_color_requires_custom_palette':
      case 'command_custom_color_required':
        return 'Луна отклонила цвет. Выберите пользовательский цвет через палитру «Свой цвет».';
      case 'invalid_positions':
      case 'positions_out_of_range':
      case 'positions_require_gradient_palette':
        return 'Позиции градиента должны быть тремя числами 0..255 вокруг кольца.';
      case 'duplicate_gradient_positions':
        return 'Расположение цветов не должно совпадать: выберите разные позиции.';
      case 'invalid_current_limit':
      case 'current_limit_out_of_range':
        return 'Лимит тока должен быть от 100 до 5000 мА.';
      case 'invalid_command_power':
      case 'invalid_command_mode':
      case 'invalid_command_palette':
      case 'brightness_out_of_range':
      case 'speed_out_of_range':
      case 'command_value_out_of_range':
      case 'invalid_command_required_fields':
      case 'invalid_command_brightness':
      case 'invalid_command_speed':
      case 'invalid_command':
      case 'command_must_be_object':
      case 'expected_object_with_commands_array':
        return 'Луна отклонила настройки. Проверьте время, дни и параметры команды.';
      case 'no_supported_fields':
        return 'В команде изменения нет ни одного известного параметра.';
      case 'update_failed':
        return 'Луна не смогла принять прошивку. Файл не записан, свет вернётся автоматически.';
      case 'no_update_data':
        return 'Файл прошивки не передан.';
      case 'update_in_progress':
        return 'Луна уже занята обновлением или другим действием. Повторите позже.';
      case 'update_too_large':
        return 'Файл прошивки слишком большой для раздела обновления.';
      default:
        return 'Луна вернула ошибку $statusCode'
            '${code is String ? ': $code' : ''}.';
    }
  }

  @override
  void close() => _client.close();
}
