import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:moon_app/models.dart';
import 'package:moon_app/moon_api.dart';

import 'support/fakes.dart';

http.Response _jsonResponse(Object body, {int status = 200}) {
  return http.Response.bytes(
    utf8.encode(jsonEncode(body)),
    status,
    headers: const {'content-type': 'application/json; charset=utf-8'},
  );
}

void main() {
  test('getStatus читает и разбирает /api/status', () async {
    late http.Request captured;
    final api = MoonApi(
      client: MockClient((request) async {
        captured = request;
        return _jsonResponse(statusJson());
      }),
    );
    final status = await api.getStatus(const DeviceEndpoint('192.168.1.42'));
    expect(captured.method, 'GET');
    expect(captured.url.toString(), 'http://192.168.1.42/api/status');
    expect(status.brightness, 60);
    expect(status.mode, 'breathe');
    api.close();
  });

  test(
    'updateState отправляет частичное изменение и разбирает ответ',
    () async {
      late http.Request captured;
      final api = MoonApi(
        client: MockClient((request) async {
          captured = request;
          final responseJson = statusJson()
            ..['brightness'] = 42
            ..['palette'] = 'ocean';
          return _jsonResponse(responseJson);
        }),
      );
      final status = await api.updateState(
        const DeviceEndpoint('moonlamp.local'),
        const LightPatch(brightness: 42, palette: 'ocean'),
      );
      expect(captured.method, 'PUT');
      expect(captured.url.toString(), 'http://moonlamp.local/api/state');
      expect(captured.headers['content-type'], contains('application/json'));
      expect(jsonDecode(captured.body), {'brightness': 42, 'palette': 'ocean'});
      expect(status.brightness, 42);
      expect(status.palette, 'ocean');
      api.close();
    },
  );

  test(
    'getSchedule разбирает команды и сохраняет необязательные поля',
    () async {
      final api = MoonApi(
        client: MockClient((request) async {
          expect(request.method, 'GET');
          expect(request.url.path, '/api/schedule');
          return _jsonResponse({
            'ok': true,
            'commands': [
              {
                'id': 3,
                'minuteOfDay': 540,
                'daysMask': 31,
                'enabled': true,
                'brightness': 30,
              },
              {'id': 4, 'minuteOfDay': 1380, 'power': false, 'mode': 'stars'},
              {
                'id': 5,
                'minuteOfDay': 1201,
                'palette': 'custom',
                'color': 0x3366CC,
                'daysMask': 127,
                'enabled': true,
              },
            ],
          });
        }),
      );
      final commands = await api.getSchedule(
        const DeviceEndpoint('192.168.1.42'),
      );
      expect(commands, hasLength(3));
      expect(commands.first.brightness, 30);
      expect(commands.first.power, isNull);
      expect(commands[1].palette, isNull);
      expect(commands.last.palette, 'custom');
      expect(commands.last.color, 0x3366CC);
      expect(commands.last.minuteOfDay, 1201);
      api.close();
    },
  );

  test(
    'putSchedule отправляет полный список и не включает null-поля',
    () async {
      late http.Request captured;
      const commands = [
        ScheduleCommand(id: 1, minuteOfDay: 540, brightness: 25),
        ScheduleCommand(id: 2, minuteOfDay: 1380, power: false),
        ScheduleCommand(
          id: 3,
          minuteOfDay: 61,
          palette: 'custom',
          color: 0x3366CC,
        ),
      ];
      final api = MoonApi(
        client: MockClient((request) async {
          captured = request;
          return _jsonResponse({
            'ok': true,
            'commands': commands.map((c) => c.toJson()).toList(),
          });
        }),
      );
      final saved = await api.putSchedule(
        const DeviceEndpoint('192.168.1.42'),
        commands,
      );
      expect(captured.method, 'PUT');
      expect(captured.url.path, '/api/schedule');
      final body = jsonDecode(captured.body) as Map<String, dynamic>;
      final list = body['commands'] as List<dynamic>;
      expect(list, hasLength(3));
      final first = list.first as Map<String, dynamic>;
      expect(first.keys, ['id', 'minuteOfDay', 'brightness']);
      expect(first['brightness'], 25);
      final second = list[1] as Map<String, dynamic>;
      expect(second.containsKey('brightness'), isFalse);
      expect(second['power'], isFalse);
      final third = list[2] as Map<String, dynamic>;
      expect(third['palette'], 'custom');
      expect(third['color'], 0x3366CC);
      expect(third.containsKey('daysMask'), isFalse);
      expect(saved, commands);
      api.close();
    },
  );

  test('ошибки сервера переводятся в понятные сообщения', () async {
    Future<MoonApiException> errorFor(Object code, [int status = 400]) async {
      final api = MoonApi(
        client: MockClient(
          (_) async =>
              _jsonResponse({'ok': false, 'error': code}, status: status),
        ),
      );
      try {
        await api.getStatus(const DeviceEndpoint('192.168.1.42'));
        fail('Ожидалась ошибка');
      } on MoonApiException catch (error) {
        expect(error.statusCode, status);
        return error;
      }
    }

    expect(
      (await errorFor('storage_write_failed', 500)).message,
      contains('встроенной памяти'),
    );
    expect(
      (await errorFor('too_many_commands')).message,
      contains('$kMaxCommands'),
    );
    expect(
      (await errorFor('unknown_command_mode')).message,
      contains('режим или палитру'),
    );
    expect(
      (await errorFor('command_changes_nothing')).message,
      contains('не меняет'),
    );
    expect(
      (await errorFor('something_new', 418)).message,
      contains('something_new'),
    );
  });

  test(
    'некорректный JSON и неожиданный формат дают MoonApiException',
    () async {
      final badJson = MoonApi(
        client: MockClient((_) async => http.Response('not json', 200)),
      );
      await expectLater(
        badJson.getStatus(const DeviceEndpoint('192.168.1.42')),
        throwsA(
          isA<MoonApiException>().having(
            (e) => e.message,
            'message',
            contains('некорректный ответ'),
          ),
        ),
      );
      final listResponse = MoonApi(
        client: MockClient((_) async => _jsonResponse([1, 2, 3])),
      );
      await expectLater(
        listResponse.getSchedule(const DeviceEndpoint('192.168.1.42')),
        throwsA(
          isA<MoonApiException>().having(
            (e) => e.message,
            'message',
            contains('неожиданного формата'),
          ),
        ),
      );
      final torcher = statusJson()..['device'] = 'torcher';
      final wrongFirmware = MoonApi(
        client: MockClient((_) async => _jsonResponse(torcher)),
      );
      await expectLater(
        wrongFirmware.getStatus(const DeviceEndpoint('192.168.1.42')),
        throwsA(
          isA<MoonApiException>().having(
            (e) => e.message,
            'message',
            contains('не похож'),
          ),
        ),
      );
      final badSchedule = MoonApi(
        client: MockClient(
          (_) async => _jsonResponse({
            'ok': true,
            'commands': [
              {'id': 'x'},
            ],
          }),
        ),
      );
      await expectLater(
        badSchedule.getSchedule(const DeviceEndpoint('192.168.1.42')),
        throwsA(
          isA<MoonApiException>().having(
            (e) => e.message,
            'message',
            contains('неизвестном формате'),
          ),
        ),
      );
    },
  );

  test('сетевые ошибки Guard возвращают понятный текст', () async {
    final api = MoonApi(
      client: MockClient((_) async => throw http.ClientException('boom')),
    );
    await expectLater(
      api.getStatus(const DeviceEndpoint('192.168.1.42')),
      throwsA(
        isA<MoonApiException>().having(
          (e) => e.message,
          'message',
          contains('Нет связи с Луной'),
        ),
      ),
    );
    api.close();
  });

  test('forgetWifi отправляет POST /api/wifi/forget и проверяет ok', () async {
    late http.Request captured;
    final api = MoonApi(
      client: MockClient((request) async {
        captured = request;
        return _jsonResponse({'ok': true, 'forgetScheduled': true});
      }),
    );
    await api.forgetWifi(const DeviceEndpoint('192.168.1.42'));
    expect(captured.method, 'POST');
    expect(captured.url.path, '/api/wifi/forget');
    expect(jsonDecode(captured.body), isEmpty);
    api.close();

    final refused = MoonApi(
      client: MockClient(
        (_) async => _jsonResponse({
          'ok': false,
          'error': 'update_in_progress',
        }, status: 409),
      ),
    );
    await expectLater(
      refused.forgetWifi(const DeviceEndpoint('192.168.1.42')),
      throwsA(
        isA<MoonApiException>().having(
          (e) => e.message,
          'message',
          contains('уже занята'),
        ),
      ),
    );
  });

  test(
    'uploadFirmware отправляет multipart-поле firmware и разбирает успех',
    () async {
      late http.Request captured;
      final api = MoonApi(
        client: MockClient((request) async {
          captured = request;
          return _jsonResponse({'ok': true, 'restarting': true, 'bytes': 4});
        }),
      );
      final bytes = [0xE9, 0x01, 0x02, 0x03];
      await api.uploadFirmware(
        const DeviceEndpoint('192.168.1.42'),
        bytes,
        filename: 'moon-controller-0.2.0.bin',
      );
      expect(captured.method, 'POST');
      expect(captured.url.path, '/api/update');
      expect(
        captured.headers['content-type'],
        contains('multipart/form-data; boundary='),
      );
      final body = latin1.decode(captured.bodyBytes);
      expect(body, contains('name="firmware"'));
      expect(body, contains('filename="moon-controller-0.2.0.bin"'));
      expect(body.codeUnits.contains(0xE9), isTrue);
      expect(body, contains('name="firmware"'));
      api.close();
    },
  );

  test(
    'ошибка прошивки от лампы переводится в понятное сообщение с кодом',
    () async {
      final api = MoonApi(
        client: MockClient(
          (_) async => _jsonResponse({
            'ok': false,
            'error': 'update_failed',
            'detail': 'flash write failed',
          }, status: 500),
        ),
      );
      await expectLater(
        api.uploadFirmware(const DeviceEndpoint('192.168.1.42'), [1, 2, 3]),
        throwsA(
          isA<MoonApiException>()
              .having((e) => e.statusCode, 'statusCode', 500)
              .having(
                (e) => e.message,
                'message',
                contains('не смогла принять прошивку'),
              ),
        ),
      );
      api.close();
    },
  );

  test('старая прошивка без OTA и забывания Wi-Fi подсказывает один раз обновиться по USB', () async {
    final api = MoonApi(
      client: MockClient(
        (_) async =>
            _jsonResponse({'ok': false, 'error': 'not_found'}, status: 404),
      ),
    );
    await expectLater(
      api.uploadFirmware(const DeviceEndpoint('192.168.1.42'), [1, 2, 3]),
      throwsA(
        isA<MoonApiException>()
            .having((e) => e.statusCode, 'statusCode', 404)
            .having(
              (e) => e.message,
              'message',
              contains('старая прошивка без OTA'),
            ),
      ),
    );
    await expectLater(
      api.forgetWifi(const DeviceEndpoint('192.168.1.42')),
      throwsA(
        isA<MoonApiException>()
            .having((e) => e.statusCode, 'statusCode', 404)
            .having((e) => e.message, 'message', contains('по USB до v0.2.0')),
      ),
    );
    api.close();
  });

  test(
    'updateState передаёт пользовательский цвет и лимит потребления',
    () async {
      late http.Request captured;
      final api = MoonApi(
        client: MockClient((request) async {
          captured = request;
          return _jsonResponse(
            statusJson()
              ..['palette'] = 'custom'
              ..['color'] = 0x3366CC
              ..['currentLimitMa'] = 2500
              ..['powerLimited'] = true,
          );
        }),
      );
      final status = await api.updateState(
        const DeviceEndpoint('192.168.1.42'),
        const LightPatch(
          palette: 'custom',
          color: 0x3366CC,
          currentLimitMa: 2500,
        ),
      );
      expect(captured.method, 'PUT');
      expect(captured.url.path, '/api/state');
      expect(jsonDecode(captured.body), {
        'palette': 'custom',
        'color': 0x3366CC,
        'currentLimitMa': 2500,
      });
      expect(status.palette, 'custom');
      expect(status.customColor, 0x3366CC);
      expect(status.currentLimitMa, 2500);
      expect(status.powerLimited, isTrue);
      api.close();
    },
  );
}
