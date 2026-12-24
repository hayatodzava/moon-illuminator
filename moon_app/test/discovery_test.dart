import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:moon_app/discovery.dart';
import 'package:moon_app/models.dart';

import 'support/fakes.dart';

http.Response _statusFor(String ip, {String version = '0.3.0'}) {
  final body = statusJson()
    ..['ip'] = ip
    ..['version'] = version;
  return http.Response.bytes(
    utf8.encode(jsonEncode(body)),
    200,
    headers: const {'content-type': 'application/json; charset=utf-8'},
  );
}

class _ListDiscovery implements DiscoveryService {
  _ListDiscovery(this.devices);

  List<DiscoveredDevice> devices;
  bool closed = false;

  @override
  Future<List<DiscoveredDevice>> discover({
    Duration timeout = const Duration(milliseconds: 2600),
  }) async => devices;

  @override
  void close() {
    closed = true;
  }
}

void main() {
  group('активный поиск ламп в LAN', () {
    test(
      'обходит адреса, узнаёт moonlamp по /api/status и находит несколько ламп',
      () async {
        final requested = <String>[];
        final client = MockClient((request) async {
          requested.add(request.url.toString());
          expect(request.url.path, '/api/status');
          if (request.url.host == '192.168.0.116') {
            return _statusFor('192.168.0.116', version: '0.3.0');
          }
          if (request.url.host == '192.168.0.115') {
            return _statusFor('192.168.0.115', version: '0.2.0');
          }
          if (request.url.host == 'moonlamp.local') {
            throw http.ClientException('mDNS недоступен');
          }
          if (request.url.host == '192.168.0.1') {
            return http.Response('<html>router</html>', 200);
          }
          return http.Response('not found', 404);
        });
        final scanner = LanScanDiscoveryService(
          client: client,
          targetsProvider: () async => const [
            ScanTarget('192.168.0.116'),
            ScanTarget('192.168.0.115'),
            ScanTarget('192.168.0.1'),
            ScanTarget('192.168.0.2'),
            ScanTarget('moonlamp.local'),
          ],
          probeTimeout: const Duration(milliseconds: 200),
          maxConcurrent: 4,
        );
        final devices = await scanner.discover();
        expect(requested, hasLength(5));
        expect(devices.map((d) => d.ip), ['192.168.0.115', '192.168.0.116']);
        expect(devices.first.version, '0.2.0');
        expect(devices.last.version, '0.3.0');
        expect(devices.last.port, 80);
        expect(devices.last.hostname, 'moonlamp');
        expect(devices.every((d) => d.hostname == 'moonlamp'), isTrue);
        scanner.close();
      },
    );

    test('имя moonlamp.local превращается в IP из ответа лампы', () async {
      final client = MockClient((request) async {
        expect(request.url.host, 'moonlamp.local');
        return _statusFor('192.168.0.116');
      });
      final scanner = LanScanDiscoveryService(
        client: client,
        targetsProvider: () async => const [ScanTarget('moonlamp.local')],
      );
      final devices = await scanner.discover();
      expect(devices, hasLength(1));
      expect(devices.single.ip, '192.168.0.116');
      scanner.close();
    });

    test(
      'нет целей или все адреса недоступны — пустой список без исключений',
      () async {
        final scanner = LanScanDiscoveryService(
          targetsProvider: () async => const [],
        );
        expect(await scanner.discover(), isEmpty);
        scanner.close();

        final failing = LanScanDiscoveryService(
          client: MockClient(
            (_) async => throw http.ClientException('timeout'),
          ),
          targetsProvider: () async => const [
            ScanTarget('10.0.0.2'),
            ScanTarget('10.0.0.3'),
          ],
          probeTimeout: const Duration(milliseconds: 20),
        );
        expect(await failing.discover(), isEmpty);
        failing.close();
      },
    );
  });

  test(
    'CompositeDiscoveryService объединяет источники и убирает дубли по IP',
    () async {
      final udp = _ListDiscovery(const [
        DiscoveredDevice(
          ip: '192.168.0.116',
          port: 80,
          hostname: 'moonlamp',
          version: '',
        ),
        DiscoveredDevice(
          ip: '192.168.0.117',
          port: 80,
          hostname: 'moonlamp',
          version: '0.3.0',
        ),
      ]);
      final lan = _ListDiscovery(const [
        DiscoveredDevice(
          ip: '192.168.0.116',
          port: 80,
          hostname: 'moonlamp',
          version: '0.3.0',
        ),
        DiscoveredDevice(
          ip: '192.168.0.118',
          port: 80,
          hostname: 'moonlamp',
          version: '0.2.0',
        ),
      ]);
      final composite = CompositeDiscoveryService([udp, lan]);
      final found = await composite.discover();
      expect(found.map((d) => d.ip), [
        '192.168.0.116',
        '192.168.0.117',
        '192.168.0.118',
      ]);
      expect(found.first.version, '0.3.0');
      composite.close();
      expect(udp.closed, isTrue);
      expect(lan.closed, isTrue);
    },
  );
}
