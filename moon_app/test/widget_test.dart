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

void _usePhoneView(WidgetTester tester, {Size size = const Size(412, 1000)}) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(() {
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });
}

Future<(MoonController, FakeMoonApi)> _pumpHome(
  WidgetTester tester, {
  FakeMoonApi? api,
}) async {
  _usePhoneView(tester);
  final fakeApi = api ?? FakeMoonApi();
  final controller = await startedController(api: fakeApi);
  addTearDown(controller.dispose);
  await tester.pumpWidget(
    MoonApp(key: UniqueKey(), controller: controller, autoCheckUpdates: false),
  );
  await tester.pumpAndSettle();
  return (controller, fakeApi);
}

Future<(MoonController, FakeMoonApi)> _pumpSchedule(
  WidgetTester tester, {
  required FakeMoonApi api,
}) async {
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
  return (controller, api);
}

double _timelineY(WidgetTester tester, int minute) {
  final topLeft = tester.getTopLeft(find.byKey(const Key('schedule-timeline')));
  return topLeft.dy + 28.0 + minute * 7.0;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(loadMoonFonts);

  group('Главный экран', () {
    testWidgets(
      'показывает состояние, эффекты и палитры; управление уходит в API',
      (tester) async {
        final (controller, api) = await _pumpHome(
          tester,
          api: FakeMoonApi(
            status: makeStatus(power: true, brightness: 60),
            commands: const [
              ScheduleCommand(
                id: 1,
                minuteOfDay: 540,
                daysMask: kAllDaysMask,
                enabled: true,
                brightness: 30,
              ),
            ],
          ),
        );
        expect(find.text('ЛУНА'), findsOneWidget);
        expect(find.text('Луна светит'), findsOneWidget);
        expect(find.text('60%'), findsAtLeastNWidgets(1));
        expect(find.text('Дыхание'), findsAtLeastNWidgets(1));
        expect(find.text('В сети'), findsOneWidget);
        expect(find.byKey(const Key('effect-meteor')), findsOneWidget);
        expect(find.byKey(const Key('effect-confetti')), findsOneWidget);
        expect(find.byKey(const Key('open-schedule')), findsOneWidget);
        expect(find.textContaining('82 LED'), findsOneWidget);
        expect(find.textContaining('22,6 °C в комнате'), findsOneWidget);
        expect(controller.status!.temperatureLabel, '22,6 °C');

        // Выключение питания.
        await tester.tap(find.byKey(const Key('power-button')));
        await tester.pumpAndSettle();
        expect(api.statePatches.last.power, isFalse);
        expect(controller.status!.power, isFalse);
        expect(find.text('Луна спит'), findsOneWidget);

        // Слайдер яркости: во время перетаскивания показываем черновик,
        // по отпусканию отправляем итоговое значение.
        var slider = tester.widget<Slider>(
          find.byKey(const Key('brightness-slider')),
        );
        slider.onChanged!(77);
        await tester.pump();
        expect(find.text('77%'), findsOneWidget);
        slider = tester.widget<Slider>(
          find.byKey(const Key('brightness-slider')),
        );
        slider.onChangeEnd!(77);
        await tester.pumpAndSettle();
        expect(api.statePatches.last.brightness, 77);
        expect(controller.status!.brightness, 77);
        expect(find.text('77%'), findsOneWidget);

        // Включаем обратно и переключаем анимацию.
        await tester.tap(find.byKey(const Key('power-button')));
        await tester.pumpAndSettle();
        expect(controller.status!.power, isTrue);

        await tester.ensureVisible(find.byKey(const Key('effect-stars')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('effect-stars')));
        await tester.pumpAndSettle();
        expect(api.statePatches.last.mode, 'stars');
        expect(controller.status!.mode, 'stars');
        expect(find.text('Звёздная пыль'), findsAtLeastNWidgets(1));

        await tester.ensureVisible(find.byKey(const Key('palette-ocean')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('palette-ocean')));
        await tester.pumpAndSettle();
        expect(api.statePatches.last.palette, 'ocean');
        expect(controller.status!.palette, 'ocean');

        var speedSlider = tester.widget<Slider>(
          find.byKey(const Key('speed-slider')),
        );
        speedSlider.onChanged!(75);
        await tester.pump();
        speedSlider = tester.widget<Slider>(
          find.byKey(const Key('speed-slider')),
        );
        speedSlider.onChangeEnd!(75);
        await tester.pumpAndSettle();
        expect(api.statePatches.last.speed, 75);
        expect(controller.status!.speed, 75);
        expect(controller.actionError, isNull);
        expect(controller.isOnline, isTrue);
      },
    );

    testWidgets(
      'показывает комнатную температуру без ограничения яркости и предупреждает о пропаже датчика',
      (tester) async {
        final (controller, _) = await _pumpHome(
          tester,
          api: FakeMoonApi(
            status: makeStatus(
              brightness: 80,
              temperature: 23.4,
              temperatureValid: true,
              outputOn: true,
            ),
          ),
        );
        expect(find.text('23,4 °C в комнате'), findsOneWidget);
        expect(find.text('Луна светит'), findsOneWidget);
        expect(find.textContaining('Тёплый режим'), findsNothing);
        expect(find.textContaining('Перегрев'), findsNothing);
        expect(controller.status!.brightness, 80);
        expect(controller.status!.outputOn, isTrue);

        await _pumpHome(
          tester,
          api: FakeMoonApi(
            status: makeStatus(
              temperature: null,
              temperatureValid: false,
              outputOn: true,
            ),
          ),
        );
        expect(find.text('Датчик комнаты не отвечает'), findsOneWidget);
        expect(find.textContaining('DS18B20'), findsOneWidget);
        expect(
          find.textContaining('Свет при этом продолжает работать'),
          findsOneWidget,
        );
        expect(find.text('Луна светит'), findsOneWidget);
      },
    );

    testWidgets('режим точки настройки показывает инструкцию Wi-Fi', (
      tester,
    ) async {
      await _pumpHome(
        tester,
        api: FakeMoonApi(
          status: makeStatus(
            connected: false,
            portalActive: true,
            wifiProvisioned: false,
            wifiMode: 'setup',
            ip: '192.168.4.1',
            apSsid: 'MoonLamp-Setup',
            rssi: 0,
          ),
        ),
      );
      expect(find.text('Луна ждёт данные вашей Wi-Fi'), findsOneWidget);
      expect(find.textContaining('MoonLamp-Setup'), findsAtLeastNWidgets(1));
      expect(find.textContaining('http://192.168.4.1'), findsOneWidget);
      expect(find.text('Настройка'), findsOneWidget);
      expect(find.text('Точка MoonLamp-Setup'), findsOneWidget);
      // Управление по локальной сети продолжает работать, даже если STA нет.
      expect(find.byKey(const Key('power-button')), findsOneWidget);
    });

    testWidgets(
      'при потере связи показывает баннер, сохраняет последний статус',
      (tester) async {
        final (controller, api) = await _pumpHome(tester);
        expect(find.text('Связь с Луной потеряна'), findsNothing);
        api.offline = true;
        await controller.refresh();
        await tester.pumpAndSettle();
        expect(controller.isOnline, isFalse);
        expect(find.text('Связь с Луной потеряна'), findsOneWidget);
        expect(find.text('Нет связи'), findsOneWidget);
        expect(find.text('Луна светит'), findsOneWidget);
        expect(find.text('Подключение'), findsOneWidget);
      },
    );

    testWidgets('без найденной лампы показывает экран первичного подключения', (
      tester,
    ) async {
      _usePhoneView(tester);
      final api = FakeMoonApi()..offline = true;
      final controller = await startedController(
        api: api,
        discovery: FakeDiscoveryService(),
      );
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        MoonApp(
          key: UniqueKey(),
          controller: controller,
          autoCheckUpdates: false,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Луна пока не на связи'), findsOneWidget);
      expect(find.byKey(const Key('discover-button')), findsOneWidget);
      expect(find.text('Найти луну в сети'), findsOneWidget);
      expect(find.text('Подключиться по адресу'), findsOneWidget);
    });

    testWidgets('кнопка «Расписание» открывает экран шкалы', (tester) async {
      final (controller, api) = await _pumpHome(tester);
      expect(controller.isOnline, isTrue);
      await tester.tap(find.byKey(const Key('open-schedule')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('schedule-timeline')), findsOneWidget);
      expect(find.byKey(const Key('minute-panel')), findsNothing);
      expect(api.savedSchedules, isEmpty);
    });
  });

  group('Расписание', () {
    FakeMoonApi scheduleApi() => FakeMoonApi(
      status: makeStatus(localTime: '2026-12-22 09:00:00'),
      commands: const [
        ScheduleCommand(
          id: 1,
          minuteOfDay: 540,
          daysMask: kAllDaysMask,
          enabled: true,
          brightness: 30,
        ),
        ScheduleCommand(
          id: 2,
          minuteOfDay: 540,
          daysMask: 0x1F,
          enabled: false,
          power: false,
        ),
        ScheduleCommand(
          id: 5,
          minuteOfDay: 720,
          daysMask: kAllDaysMask,
          enabled: true,
          mode: 'stars',
          palette: 'ocean',
        ),
      ],
    );

    testWidgets('шкала длинная и прокручиваемая, от 00:00 до 23:59', (
      tester,
    ) async {
      final (_, _) = await _pumpSchedule(tester, api: scheduleApi());
      final timeline = find.byKey(const Key('schedule-timeline'));
      expect(timeline, findsOneWidget);
      expect(tester.getSize(timeline).height, greaterThan(10000));
      final scrollable = tester.state<ScrollableState>(
        find.ancestor(of: timeline, matching: find.byType(Scrollable)).first,
      );
      expect(scrollable.position.maxScrollExtent, greaterThan(8500));
      // Открытие подводит шкалу к текущему времени (около 09:00).
      expect(scrollable.position.pixels, greaterThan(3000));
      final before = scrollable.position.pixels;
      await tester.dragFrom(const Offset(200, 350), const Offset(0, -180));
      await tester.pumpAndSettle();
      expect(scrollable.position.pixels, greaterThan(before));
      // Верхняя часть доступна прокруткой до 00:00.
      scrollable.position.jumpTo(0);
      await tester.pump();
      expect(scrollable.position.pixels, 0);
      expect(
        scrollable.position.maxScrollExtent,
        greaterThanOrEqualTo(timelineHeightMinusViewport),
      );
    });

    testWidgets(
      'мини-меню не модальное: шкала листается и принимает новые нажатия',
      (tester) async {
        final (_, _) = await _pumpSchedule(tester, api: scheduleApi());
        final timeline = find.byKey(const Key('schedule-timeline'));
        final scrollable = tester.state<ScrollableState>(
          find.ancestor(of: timeline, matching: find.byType(Scrollable)).first,
        );
        final barriersBefore = find.byType(ModalBarrier).evaluate().length;
        final focusBefore = FocusManager.instance.primaryFocus;

        await tester.tapAt(Offset(210, _timelineY(tester, 540)));
        await tester.pumpAndSettle();
        final panel = find.byKey(const Key('minute-panel'));
        expect(panel, findsOneWidget);
        expect(find.text('09:00'), findsOneWidget);
        expect(find.text('2 команды на это время'), findsOneWidget);
        expect(find.byKey(const Key('edit-command-1')), findsOneWidget);
        expect(find.byKey(const Key('edit-command-2')), findsOneWidget);
        expect(find.textContaining('выключена'), findsOneWidget);
        expect(find.byType(ModalBarrier).evaluate().length, barriersBefore);
        expect(FocusManager.instance.primaryFocus, same(focusBefore));

        // Не закрывая меню, нажимаем на свободное время 09:30 на той же шкале.
        final y0930 = _timelineY(tester, 570);
        expect(y0930, lessThan(tester.getTopLeft(panel).dy));
        await tester.tapAt(Offset(210, y0930));
        await tester.pumpAndSettle();
        expect(panel, findsOneWidget);
        expect(find.text('09:30'), findsOneWidget);
        expect(find.textContaining('команд пока нет'), findsOneWidget);
        expect(find.byKey(const Key('edit-command-1')), findsNothing);
        expect(find.byType(ModalBarrier).evaluate().length, barriersBefore);
        expect(FocusManager.instance.primaryFocus, same(focusBefore));

        // И листаем шкалу, пока меню остаётся открытым.
        final before = scrollable.position.pixels;
        await tester.dragFrom(const Offset(180, 300), const Offset(0, -140));
        await tester.pumpAndSettle();
        expect(scrollable.position.pixels, greaterThan(before));
        expect(panel, findsOneWidget);
        expect(find.byType(ModalBarrier).evaluate().length, barriersBefore);
      },
    );

    testWidgets(
      'создание команды: по умолчанию всё «Не изменять», сохраняется только включённое',
      (tester) async {
        final (controller, api) = await _pumpSchedule(
          tester,
          api: scheduleApi(),
        );
        await tester.tapAt(Offset(210, _timelineY(tester, 570)));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('minute-panel')), findsOneWidget);
        await tester.tap(find.byKey(const Key('add-command')));
        await tester.pumpAndSettle();

        expect(find.text('Новая команда'), findsOneWidget);
        expect(find.text('09:30'), findsOneWidget);
        expect(find.text('Не изменять'), findsNWidgets(5));
        expect(find.textContaining('Пока ничего не выбрано'), findsOneWidget);

        final powerSwitch = find.byKey(const Key('toggle-power'));
        await tester.ensureVisible(powerSwitch);
        await tester.pumpAndSettle();
        await tester.tap(powerSwitch);
        await tester.pumpAndSettle();
        expect(find.text('Не изменять'), findsNWidgets(4));
        expect(find.text('Включить свет'), findsAtLeastNWidgets(1));

        // Проверяем, что незаполненная команда не уходит на лампу.
        await tester.tap(find.byKey(const Key('editor-save')));
        await tester.pumpAndSettle();
        expect(api.savedSchedules, hasLength(1));
        const expected = ScheduleCommand(
          id: 6,
          minuteOfDay: 570,
          daysMask: kAllDaysMask,
          enabled: true,
          power: true,
        );
        expect(api.savedSchedules.single, hasLength(4));
        expect(api.savedSchedules.single, contains(expected));
        expect(controller.commands, contains(expected));
        expect(controller.commands.map((c) => c.minuteOfDay), [
          540,
          540,
          570,
          720,
        ]);
        expect(controller.status!.commandsCount, 4);
        // После сохранения снова видна шкала с открытым меню 09:30 и новой карточкой.
        expect(find.byKey(const Key('schedule-timeline')), findsOneWidget);
        expect(find.byKey(const Key('minute-panel')), findsOneWidget);
        expect(find.text('09:30'), findsOneWidget);
        expect(find.byKey(const Key('edit-command-6')), findsOneWidget);
        expect(find.text('1 команда на это время'), findsOneWidget);
      },
    );

    testWidgets(
      'пустую команду нельзя сохранить: показывается ошибка валидации',
      (tester) async {
        final (controller, api) = await _pumpSchedule(
          tester,
          api: scheduleApi(),
        );
        await tester.tapAt(Offset(210, _timelineY(tester, 570)));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('add-command')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('editor-save')));
        await tester.pumpAndSettle();
        expect(find.textContaining('хотя бы один параметр'), findsOneWidget);
        expect(find.text('Новая команда'), findsOneWidget);
        expect(api.savedSchedules, isEmpty);
        expect(controller.commands, hasLength(3));
      },
    );

    testWidgets(
      'карточка открывает редактор с текущими параметрами; пикер времени открывается; удаление подтверждается',
      (tester) async {
        final (controller, api) = await _pumpSchedule(
          tester,
          api: scheduleApi(),
        );
        await tester.tapAt(Offset(210, _timelineY(tester, 540)));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('edit-command-1')));
        await tester.pumpAndSettle();

        expect(find.text('Команда'), findsOneWidget);
        expect(find.text('09:00'), findsOneWidget);
        expect(
          tester.widget<Switch>(find.byKey(const Key('toggle-power'))).value,
          isFalse,
        );
        expect(
          tester
              .widget<Switch>(find.byKey(const Key('toggle-brightness')))
              .value,
          isTrue,
        );
        expect(
          tester.widget<Switch>(find.byKey(const Key('toggle-mode'))).value,
          isFalse,
        );
        expect(find.text('Не изменять'), findsNWidgets(4));
        expect(find.textContaining('Яркость 30%'), findsAtLeastNWidgets(1));

        // Время меняется в стандартном 24-часовом пикере.
        await tester.tap(find.byKey(const Key('editor-time')));
        await tester.pumpAndSettle();
        expect(find.byType(TimePickerDialog), findsOneWidget);
        await tester.tap(find.text('Отмена'));
        await tester.pumpAndSettle();
        expect(find.byType(TimePickerDialog), findsNothing);
        expect(find.text('Команда'), findsOneWidget);

        // Вводим новое время 10:45 в текстовом режиме пикера и подтверждаем.
        await tester.tap(find.byKey(const Key('editor-time')));
        await tester.pumpAndSettle();
        await tester.tap(find.byIcon(Icons.keyboard_outlined));
        await tester.pumpAndSettle();
        final timeFields = find.descendant(
          of: find.byType(TimePickerDialog),
          matching: find.byType(TextField),
        );
        expect(timeFields, findsNWidgets(2));
        await tester.enterText(timeFields.at(0), '10');
        await tester.enterText(timeFields.at(1), '45');
        await tester.tap(find.text('Готово'));
        await tester.pumpAndSettle();
        expect(find.byType(TimePickerDialog), findsNothing);
        expect(find.text('10:45'), findsOneWidget);
        expect(find.textContaining('Яркость 30%'), findsAtLeastNWidgets(1));

        // Удаление из редактора: сначала подтверждение, затем API и возврат.
        await tester.ensureVisible(find.byKey(const Key('editor-delete')));
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const Key('editor-delete')));
        await tester.pumpAndSettle();
        expect(find.text('Удалить команду?'), findsOneWidget);
        expect(find.textContaining('сразу изменит расписание'), findsOneWidget);
        await tester.tap(find.byKey(const Key('confirm-delete')));
        await tester.pumpAndSettle();
        expect(find.byKey(const Key('schedule-timeline')), findsOneWidget);
        expect(find.text('Удалить команду?'), findsNothing);
        expect(api.savedSchedules, hasLength(1));
        expect(api.savedSchedules.single.map((c) => c.id), [2, 5]);
        expect(controller.commands.map((c) => c.id), [2, 5]);
        expect(controller.status!.commandsCount, 2);
        expect(find.byKey(const Key('edit-command-1')), findsNothing);
        expect(find.byKey(const Key('edit-command-2')), findsOneWidget);
        expect(find.text('1 команда на это время'), findsOneWidget);
      },
    );
  });
}

// Нижняя граница maxScrollExtent: высота шкалы (10136) + нижний отступ (28)
// минус высота видимой области. В тесте проверяем только разумный минимум.
const double timelineHeightMinusViewport = 8500;
