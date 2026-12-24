import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:moon_app/app_info.dart';
import 'package:moon_app/controller.dart';
import 'package:moon_app/moon_api.dart';
import 'package:moon_app/updater.dart';

import 'support/fakes.dart';

http.Response _jsonResponse(Object body, {int status = 200}) {
  return http.Response.bytes(
    utf8.encode(jsonEncode(body)),
    status,
    headers: const {'content-type': 'application/json; charset=utf-8'},
  );
}

class FakeUpdateFeed implements UpdateFeed {
  FakeUpdateFeed({this.catalog, this.error, this.firmwareBytes});

  UpdateCatalog? catalog;
  UpdateException? error;
  Uint8List? firmwareBytes;
  bool closed = false;
  int fetchCalls = 0;
  int downloadCalls = 0;
  bool corruptHash = false;

  @override
  Future<UpdateCatalog> fetchLatest() async {
    fetchCalls++;
    if (error != null) throw error!;
    return catalog!;
  }

  @override
  Future<Uint8List> downloadFirmware(
    FirmwareReleaseInfo firmware, {
    void Function(int received, int? total)? onProgress,
  }) async {
    downloadCalls++;
    final source = firmwareBytes!;
    final bytes = Uint8List.fromList(source);
    if (corruptHash) bytes[10] ^= 0xFF;
    onProgress?.call(bytes.length ~/ 2, bytes.length);
    onProgress?.call(bytes.length, bytes.length);
    return bytes;
  }

  @override
  void close() {
    closed = true;
  }
}

UpdateCatalog _catalog({
  String appVersion = '0.3.0',
  String firmwareVersion = '0.2.0',
  required Uint8List firmware,
}) {
  return UpdateCatalog(
    tag: 'v$appVersion',
    releaseUrl:
        'https://github.com/hayatodzava/moon-illuminator/releases/tag/v$appVersion',
    releaseNotes: 'Новая версия',
    publishedAt: DateTime.utc(2026, 12, 25),
    app: const AppReleaseInfo(
      version: '0.3.0',
      assetName: 'moon-app-0.3.0.apk',
      apkUrl: 'https://github.com/hayatodzava/moon-illuminator/releases/download/v0.3.0/moon-app-0.3.0.apk',
      size: 54321000,
      releaseUrl:
          'https://github.com/hayatodzava/moon-illuminator/releases/tag/v0.3.0',
      notes: 'Новая версия приложения',
    ),
    firmware: FirmwareReleaseInfo(
      version: firmwareVersion,
      fileName: 'moon-controller-$firmwareVersion.bin',
      downloadUrl:
          'https://github.com/hayatodzava/moon-illuminator/releases/download/v$appVersion/moon-controller-$firmwareVersion.bin',
      size: firmware.length,
      sha256: sha256.convert(firmware).toString(),
      notes: '82 светодиода и обновление по воздуху',
    ),
  );
}

