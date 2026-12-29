import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moon_app/app_theme.dart';
import 'package:moon_app/controller.dart';
import 'package:moon_app/main.dart';
import 'package:moon_app/models.dart';
import 'package:moon_app/screens/schedule_screen.dart';
import 'package:moon_app/screens/updates_screen.dart';
import 'package:moon_app/updater.dart';

import 'support/fakes.dart';
import 'support/test_fonts.dart';

const Key _shotKey = Key('golden-shot');

void _useRetinaView(WidgetTester tester) {
  tester.view.physicalSize = const Size(824, 2000);
  tester.view.devicePixelRatio = 2.0;
  addTearDown(() {
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });
}

FakeMoonApi _api({String localTime = '2026-12-22 09:00:00'}) {
  return FakeMoonApi(
    status: makeStatus(
      power: true,
      brightness: 72,
      mode: 'aurora',
      palette: 'amber',
      speed: 48,
      temperature: 23.8,
      localTime: localTime,
    ),
    commands: const [
      ScheduleCommand(
        id: 1,
        minuteOfDay: 510,
        power: true,
        brightness: 35,
        mode: 'breathe',
        palette: 'amber',
      ),
      ScheduleCommand(
        id: 2,
        minuteOfDay: 540,
        brightness: 80,
        mode: 'stars',
        palette: 'ocean',
      ),
      ScheduleCommand(id: 3, minuteOfDay: 540, palette: 'moonlight'),
      ScheduleCommand(id: 4, minuteOfDay: 600, speed: 20),
      ScheduleCommand(id: 5, minuteOfDay: 1380, power: false),
    ],
  );
}

