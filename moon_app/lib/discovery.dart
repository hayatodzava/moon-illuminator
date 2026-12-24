import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'models.dart';

abstract interface class DiscoveryService {
  Future<List<DiscoveredDevice>> discover({Duration timeout});
}

/// Ищет светильник «Луна» широковещательным UDP-запросом в домашней сети.
/// Если сеть блокирует broadcast, в приложении остаётся ручной ввод IP.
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
}
