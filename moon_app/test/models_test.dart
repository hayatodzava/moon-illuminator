import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moon_app/models.dart';
import 'package:moon_app/moon_catalog.dart';

import 'support/fakes.dart';

void main() {
  group('каталог и пользовательский цвет', () {
    test('17 эффектов, 14 встроенных палитр и виртуальная custom', () {
      expect(kEffects, hasLength(17));
      expect(kPalettes, hasLength(14));
      expect(kEffects.map((e) => e.id).toSet(), hasLength(17));
      expect(kPalettes.map((p) => p.id).toSet(), hasLength(14));
      expect(isKnownEffect('solid'), isTrue);
      expect(isKnownEffect('clock'), isTrue);
      expect(effectFor('clock').title, 'Часы');
      expect(kEffects.last.id, 'clock');
      expect(isKnownEffect('nope'), isFalse);
      expect(isKnownPalette('prism'), isTrue);
      expect(isKnownPalette('custom'), isTrue);
      expect(isKnownPalette('nope'), isFalse);
      expect(effectFor('unknown').id, 'breathe');
      expect(paletteFor('unknown').id, 'amber');
      expect(paletteFor('custom').id, 'custom');
      for (final palette in kPalettes) {
        expect(palette.colors.length, inInclusiveRange(3, 7));
      }
    });

    test('customPaletteForRgb повторяет формулу прошивки и HEX', () {
      // «Свой цвет» — ровно один сплошной цвет, без светлого блика.
      final palette = customPaletteForRgb(0x3366CC);
      expect(palette.id, 'custom');
      expect(palette.title, 'Свой цвет');
      expect(palette.colors, [const Color(0xFF3366CC)]);
      expect(palette.positions, isNull);
      for (final pos in [0.0, 0.13, 0.25, 0.5, 0.999, 1.0]) {
        expect(samplePaletteDef(palette, pos), const Color(0xFF3366CC));
      }
      final gradient = paletteGradient(palette);
      final gradientColors = (gradient as LinearGradient).colors;
      expect(gradientColors, everyElement(const Color(0xFF3366CC)));
      expect(customPaletteForRgb(0).colors, [const Color(0xFF000000)]);
      expect(colorToHex(0x12ABEF), '#12ABEF');
      expect(colorToHex(0), '#000000');
      expect(paletteForStatus('custom', 0x3366CC).colors, [
        const Color(0xFF3366CC),
      ]);
      expect(paletteForStatus('ocean', 0x3366CC).id, 'ocean');
      expect(isKnownPalette('custom2'), isTrue);
      expect(isKnownPalette('custom3'), isTrue);
      expect(paletteFor('custom2').title, 'Свой двойной градиент');
      expect(paletteFor('custom3').title, 'Свой тройной градиент');
    });

    test('двойной градиент: два цвета, позиции по кольцу и замыкание', () {
      final palette = customGradientPalette(
        id: 'custom2',
        color1: 0xFF0000,
        color2: 0x0000FF,
        positions: const [0, 128, 192],
      );
      expect(palette.title, 'Свой двойной градиент');
      expect(palette.positions, [0, 128]);
      expect(palette.colors, [
        const Color(0xFFFF0000),
        const Color(0xFF0000FF),
      ]);
      expect(samplePaletteDef(palette, 0), const Color(0xFFFF0000));
      expect(samplePaletteDef(palette, 128 / 256), const Color(0xFF0000FF));
      expect(samplePaletteDef(palette, 0.25), const Color(0xFF800080));
      expect(samplePaletteDef(palette, 0.75), const Color(0xFF800080));
      expect(
        (samplePaletteDef(palette, 0.9999).r * 255).round(),
        greaterThanOrEqualTo(253),
      );
      // Переставленные цвета сортируются по позициям.
      final reordered = customGradientPalette(
        id: 'custom2',
        color1: 0x00FF00,
        color2: 0xFF0000,
        positions: const [200, 20, 192],
      );
      expect(reordered.positions, [20, 200]);
      expect(reordered.colors, [
        const Color(0xFFFF0000),
        const Color(0xFF00FF00),
      ]);
      expect(samplePaletteDef(reordered, 20 / 256), const Color(0xFFFF0000));
      expect(samplePaletteDef(reordered, 200 / 256), const Color(0xFF00FF00));
      // Превью-градиент всегда содержит 33 цвета, даже для двух опорных.
      expect(
        (paletteGradient(palette) as LinearGradient).colors,
        hasLength(33),
      );
    });

    test(
      'тройной градиент: три цвета в произвольных точках и плавный стык',
      () {
        final palette = customGradientPalette(
          id: 'custom3',
          color1: 0xFF0000,
          color2: 0x00FF00,
          color3: 0x0000FF,
          positions: const [20, 100, 180],
        );
        expect(palette.title, 'Свой тройной градиент');
        expect(palette.positions, [20, 100, 180]);
        expect(samplePaletteDef(palette, 20 / 256), const Color(0xFFFF0000));
        expect(samplePaletteDef(palette, 100 / 256), const Color(0xFF00FF00));
        expect(samplePaletteDef(palette, 180 / 256), const Color(0xFF0000FF));
        expect(samplePaletteDef(palette, 60 / 256), const Color(0xFF808000));
        expect(samplePaletteDef(palette, 140 / 256), const Color(0xFF008080));
        final wrap = samplePaletteDef(palette, 220 / 256);
        expect(wrap.g, 0);
        expect(wrap.r, greaterThan(0));
        expect(wrap.b, greaterThan(0));
        final nearOne = samplePaletteDef(palette, 0.9999);
        final zero = samplePaletteDef(palette, 0);
        expect(
          ((nearOne.r - zero.r) * 255).abs().round(),
          lessThanOrEqualTo(3),
        );
        expect(
          ((nearOne.g - zero.g) * 255).abs().round(),
          lessThanOrEqualTo(3),
        );
        expect(
          ((nearOne.b - zero.b) * 255).abs().round(),
          lessThanOrEqualTo(3),
        );
        final unsorted = customGradientPalette(
          id: 'custom3',
          color1: 0x0000FF,
          color2: 0xFF0000,
          color3: 0x00FF00,
          positions: const [180, 20, 100],
        );
        expect(unsorted.positions, [20, 100, 180]);
        expect(unsorted.colors, [
          const Color(0xFFFF0000),
          const Color(0xFF00FF00),
          const Color(0xFF0000FF),
        ]);
        expect(gradientPositionDegrees(0), '0°');
        expect(gradientPositionDegrees(128), '180°');
        expect(gradientPositionDegrees(255), '359°');
      },
    );
  });

  group('время и шаг шкалы 5 минут', () {
    test('formatMinutes', () {
      expect(formatMinutes(0), '00:00');
      expect(formatMinutes(539), '08:59');
      expect(formatMinutes(540), '09:00');
      expect(formatMinutes(1439), '23:59');
    });

    test(
      'команда 20:01 попадает в шаг 20:00–20:04, последний шаг 23:55–23:59',
      () {
        expect(kScheduleStepsPerDay, 288);
        expect(scheduleStepForMinute(0), 0);
        expect(scheduleStepForMinute(4), 0);
        expect(scheduleStepForMinute(5), 1);
        expect(scheduleStepForMinute(20 * 60 + 1), 240);
        expect(formatScheduleStepRange(240), '20:00–20:04');
        expect(scheduleStepForMinute(20 * 60 + 4), 240);
        expect(scheduleStepForMinute(20 * 60 + 5), 241);
        expect(formatScheduleStepRange(241), '20:05–20:09');
        expect(scheduleStepForMinute(540), 108);
        expect(formatScheduleStepRange(108), '09:00–09:04');
        expect(scheduleStepForMinute(570), 114);
        expect(formatScheduleStepRange(114), '09:30–09:34');
        expect(scheduleStepForMinute(1435), 287);
        expect(scheduleStepForMinute(1439), 287);
        expect(formatScheduleStepRange(287), '23:55–23:59');
        expect(scheduleStepEndMinute(287), 1439);
        expect(scheduleStepStartMinute(999), 1435);
        expect(scheduleStepForMinute(-10), 0);
      },
    );
  });

  group('ScheduleCommand', () {
    test('разбор полной команды и игнорирование старых дней недели', () {
      final full = ScheduleCommand.fromJson({
        'id': 7,
        'minuteOfDay': 20 * 60 + 1,
        'daysMask': 31,
        'enabled': false,
        'power': false,
        'mode': 'breathe',
        'brightness': 35,
        'palette': 'custom',
        'color': 0x3366CC,
        'speed': 40,
      });
      expect(full.id, 7);
      expect(full.timeLabel, '20:01');
      expect(full.power, isFalse);
      expect(full.mode, 'breathe');
      expect(full.brightness, 35);
      expect(full.palette, 'custom');
      expect(full.color, 0x3366CC);
      expect(full.speed, 40);
      expect(full.isValid, isTrue);
      expect(full.toJson().keys, isNot(contains('daysMask')));
      expect(full.toJson().keys, isNot(contains('enabled')));
      expect(full.toJson()['color'], 0x3366CC);
      expect(full.changeLabels, contains('Свой цвет #3366CC'));
      expect(full.appliesAt(20 * 60 + 1), isTrue);
      expect(full.appliesAt(20 * 60 + 2), isFalse);
      // Команда срабатывает каждый день — дня недели в модели больше нет.
      expect(full.appliesAt(0), isFalse);

      final partial = ScheduleCommand.fromJson({
        'id': 8,
        'minuteOfDay': 1380,
        'daysMask': 127,
        'enabled': true,
        'brightness': 20,
      });
      expect(partial.power, isNull);
      expect(partial.palette, isNull);
      expect(partial.color, isNull);
      expect(partial.toJson().keys, ['id', 'minuteOfDay', 'brightness']);
      expect(partial.changeLabels, ['Яркость 20%']);
    });

    test('по умолчанию ничего не меняет и невалидна без параметров', () {
      const command = ScheduleCommand(id: 1, minuteOfDay: 540);
      expect(command.changesAnything, isFalse);
      expect(command.validationError, contains('хотя бы один параметр'));
      expect(command.summaryLabel, isEmpty);
      expect(command.toJson().keys, ['id', 'minuteOfDay']);
    });

    test('валидация времени, яркости, скорости, цвета и палитры', () {
      ScheduleCommand base({
        int id = 1,
        int minute = 540,
        bool? power,
        String? mode,
        int? brightness,
        String? palette,
        int? color,
        int? speed,
      }) {
        return ScheduleCommand(
          id: id,
          minuteOfDay: minute,
          power: power,
          mode: mode,
          brightness: brightness,
          palette: palette,
          color: color,
          speed: speed,
        );
      }

      expect(base(power: true).isValid, isTrue);
      expect(base(power: false).isValid, isTrue);
      expect(base(mode: 'confetti').isValid, isTrue);
      expect(base(brightness: 100).isValid, isTrue);
      expect(base(speed: 1).isValid, isTrue);
      expect(base(minute: 20 * 60 + 1, brightness: 50).isValid, isTrue);
      expect(base(minute: 1439, power: false).isValid, isTrue);
      expect(base(palette: 'custom', color: 0x000000).isValid, isTrue);
      expect(
        base(color: 0x12ABEF).isValid,
        isTrue,
      ); // color сам включает custom
      expect(base(id: 0).validationError, isNotNull);
      expect(base(id: 65536).validationError, isNotNull);
      expect(base(minute: -1).validationError, isNotNull);
      expect(base(minute: 1440).validationError, isNotNull);
      expect(base(brightness: 0).validationError, contains('Яркость'));
      expect(base(brightness: 101).validationError, contains('Яркость'));
      expect(base(speed: 0).validationError, contains('Скорость'));
      expect(base(speed: 101).validationError, contains('Скорость'));
      expect(base(mode: 'disco').validationError, contains('режим'));
      expect(base(palette: 'neon').validationError, contains('палитра'));
      expect(
        base(palette: 'custom').validationError,
        contains('выберите цвет'),
      );
      expect(base(color: -1).validationError, contains('Цвет'));
      expect(base(color: 0x1000000).validationError, contains('Цвет'));
      expect(
        base(palette: 'amber', color: 0x123456).validationError,
        contains('нельзя сочетать'),
      );
      expect(
        base(palette: 'amber', color: 0x123456).validationError,
        contains('сочетать'),
      );
    });

    test('JSON round-trip, подписи и ежедневное время', () {
      const command = ScheduleCommand(
        id: 42,
        minuteOfDay: 0,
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
      expect(command.appliesAt(0), isTrue);
      expect(command.appliesAt(1), isFalse);
      const withColor = ScheduleCommand(
        id: 43,
        minuteOfDay: 61,
        palette: 'custom',
        color: 0xFF6600,
      );
      expect(withColor.summaryLabel, 'Свой цвет #FF6600');
      expect(withColor.toJson()['palette'], 'custom');
      expect(withColor.toJson()['color'], 0xFF6600);
      expect(withColor == command, isFalse);
    });

    test('некорректные типы обязательных и необязательных полей', () {
      Map<String, dynamic> valid() => {'id': 1, 'minuteOfDay': 540};
      expect(() => ScheduleCommand.fromJson({}), throwsFormatException);
      final wrongPower = valid()..['power'] = 'yes';
      expect(() => ScheduleCommand.fromJson(wrongPower), throwsFormatException);
      final wrongColor = valid()..['color'] = 'red';
      expect(() => ScheduleCommand.fromJson(wrongColor), throwsFormatException);
      final wrongSpeed = valid()..['speed'] = 50.5;
      expect(() => ScheduleCommand.fromJson(wrongSpeed), throwsFormatException);
      // Старые лишние поля больше не требуются и не мешают разбору.
      final oldClient = valid()
        ..['daysMask'] = 'broken'
        ..['enabled'] = 'broken';
      expect(ScheduleCommand.fromJson(oldClient).isValid, isFalse);
    });
  });

  group('LightPatch', () {
    test('передаёт только изменяемые поля, включая цвет и лимит тока', () {
      const patch = LightPatch(
        power: true,
        brightness: 42,
        palette: 'custom',
        color: 0x3366CC,
        currentLimitMa: 2500,
        speed: 70,
      );
      expect(patch.isEmpty, isFalse);
      expect(patch.toJson(), {
        'power': true,
        'brightness': 42,
        'palette': 'custom',
        'color': 0x3366CC,
        'currentLimitMa': 2500,
        'speed': 70,
      });
      expect(const LightPatch().isEmpty, isTrue);
      expect(const LightPatch(currentLimitMa: 1000).toJson(), {
        'currentLimitMa': 1000,
      });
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
    test('разбор ответа v0.3: комната, свой цвет и лимит тока', () {
      final json = statusJson()
        ..['palette'] = 'custom3'
        ..['color'] = 0x12ABEF
        ..['color2'] = 0x22CC88
        ..['color3'] = 0xAA44FF
        ..['positions'] = [12, 90, 210]
        ..['currentLimitMa'] = 2300
        ..['powerLimited'] = true;
      final status = DeviceStatus.fromJson(json);
      expect(status.device, 'moonlamp');
      expect(status.version, '0.4.0');
      expect(status.power, isTrue);
      expect(status.brightness, 60);
      expect(status.ledCount, 82);
      expect(status.temperature, 22.6);
      expect(status.temperatureValid, isTrue);
      expect(status.temperatureLabel, '22,6 °C');
      expect(status.temperatureShort, '22,6°');
      expect(status.currentMinuteOfDay, 540);
      expect(status.clockLabel, '09:00');
      expect(status.dateLabel, '22.12.2026');
      expect(status.customColor, 0x12ABEF);
      expect(status.gradientColor2, 0x22CC88);
      expect(status.gradientColor3, 0xAA44FF);
      expect(status.gradientPositions, [12, 90, 210]);
      expect(status.activePalette.id, 'custom3');
      expect(status.activePalette.positions, [12, 90, 210]);
      expect(status.currentLimitMa, 2300);
      expect(status.powerLimited, isTrue);
      expect(status.connectionLabel, 'В сети');
      expect(status.signalLabel, 'Отличный сигнал');
      final withCount = status.withCommandsCount(5);
      expect(withCount.commandsCount, 5);
      expect(withCount.customColor, 0x12ABEF);
      expect(withCount.gradientColor2, 0x22CC88);
      expect(withCount.gradientColor3, 0xAA44FF);
      expect(withCount.gradientPositions, [12, 90, 210]);
      expect(withCount.currentLimitMa, 2300);
      expect(status.commandsCount, 1);
    });

    test('ответ старой прошивки без color/currentLimitMa получает безопасные значения', () {
      final old = statusJson()
        ..remove('color')
        ..remove('color2')
        ..remove('color3')
        ..remove('positions')
        ..remove('currentLimitMa')
        ..remove('powerLimited');
      final status = DeviceStatus.fromJson(old);
      expect(status.customColor, kDefaultCustomColor);
      expect(status.gradientColor2, kDefaultGradientColor2);
      expect(status.gradientColor3, kDefaultGradientColor3);
      expect(status.gradientPositions, kDefaultGradientPositions);
      expect(status.currentLimitMa, 1800);
      expect(status.powerLimited, isFalse);
    });

    test('некорректные позиции градиента отклоняются', () {
      for (final bad in [
        [1, 2],
        [1, 2, 256],
        [1, 2, -1],
        ['1', 2, 3],
      ]) {
        final json = statusJson()..['positions'] = bad;
        expect(() => DeviceStatus.fromJson(json), throwsFormatException);
      }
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
      final badLimit = statusJson()..['currentLimitMa'] = 50;
      expect(() => DeviceStatus.fromJson(badLimit), throwsFormatException);
      final wrongTemperature = statusJson()..['temperature'] = 'hot';
      final parsed = DeviceStatus.fromJson(wrongTemperature);
      expect(parsed.temperature, isNull);
    });
  });

  group('DiscoveredDevice', () {
    test('принимает только ответ moonlamp', () {
      final bytes = utf8.encode(
        '{"device":"moonlamp","hostname":"moonlamp","ip":"192.168.1.42","port":80,"version":"0.3.0"}',
      );
      final found = DiscoveredDevice.tryParsePacket(bytes);
      expect(found, isNotNull);
      expect(found!.endpoint, const DeviceEndpoint('192.168.1.42'));
      expect(found.version, '0.3.0');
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

  group('режим часов', () {
    const hand = Color(0xFFEEEEEE);
    const hourHand = Color(0xFFEE0000);
    const minuteHand = Color(0xFF00EE00);
    const bg = Color(0xFF0000EE);
    final dimBg = clockDimBackground(bg);
    final dimHourBg = clockDimBackground(hand);

    test('номер LED по углу: 3:00, 9:00, 6:00, 18:00 и обратное направление', () {
      expect(clockLedIndexForAngle(90, true), 61);
      expect(clockLedIndexForAngle(0, true), 41);
      expect(clockLedIndexForAngle(270, true), 20);
      expect(clockLedIndexForAngle(270, false), 61);
      expect(clockLedIndexForAngle(90, false), 20);
      expect(clockLedIndexForAngle(180, true), anyOf(0, 81));
    });

    test('один цвет: фон чёрный, стрелки выбранным цветом; 3:00', () {
      final roles = clockRolePalette('custom', 0xEEEEEE);
      final frame = clockLedFrame(roles, minuteOfDay: 3 * 60);
      expect(frame, hasLength(82));
      expect(frame.where((c) => c == hand), hasLength(2));
      expect(frame[61], hand);
      expect(frame[41], hand);
      expect(frame.where((c) => c == const Color(0xFF000000)), hasLength(80));
    });

    test('два цвета: фон = цвет 1 (15%), час и минута = цвет 2', () {
      final roles = clockRolePalette(
        'custom2',
        bg.toARGB32() & 0xFFFFFF,
        color2: hand.toARGB32() & 0xFFFFFF,
      );
      expect(roles.colors, [bg, hand]);
      final frame = clockLedFrame(roles, minuteOfDay: 3 * 60);
      expect(frame[61], hand);
      expect(frame[41], hand);
      expect(frame.where((c) => c == dimBg), hasLength(80));
    });

    test('три цвета: фон (15%), час, минута — в порядке выбора, а не по позициям', () {
      final roles = clockRolePalette(
        'custom3',
        bg.toARGB32() & 0xFFFFFF,
        color2: hourHand.toARGB32() & 0xFFFFFF,
        color3: minuteHand.toARGB32() & 0xFFFFFF,
      );
      expect(roles.colors, [bg, hourHand, minuteHand]);
      final frame = clockLedFrame(roles, minuteOfDay: 3 * 60);
      expect(frame[61], hourHand);
      expect(frame[41], minuteHand);
      expect(frame.where((c) => c == dimBg), hasLength(80));
    });

    test('6:00 и 18:00: часовая стрелка внизу зажигает LED0 и LED81', () {
      final roles = clockRolePalette(
        'custom3',
        bg.toARGB32() & 0xFFFFFF,
        color2: hourHand.toARGB32() & 0xFFFFFF,
        color3: minuteHand.toARGB32() & 0xFFFFFF,
      );
      for (final minuteOfDay in [6 * 60, 18 * 60]) {
        final frame = clockLedFrame(roles, minuteOfDay: minuteOfDay);
        expect(frame[0], hourHand);
        expect(frame[81], hourHand);
        expect(frame[41], minuteHand);
        expect(frame.where((c) => c != dimBg), hasLength(3));
      }
    });

    test('6:30, 3:45, 23:59 и перекрытие стрелок в 12:00', () {
      final roles = clockRolePalette(
        'custom3',
        bg.toARGB32() & 0xFFFFFF,
        color2: hourHand.toARGB32() & 0xFFFFFF,
        color3: minuteHand.toARGB32() & 0xFFFFFF,
      );
      final sixThirty = clockLedFrame(roles, minuteOfDay: 6 * 60 + 30);
      expect(sixThirty[0], minuteHand);
      expect(sixThirty[81], minuteHand);
      expect(sixThirty[3], hourHand);
      final threeFortyFive = clockLedFrame(roles, minuteOfDay: 3 * 60 + 45);
      expect(threeFortyFive[66], hourHand);
      expect(threeFortyFive[20], minuteHand);
      final endOfDay = clockLedFrame(roles, minuteOfDay: 23 * 60 + 59);
      expect(endOfDay[40], hourHand);
      expect(endOfDay[39], minuteHand);
      final noon = clockLedFrame(roles, minuteOfDay: 12 * 60);
      expect(noon[41], minuteHand);
      expect(noon.where((c) => c == hourHand), isEmpty);
      expect(noon.where((c) => c != dimBg), hasLength(1));
    });

    test('время не синхронизировано — только фон', () {
      final roles = clockRolePalette(
        'custom3',
        bg.toARGB32() & 0xFFFFFF,
        color2: hourHand.toARGB32() & 0xFFFFFF,
        color3: minuteHand.toARGB32() & 0xFFFFFF,
      );
      final frame = clockLedFrame(roles);
      expect(frame.every((c) => c == dimBg), isTrue);
      final oneColor = clockLedFrame(clockRolePalette('custom', 0xEEEEEE));
      expect(
        oneColor.every((c) => c == const Color(0xFF000000)),
        isTrue,
      );
    });

    test('фон часов приглушается до 15% (как в прошивке kClockBackgroundBrightness)', () {
      expect(kClockBackgroundDim, 0.15);
      expect(clockDimBackground(const Color(0xFF00C040)), const Color(0xFF001D0A));
      expect(clockDimBackground(const Color(0xFFFFFFFF)), const Color(0xFF262626));
      expect(clockDimBackground(const Color(0xFF000000)), const Color(0xFF000000));
      expect(clockDimBackground(bg), dimBg);
      expect(clockDimBackground(hand), dimHourBg);
      // Компоненты фона строго меньше исходных (или равны 0/1 из-за округления).
      final roles = clockRolePalette(
        'custom2',
        const Color(0xFF00C040).toARGB32() & 0xFFFFFF,
        color2: const Color(0xFF2040FF).toARGB32() & 0xFFFFFF,
      );
      final frame = clockLedFrame(roles, minuteOfDay: 3 * 60);
      expect(frame[0], const Color(0xFF001D0A));
      expect(frame[61], const Color(0xFF2040FF));
      expect(frame[41], const Color(0xFF2040FF));
      expect(frame[0].computeLuminance(), lessThan(frame[61].computeLuminance()));
    });

    test('номера LED стрелок для превью', () {
      expect(clockHandLedIndices(minuteOfDay: 3 * 60), {61, 41});
      expect(clockHandLedIndices(minuteOfDay: 9 * 60), {20, 41});
      expect(clockHandLedIndices(minuteOfDay: 6 * 60), {0, 81, 41});
      expect(clockHandLedIndices(minuteOfDay: 6 * 60 + 30), {0, 81, 3});
      expect(clockHandLedIndices(minuteOfDay: 12 * 60), {41});
      expect(clockHandLedIndices(minuteOfDay: 3 * 60, clockwise: false), {20, 41});
      expect(clockHandLedIndices(), isEmpty);
      expect(clockHandLedIndices(minuteOfDay: 1440), isEmpty);
    });

    test('встроенные палитры: 3+ цветов — фон/час/минута; перебор всех минут', () {
      for (final palette in kPalettes) {
        final roles = clockRolePalette(palette.id, kDefaultCustomColor);
        expect(roles.colors, palette.colors);
        final frame = clockLedFrame(roles, minuteOfDay: 9 * 60);
        if (roles.colors.length >= 3) {
          expect(frame[20], roles.colors[1]);
          expect(frame[41], roles.colors[2]);
        } else {
          expect(frame[20], roles.colors[1]);
          expect(frame[41], roles.colors[1]);
        }
        expect(
          frame.where((c) => c == clockDimBackground(roles.colors[0])).length,
          greaterThan(75),
        );
      }
      final roles = clockRolePalette(
        'custom3',
        bg.toARGB32() & 0xFFFFFF,
        color2: hourHand.toARGB32() & 0xFFFFFF,
        color3: minuteHand.toARGB32() & 0xFFFFFF,
      );
      for (var minute = 0; minute < 1440; minute++) {
        for (final clockwise in [true, false]) {
          final frame = clockLedFrame(
            roles,
            minuteOfDay: minute,
            clockwise: clockwise,
          );
          expect(frame, hasLength(82));
          final lit = frame.where((c) => c != dimBg).length;
          expect(lit, inInclusiveRange(1, 4));
          expect(frame.where((c) => c == hourHand).length, inInclusiveRange(0, 2));
          expect(
            frame.where((c) => c == minuteHand).length,
            inInclusiveRange(1, 2),
          );
        }
      }
    });

    test('статус: clockClockwise разбирается, старый ответ — по часовой', () {
      final clockwise = DeviceStatus.fromJson(statusJson());
      expect(clockwise.clockClockwise, isTrue);
      expect(clockwise.withCommandsCount(3).clockClockwise, isTrue);
      final reverse = DeviceStatus.fromJson(
        statusJson()..['clockClockwise'] = false,
      );
      expect(reverse.clockClockwise, isFalse);
      expect(reverse.withCommandsCount(3).clockClockwise, isFalse);
      final old = DeviceStatus.fromJson(statusJson()..remove('clockClockwise'));
      expect(old.clockClockwise, isTrue);
      final patch = LightPatch(
        mode: 'clock',
        clockClockwise: false,
        color: 0x112233,
      );
      expect(patch.isEmpty, isFalse);
      expect(patch.toJson(), {
        'mode': 'clock',
        'clockClockwise': false,
        'color': 0x112233,
      });
      expect(const LightPatch().isEmpty, isTrue);
      expect(const LightPatch(clockClockwise: true).isEmpty, isFalse);
      expect(const LightPatch(clockClockwise: true).toJson(), {
        'clockClockwise': true,
      });
      // clockPalette для custom3 не сортирует цвета по позициям градиента.
      final status = DeviceStatus.fromJson(
        statusJson()
          ..['palette'] = 'custom3'
          ..['color'] = 0x0000EE
          ..['color2'] = 0xEE0000
          ..['color3'] = 0x00EE00
          ..['positions'] = [200, 10, 120],
      );
      expect(status.clockPalette.colors, [bg, hourHand, minuteHand]);
    });
  });
}
