import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moon_app/app_theme.dart';
import 'package:moon_app/controller.dart';
import 'package:moon_app/device_finder.dart';
import 'package:moon_app/main.dart';

import 'support/fakes.dart';
import 'support/test_fonts.dart';

void _usePhoneView(WidgetTester tester) {
  tester.view.physicalSize = const Size(412, 1200);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(() {
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });
}

Future<MoonController> _pumpHome(
  WidgetTester tester,
  FakeMoonApi api, {
  Duration offlineGrace = Duration.zero,
  int offlineMinimumFailures = 1,
  DateTime Function()? clock,
}) async {
  _usePhoneView(tester);
  final controller = await startedController(
    api: api,
    offlineGrace: offlineGrace,
    offlineMinimumFailures: offlineMinimumFailures,
    clock: clock,
  );
  addTearDown(controller.dispose);
  await tester.pumpWidget(
    MoonApp(key: UniqueKey(), controller: controller, autoCheckUpdates: false),
  );
  await tester.pumpAndSettle();
  return controller;
}

Future<MoonController> _pumpSheetHost(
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
      home: Scaffold(
        body: Builder(
          builder: (context) => Center(
            child: ElevatedButton(
              key: const Key('open-sheet'),
              onPressed: () => showDeviceSheet(context, controller),
              child: const Text('Открыть'),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return controller;
}

Future<void> _openSheet(WidgetTester tester) async {
  await tester.tap(find.byKey(const Key('open-sheet')));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 350));
  await tester.pump(const Duration(milliseconds: 350));
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(loadMoonFonts);

  testWidgets(
    'режим «Часы»: карточка направления, переключатель и роли цветов',
    (tester) async {
      final api = FakeMoonApi(
        status: makeStatus(
          mode: 'clock',
          palette: 'custom3',
          customColor: 0x112233,
          gradientColor2: 0x445566,
          gradientColor3: 0x778899,
          clockClockwise: true,
          localTime: '2026-12-29 03:00:00',
        ),
      );
      final controller = await _pumpHome(tester, api);

      // 17-й эффект есть в каталоге и выбран.
      expect(find.text('17 режимов'), findsOneWidget);
      expect(find.byKey(const Key('effect-clock')), findsOneWidget);
      // Карточка направления часов видна только в этом режиме.
      expect(find.text('Направление часов'), findsOneWidget);
      expect(find.text('По часовой стрелке'), findsOneWidget);
      expect(find.text('Против часовой стрелки'), findsNothing);
      expect(find.byKey(const Key('clock-direction-label')), findsOneWidget);
      final card = find.byKey(const Key('clock-direction-switch'));
      expect(tester.widget<Switch>(card).value, isTrue);

      await tester.ensureVisible(card);
      await tester.pumpAndSettle();
      await tester.tap(card);
      await tester.pumpAndSettle();

      expect(api.statePatches, hasLength(1));
      expect(api.statePatches.single.clockClockwise, isFalse);
      expect(api.statePatches.single.mode, isNull);
      expect(controller.status!.clockClockwise, isFalse);
      expect(find.text('Против часовой стрелки'), findsOneWidget);
      expect(find.text('По часовой стрелке'), findsNothing);
      expect(tester.widget<Switch>(card).value, isFalse);

      // Обратно по часовой.
      await tester.tap(card);
      await tester.pumpAndSettle();
      expect(api.statePatches.last.clockClockwise, isTrue);
      expect(tester.widget<Switch>(card).value, isTrue);
      expect(find.text('По часовой стрелке'), findsOneWidget);
    },
  );

  testWidgets('карточки направления часов нет в обычном режиме', (tester) async {
    final api = FakeMoonApi(status: makeStatus(mode: 'breathe'));
    await _pumpHome(tester, api);
    expect(find.text('Направление часов'), findsNothing);
    expect(find.byKey(const Key('clock-direction-switch')), findsNothing);
  });

  testWidgets(
    'DeviceSheet: открыт при offline, фоновое восстановление связи закрывает окно и показывает SnackBar',
    (tester) async {
      final api = FakeMoonApi()..offline = true;
      final controller = await _pumpSheetHost(tester, api);
      expect(controller.phase, ConnectionPhase.offline);

      await _openSheet(tester);
      expect(find.text('Подключение'), findsOneWidget);
      expect(find.byKey(const Key('connection-banner-title')), findsOneWidget);
      expect(find.text('Нет связи'), findsOneWidget);

      // Лампа вернулась в сеть, фоновый опрос это обнаружил.
      api.offline = false;
      expect(await controller.refresh(), isTrue);
      await tester.pump();
      expect(controller.phase, ConnectionPhase.online);
      expect(find.text('Подключено'), findsOneWidget);
      expect(find.textContaining('192.168.1.42'), findsAtLeastNWidgets(1));
      // Окно ещё открыто в момент показа зелёного баннера.
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Подключение'), findsOneWidget);

      // После ~800 мс окно закрывается само, SnackBar — на Home.
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pumpAndSettle();
      expect(find.text('Подключение'), findsNothing);
      expect(find.byKey(const Key('connection-banner-title')), findsNothing);
      expect(find.text('Подключено: Луна · 192.168.1.42'), findsOneWidget);

      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
    },
  );

  testWidgets(
    'DeviceSheet: ручное подключение по адресу тоже закрывает окно после перехода в online',
    (tester) async {
      final api = FakeMoonApi()..offline = true;
      final controller = await _pumpSheetHost(tester, api);
      await _openSheet(tester);
      expect(find.text('Подключение'), findsOneWidget);

      api.offline = false;
      await tester.enterText(find.byType(TextField), '192.168.1.42');
      final connectButton = find.byKey(const Key('connect-manual-button'));
      await tester.ensureVisible(connectButton);
      await tester.pumpAndSettle();
      await tester.tap(connectButton);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(controller.phase, ConnectionPhase.online);
      expect(find.text('Подключено'), findsOneWidget);

      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Подключение'), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pumpAndSettle();
      expect(find.text('Подключение'), findsNothing);
      expect(find.text('Подключено: Луна · 192.168.1.42'), findsOneWidget);
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
    },
  );

  testWidgets(
    'DeviceSheet: если открыт уже online — баннер «Подключено» есть, окно само не закрывается',
    (tester) async {
      final api = FakeMoonApi(status: makeStatus(version: '0.5.0'));
      final controller = await _pumpSheetHost(tester, api);
      await _openSheet(tester);
      expect(find.text('Подключено'), findsOneWidget);
      expect(find.textContaining('Луна · 192.168.1.42 · прошивка 0.5.0'), findsOneWidget);
      expect(find.text('Подключение'), findsOneWidget);

      await tester.pump(const Duration(seconds: 2));
      await tester.pumpAndSettle();
      expect(find.text('Подключение'), findsOneWidget);
      expect(controller.phase, ConnectionPhase.online);
      expect(find.byKey(const Key('connection-banner-title')), findsOneWidget);
      // Закрытие пользователем ничего не возвращает — SnackBar не нужен.
      await tester.tap(find.byTooltip('Закрыть'));
      await tester.pumpAndSettle();
      expect(find.text('Подключение'), findsNothing);
      expect(find.textContaining('Подключено: Луна'), findsNothing);
    },
  );

  testWidgets(
    'короткий сбой: в шапке «Проверяем связь…», без красного баннера и без блокировки; после grace — offline',
    (tester) async {
      var now = DateTime(2026, 12, 29, 12);
      final api = FakeMoonApi(status: makeStatus(mode: 'clock'));
      final controller = await _pumpHome(
        tester,
        api,
        offlineGrace: const Duration(seconds: 12),
        offlineMinimumFailures: 2,
        clock: () => now,
      );
      expect(find.text('В сети'), findsOneWidget);
      expect(find.text('Связь с Луной потеряна'), findsNothing);

      api.offline = true;
      expect(await controller.refresh(), isFalse);
      await tester.pump();
      expect(find.text('Проверяем связь…'), findsOneWidget);
      expect(find.text('Связь с Луной потеряна'), findsNothing);
      expect(find.text('Нет связи'), findsNothing);
      expect(controller.isOnline, isTrue);
      // Управление не блокируется: карточка часов на месте и активна.
      expect(find.byKey(const Key('clock-direction-switch')), findsOneWidget);
      final switchWidget = tester.widget<Switch>(
        find.byKey(const Key('clock-direction-switch')),
      );
      expect(switchWidget.onChanged, isNotNull);

      // Восстановление: шапка снова зелёная «В сети».
      api.offline = false;
      expect(await controller.refresh(), isTrue);
      await tester.pump();
      expect(find.text('В сети'), findsOneWidget);
      expect(find.text('Проверяем связь…'), findsNothing);

      // Устойчивая потеря: два сбоя и не меньше 12 секунд.
      api.offline = true;
      expect(await controller.refresh(), isFalse);
      now = now.add(const Duration(seconds: 12));
      expect(await controller.refresh(), isFalse);
      await tester.pump();
      expect(controller.phase, ConnectionPhase.offline);
      expect(find.text('Нет связи'), findsOneWidget);
      expect(find.text('Связь с Луной потеряна'), findsOneWidget);
      await tester.pumpAndSettle();
    },
  );
}