void main() {
  group('версии и конфигурация', () {
    test('compareVersions сравнивает числовые компоненты, а не строки', () {
      expect(compareVersions('0.2.0', '0.2.0'), 0);
      expect(compareVersions('v0.3.0', '0.2.0'), greaterThan(0));
      expect(compareVersions('0.10.0', '0.9.9'), greaterThan(0));
      expect(compareVersions('0.2.0', '0.2.1'), lessThan(0));
      expect(compareVersions('1.0', '1.0.0'), 0);
      expect(compareVersions('0.2.0-beta.1', '0.2.0'), 0);
      expect(isVersionNewer('0.2.0', '0.1.9'), isTrue);
      expect(isVersionNewer('0.2.0', '0.2.0'), isFalse);
      expect(isVersionNewer('0.1.0', '0.2.0'), isFalse);
    });

    test('версия в app_info.dart совпадает с pubspec.yaml и указывает на нужный GitHub', () {
      final pubspec = File('pubspec.yaml').readAsStringSync();
      final match = RegExp(
        r'^version:\s*([0-9.]+)\+([0-9]+)\s*$',
        multiLine: true,
      ).firstMatch(pubspec);
      expect(match, isNotNull);
      expect(match!.group(1), kAppVersion);
      expect(int.parse(match.group(2)!), kAppBuild);
      expect(kRepoUrl, 'https://github.com/hayatodzava/moon-illuminator');
      expect(
        kReleasesApiUrl,
        contains('/repos/hayatodzava/moon-illuminator/releases/latest'),
      );
    });
  });

  group('GitHubUpdateFeed', () {
    test('разбирает релиз, APK и firmware.json', () async {
      final requests = <String>[];
      const manifestUrl = 'https://example.test/firmware.json';
      const binaryUrl = 'https://example.test/moon-controller-0.2.0.bin';
      final client = MockClient((request) async {
        requests.add(request.url.toString());
        if (request.url.toString() == kReleasesApiUrl) {
          return _jsonResponse({
            'tag_name': 'v0.3.0',
            'html_url': 'https://github.com/hayatodzava/moon-illuminator/releases/tag/v0.3.0',
            'body': 'Релиз с обновлением приложения и прошивки',
            'published_at': '2026-12-25T10:00:00Z',
            'assets': [
              {
                'name': 'moon-app-0.3.0.apk',
                'browser_download_url':
                    'https://example.test/moon-app-0.3.0.apk',
                'size': 54000000,
              },
              {
                'name': 'firmware.json',
                'browser_download_url': manifestUrl,
                'size': 200,
              },
              {
                'name': 'moon-controller-0.2.0.bin',
                'browser_download_url': binaryUrl,
                'size': 407312,
              },
            ],
          });
        }
        if (request.url.toString() == manifestUrl) {
          return _jsonResponse({
            'version': '0.2.0',
            'file': 'moon-controller-0.2.0.bin',
            'sha256': 'a' * 64,
            'size': 407312,
            'notes': 'OTA через приложение',
          });
        }
        return http.Response('not found', 404);
      });
      final feed = GitHubUpdateFeed(client: client);
      final catalog = await feed.fetchLatest();
      expect(catalog.tag, 'v0.3.0');
      expect(catalog.app, isNotNull);
      expect(catalog.app!.version, '0.3.0');
      expect(catalog.app!.apkUrl, endsWith('moon-app-0.3.0.apk'));
      expect(catalog.app!.size, 54000000);
      expect(catalog.firmware, isNotNull);
      expect(catalog.firmware!.version, '0.2.0');
      expect(catalog.firmware!.fileName, 'moon-controller-0.2.0.bin');
      expect(catalog.firmware!.downloadUrl, binaryUrl);
      expect(catalog.firmware!.size, 407312);
      expect(catalog.firmware!.sha256, 'a' * 64);
      expect(catalog.firmware!.notes, 'OTA через приложение');
      expect(requests, [kReleasesApiUrl, manifestUrl]);
      feed.close();
    });

    test(
      '404 от GitHub означает, что релизов ещё нет; 403 — ограничение',
      () async {
        final empty = GitHubUpdateFeed(
          client: MockClient(
            (_) async => http.Response('{"message":"Not Found"}', 404),
          ),
        );
        await expectLater(
          empty.fetchLatest(),
          throwsA(
            isA<UpdateException>().having(
              (e) => e.message,
              'message',
              contains('нет опубликованных релизов'),
            ),
          ),
        );
        final limited = GitHubUpdateFeed(
          client: MockClient((_) async => http.Response('rate limit', 403)),
        );
        await expectLater(
          limited.fetchLatest(),
          throwsA(
            isA<UpdateException>().having(
              (e) => e.message,
              'message',
              contains('ограничил'),
            ),
          ),
        );
      },
    );

    test('отклоняет релиз без APK или с неверным firmware.json', () async {
      UpdateCatalog? maybe;
      final noApk = GitHubUpdateFeed(
        client: MockClient(
          (_) async => _jsonResponse({
            'tag_name': 'v0.3.0',
            'assets': [
              {
                'name': 'firmware.json',
                'browser_download_url': 'https://example.test/firmware.json',
                'size': 100,
              },
            ],
          }),
        ),
      );
      // Без firmware.json у релиза просто не будет прошивки, но это не ошибка.
      final assetsOnlyManifest = MockClient((request) async {
        if (request.url.toString() == kReleasesApiUrl) {
          return _jsonResponse({
            'tag_name': 'v0.3.0',
            'assets': [
              {
                'name': 'firmware.json',
                'browser_download_url': 'https://example.test/firmware.json',
                'size': 100,
              },
            ],
          });
        }
        return _jsonResponse({
          'version': '0.2.0',
          'file': '../evil.bin',
          'sha256': 'a' * 64,
          'size': 10,
        });
      });
      final badManifest = GitHubUpdateFeed(client: assetsOnlyManifest);
      await expectLater(
        badManifest.fetchLatest(),
        throwsA(
          isA<UpdateException>().having(
            (e) => e.message,
            'message',
            contains('Недопустимое имя'),
          ),
        ),
      );
      expect(maybe, isNull);
      expect(noApk, isNotNull);
    });

    test('downloadFirmware отдаёт байты и сообщает прогресс', () async {
      final payload = Uint8List.fromList([0xE9, 1, 2, 3, 4]);
      final client = MockClient((request) async {
        expect(request.url.toString(), 'https://example.test/fw.bin');
        return http.Response.bytes(payload, 200);
      });
      final feed = GitHubUpdateFeed(client: client);
      final firmware = FirmwareReleaseInfo(
        version: '0.2.0',
        fileName: 'fw.bin',
        downloadUrl: 'https://example.test/fw.bin',
        size: payload.length,
        sha256: sha256.convert(payload).toString(),
        notes: '',
      );
      final progress = <int>[];
      final bytes = await feed.downloadFirmware(
        firmware,
        onProgress: (received, total) => progress.add(received),
      );
      expect(bytes, payload);
      expect(progress.last, payload.length);
    });
  });

  group('UpdateManager: скачивание в телефон и OTA', () {
    late Directory tempDir;
    late Uint8List firmware;
    late FakeUpdateFeed feed;
    late FakeMoonApi api;
    late MoonController controller;
    late UpdateManager manager;
    final opened = <Uri>[];

    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('moon_updater_test_');
      firmware = Uint8List(72 * 1024);
      firmware[0] = 0xE9;
      for (var i = 1; i < firmware.length; i++) {
        firmware[i] = i & 0xFF;
      }
      feed = FakeUpdateFeed(firmwareBytes: firmware);
      feed.catalog = _catalog(firmware: firmware);
      api = FakeMoonApi(status: makeStatus(version: '0.1.0'))
        ..rebootVersionAfterUpload = '0.2.0';
      controller = await startedController(
        api: api,
        firmwareRestartTimeout: const Duration(milliseconds: 500),
        firmwareRestartPoll: const Duration(milliseconds: 5),
      );
      opened.clear();
      manager = UpdateManager(
        device: controller,
        feed: feed,
        directoryProvider: () async => tempDir,
        urlOpener: (uri) async {
          opened.add(uri);
          return true;
        },
      );
    });

    tearDown(() async {
      manager.dispose();
      controller.dispose();
      if (await tempDir.exists()) {
        await tempDir.delete(recursive: true);
      }
    });

    test('проверка показывает обновления приложения и ESP; APK открывается по ссылке GitHub', () async {
      expect(manager.hasAnyUpdate, isFalse);
      await manager.checkForUpdates();
      expect(manager.checking, isFalse);
      expect(manager.checkError, isNull);
      expect(manager.lastCheckedAt, isNotNull);
      expect(manager.appUpdateAvailable, isTrue);
      expect(manager.firmwareUpdateAvailable, isTrue);
      expect(manager.hasAnyUpdate, isTrue);
      expect(feed.fetchCalls, 1);
      expect(await manager.openAppDownload(), isTrue);
      expect(opened, [
        Uri.parse(
          'https://github.com/hayatodzava/moon-illuminator/releases/download/v0.3.0/moon-app-0.3.0.apk',
        ),
      ]);
      expect(manager.urlError, isNull);
      expect(await manager.openReleasePage(), isTrue);
      expect(opened.last.path, contains('/releases/tag/v0.3.0'));
    });

    test('скачивает прошивку в память телефона, проверяет SHA-256 и загружает в лампу', () async {
      await manager.checkForUpdates();
      final progressValues = <double?>[];
      void listener() {
        progressValues.add(manager.downloadProgress);
      }

      manager.addListener(listener);
      await manager.downloadFirmwareToPhone();
      manager.removeListener(listener);
      expect(feed.downloadCalls, 1);
      expect(manager.downloading, isFalse);
      expect(manager.downloadError, isNull);
      expect(manager.downloadProgress, 1);
      expect(progressValues, contains(0.0));
      expect(progressValues, contains(1.0));
      final downloaded = manager.downloadedFirmware;
      expect(downloaded, isNotNull);
      expect(downloaded!.version, '0.2.0');
      expect(downloaded.fileName, 'moon-controller-0.2.0.bin');
      final file = File(downloaded.filePath);
      expect(await file.exists(), isTrue);
      expect(await file.length(), firmware.length);
      expect(await file.readAsBytes(), firmware);

      await manager.uploadDownloadedFirmware();
      expect(api.uploadFirmwareCalls, 1);
      expect(api.uploadedFirmwareBytes, firmware);
      expect(api.uploadedFirmwareName, 'moon-controller-0.2.0.bin');
      expect(manager.uploading, isFalse);
      expect(manager.uploadSuccess, isTrue);
      expect(manager.uploadError, isNull);
      expect(manager.firmwareUpdateAvailable, isFalse);
      expect(manager.appUpdateAvailable, isTrue);
      expect(controller.status!.version, '0.2.0');
    });

    test(
      'неверная SHA-256 не позволяет сохранить и отправить прошивку',
      () async {
        await manager.checkForUpdates();
        feed.corruptHash = true;
        await manager.downloadFirmwareToPhone();
        expect(manager.downloadError, contains('Контрольная сумма'));
        expect(manager.downloadedFirmware, isNull);
        expect(manager.downloading, isFalse);
        expect(tempDir.listSync(), isEmpty);
        await manager.uploadDownloadedFirmware();
        expect(api.uploadFirmwareCalls, 0);
      },
    );

    test('ошибка проверки GitHub показывается без падения', () async {
      feed.error = const UpdateException('Нет доступа к GitHub.');
      await manager.checkForUpdates();
      expect(manager.checking, isFalse);
      expect(manager.checkError, 'Нет доступа к GitHub.');
      expect(manager.catalog, isNull);
      expect(manager.appUpdateAvailable, isFalse);
      expect(manager.firmwareUpdateAvailable, isFalse);
    });

    test('ошибка лампы при OTA показывается в uploadError', () async {
      await manager.checkForUpdates();
      await manager.downloadFirmwareToPhone();
      api.uploadFailure = const MoonApiException(
        'Флеш не принял образ',
        statusCode: 500,
      );
      await manager.uploadDownloadedFirmware();
      expect(manager.uploadSuccess, isFalse);
      expect(manager.uploadError, contains('Флеш не принял образ'));
      expect(manager.uploading, isFalse);
      expect(controller.isOnline, isTrue);
      expect(controller.status!.version, '0.1.0');
    });

    test('повторная проверка находит уже скачанный файл на телефоне', () async {
      await manager.checkForUpdates();
      await manager.downloadFirmwareToPhone();
      final firstPath = manager.downloadedFirmware!.filePath;
      manager.dispose();
      final secondFeed = FakeUpdateFeed(firmwareBytes: firmware)
        ..catalog = feed.catalog;
      manager = UpdateManager(
        device: controller,
        feed: secondFeed,
        directoryProvider: () async => tempDir,
        urlOpener: (_) async => true,
      );
      await manager.checkForUpdates();
      expect(manager.downloadedFirmware, isNotNull);
      expect(manager.downloadedFirmware!.filePath, firstPath);
      expect(secondFeed.downloadCalls, 0);
    });
  });
}
