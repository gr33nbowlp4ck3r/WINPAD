import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:wakelock_plus/wakelock_plus.dart';
import 'package:web_socket_channel/io.dart';
import '../models/app_models.dart';
import 'storage_service.dart';

enum ConnectionPhase { disconnected, connecting, pairing, connected, authFailed }

class RemoteClient extends ChangeNotifier {
  RemoteClient({required this.storage}) {
    settings = storage.loadSettings();
  }

  final StorageService storage;

  ConnectionPhase phase = ConnectionPhase.disconnected;
  String statusMessage = 'Disconnected';
  String pcName = 'Windows PC';
  double volume = 0.5;
  bool muted = false;
  int? brightness;
  late AppSettings settings;

  IOWebSocketChannel? _channel;
  StreamSubscription? _wsSub;
  RawDatagramSocket? _udpSocket;
  InternetAddress? _udpTarget;
  int _udpPort = 8766;
  String? _sessionToken;
  Uint8List? _udpKey;
  int _seq = 0;

  bool _manualDisconnect = false;
  Timer? _reconnectTimer;
  int _retryAttempt = 0;

  String? _activeHost;
  int _activeWsPort = 8765;

  bool get isConnected => phase == ConnectionPhase.connected;

  Future<void> updateSettings(AppSettings next) async {
    settings = next;
    await storage.saveSettings(next);
    notifyListeners();
  }

  Future<bool> pairWithPin({
    required String host,
    required int wsPort,
    required int udpPort,
    required String pin,
    String deviceName = 'Android Phone',
  }) async {
    _manualDisconnect = false;
    _activeHost = host;
    _activeWsPort = wsPort;
    _udpPort = udpPort;
    _setPhase(ConnectionPhase.pairing, 'Pairing with $host...');

    final completer = Completer<bool>();
    await _closeSockets();

    try {
      final ws = await WebSocket.connect('ws://$host:$wsPort')
          .timeout(const Duration(seconds: 5));
      _channel = IOWebSocketChannel(ws);
      _wsSub = _channel!.stream.listen(
        (raw) async {
          final msg = jsonDecode(raw as String) as Map<String, dynamic>;
          final type = msg['type'] as String?;
          if (type == 'paired') {
            final token = msg['token'] as String;
            final remoteName = (msg['pcName'] as String?) ?? host;
            final remoteUdp = (msg['udpPort'] as int?) ?? udpPort;
            await storage.saveConnection(
              host: host,
              wsPort: wsPort,
              udpPort: remoteUdp,
              pcName: remoteName,
              token: token,
            );
            _applyAuthSuccess(host, remoteUdp, remoteName, token, msg);
            if (!completer.isCompleted) completer.complete(true);
          } else if (type == 'auth_error') {
            _setPhase(
              ConnectionPhase.authFailed,
              (msg['message'] as String?) ?? 'Invalid PIN',
            );
            if (!completer.isCompleted) completer.complete(false);
          } else {
            _handleServerEvent(msg);
          }
        },
        onError: (_) {
          if (!completer.isCompleted) completer.complete(false);
          _handleDisconnect();
        },
        onDone: () {
          if (!completer.isCompleted) completer.complete(false);
          _handleDisconnect();
        },
      );

      _sendJson({
        'type': 'pair',
        'pin': pin.trim(),
        'device': deviceName,
      });
    } catch (err) {
      _setPhase(ConnectionPhase.disconnected, 'Cannot reach $host:$wsPort');
      if (!completer.isCompleted) completer.complete(false);
    }

    return completer.future.timeout(
      const Duration(seconds: 6),
      onTimeout: () => false,
    );
  }

  Future<void> connectSaved() async {
    final host = storage.savedHost;
    final token = storage.savedToken;
    if (host == null || token == null) return;

    _manualDisconnect = false;
    _activeHost = host;
    _activeWsPort = storage.savedWsPort;
    _udpPort = storage.savedUdpPort;
    _setPhase(ConnectionPhase.connecting, 'Connecting to $host...');
    await _closeSockets();

    try {
      final ws = await WebSocket.connect('ws://$host:$_activeWsPort')
          .timeout(const Duration(seconds: 4));
      _channel = IOWebSocketChannel(ws);
      _wsSub = _channel!.stream.listen(
        (raw) {
          final msg = jsonDecode(raw as String) as Map<String, dynamic>;
          final type = msg['type'] as String?;
          if (type == 'auth_ok') {
            _applyAuthSuccess(
              host,
              (msg['udpPort'] as int?) ?? _udpPort,
              (msg['pcName'] as String?) ?? storage.savedPcName,
              token,
              msg,
            );
          } else if (type == 'auth_error') {
            _manualDisconnect = true;
            _setPhase(
              ConnectionPhase.authFailed,
              (msg['message'] as String?) ?? 'Please re-pair this phone',
            );
          } else {
            _handleServerEvent(msg);
          }
        },
        onError: (_) => _handleDisconnect(),
        onDone: _handleDisconnect,
      );

      _sendJson({'type': 'auth', 'token': token});
    } catch (_) {
      _handleDisconnect();
    }
  }

  Future<void> _applyAuthSuccess(
    String host,
    int udpPort,
    String remoteName,
    String token,
    Map<String, dynamic> msg,
  ) async {
    pcName = remoteName;
    _udpPort = udpPort;
    _sessionToken = token;
    _udpKey = Uint8List.fromList(
      sha256.convert(utf8.encode('winpad-udp:$token')).bytes,
    );
    _retryAttempt = 0;
    volume = ((msg['volume'] as num?) ?? volume).toDouble().clamp(0.0, 1.0);
    muted = (msg['muted'] as bool?) ?? muted;
    brightness = msg['brightness'] is num ? (msg['brightness'] as num).toInt() : null;

    await _openUdp(host);
    await WakelockPlus.enable();
    _setPhase(ConnectionPhase.connected, 'Connected · $remoteName');
  }

