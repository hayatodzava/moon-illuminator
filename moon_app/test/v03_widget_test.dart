import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moon_app/app_theme.dart';
import 'package:moon_app/controller.dart';
import 'package:moon_app/main.dart';
import 'package:moon_app/models.dart';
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

Future<MoonController> _pumpHome(
  WidgetTester tester, {
  required FakeMoonApi api,
  FakeDeviceStore? store,
  FakeDiscoveryService? discovery,
}) async {
  _usePhoneView(tester);
  final controller = await startedController(
    api: api,
    store: store,
    discovery: discovery,
  );
  addTearDown(controller.dispose);
  await tester.pumpWidget(
    MoonApp(key: UniqueKey(), controller: controller, autoCheckUpdates: false),
  );
  await tester.pumpAndSettle();
  return controller;
}

Future<MoonController> _pumpSchedule(
  WidgetTester tester,
  FakeMoonApi api,
) async {
  _usePhoneView(tester);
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
  return controller;
}

double _stepY(WidgetTester tester, int step) {
  final topLeft = tester.getTopLeft(find.byKey(const Key('schedule-timeline')));
  return topLeft.dy + 26.0 + step * 18.0;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(loadMoonFonts);

  testWidgets(
    'главный экран: колор-пикер выбирает свой цвет и отправляет palette=custom',
    (tester) async {
      final api = FakeMoonApi(status: makeStatus(palette: 'amber'));
      final controller = await _pumpHome(tester, api: api);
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
      expect(find.text('Свой цвет'), findsAtLeastNWidgets(1));
      expect(find.byKey(const Key('color-sv-area')), findsOneWidget);
      expect(find.byKey(const Key('color-hue-slider')), findsOneWidget);
      expect(find.byKey(const Key('color-hex-field')), findsOneWidget);

      // Пресет + применение из пикера.
      await tester.tap(find.byKey(const Key('color-preset-4CE0B3')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('color-picker-apply')));
      await tester.pumpAndSettle();
      expect(api.statePatches.last.palette, 'custom');
      expect(api.statePatches.last.color, 0x4CE0B3);
      expect(controller.status!.palette, 'custom');
      expect(controller.status!.customColor, 0x4CE0B3);
      expect(controller.isOnline, isTrue);

      // Повторное открытие: HEX-редактирование и изменение оттенка/насыщенности.
      await tester.tap(find.byKey(const Key('palette-custom')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byKey(const Key('color-hex-field')),
        'FF3366',
      );
      await tester.pump();
      expect(find.text('#FF3366'), findsAtLeastNWidgets(1));
      await tester.tapAt(
        tester.getTopLeft(find.byKey(const Key('color-hue-slider'))) +
            const Offset(40, 15),
      );
      await tester.pump();
      await tester.tap(find.byKey(const Key('color-picker-apply')));
      await tester.pumpAndSettle();
      final chosen = api.statePatches.last.color!;
      expect(chosen, isNot(0xFF3366));
      expect(api.statePatches.last.palette, 'custom');
      expect(controller.status!.customColor, chosen);
      expect(controller.actionError, isNull);
    },
  );

  testWidgets(
    'главный экран: слайдер лимита потребления отправляет currentLimitMa',
    (tester) async {
      final api = FakeMoonApi(status: makeStatus(currentLimitMa: 1800));
      final controller = await _pumpHome(tester, api: api);
      expect(find.text('Лимит потребления'), findsOneWidget);
      expect(find.text('1800 мА'), findsAtLeastNWidgets(1));
      var slider = tester.widget<Slider>(
        find.byKey(const Key('current-limit-slider')),
      );
      expect(slider.min, 100);
      expect(slider.max, 5000);
      slider.onChanged!(3000);
      await tester.pump();
      expect(find.text('3000 мА'), findsAtLeastNWidgets(1));
      slider = tester.widget<Slider>(
        find.byKey(const Key('current-limit-slider')),
      );
      slider.onChangeEnd!(3000);
      await tester.pumpAndSettle();
      expect(api.statePatches.last.currentLimitMa, 3000);
      expect(api.statePatches.last.power, isNull);
      expect(controller.status!.currentLimitMa, 3000);
      expect(find.text('3000 мА'), findsAtLeastNWidgets(1));
      expect(controller.actionError, isNull);
    },
  );

  testWidgets(
    'поиск находит несколько лун, приложение даёт выбрать нужный IP',
    (tester) async {
      final api = FakeMoonApi(status: makeStatus(version: '0.3.0'));
      final store = FakeDeviceStore();
      final discovery = FakeDiscoveryService(
        devices: const [
          DiscoveredDevice(
            ip: '192.168.0.115',
            port: 80,
            hostname: 'moonlamp',
            version: '0.3.0',
          ),
          DiscoveredDevice(
            ip: '192.168.0.116',
            port: 80,
            hostname: 'moonlamp',
            version: '0.3.0',
          ),
        ],
      );
      final controller = await _pumpHome(
        tester,
        api: api,
        store: store,
        discovery: discovery,
      );
      expect(find.text('Найдено несколько лун'), findsOneWidget);
      expect(find.byKey(const Key('found-lamp-192.168.0.115')), findsOneWidget);
      expect(find.byKey(const Key('found-lamp-192.168.0.116')), findsOneWidget);
      await tester.ensureVisible(
        find.byKey(const Key('found-lamp-192.168.0.116')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('found-lamp-192.168.0.116')));
      await tester.pumpAndSettle();
      expect(controller.isOnline, isTrue);
      expect(controller.endpoint, const DeviceEndpoint('192.168.0.116'));
      expect(store.endpoint, const DeviceEndpoint('192.168.0.116'));
      expect(find.text('Луна светит'), findsOneWidget);
    },
  );

  testWidgets(
    'шкала 5 минут: 20:00 показывает команды до 20:04, 20:05 — следующие, 23:59 в последнем интервале',
    (tester) async {
      final api = FakeMoonApi(
        status: makeStatus(localTime: '2026-12-24 20:00:00'),
        commands: const [
          ScheduleCommand(id: 1, minuteOfDay: 1201, brightness: 30),
          ScheduleCommand(id: 2, minuteOfDay: 1204, mode: 'stars'),
          ScheduleCommand(id: 3, minuteOfDay: 1200, power: true),
          ScheduleCommand(id: 4, minuteOfDay: 1205, brightness: 70),
          ScheduleCommand(id: 5, minuteOfDay: 1439, power: false),
          ScheduleCommand(id: 6, minuteOfDay: 1435, palette: 'ocean'),
        ],
      );
      await _pumpSchedule(tester, api);
      final timeline = find.byKey(const Key('schedule-timeline'));
      expect(tester.getSize(timeline).height, lessThan(6000));
      expect(tester.getSize(timeline).height, greaterThan(5000));

      // Шаг 20:00 (240) — три команды 20:00, 20:01 и 20:04.
      await tester.tapAt(Offset(210, _stepY(tester, 240)));
      await tester.pumpAndSettle();
      expect(find.text('20:00–20:04'), findsAtLeastNWidgets(1));
      expect(find.text('3 команды · 20:00–20:04'), findsOneWidget);
      expect(find.byKey(const Key('edit-command-1')), findsOneWidget);
      expect(find.byKey(const Key('edit-command-2')), findsOneWidget);
      expect(find.byKey(const Key('edit-command-3')), findsOneWidget);
      expect(find.byKey(const Key('edit-command-4')), findsNothing);
      expect(find.textContaining('20:01 · ежедневно'), findsOneWidget);
      // Дней недели в карточке больше нет.
      expect(find.textContaining('По будням'), findsNothing);
      expect(find.textContaining('Ежедневно'), findsNothing);

      // Следующий шаг 20:05 — только команда 20:05.
      await tester.tapAt(Offset(210, _stepY(tester, 241)));
      await tester.pumpAndSettle();
      expect(find.text('20:05–20:09'), findsAtLeastNWidgets(1));
      expect(find.byKey(const Key('edit-command-4')), findsOneWidget);
      expect(find.byKey(const Key('edit-command-1')), findsNothing);

      // Последний шаг 23:55–23:59 включает и 23:55, и 23:59.
      final scrollable = tester.state<ScrollableState>(
        find.ancestor(of: timeline, matching: find.byType(Scrollable)).first,
      );
      scrollable.position.jumpTo(scrollable.position.maxScrollExtent);
      await tester.pumpAndSettle();
      await tester.tapAt(Offset(210, _stepY(tester, 287)));
      await tester.pumpAndSettle();
      expect(find.text('23:55–23:59'), findsAtLeastNWidgets(1));
      expect(find.byKey(const Key('edit-command-5')), findsOneWidget);
      expect(find.byKey(const Key('edit-command-6')), findsOneWidget);
      expect(find.textContaining('23:59 · ежедневно'), findsOneWidget);
    },
  );

  testWidgets(
    'создание команды: со шкалы 20:00 можно выбрать 20:01 и сохранить точное время',
    (tester) async {
      final api = FakeMoonApi(
        status: makeStatus(localTime: '2026-12-24 20:00:00'),
      );
      final controller = await _pumpSchedule(tester, api);
      await tester.tapAt(Offset(210, _stepY(tester, 240)));
      await tester.pumpAndSettle();
      expect(find.text('20:00–20:04'), findsAtLeastNWidgets(1));
      await tester.tap(find.byKey(const Key('add-command')));
      await tester.pumpAndSettle();
      expect(find.text('Новая команда'), findsOneWidget);
      expect(find.text('20:00'), findsOneWidget);
      expect(find.text('Не изменять'), findsNWidgets(5));
      // В редакторе больше нет дней недели и переключателя активности.
      expect(find.byKey(const Key('day-toggle-0')), findsNothing);
      expect(find.text('Дни недели'), findsNothing);
      expect(find.byKey(const Key('toggle-enabled')), findsNothing);

      await tester.tap(find.byKey(const Key('editor-time')));
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.keyboard_outlined));
      await tester.pumpAndSettle();
      final fields = find.descendant(
        of: find.byType(TimePickerDialog),
        matching: find.byType(TextField),
      );
      await tester.enterText(fields.at(0), '20');
      await tester.enterText(fields.at(1), '01');
      await tester.tap(find.text('Готово'));
      await tester.pumpAndSettle();
      expect(find.text('20:01'), findsOneWidget);

      final powerSwitch = find.byKey(const Key('toggle-power'));
      await tester.ensureVisible(powerSwitch);
      await tester.pumpAndSettle();
      await tester.tap(powerSwitch);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('editor-save')));
      await tester.pumpAndSettle();
      final saved = controller.commands.single;
      expect(saved.minuteOfDay, 1201);
      expect(saved.power, isTrue);
      expect(saved.mode, isNull);
      expect(saved.brightness, isNull);
      // После сохранения карточка снова сгруппирована в интервал 20:00–20:04.
      expect(find.byKey(const Key('edit-command-1')), findsOneWidget);
      expect(find.textContaining('20:01 · ежедневно'), findsOneWidget);
    },
  );

  testWidgets(
    'редактор существующей команды с custom-цветом показывает выбор цвета и сохраняет новый оттенок',
    (tester) async {
      final api = FakeMoonApi(
        status: makeStatus(localTime: '2026-12-24 09:00:00'),
        commands: const [
          ScheduleCommand(
            id: 9,
            minuteOfDay: 9 * 60 + 1,
            palette: 'custom',
            color: 0x3366CC,
          ),
        ],
      );
      final controller = await _pumpSchedule(tester, api);
      await tester.tapAt(Offset(210, _stepY(tester, 108)));
      await tester.pumpAndSettle();
      expect(find.textContaining('Свой цвет #3366CC'), findsOneWidget);
      await tester.tap(find.byKey(const Key('edit-command-9')));
      await tester.pumpAndSettle();
      expect(find.text('09:01'), findsAtLeastNWidgets(1));
      expect(
        tester.widget<Switch>(find.byKey(const Key('toggle-palette'))).value,
        isTrue,
      );
      expect(find.textContaining('Свой цвет #3366CC'), findsAtLeastNWidgets(1));
      final pick = find.byKey(const Key('editor-pick-color'));
      await tester.ensureVisible(pick);
      await tester.pumpAndSettle();
      await tester.tap(pick);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('color-preset-FF4D9A')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('color-picker-apply')));
      await tester.pumpAndSettle();
      expect(find.textContaining('Свой цвет #FF4D9A'), findsAtLeastNWidgets(1));
      await tester.tap(find.byKey(const Key('editor-save')));
      await tester.pumpAndSettle();
      final saved = controller.commands.single;
      expect(saved.palette, 'custom');
      expect(saved.color, 0xFF4D9A);
      expect(saved.minuteOfDay, 9 * 60 + 1);
      expect(saved.power, isNull);
      expect(api.savedSchedules.single.single, saved);
    },
  );
}
