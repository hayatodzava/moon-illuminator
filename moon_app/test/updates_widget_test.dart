import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:moon_app/app_theme.dart';
import 'package:moon_app/main.dart';
import 'package:moon_app/screens/updates_screen.dart';
import 'package:moon_app/updater.dart';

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

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(loadMoonFonts);

  testWidgets(
    'экран обновлений показывает версии, скачивает прошивку на телефон и обновляет лампу',
    (tester) async {
      _usePhoneView(tester);
      final firmware = makeFirmwareBytes();
      final feed = FakeUpdateFeed(
        catalog: makeUpdateCatalog(firmware: firmware),
        firmwareBytes: firmware,
      );
      final api = FakeMoonApi(status: makeStatus(version: '0.1.0'))
        ..rebootVersionAfterUpload = '0.5.0';
      final controller = await startedController(
        api: api,
        firmwareRestartPoll: const Duration(milliseconds: 5),
        firmwareRestartTimeout: const Duration(milliseconds: 500),
      );
      addTearDown(controller.dispose);
      final temp = (await tester.runAsync(
        () => Directory.systemTemp.createTemp('moon_updates_ui_'),
      ))!;
      addTearDown(() async {
        if (await temp.exists()) await temp.delete(recursive: true);
      });
      final opened = <Uri>[];
      final updates = UpdateManager(
        device: controller,
        feed: feed,
        directoryProvider: () async => temp,
        urlOpener: (uri) async {
          opened.add(uri);
          return true;
        },
      );
      addTearDown(updates.dispose);
      await tester.runAsync(updates.checkForUpdates);

      await tester.pumpWidget(
        MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: buildMoonTheme(),
          home: UpdatesScreen(device: controller, updates: updates),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Обновления'), findsOneWidget);
      expect(
        find.text('GitHub · hayatodzava/moon-illuminator'),
        findsOneWidget,
      );
      // v0.5.1 — установленное приложение; доступная прошивка v0.5.0, ESP пока v0.1.0.
      expect(find.text('v0.5.1'), findsOneWidget);
      expect(find.text('v0.5.0'), findsOneWidget);
      expect(find.text('v0.6.0'), findsAtLeastNWidgets(1));
      expect(find.text('v0.1.0'), findsOneWidget);
      expect(find.byKey(const Key('download-app-button')), findsOneWidget);
      expect(find.byKey(const Key('download-firmware-button')), findsOneWidget);
      expect(
        tester
            .widget<FilledButton>(
              find.byKey(const Key('upload-firmware-button')),
            )
            .onPressed,
        isNull,
      );

      // APK приложения открывается во внешнем браузере по ссылке релиза.
      await tester.ensureVisible(find.byKey(const Key('download-app-button')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('download-app-button')));
      await tester.pump();
      expect(opened, hasLength(1));
      expect(opened.single.path, endsWith('moon-app-0.6.0.apk'));

      // Шаг 1: скачиваем прошивку в память телефона.
      await tester.runAsync(updates.downloadFirmwareToPhone);
      await tester.pumpAndSettle();
      expect(updates.downloading, isFalse);
      expect(updates.downloadError, isNull);
      expect(updates.downloadedFirmware, isNotNull);
      expect(find.textContaining('сохранена на телефоне'), findsOneWidget);
      final uploadButton = find.byKey(const Key('upload-firmware-button'));
      await tester.ensureVisible(uploadButton);
      await tester.pumpAndSettle();
      expect(tester.widget<FilledButton>(uploadButton).onPressed, isNotNull);

      // Шаг 2: подтверждение с предупреждением. Отмена ничего не отправляет.
      await tester.tap(uploadButton);
      await tester.pumpAndSettle();
      expect(find.text('Обновить прошивку лампы?'), findsOneWidget);
      expect(find.textContaining('Не выключайте её питание'), findsOneWidget);
      await tester.tap(find.text('Отмена'));
      await tester.pumpAndSettle();
      expect(api.uploadFirmwareCalls, 0);
      expect(updates.uploadSuccess, isFalse);

      // Загрузка в лампу и ожидание перезагрузки с новой версией.
      await tester.runAsync(updates.uploadDownloadedFirmware);
      await tester.pumpAndSettle();
      expect(api.uploadFirmwareCalls, 1);
      expect(api.uploadedFirmwareBytes, firmware);
      expect(api.uploadedFirmwareName, 'moon-controller-0.5.0.bin');
      expect(controller.status!.version, '0.5.0');
      expect(controller.isOnline, isTrue);
      expect(updates.uploadSuccess, isTrue);
      expect(updates.uploading, isFalse);
      expect(updates.uploadError, isNull);
      expect(
        find.textContaining('Прошивка лампы обновлена до v0.5.0'),
        findsOneWidget,
      );
      expect(find.byKey(const Key('upload-firmware-button')), findsNothing);
    },
  );

  testWidgets(
    'кнопка «Забыть Wi‑Fi» предупреждает о повторном первом подключении и сбрасывает связь',
    (tester) async {
      _usePhoneView(tester);
      final api = FakeMoonApi(
        status: makeStatus(version: '0.5.0', wifiProvisioned: true),
      );
      final discovery = FakeDiscoveryService();
      final controller = await startedController(
        api: api,
        discovery: discovery,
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

      await tester.tap(find.byKey(const Key('open-device-sheet')));
      await tester.pumpAndSettle();
      expect(find.text('Подключение'), findsOneWidget);
      final forgetButton = find.byKey(const Key('forget-wifi-button'));
      await tester.ensureVisible(forgetButton);
      await tester.pumpAndSettle();
      expect(
        find.textContaining('понадобится повторное первое подключение'),
        findsOneWidget,
      );

      await tester.tap(forgetButton);
      await tester.pumpAndSettle();
      expect(find.text('Забыть Wi‑Fi на лампе?'), findsOneWidget);
      expect(
        find.textContaining('Понадобится заново пройти первое подключение'),
        findsOneWidget,
      );
      expect(find.textContaining('MoonLamp-Setup'), findsAtLeastNWidgets(1));
      // Отмена в предупреждении ничего не стирает.
      await tester.tap(find.text('Отмена'));
      await tester.pumpAndSettle();
      expect(api.forgetWifiCalls, 0);
      expect(controller.isOnline, isTrue);

      await tester.tap(forgetButton);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('confirm-forget-wifi')));
      await tester.pumpAndSettle();
      expect(api.forgetWifiCalls, 1);
      expect(controller.isOnline, isFalse);
      expect(controller.status, isNull);
      expect(find.byKey(const Key('forget-wifi-button')), findsNothing);
      expect(find.text('Нужно заново настроить Wi‑Fi'), findsOneWidget);
      expect(
        find.textContaining('Лампа создала точку MoonLamp-Setup'),
        findsOneWidget,
      );
      expect(find.text('Найти луну в сети'), findsOneWidget);

      // Даём SnackBar штатно скрыться, чтобы не оставалось таймера.
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
    },
  );

  testWidgets('ошибка проверки GitHub показывается на экране обновлений', (
    tester,
  ) async {
    _usePhoneView(tester);
    final controller = await startedController();
    addTearDown(controller.dispose);
    final feed = FakeUpdateFeed(
      error: const UpdateException('Нет доступа к GitHub.'),
    );
    final updates = UpdateManager(device: controller, feed: feed);
    addTearDown(updates.dispose);
    await tester.runAsync(updates.checkForUpdates);
    await tester.pumpWidget(
      MaterialApp(
        theme: buildMoonTheme(),
        home: UpdatesScreen(device: controller, updates: updates),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Нет доступа к GitHub.'), findsOneWidget);
    expect(find.byKey(const Key('download-app-button')), findsNothing);
    expect(find.byKey(const Key('download-firmware-button')), findsNothing);
  });
}
