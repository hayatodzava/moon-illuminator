import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moon_app/app_theme.dart';
import 'package:moon_app/controller.dart';
import 'package:moon_app/main.dart';
import 'package:moon_app/models.dart';
import 'package:moon_app/moon_catalog.dart';
import 'package:moon_app/screens/schedule_screen.dart';

import 'support/fakes.dart';
import 'support/test_fonts.dart';

void _usePhoneView(WidgetTester tester) {
  tester.view.physicalSize = const Size(412, 1000);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(() {
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });
}

Future<MoonController> _pumpHome(WidgetTester tester, FakeMoonApi api) async {
  _usePhoneView(tester);
  final controller = await startedController(api: api);
  addTearDown(controller.dispose);
  await tester.pumpWidget(
    MoonApp(key: UniqueKey(), controller: controller, autoCheckUpdates: false),
  );
  await tester.pumpAndSettle();
  return controller;
}

Future<void> _openPalette(WidgetTester tester, String id) async {
  await tester.ensureVisible(find.byKey(const Key('palette-amber')));
  await tester.pumpAndSettle();
  final horizontal = find.byWidgetPredicate(
    (widget) =>
        widget is Scrollable && widget.axisDirection == AxisDirection.right,
  );
  await tester.scrollUntilVisible(
    find.byKey(Key('palette-$id')),
    240,
    scrollable: horizontal.first,
  );
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(Key('palette-$id')));
  await tester.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(loadMoonFonts);

  testWidgets(
    '«Свой двойной градиент»: два цвета, позиции, ошибка совпадения и равномерно',
    (tester) async {
      final api = FakeMoonApi(status: makeStatus(customColor: 0xFFB86B));
      final controller = await _pumpHome(tester, api);
      await _openPalette(tester, kCustom2PaletteId);
      expect(find.byKey(const Key('gradient-editor')), findsOneWidget);
      expect(find.text('Свой двойной градиент'), findsAtLeastNWidgets(1));
      expect(find.byKey(const Key('gradient-ring-preview')), findsOneWidget);
      expect(find.byKey(const Key('gradient-color-0')), findsOneWidget);
      expect(find.byKey(const Key('gradient-color-1')), findsOneWidget);
      expect(find.byKey(const Key('gradient-color-2')), findsNothing);
      expect(find.text('#FFB86B'), findsOneWidget);
      expect(find.text('#4D8DFF'), findsOneWidget);
      expect(find.text('0°'), findsAtLeastNWidgets(1));
      expect(find.text('180°'), findsAtLeastNWidgets(1));

      // Меняем второй цвет через вложенный HSV-пикер.
      await tester.tap(find.byKey(const Key('gradient-color-1')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('color-picker-apply')), findsOneWidget);
      await tester.tap(find.byKey(const Key('color-preset-FF4D9A')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('color-picker-apply')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('gradient-editor')), findsOneWidget);
      expect(find.text('#FF4D9A'), findsOneWidget);
      expect(api.statePatches, isEmpty);

      // Двигаем первую опорную точку: 64/256 = 90°.
      var slider = tester.widget<Slider>(
        find.byKey(const Key('gradient-position-0')),
      );
      slider.onChanged!(64);
      await tester.pump();
      expect(
        tester.widget<Text>(find.byKey(const Key('gradient-degrees-0'))).data,
        '90°',
      );
      // Вторая точка на том же месте — применение должно объяснить ошибку.
      slider = tester.widget<Slider>(
        find.byKey(const Key('gradient-position-1')),
      );
      slider.onChanged!(64);
      await tester.pump();
      await tester.tap(find.byKey(const Key('gradient-editor-apply')));
      await tester.pump();
      expect(find.byKey(const Key('gradient-editor-error')), findsOneWidget);
      expect(find.textContaining('не должно совпадать'), findsOneWidget);
      expect(api.statePatches, isEmpty);

      await tester.tap(find.byKey(const Key('gradient-even')));
      await tester.pump();
      expect(
        tester.widget<Text>(find.byKey(const Key('gradient-degrees-0'))).data,
        '0°',
      );
      expect(
        tester.widget<Text>(find.byKey(const Key('gradient-degrees-1'))).data,
        '180°',
      );
      await tester.tap(find.byKey(const Key('gradient-editor-apply')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('gradient-editor')), findsNothing);
      final patch = api.statePatches.single;
      expect(patch.palette, 'custom2');
      expect(patch.color, 0xFFB86B);
      expect(patch.color2, 0xFF4D9A);
      expect(patch.color3, isNull);
      expect(patch.positions, [0, 128, 192]);
      expect(controller.status!.palette, 'custom2');
      expect(controller.status!.gradientColor2, 0xFF4D9A);
      expect(controller.status!.gradientPositions, [0, 128, 192]);
      expect(controller.status!.activePalette.colors, [
        const Color(0xFFFFB86B),
        const Color(0xFFFF4D9A),
      ]);
      expect(controller.actionError, isNull);
      expect(find.text('Свой двойной градиент'), findsAtLeastNWidgets(1));
    },
  );

  testWidgets(
    '«Свой тройной градиент»: показывает 3 цвета, даёт изменить цвет и положение',
    (tester) async {
      final api = FakeMoonApi(
        status: makeStatus(
          palette: kCustom3PaletteId,
          customColor: 0xFF0000,
          gradientColor2: 0x00FF00,
          gradientColor3: 0x0000FF,
          gradientPositions: const [20, 100, 180],
        ),
      );
      final controller = await _pumpHome(tester, api);
      await _openPalette(tester, kCustom3PaletteId);
      expect(find.text('Свой тройной градиент'), findsAtLeastNWidgets(1));
      expect(find.byKey(const Key('gradient-color-2')), findsOneWidget);
      expect(find.text('#FF0000'), findsOneWidget);
      expect(find.text('#00FF00'), findsOneWidget);
      expect(find.text('#0000FF'), findsOneWidget);
      expect(find.text('28°'), findsOneWidget); // 20*360/256 = 28.1
      expect(find.text('141°'), findsOneWidget); // 100*360/256
      expect(find.text('253°'), findsOneWidget); // 180*360/256

      await tester.tap(find.byKey(const Key('gradient-color-0')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('color-preset-FF8A3D')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('color-picker-apply')));
      await tester.pumpAndSettle();
      expect(find.text('#FF8A3D'), findsOneWidget);

      final slider = tester.widget<Slider>(
        find.byKey(const Key('gradient-position-2')),
      );
      slider.onChanged!(220);
      await tester.pump();
      expect(
        tester.widget<Text>(find.byKey(const Key('gradient-degrees-2'))).data,
        '309°',
      );
      await tester.tap(find.byKey(const Key('gradient-editor-apply')));
      await tester.pumpAndSettle();
      final patch = api.statePatches.single;
      expect(patch.palette, 'custom3');
      expect(patch.color, 0xFF8A3D);
      expect(patch.color2, 0x00FF00);
      expect(patch.color3, 0x0000FF);
      expect(patch.positions, [20, 100, 220]);
      final status = controller.status!;
      expect(status.palette, 'custom3');
      expect(status.gradientPositions, [20, 100, 220]);
      expect(status.gradientColor3, 0x0000FF);
      expect(status.activePalette.positions, [20, 100, 220]);
      expect(status.activePalette.colors, [
        const Color(0xFFFF8A3D),
        const Color(0xFF00FF00),
        const Color(0xFF0000FF),
      ]);
      expect(controller.actionError, isNull);
    },
  );

  testWidgets(
    'редактор команды: «Свой двойной градиент» выбирается как сохранённая палитра',
    (tester) async {
      _usePhoneView(tester);
      final api = FakeMoonApi(
        status: makeStatus(
          localTime: '2026-12-24 09:00:00',
          palette: kCustom2PaletteId,
          gradientColor2: 0x22CC88,
        ),
        commands: const [
          ScheduleCommand(id: 9, minuteOfDay: 541, palette: kCustom2PaletteId),
        ],
      );
      final controller = await startedController(api: api);
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        MaterialApp(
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
      );
      await tester.pumpAndSettle();
      final topLeft = tester.getTopLeft(
        find.byKey(const Key('schedule-timeline')),
      );
      await tester.tapAt(
        Offset(210, topLeft.dy + 26 + scheduleStepForMinute(541) * 18),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('Свой двойной градиент'), findsOneWidget);
      await tester.tap(find.byKey(const Key('edit-command-9')));
      await tester.pumpAndSettle();
      expect(find.text('09:01'), findsAtLeastNWidgets(1));
      expect(
        tester.widget<Switch>(find.byKey(const Key('toggle-palette'))).value,
        isTrue,
      );
      expect(find.byKey(const Key('editor-gradient-info')), findsOneWidget);
      expect(find.byKey(const Key('editor-pick-color')), findsNothing);
      expect(find.text('Свой двойной градиент'), findsAtLeastNWidgets(1));
      await tester.tap(find.byKey(const Key('editor-save')));
      await tester.pumpAndSettle();
      final saved = controller.commands.single;
      expect(saved.palette, kCustom2PaletteId);
      expect(saved.color, isNull);
      expect(api.savedSchedules.single.single, saved);
      expect(saved.isValid, isTrue);
    },
  );
}
