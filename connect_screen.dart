import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import '../models/app_models.dart';
import '../services/discovery_service.dart';
import '../services/remote_client.dart';
import '../services/storage_service.dart';
import 'home_screen.dart';

class ConnectScreen extends StatefulWidget {
  const ConnectScreen({
    super.key,
    required this.storage,
    required this.client,
  });

  final StorageService storage;
  final RemoteClient client;

  @override
  State<ConnectScreen> createState() => _ConnectScreenState();
}

class _ConnectScreenState extends State<ConnectScreen> {
  final _discovery = DiscoveryService();
  final _hostCtrl = TextEditingController();
  final _pinCtrl = TextEditingController();
  List<DiscoveredPc> _pcs = [];
  int _wsPort = 8765;
  int _udpPort = 8766;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _discovery.start((items) {
      if (mounted) setState(() => _pcs = items);
    });
  }

  @override
  void dispose() {
    _discovery.stop();
    _hostCtrl.dispose();
    _pinCtrl.dispose();
    super.dispose();
  }

  Future<void> _pair({String? hostOverride, String? pinOverride, int? ws, int? udp}) async {
    final host = (hostOverride ?? _hostCtrl.text).trim();
    final pin = (pinOverride ?? _pinCtrl.text).trim();
    if (host.isEmpty || pin.length < 4) {
      setState(() => _error = 'Enter your PC IP address and the 6-digit PIN.');
      return;
    }

    setState(() {
      _busy = true;
      _error = null;
    });

    final ok = await widget.client.pairWithPin(
      host: host,
      wsPort: ws ?? _wsPort,
      udpPort: udp ?? _udpPort,
      pin: pin,
    );

    if (!mounted) return;
    setState(() => _busy = false);

    if (ok) {
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(
          builder: (_) => HomeScreen(
            storage: widget.storage,
            client: widget.client,
            autoConnect: false,
          ),
        ),
      );
    } else {
      setState(() => _error = widget.client.statusMessage);
    }
  }

  Future<void> _openQrScanner() async {
    final raw = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: const Color(0xFF0B0D10),
      builder: (ctx) => SizedBox(
        height: MediaQuery.of(ctx).size.height * 0.65,
        child: Column(
          children: [
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text(
                'Scan the QR code in the Windows server console',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
              ),
            ),
            Expanded(
              child: MobileScanner(
                onDetect: (capture) {
                  final code = capture.barcodes.firstOrNull?.rawValue;
                  if (code != null) Navigator.of(ctx).pop(code);
                },
              ),
            ),
          ],
        ),
      ),
    );

    if (raw == null) return;
    try {
      final map = jsonDecode(raw) as Map<String, dynamic>;
      final host = map['host'] as String;
      final pin = map['pin'].toString();
      final ws = (map['ws'] as int?) ?? 8765;
      final udp = (map['udp'] as int?) ?? 8766;
      _hostCtrl.text = host;
      _pinCtrl.text = pin;
      await _pair(hostOverride: host, pinOverride: pin, ws: ws, udp: udp);
    } catch (_) {
      setState(() => _error = 'That QR code is not a valid WinPad pairing code.');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Pair Windows PC'),
        backgroundColor: const Color(0xFF0B0D10),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            FilledButton.icon(
              onPressed: _busy ? null : _openQrScanner,
              icon: const Icon(Icons.qr_code_scanner),
              label: const Text('Scan QR Code from PC'),
              style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(50)),
            ),
            const SizedBox(height: 24),
            const Text(
              'Discovered on local Wi-Fi',
              style: TextStyle(fontSize: 13, color: Color(0xFF9AA5B4)),
            ),
            const SizedBox(height: 8),
            if (_pcs.isEmpty)
              const Card(
                child: Padding(
                  padding: EdgeInsets.all(16),
                  child: Text(
                    'Searching via mDNS... Run "python server.py" on your PC or enter its IP below.',
                    style: TextStyle(color: Color(0xFF9AA5B4), fontSize: 13),
                  ),
                ),
              )
            else
              ..._pcs.map(
                (pc) => Card(
                  margin: const EdgeInsets.only(bottom: 8),
                  child: ListTile(
                    leading: const Icon(Icons.desktop_windows, color: Color(0xFF38BDF8)),
                    title: Text(pc.name),
                    subtitle: Text('${pc.host}:${pc.wsPort}'),
                    onTap: () {
                      setState(() {
                        _hostCtrl.text = pc.host;
                        _wsPort = pc.wsPort;
                        _udpPort = pc.udpPort;
                      });
                    },
                  ),
                ),
              ),
            const SizedBox(height: 24),
            const Text(
              'Manual IP & PIN pairing',
              style: TextStyle(fontSize: 13, color: Color(0xFF9AA5B4)),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _hostCtrl,
              keyboardType: TextInputType.url,
              decoration: const InputDecoration(
                labelText: 'PC Local IP Address',
                hintText: '192.168.1.42',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _pinCtrl,
              keyboardType: TextInputType.number,
              maxLength: 6,
              decoration: const InputDecoration(
                labelText: '6-digit Pairing PIN',
                border: OutlineInputBorder(),
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(_error!, style: const TextStyle(color: Color(0xFFF59E0B), fontSize: 13)),
            ],
            const SizedBox(height: 12),
            FilledButton(
              onPressed: _busy ? null : () => _pair(),
              style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(50)),
              child: Text(_busy ? 'Pairing...' : 'Pair & Save'),
            ),
          ],
        ),
      ),
    );
  }
}
