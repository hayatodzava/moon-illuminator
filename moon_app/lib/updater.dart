import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:url_launcher/url_launcher.dart';

import 'app_info.dart';
import 'controller.dart';

class UpdateException implements Exception {
  const UpdateException(this.message);

  final String message;

  @override
  String toString() => message;
}

class AppReleaseInfo {
  const AppReleaseInfo({
    required this.version,
    required this.assetName,
    required this.apkUrl,
    required this.size,
    required this.releaseUrl,
    required this.notes,
  });

  final String version;
  final String assetName;
  final String apkUrl;
  final int size;
  final String releaseUrl;
  final String notes;
}

class FirmwareReleaseInfo {
  const FirmwareReleaseInfo({
    required this.version,
    required this.fileName,
    required this.downloadUrl,
    required this.size,
    required this.sha256,
    required this.notes,
  });

  final String version;
  final String fileName;
  final String downloadUrl;
  final int size;
  final String sha256;
  final String notes;
}

class UpdateCatalog {
  const UpdateCatalog({
    required this.tag,
    required this.releaseUrl,
    required this.releaseNotes,
    required this.publishedAt,
    this.app,
    this.firmware,
  });

  final String tag;
  final String releaseUrl;
  final String releaseNotes;
  final DateTime? publishedAt;
  final AppReleaseInfo? app;
  final FirmwareReleaseInfo? firmware;
}

class DownloadedFirmware {
  const DownloadedFirmware({
    required this.version,
    required this.fileName,
    required this.filePath,
    required this.size,
    required this.sha256,
  });

  final String version;
  final String fileName;
  final String filePath;
  final int size;
  final String sha256;
}

/// Источник релизов GitHub. Вынесен в интерфейс, чтобы UI и загрузка
/// прошивки проверялись без реальной сети.
abstract interface class UpdateFeed {
  Future<UpdateCatalog> fetchLatest();

  Future<Uint8List> downloadFirmware(
    FirmwareReleaseInfo firmware, {
    void Function(int received, int? total)? onProgress,
  });

  void close();
}

class _Asset {
  const _Asset({required this.name, required this.url, required this.size});

  final String name;
  final String url;
  final int size;
}

class GitHubUpdateFeed implements UpdateFeed {
  GitHubUpdateFeed({http.Client? client, this.releasesUrl = kReleasesApiUrl})
    : _client = client ?? http.Client(),
      _ownsClient = client == null;

  final http.Client _client;
  final bool _ownsClient;
  final String releasesUrl;

  static const Map<String, String> _headers = {
    'Accept': 'application/vnd.github+json',
    'X-GitHub-Api-Version': '2022-11-28',
  };
  static const Duration _apiTimeout = Duration(seconds: 12);
  static const Duration _downloadTimeout = Duration(seconds: 30);

  static String _cleanVersion(String value) =>
      value.trim().replaceFirst(RegExp(r'^[vV]'), '');

  Future<http.Response> _get(Uri uri, {Duration timeout = _apiTimeout}) async {
    try {
      return await _client.get(uri, headers: _headers).timeout(timeout);
    } on TimeoutException {
      throw const UpdateException(
        'GitHub не ответил вовремя. Проверьте интернет и повторите попытку.',
      );
    } on SocketException {
      throw const UpdateException(
        'Нет доступа к GitHub. Проверьте подключение телефона к интернету.',
      );
    } on http.ClientException {
      throw const UpdateException(
        'Не удалось связаться с GitHub. Проверьте интернет и повторите попытку.',
      );
    }
  }

  Map<String, dynamic> _decodeJson(List<int> bytes, String what) {
    dynamic decoded;
    try {
      decoded = jsonDecode(utf8.decode(bytes));
    } on Object {
      throw UpdateException('GitHub вернул некорректные данные: $what.');
    }
    if (decoded is! Map<String, dynamic>) {
      throw UpdateException('GitHub вернул неожиданный формат: $what.');
    }
    return decoded;
  }