  Future<void> _openUdp(String host) async {
    _udpSocket?.close();
    _udpSocket = null;
    try {
      _udpTarget = InternetAddress(host);
      _udpSocket = await RawDatagramSocket.bind(InternetAddress.anyIPv4, 0);
    } catch (_) {
      // Transparently falls back to WebSocket mouse_move/scroll
      _udpSocket = null;
    }
  }

  void _handleServerEvent(Map<String, dynamic> msg) {
    final type = msg['type'] as String?;
    if (type == 'volume_state') {
      volume = ((msg['level'] as num?) ?? volume).toDouble().clamp(0.0, 1.0);
      muted = (msg['muted'] as bool?) ?? muted;
      notifyListeners();
    } else if (type == 'brightness_state' && msg['level'] is num) {
      brightness = (msg['level'] as num).toInt();
      notifyListeners();
    }
  }

  void _handleDisconnect() {
    WakelockPlus.disable();
    _udpSocket?.close();
    _udpSocket = null;
    if (_manualDisconnect || phase == ConnectionPhase.authFailed) {
      return;
    }
    _setPhase(ConnectionPhase.disconnected, 'Reconnecting...');
    _reconnectTimer?.cancel();
    final delaySec = (1 << _retryAttempt.clamp(0, 3)); // 1s, 2s, 4s, 8s
    _retryAttempt++;
    _reconnectTimer = Timer(Duration(seconds: delaySec), () {
      if (!_manualDisconnect && _activeHost != null && storage.savedToken != null) {
        connectSaved();
      }
    });
  }

  Future<void> disconnect() async {
    _manualDisconnect = true;
    _reconnectTimer?.cancel();
    await _closeSockets();
    await WakelockPlus.disable();
    _setPhase(ConnectionPhase.disconnected, 'Disconnected');
  }

  Future<void> _closeSockets() async {
    await _wsSub?.cancel();
    _wsSub = null;
    try {
      await _channel?.sink.close();
    } catch (_) {}
    _channel = null;
    _udpSocket?.close();
    _udpSocket = null;
  }

  void _setPhase(ConnectionPhase next, String message) {
    phase = next;
    statusMessage = message;
    notifyListeners();
  }

  void _sendJson(Map<String, dynamic> payload) {
    final ch = _channel;
    if (ch == null) return;
    try {
      ch.sink.add(jsonEncode(payload));
    } catch (_) {}
  }

  /// Sends a 20-byte big-endian HMAC-signed UDP datagram: !Ihhhh8s
  /// Falls back to WebSocket if UDP is disabled or unavailable.
  void sendMotion({int dx = 0, int dy = 0, int sx = 0, int sy = 0}) {
    if (!isConnected) return;
    if (dx == 0 && dy == 0 && sx == 0 && sy == 0) return;

    final clampedDx = dx.clamp(-32767, 32767);
    final clampedDy = dy.clamp(-32767, 32767);
    final clampedSx = sx.clamp(-32767, 32767);
    final clampedSy = sy.clamp(-32767, 32767);

    final sock = _udpSocket;
    final target = _udpTarget;
    final key = _udpKey;

    if (settings.useUdpCursor && sock != null && target != null && key != null) {
      _seq = (_seq + 1) & 0xFFFFFFFF;
      final packet = ByteData(20);
      packet.setUint32(0, _seq, Endian.big);
      packet.setInt16(4, clampedDx, Endian.big);
      packet.setInt16(6, clampedDy, Endian.big);
      packet.setInt16(8, clampedSx, Endian.big);
      packet.setInt16(10, clampedSy, Endian.big);

      final bytes = packet.buffer.asUint8List();
      final body = bytes.sublist(0, 12);
      final tag = Hmac(sha256, key).convert(body).bytes;
      for (var i = 0; i < 8; i++) {
        bytes[12 + i] = tag[i];
      }
      sock.send(bytes, target, _udpPort);
      return;
    }

    if (clampedDx != 0 || clampedDy != 0) {
      _sendJson({'type': 'mouse_move', 'dx': clampedDx, 'dy': clampedDy});
    }
    if (clampedSx != 0 || clampedSy != 0) {
      _sendJson({'type': 'scroll', 'sx': clampedSx, 'sy': clampedSy});
    }
  }

  void sendClick(String button, {String action = 'click'}) =>
      _sendJson({'type': 'click', 'button': button, 'action': action});

  void sendText(String text) {
    if (text.isEmpty) return;
    _sendJson({'type': 'text', 'text': text});
  }

  void sendKey(String key, {String action = 'tap'}) =>
      _sendJson({'type': 'key', 'key': key, 'action': action});

  void sendHotkey(List<String> keys) =>
      _sendJson({'type': 'hotkey', 'keys': keys});

  void sendMedia(String action) =>
      _sendJson({'type': 'media', 'action': action});

  void setVolume(double level) {
    volume = level.clamp(0.0, 1.0);
    if (volume > 0) muted = false;
    notifyListeners();
    _sendJson({'type': 'volume_set', 'level': volume});
  }

  void toggleMute() {
    muted = !muted;
    notifyListeners();
    _sendJson({'type': 'mute', 'muted': muted});
  }

  void setBrightness(int level) {
    brightness = level.clamp(5, 100);
    notifyListeners();
    _sendJson({'type': 'brightness_set', 'level': brightness});
  }

  void sendPower(String action, {required bool confirmed}) {
    if (!confirmed) return;
    _sendJson({'type': 'power', 'action': action, 'confirmed': true});
  }

  @override
  void dispose() {
    _reconnectTimer?.cancel();
    _closeSockets();
    super.dispose();
  }
}
