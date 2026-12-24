import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:moon_app/models.dart';
import 'package:moon_app/moon_catalog.dart';

import 'support/fakes.dart';

void main() {
  group('каталог', () {
    test('16 эффектов и 14 палитр с уникальными id', () {
      expect(kEffects, hasLength(16));
      expect(kPalettes, hasLength(14));
      expect(kEffects.map((e) => e.id).toSet(), hasLength(16));
      expect(kPalettes.map((p) => p.id).toSet(), hasLength(14));
      expect(isKnownEffect('solid'), isTrue);
      expect(isKnownEffect('plasma'), isTrue);
      expect(isKnownEffect('nope'), isFalse);
      expect(isKnownPalette('prism'), isTrue);
      expect(isKnownPalette('nope'), isFalse);
      expect(effectFor('unknown').id, 'breathe');
      expect(paletteFor('unknown').id, 'amber');
      for (final palette in kPalettes) {
        expect(palette.colors.length, inInclusiveRange(3, 7));
      }
    });
  });

  group('форматирование времени и дней', () {
    test('минуты от полуночи', () {
      expect(formatMinutes(0), '00:00');
      expect(formatMinutes(539), '08:59');
      expect(formatMinutes(540), '09:00');
      expect(formatMinutes(1439), '23:59');
    });

    test('маски дней недели', () {
      expect(daysMaskLabel(0), 'Дни не выбраны');
      expect(daysMaskLabel(kAllDaysMask), 'Ежедневно');
      expect(daysMaskLabel(0x1f), 'По будням');
      expect(daysMaskLabel(0x60), 'По выходным');
      expect(daysMaskLabel(1), 'Понедельник');
      expect(daysMaskLabel(1 | (1 << 2) | (1 << 4)), 'Пн, Ср, Пт');
    });
  });

  group('ScheduleCommand', () {
    test('разбор полной и частичной команды', () {
      final full = ScheduleCommand.fromJson({
        'id': 7,
        'minuteOfDay': 540,
        'daysMask': 31,
        'enabled': true,
        'power': false,
        'mode': 'breathe',
        'brightness': 35,
        'palette': 'ocean',
        'speed': 40,
      });
      expect(full.id, 7);
      expect(full.timeLabel, '09:00');
      expect(full.daysLabel, 'По будням');
      expect(full.power, isFalse);
      expect(full.mode, 'breathe');
      expect(full.brightness, 35);
      expect(full.palette, 'ocean');
      expect(full.speed, 40);
      expect(full.isValid, isTrue);
      expect(full.toJson().keys, containsAll(['id', 'power', 'mode', 'speed']));

      final partial = ScheduleCommand.fromJson({
        'id': 8,
        'minuteOfDay': 1380,
        'daysMask': 127,
        'enabled': false,
        'brightness': 20,
      });
      expect(partial.power, isNull);
      expect(partial.mode, isNull);
      expect(partial.palette, isNull);
      expect(partial.speed, isNull);
      expect(partial.isValid, isTrue);
      expect(partial.toJson().containsKey('power'), isFalse);
      expect(partial.toJson()['brightness'], 20);
      expect(partial.enabled, isFalse);
      expect(partial.changeLabels, ['Яркость 20%']);
      expect(partial.appliesAt(0, 1380), isFalse);
    });

    test('конструктор и сериализация по умолчанию ничего не меняют', () {
      const command = ScheduleCommand(
        id: 1,
        minuteOfDay: 540,
        daysMask: kAllDaysMask,
        enabled: true,
      );
      expect(command.changesAnything, isFalse);
      expect(command.validationError, contains('хотя бы один параметр'));
      expect(command.summaryLabel, isEmpty);
      expect(command.toJson().keys, [
        'id',
        'minuteOfDay',
        'daysMask',
        'enabled',
      ]);
    });

    test('валидация диапазонов и неизвестных идентификаторов', () {
      ScheduleCommand base({
        int id = 1,
        int minute = 540,
        int days = 127,
        bool enabled = true,
        bool? power,
        String? mode,
        int? brightness,
        String? palette,
        int? speed,
      }) {
        return ScheduleCommand(
          id: id,
          minuteOfDay: minute,
          daysMask: days,
          enabled: enabled,
          power: power,
          mode: mode,
          brightness: brightness,
          palette: palette,
          speed: speed,
        );
      }

      expect(base(power: true).isValid, isTrue);
      expect(base(power: false).isValid, isTrue);
      expect(base(mode: 'confetti').isValid, isTrue);
      expect(base(brightness: 1).isValid, isTrue);
      expect(base(brightness: 100).isValid, isTrue);
      expect(base(speed: 1).isValid, isTrue);
      expect(base(id: 0).validationError, isNotNull);
      expect(base(id: 65536).validationError, isNotNull);
      expect(base(minute: -1).validationError, isNotNull);
      expect(base(minute: 1440).validationError, isNotNull);
      expect(base(days: 0).validationError, isNotNull);
      expect(base(days: 128).validationError, isNotNull);
      expect(base(brightness: 0).validationError, contains('Яркость'));
      expect(base(brightness: 101).validationError, contains('Яркость'));
      expect(base(speed: 0).validationError, contains('Скорость'));
      expect(base(speed: 101).validationError, contains('Скорость'));
      expect(base(mode: 'disco').validationError, contains('режим'));
      expect(base(palette: 'neon').validationError, contains('палитра'));
      expect(base(enabled: false, power: true).isValid, isTrue);
    });

    test('JSON round-trip и равенство', () {
      const command = ScheduleCommand(
        id: 42,
        minuteOfDay: 0,
        daysMask: 0x55,
        enabled: true,
        power: true,
        brightness: 100,
        mode: 'stars',
        palette: 'moonlight',
        speed: 1,
      );
      final copy = ScheduleCommand.fromJson(
        jsonDecode(jsonEncode(command.toJson())) as Map<String, dynamic>,
      );
      expect(copy, command);
      expect(copy.hashCode, command.hashCode);
      expect(command.changeLabels, [
        'Включить свет',
        'Яркость 100%',
        'Звёздная пыль',
        'Палитра «Лунный свет»',
        'Скорость 1%',
      ]);
      expect(command.summaryLabel, contains('Включить свет'));
      expect(command.appliesAt(0, 0), isTrue);
      expect(command.appliesAt(1, 0), isFalse);
      expect(command.appliesAt(0, 1), isFalse);
    });

    test('обязательные поля и типы проверяются при разборе', () {
      Map<String, dynamic> valid() => {
        'id': 1,
        'minuteOfDay': 540,
        'daysMask': 127,
        'enabled': true,
      };
      expect(() => ScheduleCommand.fromJson({}), throwsFormatException);
      final wrongEnabled = valid()..['enabled'] = 'yes';
      expect(
        () => ScheduleCommand.fromJson(wrongEnabled),
        throwsFormatException,
      );
      final wrongPower = valid()..['power'] = 'yes';
      expect(() => ScheduleCommand.fromJson(wrongPower), throwsFormatException);
      final wrongBrightness = valid()..['brightness'] = '50';
      expect(
        () => ScheduleCommand.fromJson(wrongBrightness),
        throwsFormatException,
      );
      final wrongSpeed = valid()..['speed'] = 50.5;
      expect(() => ScheduleCommand.fromJson(wrongSpeed), throwsFormatException);
    });
  });

  group('LightPatch', () {
    test('передаёт только изменяемые поля', () {
      const patch = LightPatch(power: true, brightness: 42, palette: 'ocean');
      expect(patch.isEmpty, isFalse);
      expect(patch.toJson(), {
        'power': true,
        'brightness': 42,
        'palette': 'ocean',
      });
      expect(const LightPatch().isEmpty, isTrue);
      expect(const LightPatch().toJson(), isEmpty);
    });
  });

  group('DeviceEndpoint', () {
    test('разбор адресов', () {
      expect(
        DeviceEndpoint.tryParse('192.168.1.42'),
        const DeviceEndpoint('192.168.1.42'),
      );
      expect(
        DeviceEndpoint.tryParse(' http://moonlamp.local/ '),
        const DeviceEndpoint('moonlamp.local'),
      );
      expect(
        DeviceEndpoint.tryParse('192.168.4.1:8080'),
        const DeviceEndpoint('192.168.4.1', port: 8080),
      );
      expect(DeviceEndpoint.tryParse(''), isNull);
      expect(DeviceEndpoint.tryParse('https://example.com'), isNull);
      expect(DeviceEndpoint.tryParse('999.1.1.1'), isNull);
      expect(DeviceEndpoint.tryParse('1.2.3'), isNull);
      expect(DeviceEndpoint.tryParse('bad host'), isNull);
      expect(
        DeviceEndpoint.tryParse('moonlamp.local').toString(),
        'moonlamp.local',
      );
      expect(
        const DeviceEndpoint('moonlamp.local').uri('/api/status').toString(),
        'http://moonlamp.local/api/status',
      );
    });

    test('JSON round-trip', () {
      expect(
        DeviceEndpoint.fromJson({'host': 'moonlamp.local', 'port': 80}),
        const DeviceEndpoint('moonlamp.local'),
      );
      expect(DeviceEndpoint.fromJson({'host': '', 'port': 80}), isNull);
      expect(DeviceEndpoint.fromJson({'host': 'x', 'port': 70000}), isNull);
    });
  });

  group('DeviceStatus', () {
    test('разбор ответа прошивки', () {
      final status = DeviceStatus.fromJson(statusJson());
      expect(status.device, 'moonlamp');
      expect(status.power, isTrue);
      expect(status.brightness, 60);
      expect(status.temperature, 22.6);
      expect(status.temperatureValid, isTrue);
      expect(status.temperatureLabel, '22,6 °C');
      expect(status.temperatureShort, '22,6°');
      expect(status.ledCount, 82);
      expect(status.currentMinuteOfDay, 540);
      expect(status.clockLabel, '09:00');
      expect(status.dateLabel, '22.12.2026');
      expect(status.thermalLimited, isFalse);
      expect(status.connectionLabel, 'В сети');
      expect(status.signalLabel, 'Отличный сигнал');
      expect(status.withCommandsCount(5).commandsCount, 5);
      expect(status.commandsCount, 1);
    });

    test('нет датчика и режим точки настройки', () {
      final json = statusJson()
        ..['temperature'] = null
        ..['temperatureValid'] = false
        ..['connected'] = false
        ..['portalActive'] = true
        ..['wifiMode'] = 'setup'
        ..['apSsid'] = 'MoonLamp-Setup'
        ..['ip'] = '192.168.4.1';
      final status = DeviceStatus.fromJson(json);
      expect(status.temperature, isNull);
      expect(status.temperatureValid, isFalse);
      expect(status.temperatureLabel, 'Нет данных');
      expect(status.temperatureShort, '—');
      expect(status.connectionLabel, 'Точка настройки');
      expect(status.signalLabel, 'Нет домашней сети');
    });

    test('комнатный датчик — только показание; проверка диапазонов ответа', () {
      final room = makeStatus(
        brightness: 80,
        temperature: 23.4,
        outputOn: true,
        effectiveBrightness: 80,
      );
      expect(room.ledCount, 82);
      expect(room.effectiveBrightness, 80);
      expect(room.outputOn, isTrue);
      expect(room.temperatureLabel, '23,4 °C');
      final wrongDevice = statusJson()..['device'] = 'torcher';
      expect(() => DeviceStatus.fromJson(wrongDevice), throwsFormatException);
      final missing = statusJson()..remove('temperature');
      final fallback = DeviceStatus.fromJson(missing);
      expect(fallback.temperatureValid, isTrue);
      expect(fallback.temperature, isNull);
      final wrongType = statusJson()..['power'] = 'on';
      expect(() => DeviceStatus.fromJson(wrongType), throwsFormatException);
      final zeroBrightness = statusJson()..['brightness'] = 0;
      expect(
        () => DeviceStatus.fromJson(zeroBrightness),
        throwsFormatException,
      );
      final wrongTemperature = statusJson()..['temperature'] = 'hot';
      // Нечисловая температура трактуется как отсутствие показания, но
      // temperatureValid остаётся ответом прошивки.
      final parsed = DeviceStatus.fromJson(wrongTemperature);
      expect(parsed.temperature, isNull);
    });
  });

  group('DiscoveredDevice', () {
    test('принимает только ответ moonlamp', () {
      final bytes = utf8.encode(
        '{"device":"moonlamp","hostname":"moonlamp","ip":"192.168.1.42","port":80,"version":"0.1.0"}',
      );
      final found = DiscoveredDevice.tryParsePacket(bytes);
      expect(found, isNotNull);
      expect(found!.endpoint, const DeviceEndpoint('192.168.1.42'));
      expect(found.version, '0.1.0');
      expect(
        DiscoveredDevice.tryParsePacket(
          utf8.encode('{"device":"torcher","ip":"192.168.1.42","port":80}'),
        ),
        isNull,
      );
      expect(DiscoveredDevice.tryParsePacket(utf8.encode('not json')), isNull);
      expect(DiscoveredDevice.tryParsePacket(utf8.encode('[]')), isNull);
    });
  });
}
