import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

import 'models.dart';

abstract interface class DiscoveryService {
  Future<List<DiscoveredDevice>> discover({Duration timeout});

  void close();
}

/// Ищет светильник «Луна» широковещательным UDP-запросом в домашней сети.
/// Если сеть блокирует broadcast, в приложении остаётся ручной ввод IP или
/// активный скан локальной сети [LanScanDiscoveryService].
class UdpDiscoveryService implements DiscoveryService {
  const UdpDiscoveryService({this.port = 4211});

  final int port;

  @override
  Future<List<DiscoveredDevice>> discover({
    Duration timeout = const Duration(milliseconds: 2600),
  }) async {
    RawDatagramSocket? socket;
    StreamSubscription<RawSocketEvent>? subscription;
    Timer? repeat;
    final found = <String, DiscoveredDevice>{};

    try {
      socket = await RawDatagramSocket.bind(InternetAddress.anyIPv4, 0);
      socket.broadcastEnabled = true;
      subscription = socket.listen((event) {
        if (event != RawSocketEvent.read) return;
        while (true) {
          final datagram = socket?.receive();
          if (datagram == null) break;
          final device = DiscoveredDevice.tryParsePacket(datagram.data);
          if (device != null) found[device.ip] = device;
        }
      });

      final payload = utf8.encode('MOONLAMP_DISCOVER');
      final targets = <InternetAddress>{InternetAddress('255.255.255.255')};
      try {
        final interfaces = await NetworkInterface.list(
          type: InternetAddressType.IPv4,
          includeLoopback: false,
        );
        for (final interface in interfaces) {
          for (final address in interface.addresses) {
            final parts = address.address.split('.');
            if (parts.length == 4 && parts[0] != '127') {
              targets.add(
                InternetAddress('${parts[0]}.${parts[1]}.${parts[2]}.255'),
              );
            }
          }
        }
      } on Object {
        // Глобальный broadcast остаётся в списке.
      }

      void sendToAll() {
        for (final target in targets) {
          try {
            socket?.send(payload, target, port);
          } on Object {
            // Один недоступный адрес не должен ломать поиск.
          }
        }
      }

      sendToAll();
      repeat = Timer.periodic(
        const Duration(milliseconds: 650),
        (_) => sendToAll(),
      );
      await Future<void>.delayed(timeout);
      return found.values.toList(growable: false);
    } on SocketException {
      return const [];
    } finally {
      repeat?.cancel();
      if (subscription != null) await subscription.cancel();
      socket?.close();
    }
  }

  @override
  void close() {}
}

/// Адрес, который проверяется активным сканированием. Обычно это IP из /24
/// подсети телефона; первым добавляется имя `moonlamp.local`.
class ScanTarget {
  const ScanTarget(this.host, {this.port = 80});

  final String host;
  final int port;
}

typedef ScanTargetsProvider = Future<List<ScanTarget>> Function();

/// Активный поиск ламп по локальной сети:
/// 1. пробует имя `moonlamp.local` (mDNS/системный резолвер);
/// 2. проверяет адреса своей /24 подсети HTTP-запросом `GET /api/status`
///    с коротким таймаутом и узнаёт устройство по полю `"device":"moonlamp"`.
///
/// В отличие от UDP-broadcast, это обычные TCP-соединения внутри LAN, поэтому
/// работает и на роутерах/телефонах, которые режут широковещательные пакеты.
/// Находит несколько ламп одновременно; выбор делает интерфейс приложения.
class LanScanDiscoveryService implements DiscoveryService {
  LanScanDiscoveryService({
    http.Client? client,
    Future<List<ScanTarget>> Function()? targetsProvider,
    this.probeTimeout = const Duration(milliseconds: 450),
    this.maxConcurrent = 28,
  }) : _client = client ?? http.Client(),
       _ownsClient = client == null,
       _targetsProvider = targetsProvider ?? defaultLanScanTargets;

  final http.Client _client;
  final bool _ownsClient;
  final Future<List<ScanTarget>> Function() _targetsProvider;
  final Duration probeTimeout;
  final int maxConcurrent;

  @override
  Future<List<DiscoveredDevice>> discover({
    Duration timeout = const Duration(milliseconds: 6000),
  }) async {
    List<ScanTarget> targets;
    try {
      targets = await _targetsProvider();
    } on Object {
      return const [];
    }
    if (targets.isEmpty) return const [];

    final found = <String, DiscoveredDevice>{};
    var next = 0;

    Future<void> worker() async {
      while (true) {
        final index = next;
        if (index >= targets.length) return;
        next++;
        final device = await _probe(targets[index]);
        if (device != null) found[device.ip] = device;
      }
    }

    final workerCount = maxConcurrent < targets.length
        ? maxConcurrent
        : targets.length;
    await Future.wait(
      List<Future<void>>.generate(workerCount, (_) => worker()),
    );
    final result = found.values.toList(growable: false)
      ..sort((a, b) => _ipSortKey(a.ip).compareTo(_ipSortKey(b.ip)));
    return result;
  }

