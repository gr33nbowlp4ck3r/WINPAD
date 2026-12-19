import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/app_models.dart';

class StorageService {
  StorageService._(this._prefs, this._secure);

  final SharedPreferences _prefs;
  final FlutterSecureStorage _secure;

  String? savedToken;

  static const _kToken = 'winpad_auth_token';
  static const _kHost = 'winpad_host';
  static const _kWsPort = 'winpad_ws_port';
  static const _kUdpPort = 'winpad_udp_port';
  static const _kPcName = 'winpad_pc_name';
  static const _kSensitivity = 'winpad_sensitivity';
  static const _kScrollSpeed = 'winpad_scroll_speed';
  static const _kNaturalScroll = 'winpad_natural_scroll';
  static const _kUseUdp = 'winpad_use_udp';
  static const _kShortcuts = 'winpad_shortcuts';

  static Future<StorageService> init() async {
    final prefs = await SharedPreferences.getInstance();
    const secure = FlutterSecureStorage(
      aOptions: AndroidOptions(encryptedSharedPreferences: true),
    );
    final service = StorageService._(prefs, secure);
    service.savedToken = await secure.read(key: _kToken);
    return service;
  }

  String? get savedHost => _prefs.getString(_kHost);
  int get savedWsPort => _prefs.getInt(_kWsPort) ?? 8765;
  int get savedUdpPort => _prefs.getInt(_kUdpPort) ?? 8766;
  String get savedPcName => _prefs.getString(_kPcName) ?? 'Windows PC';

  Future<void> saveConnection({
    required String host,
    required int wsPort,
    required int udpPort,
    required String pcName,
    required String token,
  }) async {
    savedToken = token;
    await _secure.write(key: _kToken, value: token);
    await _prefs.setString(_kHost, host);
    await _prefs.setInt(_kWsPort, wsPort);
    await _prefs.setInt(_kUdpPort, udpPort);
    await _prefs.setString(_kPcName, pcName);
  }

  Future<void> clearConnection() async {
    savedToken = null;
    await _secure.delete(key: _kToken);
    await _prefs.remove(_kHost);
    await _prefs.remove(_kPcName);
  }

  AppSettings loadSettings() => AppSettings(
        sensitivity: _prefs.getDouble(_kSensitivity) ?? 1.4,
        scrollSpeed: _prefs.getDouble(_kScrollSpeed) ?? 1.0,
        naturalScroll: _prefs.getBool(_kNaturalScroll) ?? true,
        useUdpCursor: _prefs.getBool(_kUseUdp) ?? true,
      );

  Future<void> saveSettings(AppSettings s) async {
    await _prefs.setDouble(_kSensitivity, s.sensitivity);
    await _prefs.setDouble(_kScrollSpeed, s.scrollSpeed);
    await _prefs.setBool(_kNaturalScroll, s.naturalScroll);
    await _prefs.setBool(_kUseUdp, s.useUdpCursor);
  }

  List<ShortcutItem> loadShortcuts() {
    final raw = _prefs.getString(_kShortcuts);
    if (raw == null || raw.isEmpty) return ShortcutItem.defaults();
    try {
      return ShortcutItem.decodeList(raw);
    } catch (_) {
      return ShortcutItem.defaults();
    }
  }

  Future<void> saveShortcuts(List<ShortcutItem> items) async {
    await _prefs.setString(_kShortcuts, ShortcutItem.encodeList(items));
  }
}