Future<(MoonController, FakeMoonApi)> _start(WidgetTester tester) async {
  _useRetinaView(tester);
  final api = _api();
  final controller = await startedController(api: api);
  addTearDown(controller.dispose);
  return (controller, api);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(loadMoonFonts);

  testWidgets('golden: главный экран', (tester) async {
    final (controller, _) = await _start(tester);
    await tester.pumpWidget(
      RepaintBoundary(
        key: _shotKey,
        child: MoonApp(
          key: UniqueKey(),
          controller: controller,
          autoCheckUpdates: false,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await expectLater(
      find.byKey(_shotKey),
      matchesGoldenFile('goldens/home.png'),
    );

    await tester.drag(
      find.byType(SingleChildScrollView),
      const Offset(0, -430),
    );
    await tester.pumpAndSettle();
    await expectLater(
      find.byKey(_shotKey),
      matchesGoldenFile('goldens/home_effects.png'),
    );

    await tester.ensureVisible(find.byKey(const Key('palette-amber')));
    await tester.drag(
      find.byType(SingleChildScrollView),
      const Offset(0, -640),
    );
    await tester.pumpAndSettle();
    final paletteList = find.byWidgetPredicate(
      (widget) =>
          widget is Scrollable && widget.axisDirection == AxisDirection.right,
    );
    await tester.drag(paletteList.first, const Offset(-5000, 0));
    await tester.pumpAndSettle();
    await expectLater(
      find.byKey(_shotKey),
      matchesGoldenFile('goldens/home_palettes.png'),
    );
  });

  testWidgets('golden: расписание и мини-меню', (tester) async {
    final (controller, _) = await _start(tester);
    await tester.pumpWidget(
      RepaintBoundary(
        key: _shotKey,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: buildMoonTheme(),
          locale: const Locale('ru'),
          supportedLocales: const [Locale('ru')],
          localizationsDelegates: const [
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          home: ScheduleScreen(controller: controller),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final timeline = find.byKey(const Key('schedule-timeline'));
    final topLeft = tester.getTopLeft(timeline);
    await tester.tapAt(
      Offset(210, topLeft.dy + 26 + scheduleStepForMinute(540) * 18),
    );
    await tester.pumpAndSettle();
    await expectLater(
      find.byKey(_shotKey),
      matchesGoldenFile('goldens/schedule.png'),
    );
  });

  testWidgets('golden: редактор команды', (tester) async {
    final (controller, _) = await _start(tester);
    await tester.pumpWidget(
      RepaintBoundary(
        key: _shotKey,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: buildMoonTheme(),
          locale: const Locale('ru'),
          supportedLocales: const [Locale('ru')],
          localizationsDelegates: const [
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          home: ScheduleScreen(controller: controller),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final timeline = find.byKey(const Key('schedule-timeline'));
    final topLeft = tester.getTopLeft(timeline);
    await tester.tapAt(
      Offset(210, topLeft.dy + 26 + scheduleStepForMinute(570) * 18),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('add-command')));
    await tester.pumpAndSettle();
    await expectLater(
      find.byKey(_shotKey),
      matchesGoldenFile('goldens/editor_default.png'),
    );

    await tester.ensureVisible(find.byKey(const Key('toggle-power')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('toggle-power')));
    await tester.tap(find.byKey(const Key('toggle-brightness')));
    await tester.pumpAndSettle();
    await expectLater(
      find.byKey(_shotKey),
      matchesGoldenFile('goldens/editor_options.png'),
    );
  });

  testWidgets('golden: экран обновлений', (tester) async {
    _useRetinaView(tester);
    final firmware = makeFirmwareBytes();
    final feed = FakeUpdateFeed(
      catalog: makeUpdateCatalog(firmware: firmware),
      firmwareBytes: firmware,
    );
    final api = FakeMoonApi(status: makeStatus(version: '0.1.0'));
    final controller = await startedController(api: api);
    addTearDown(controller.dispose);
    final updates = UpdateManager(
      device: controller,
      feed: feed,
      directoryProvider: () async => Directory.systemTemp,
      urlOpener: (_) async => true,
      clock: () => DateTime(2026, 12, 25, 18, 31),
    );
    addTearDown(updates.dispose);
    await tester.runAsync(updates.checkForUpdates);
    await tester.pumpWidget(
      RepaintBoundary(
        key: _shotKey,
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: buildMoonTheme(),
          home: UpdatesScreen(device: controller, updates: updates),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await expectLater(
      find.byKey(_shotKey),
      matchesGoldenFile('goldens/updates.png'),
    );
  });

  testWidgets('golden: выбор своего цвета', (tester) async {
    final (controller, _) = await _start(tester);
    await tester.pumpWidget(
      RepaintBoundary(
        key: _shotKey,
        child: MoonApp(
          key: UniqueKey(),
          controller: controller,
          autoCheckUpdates: false,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('palette-amber')));
    await tester.pumpAndSettle();
    final horizontal = find.byWidgetPredicate(
      (widget) =>
          widget is Scrollable && widget.axisDirection == AxisDirection.right,
    );
    await tester.scrollUntilVisible(
      find.byKey(const Key('palette-custom')),
      200,
      scrollable: horizontal.first,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('palette-custom')));
    await tester.pumpAndSettle();
    await expectLater(
      find.byKey(_shotKey),
      matchesGoldenFile('goldens/color_picker.png'),
    );
  });

  testWidgets('golden: режим часов и направление', (tester) async {
    _useRetinaView(tester);
    final api = FakeMoonApi(
      status: makeStatus(
        power: true,
        brightness: 78,
        mode: 'clock',
        palette: 'custom3',
        customColor: 0x0B1026,
        gradientColor2: 0xFFB86B,
        gradientColor3: 0x4D8DFF,
        clockClockwise: true,
        speed: 48,
        temperature: 23.8,
        localTime: '2026-12-29 03:00:00',
      ),
    );
    final controller = await startedController(api: api);
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      RepaintBoundary(
        key: _shotKey,
        child: MoonApp(
          key: UniqueKey(),
          controller: controller,
          autoCheckUpdates: false,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await expectLater(
      find.byKey(_shotKey),
      matchesGoldenFile('goldens/clock.png'),
    );

    await tester.drag(
      find.byType(SingleChildScrollView),
      const Offset(0, -860),
    );
    await tester.pumpAndSettle();
    await expectLater(
      find.byKey(_shotKey),
      matchesGoldenFile('goldens/clock_controls.png'),
    );
  });

  testWidgets('golden: свой двойной градиент', (tester) async {
    final (controller, _) = await _start(tester);
    await tester.pumpWidget(
      RepaintBoundary(
        key: _shotKey,
        child: MoonApp(
          key: UniqueKey(),
          controller: controller,
          autoCheckUpdates: false,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byKey(const Key('palette-amber')));
    await tester.pumpAndSettle();
    final horizontal = find.byWidgetPredicate(
      (widget) =>
          widget is Scrollable && widget.axisDirection == AxisDirection.right,
    );
    await tester.scrollUntilVisible(
      find.byKey(const Key('palette-custom2')),
      220,
      scrollable: horizontal.first,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('palette-custom2')));
    await tester.pumpAndSettle();
    await expectLater(
      find.byKey(_shotKey),
      matchesGoldenFile('goldens/gradient_editor.png'),
    );
  });
}
