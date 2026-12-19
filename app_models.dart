import 'dart:convert';

class DiscoveredPc {
  const DiscoveredPc({
    required this.name,
    required this.host,
    this.wsPort = 8765,
    this.udpPort = 8766,
  });

  final String name;
  final String host;
  final int wsPort;
  final int udpPort;
}

class ShortcutItem {
  const ShortcutItem({
    required this.id,
    required this.label,
    required this.keys,
    this.isPower = false,
    this.powerAction,
  });

  final String id;
  final String label;
  final List<String> keys;
  final bool isPower;
  final String? powerAction;

  String get comboLabel => isPower ? (powerAction ?? 'power') : keys.join('+');

  Map<String, dynamic> toJson() => {
        'id': id,
        'label': label,
        'keys': keys,
        'isPower': isPower,
        'powerAction': powerAction,
      };

  factory ShortcutItem.fromJson(Map<String, dynamic> map) => ShortcutItem(
        id: map['id'] as String,
        label: map['label'] as String,
        keys: (map['keys'] as List<dynamic>).map((e) => e.toString()).toList(),
        isPower: map['isPower'] as bool? ?? false,
        powerAction: map['powerAction'] as String?,
      );

  static List<ShortcutItem> defaults() => const [
        ShortcutItem(id: 'alt_tab', label: 'Switch App', keys: ['alt', 'tab']),
        ShortcutItem(id: 'win_d', label: 'Desktop', keys: ['win', 'd']),
        ShortcutItem(id: 'win_tab', label: 'Task View', keys: ['win', 'tab']),
        ShortcutItem(id: 'copy', label: 'Copy', keys: ['ctrl', 'c']),
        ShortcutItem(id: 'paste', label: 'Paste', keys: ['ctrl', 'v']),
        ShortcutItem(id: 'undo', label: 'Undo', keys: ['ctrl', 'z']),
        ShortcutItem(id: 'taskmgr', label: 'Task Mgr', keys: ['ctrl', 'shift', 'esc']),
        ShortcutItem(id: 'snip', label: 'Screenshot', keys: ['win', 'shift', 's']),
        ShortcutItem(id: 'lock', label: 'Lock PC', keys: ['win', 'l']),
        ShortcutItem(id: 'close', label: 'Close Win', keys: ['alt', 'f4']),
        ShortcutItem(id: 'sleep', label: 'Sleep', keys: [], isPower: true, powerAction: 'sleep'),
        ShortcutItem(id: 'restart', label: 'Restart', keys: [], isPower: true, powerAction: 'restart'),
        ShortcutItem(id: 'shutdown', label: 'Shutdown', keys: [], isPower: true, powerAction: 'shutdown'),
      ];

  static String encodeList(List<ShortcutItem> items) =>
      jsonEncode(items.map((e) => e.toJson()).toList());

  static List<ShortcutItem> decodeList(String raw) {
    final decoded = jsonDecode(raw) as List<dynamic>;
    return decoded
        .map((e) => ShortcutItem.fromJson(e as Map<String, dynamic>))
        .toList();
  }
}

class AppSettings {
  const AppSettings({
    this.sensitivity = 1.4,
    this.scrollSpeed = 1.0,
    this.naturalScroll = true,
    this.useUdpCursor = true,
  });

  final double sensitivity;
  final double scrollSpeed;
  final bool naturalScroll;
  final bool useUdpCursor;

  AppSettings copyWith({
    double? sensitivity,
    double? scrollSpeed,
    bool? naturalScroll,
    bool? useUdpCursor,
  }) =>
      AppSettings(
        sensitivity: sensitivity ?? this.sensitivity,
        scrollSpeed: scrollSpeed ?? this.scrollSpeed,
        naturalScroll: naturalScroll ?? this.naturalScroll,
        useUdpCursor: useUdpCursor ?? this.useUdpCursor,
      );
}