  @override
  Future<UpdateCatalog> fetchLatest() async {
    final response = await _get(Uri.parse(releasesUrl));
    if (response.statusCode == 404) {
      throw const UpdateException(
        'На GitHub пока нет опубликованных релизов. Они появятся после первой публикации.',
      );
    }
    if (response.statusCode == 403) {
      throw const UpdateException(
        'GitHub временно ограничил проверку обновлений. Повторите через несколько минут.',
      );
    }
    if (response.statusCode != 200) {
      throw UpdateException(
        'GitHub вернул ошибку ${response.statusCode} при проверке релиза.',
      );
    }
    final release = _decodeJson(response.bodyBytes, 'релиз');
    final tagRaw = release['tag_name'];
    if (tagRaw is! String || tagRaw.trim().isEmpty) {
      throw const UpdateException('В ответе GitHub нет номера релиза.');
    }
    final tag = tagRaw.trim();
    final releaseVersion = _cleanVersion(tag);
    final releaseUrl = release['html_url'] is String
        ? release['html_url'] as String
        : kReleasesPageUrl;
    final releaseNotes = release['body'] is String
        ? release['body'] as String
        : '';
    DateTime? publishedAt;
    if (release['published_at'] is String) {
      publishedAt = DateTime.tryParse(release['published_at'] as String);
    }

    final assets = <_Asset>[];
    final rawAssets = release['assets'];
    if (rawAssets is List) {
      for (final raw in rawAssets) {
        if (raw is! Map) continue;
        final name = raw['name'];
        final url = raw['browser_download_url'];
        if (name is! String || url is! String) continue;
        final size = raw['size'] is num ? (raw['size'] as num).toInt() : 0;
        assets.add(_Asset(name: name, url: url, size: size));
      }
    }

    AppReleaseInfo? app;
    final apkAssets = assets
        .where((asset) => asset.name.endsWith('.apk'))
        .toList(growable: false);
    if (apkAssets.isNotEmpty) {
      _Asset chosen = apkAssets.first;
      var chosenVersion = releaseVersion;
      var bestVersion = '';
      for (final asset in apkAssets) {
        final match = RegExp(r'moon-app-(\d+\.\d+\.\d+)\.apk$')
            .firstMatch(asset.name);
        final assetVersion = match?.group(1) ?? releaseVersion;
        if (bestVersion.isEmpty || isVersionNewer(assetVersion, bestVersion)) {
          chosen = asset;
          chosenVersion = assetVersion;
          bestVersion = assetVersion;
        }
      }
      app = AppReleaseInfo(
        version: chosenVersion,
        assetName: chosen.name,
        apkUrl: chosen.url,
        size: chosen.size,
        releaseUrl: releaseUrl,
        notes: releaseNotes,
      );
    }

    FirmwareReleaseInfo? firmware;
    _Asset? manifestAsset;
    for (final asset in assets) {
      if (asset.name == 'firmware.json') {
        manifestAsset = asset;
        break;
      }
    }
    if (manifestAsset != null) {
      final manifestResponse = await _get(Uri.parse(manifestAsset.url));
      if (manifestResponse.statusCode != 200) {
        throw UpdateException(
          'Не удалось скачать firmware.json (HTTP ${manifestResponse.statusCode}).',
        );
      }
      final manifest = _decodeJson(manifestResponse.bodyBytes, 'firmware.json');
      final version = manifest['version'];
      final file = manifest['file'];
      final hash = manifest['sha256'];
      final size = manifest['size'];
      if (version is! String ||
          file is! String ||
          hash is! String ||
          size is! int) {
        throw const UpdateException(
          'В firmware.json не хватает версии, имени файла, размера или SHA-256.',
        );
      }
      if (!RegExp(r'^[A-Za-z0-9._-]+\.bin$').hasMatch(file)) {
        throw const UpdateException(
          'Недопустимое имя файла прошивки в релизе.',
        );
      }
      if (size <= 0 || size > 1048576) {
        throw const UpdateException(
          'Размер прошивки в релизе вне допустимых пределов.',
        );
      }
      if (!RegExp(r'^[0-9a-fA-F]{64}$').hasMatch(hash)) {
        throw const UpdateException(
          'Некорректная контрольная сумма прошивки в релизе.',
        );
      }
      _Asset? binary;
      for (final asset in assets) {
        if (asset.name == file) {
          binary = asset;
          break;
        }
      }
      if (binary == null) {
        throw UpdateException('В релизе нет файла прошивки $file.');
      }
      if (binary.size > 0 && binary.size != size) {
        throw const UpdateException(
          'Размер прошивки в firmware.json не совпадает с размером файла в релизе.',
        );
      }
      final notes = manifest['notes'] is String
          ? manifest['notes'] as String
          : releaseNotes;
      firmware = FirmwareReleaseInfo(
        version: _cleanVersion(version),
        fileName: file,
        downloadUrl: binary.url,
        size: size,
        sha256: hash.toLowerCase(),
        notes: notes,
      );
    }

    return UpdateCatalog(
      tag: tag,
      releaseUrl: releaseUrl,
      releaseNotes: releaseNotes,
      publishedAt: publishedAt,
      app: app,
      firmware: firmware,
    );
  }