  static int _ipSortKey(String ip) {
    final parts = ip.split('.');
    if (parts.length != 4) return 0x7fffffff;
    var value = 0;
    for (final part in parts) {
      final octet = int.tryParse(part);
      if (octet == null || octet < 0 || octet > 255) return 0x7fffffff;
      value = (value << 8) | octet;
    }
    return value;
  }

  Future<DiscoveredDevice?> _probe(ScanTarget target) async {
    try {
      final response = await _client
          .get(
            Uri(
              scheme: 'http',
              host: target.host,
              port: target.port == 80 ? null : target.port,
              path: '/api/status',
            ),
            headers: const {'Cache-Control': 'no-cache'},
          )
          .timeout(probeTimeout);
      if (response.statusCode != 200) return null;
      final decoded = jsonDecode(utf8.decode(response.bodyBytes));
      if (decoded is! Map<String, dynamic> || decoded['device'] != 'moonlamp') {
        return null;
      }
      final reportedIp = decoded['ip'];
      final ip = reportedIp is String && reportedIp.contains('.')
          ? reportedIp
          : target.host;
      if (!ip.contains('.')) return null;
      final port = decoded['port'];
      final hostname = decoded['hostname'];
      final version = decoded['version'];
      return DiscoveredDevice(
        ip: ip,
        port: port is int && port >= 1 && port <= 65535 ? port : target.port,
        hostname: hostname is String && hostname.isNotEmpty
            ? hostname
            : 'moonlamp',
        version: version is String ? version : '',
      );
    } on Object {
      // Закрытый порт, таймаут, чужой ответ, обрыв — просто не лампа.
      return null;
    }
  }

  @override
  void close() {
    if (_ownsClient) _client.close();
  }
}

bool _isPrivateLanIpv4(String ip) {
  final parts = ip.split('.').map(int.tryParse).toList(growable: false);
  if (parts.length != 4 || parts.any((p) => p == null || p < 0 || p > 255)) {
    return false;
  }
  final a = parts[0]!;
  final b = parts[1]!;
  return a == 10 || (a == 172 && b >= 16 && b <= 31) || (a == 192 && b == 168);
}

/// Цели по умолчанию: `moonlamp.local` + адреса .1..254 своей /24 подсети.
/// Маска /24 — типичная для домашних роутеров; сам телефон исключается.
Future<List<ScanTarget>> defaultLanScanTargets() async {
  final targets = <ScanTarget>[const ScanTarget('moonlamp.local')];
  final seen = <String>{'moonlamp.local'};
  try {
    final interfaces = await NetworkInterface.list(
      type: InternetAddressType.IPv4,
      includeLoopback: false,
    );
    for (final interface in interfaces) {
      for (final address in interface.addresses) {
        final ip = address.address;
        if (!_isPrivateLanIpv4(ip)) continue;
        final parts = ip.split('.');
        final prefix = '${parts[0]}.${parts[1]}.${parts[2]}';
        for (var host = 1; host <= 254; host++) {
          final candidate = '$prefix.$host';
          if (candidate == ip || !seen.add(candidate)) continue;
          targets.add(ScanTarget(candidate));
        }
      }
    }
  } on Object {
    // Остаётся только имя moonlamp.local.
  }
  return targets;
}

/// Объединяет несколько способов поиска (UDP broadcast + активный LAN-скан),
/// запускает их параллельно и убирает дубли по IP.
class CompositeDiscoveryService implements DiscoveryService {
  const CompositeDiscoveryService(this.services);

  final List<DiscoveryService> services;

  @override
  Future<List<DiscoveredDevice>> discover({
    Duration timeout = const Duration(milliseconds: 6000),
  }) async {
    final lists = await Future.wait(
      services.map((service) async {
        try {
          return await service.discover(timeout: timeout);
        } on Object {
          return const <DiscoveredDevice>[];
        }
      }),
    );
    final byIp = <String, DiscoveredDevice>{};
    for (final list in lists) {
      for (final device in list) {
        // Версия из активного скана обычно полнее; пустую не затираем.
        final previous = byIp[device.ip];
        if (previous == null || previous.version.isEmpty) {
          byIp[device.ip] = device;
        }
      }
    }
    final result = byIp.values.toList(growable: false)
      ..sort((a, b) => a.ip.compareTo(b.ip));
    return result;
  }

  @override
  void close() {
    for (final service in services) {
      service.close();
    }
  }
}
