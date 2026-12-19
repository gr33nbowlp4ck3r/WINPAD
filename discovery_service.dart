import 'dart:async';
import 'dart:convert';
import 'package:nsd/nsd.dart' as nsd;
import '../models/app_models.dart';

class DiscoveryService {
  static const String _serviceType = '_winpad._tcp';
  nsd.Discovery? _discovery;

  Future<void> start(void Function(List<DiscoveredPc>) onUpdate) async {
    await stop();
    final found = <String, DiscoveredPc>{};
    try {
      final discovery = await nsd.startDiscovery(
        _serviceType,
        autoResolve: true,
        ipLookupType: nsd.IpLookupType.v4,
      );
      _discovery = discovery;
      discovery.addServiceListener((service, status) {
        final host = service.addresses?.isNotEmpty == true
            ? service.addresses!.first.address
            : service.host;
        if (host == null || host.isEmpty) return;

        if (status == nsd.ServiceStatus.found) {
          final txt = service.txt ?? {};
          String? readTxt(String key) {
            final bytes = txt[key];
            return bytes == null ? null : utf8.decode(bytes, allowMalformed: true);
          }

          final wsPort = int.tryParse(readTxt('ws') ?? '') ?? service.port ?? 8765;
          final udpPort = int.tryParse(readTxt('udp') ?? '') ?? 8766;
          final pcName = readTxt('name') ?? service.name ?? host;
          found[host] = DiscoveredPc(
            name: pcName,
            host: host,
            wsPort: wsPort,
            udpPort: udpPort,
          );
        } else {
          found.remove(host);
        }
        onUpdate(found.values.toList());
      });
    } catch (_) {
      // Manual IP entry and QR pairing still work if mDNS is unavailable
    }
  }

  Future<void> stop() async {
    final current = _discovery;
    _discovery = null;
    if (current != null) {
      try {
        await nsd.stopDiscovery(current);
      } catch (_) {}
    }
  }
}