  @override
  Future<Uint8List> downloadFirmware(
    FirmwareReleaseInfo firmware, {
    void Function(int received, int? total)? onProgress,
  }) async {
    http.StreamedResponse response;
    try {
      response = await _client
          .send(http.Request('GET', Uri.parse(firmware.downloadUrl)))
          .timeout(_downloadTimeout);
    } on TimeoutException {
      throw const UpdateException(
        'GitHub не начал отдавать файл прошивки вовремя.',
      );
    } on SocketException {
      throw const UpdateException(
        'Нет доступа к GitHub для скачивания прошивки.',
      );
    } on http.ClientException {
      throw const UpdateException(
        'Не удалось начать скачивание прошивки с GitHub.',
      );
    }
    if (response.statusCode != 200) {
      throw UpdateException(
        'GitHub вернул ошибку ${response.statusCode} при скачивании прошивки.',
      );
    }
    final builder = BytesBuilder(copy: false);
    var received = 0;
    try {
      await for (final chunk in response.stream.timeout(_downloadTimeout)) {
        received += chunk.length;
        if (received > firmware.size) {
          throw const UpdateException(
            'Скачанный файл больше заявленного размера прошивки.',
          );
        }
        builder.add(chunk);
        onProgress?.call(received, firmware.size);
      }
    } on UpdateException {
      rethrow;
    } on Object {
      throw const UpdateException(
        'Скачивание прошивки прервалось. Проверьте интернет и повторите.',
      );
    }
    return builder.takeBytes();
  }

  @override
  void close() {
    if (_ownsClient) _client.close();
  }
}

Future<bool> _launchExternal(Uri uri) {
  return launchUrl(uri, mode: LaunchMode.externalApplication);
}

/// Проверяет релизы, скачивает прошивку в память телефона и отправляет её
/// в лампу. Отдельный ChangeNotifier, чтобы экран обновлений не смешивался
/// с повседневным управлением светом.
class UpdateManager extends ChangeNotifier {
  UpdateManager({
    required this.device,
    UpdateFeed? feed,
    Future<Directory> Function()? directoryProvider,
    Future<bool> Function(Uri)? urlOpener,
    this.clock = DateTime.now,
  }) : _feed = feed ?? GitHubUpdateFeed(),
       _directoryProvider =
           directoryProvider ?? getApplicationDocumentsDirectory,
       _urlOpener = urlOpener ?? _launchExternal;

  final MoonController device;
  final UpdateFeed _feed;
  final Future<Directory> Function() _directoryProvider;
  final Future<bool> Function(Uri) _urlOpener;
  final DateTime Function() clock;

  bool _disposed = false;
  bool _checking = false;
  UpdateCatalog? _catalog;
  String? _checkError;
  DateTime? _lastCheckedAt;
  bool _downloading = false;
  double? _downloadProgress;
  String? _downloadError;
  DownloadedFirmware? _downloaded;
  bool _uploading = false;
  bool _uploadSuccess = false;
  String? _uploadError;
  String? _urlError;

  bool get checking => _checking;
  UpdateCatalog? get catalog => _catalog;
  String? get checkError => _checkError;
  String? get urlError => _urlError;
  DateTime? get lastCheckedAt => _lastCheckedAt;
  bool get downloading => _downloading;
  double? get downloadProgress => _downloadProgress;
  String? get downloadError => _downloadError;
  DownloadedFirmware? get downloadedFirmware => _downloaded;
  bool get uploading => _uploading;
  bool get uploadSuccess => _uploadSuccess;
  String? get uploadError => _uploadError;
  bool get appUpdateAvailable {
    final app = _catalog?.app;
    return app != null && isVersionNewer(app.version, kAppVersion);
  }

  bool get firmwareUpdateAvailable {
    final firmware = _catalog?.firmware;
    final current = device.status?.version;
    return firmware != null &&
        current != null &&
        isVersionNewer(firmware.version, current);
  }

  bool get hasAnyUpdate => appUpdateAvailable || firmwareUpdateAvailable;

  Future<void> checkForUpdates() async {
    if (_checking || _disposed) return;
    _checking = true;
    _checkError = null;
    _urlError = null;
    _safeNotify();
    try {
      final result = await _feed.fetchLatest();
      if (_disposed) return;
      final previousFirmware = _downloaded?.version;
      _catalog = result;
      _lastCheckedAt = clock();
      _downloadError = null;
      _uploadError = null;
      _downloadProgress = null;
      final firmware = result.firmware;
      if (firmware == null) {
        _downloaded = null;
      } else if (previousFirmware != firmware.version) {
        _downloaded = null;
        _uploadSuccess = false;
      }
      if (firmware != null && _downloaded == null) {
        await _restoreDownloaded(firmware);
      }
    } on UpdateException catch (error) {
      if (!_disposed) _checkError = error.message;
    } on Object {
      if (!_disposed) {
        _checkError = 'Не удалось проверить обновления. Проверьте интернет и повторите попытку.';
      }
    } finally {
      _checking = false;
      _safeNotify();
    }
  }

  String _filePath(Directory directory, String fileName) =>
      '${directory.path}${Platform.pathSeparator}$fileName';

  Future<void> _restoreDownloaded(FirmwareReleaseInfo firmware) async {
    try {
      final directory = await _directoryProvider();
      final file = File(_filePath(directory, firmware.fileName));
      if (await file.exists() && await file.length() == firmware.size) {
        _downloaded = DownloadedFirmware(
          version: firmware.version,
          fileName: firmware.fileName,
          filePath: file.path,
          size: firmware.size,
          sha256: firmware.sha256,
        );
      }
    } on Object {
      // Не смогли прочитать кэш — просто предложим скачать заново.
    }
  }

  Future<void> downloadFirmwareToPhone() async {
    final firmware = _catalog?.firmware;
    if (firmware == null || _downloading || _disposed) return;
    _downloading = true;
    _downloadProgress = 0;
    _downloadError = null;
    _uploadError = null;
    _uploadSuccess = false;
    _safeNotify();
    try {
      final bytes = await _feed.downloadFirmware(
        firmware,
        onProgress: (received, total) {
          if (_disposed) return;
          final denominator = total != null && total > 0
              ? total
              : firmware.size;
          _downloadProgress = denominator > 0
              ? (received / denominator).clamp(0.0, 1.0).toDouble()
              : null;
          _safeNotify();
        },
      );
      if (_disposed) return;
      if (bytes.length != firmware.size) {
        throw UpdateException(
          'Размер скачанной прошивки (${bytes.length}) не совпал с ожидаемым (${firmware.size}).',
        );
      }
      final digest = sha256.convert(bytes).toString();
      if (digest != firmware.sha256) {
        throw const UpdateException(
          'Контрольная сумма прошивки не совпала. Файл не сохранён, повторите скачивание.',
        );
      }
      final directory = await _directoryProvider();
      await directory.create(recursive: true);
      final file = File(_filePath(directory, firmware.fileName));
      await file.writeAsBytes(bytes, flush: true);
      if (_disposed) return;
      _downloaded = DownloadedFirmware(
        version: firmware.version,
        fileName: firmware.fileName,
        filePath: file.path,
        size: firmware.size,
        sha256: firmware.sha256,
      );
      _downloadProgress = 1;
    } on UpdateException catch (error) {
      _downloadError = error.message;
      _downloaded = null;
    } on Object {
      _downloadError = 'Не удалось сохранить прошивку в памяти телефона. Проверьте свободное место и повторите.';
      _downloaded = null;
    } finally {
      _downloading = false;
      _safeNotify();
    }
  }

  Future<void> uploadDownloadedFirmware() async {
    final firmware = _catalog?.firmware;
    final downloaded = _downloaded;
    if (firmware == null ||
        downloaded == null ||
        downloaded.version != firmware.version ||
        _uploading ||
        _disposed) {
      return;
    }
    if (!device.isOnline) {
      _uploadError =
          'Лампа не в сети. Подключитесь к ней и повторите загрузку.';
      _safeNotify();
      return;
    }
    _uploading = true;
    _uploadSuccess = false;
    _uploadError = null;
    _safeNotify();
    try {
      final bytes = await File(downloaded.filePath).readAsBytes();
      if (_disposed) return;
      if (bytes.length != firmware.size ||
          sha256.convert(bytes).toString() != firmware.sha256) {
        throw const UpdateException(
          'Сохранённый на телефоне файл повреждён. Скачайте прошивку заново.',
        );
      }
      final ok = await device.installFirmware(
        bytes,
        targetVersion: firmware.version,
        filename: firmware.fileName,
      );
      if (_disposed) return;
      if (ok) {
        _uploadSuccess = true;
        _uploadError = null;
      } else {
        _uploadError =
            device.actionError ??
            device.lastError ??
            'Лампа не подтвердила обновление прошивки.';
      }
    } on UpdateException catch (error) {
      _uploadError = error.message;
    } on Object {
      _uploadError =
          'Не удалось прочитать или отправить прошивку. Повторите попытку.';
    } finally {
      _uploading = false;
      _safeNotify();
    }
  }

  Future<bool> _open(Uri uri) async {
    _urlError = null;
    try {
      final ok = await _urlOpener(uri);
      if (!ok && !_disposed) {
        _urlError = 'Не удалось открыть ссылку в браузере.';
        _safeNotify();
      }
      return ok;
    } on Object {
      if (!_disposed) {
        _urlError = 'Не удалось открыть ссылку в браузере.';
        _safeNotify();
      }
      return false;
    }
  }

  /// Открывает APK из последнего релиза во внешнем браузере/загрузчике.
  Future<bool> openAppDownload() async {
    final app = _catalog?.app;
    if (app == null) return false;
    return _open(Uri.parse(app.apkUrl));
  }

  Future<bool> openReleasePage() {
    final url = _catalog?.releaseUrl ?? kReleasesPageUrl;
    return _open(Uri.parse(url));
  }

  void _safeNotify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _feed.close();
    super.dispose();
  }
}
