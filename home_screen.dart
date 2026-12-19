import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../services/remote_client.dart';
import '../services/storage_service.dart';
import 'connect_screen.dart';
import 'keyboard_tab.dart';
import 'media_tab.dart';
import 'shortcuts_tab.dart';
import 'trackpad_tab.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({
    super.key,
    required this.storage,
    required this.client,
    required this.autoConnect,
  });

  final StorageService storage;
  final RemoteClient client;
  final bool autoConnect;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _tabIndex = 0;

  @override
  void initState() {
    super.initState();
    widget.client.addListener(_onClientChange);
    if (widget.autoConnect) {
      widget.client.connectSaved();
    }
  }

  @override
  void dispose() {
    widget.client.removeListener(_onClientChange);
    super.dispose();
  }

  void _onClientChange() {
    if (mounted) setState(() {});
  }

  void _openSettings() {
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF11151B),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          final s = widget.client.settings;
          return SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Remote Settings',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 16),
                  Text('Cursor sensitivity (${s.sensitivity.toStringAsFixed(1)}x)'),
                  Slider(
                    value: s.sensitivity,
                    min: 0.6,
                    max: 3.0,
                    onChanged: (v) {
                      widget.client.updateSettings(s.copyWith(sensitivity: v));
                      setSheetState(() {});
                    },
                  ),
                  Text('Scroll speed (${s.scrollSpeed.toStringAsFixed(1)}x)'),
                  Slider(
                    value: s.scrollSpeed,
                    min: 0.4,
                    max: 2.5,
                    onChanged: (v) {
                      widget.client.updateSettings(s.copyWith(scrollSpeed: v));
                      setSheetState(() {});
                    },
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Natural scroll'),
                    value: s.naturalScroll,
                    onChanged: (v) {
                      widget.client.updateSettings(s.copyWith(naturalScroll: v));
                      setSheetState(() {});
                    },
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Low-latency UDP cursor'),
                    subtitle: const Text('Turn off only if Wi-Fi router blocks UDP'),
                    value: s.useUdpCursor,
                    onChanged: (v) {
                      widget.client.updateSettings(s.copyWith(useUdpCursor: v));
                      setSheetState(() {});
                    },
                  ),
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    onPressed: () async {
                      Navigator.of(ctx).pop();
                      await widget.client.disconnect();
                      await widget.storage.clearConnection();
                      if (!mounted) return;
                      Navigator.of(context).pushReplacement(
                        MaterialPageRoute(
                          builder: (_) => ConnectScreen(
                            storage: widget.storage,
                            client: widget.client,
                          ),
                        ),
                      );
                    },
                    icon: const Icon(Icons.link_off),
                    label: const Text('Unpair & Switch PC'),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.client;
    final statusColor = c.isConnected
        ? const Color(0xFF34D399)
        : c.phase == ConnectionPhase.authFailed
            ? const Color(0xFFF87171)
            : const Color(0xFFF59E0B);

    final pages = [
      TrackpadTab(client: c),
      KeyboardTab(client: c),
      MediaTab(client: c),
      ShortcutsTab(client: c, storage: widget.storage),
    ];

    const destinations = [
      NavigationDestination(icon: Icon(Icons.mouse_outlined), label: 'Trackpad'),
      NavigationDestination(icon: Icon(Icons.keyboard_outlined), label: 'Keyboard'),
      NavigationDestination(icon: Icon(Icons.volume_up_outlined), label: 'Media'),
      NavigationDestination(icon: Icon(Icons.grid_view_outlined), label: 'Shortcuts'),
    ];

    return OrientationBuilder(
      builder: (context, orientation) {
        final isLandscape = orientation == Orientation.landscape;

        return Scaffold(
          appBar: AppBar(
            toolbarHeight: 52,
            backgroundColor: const Color(0xFF0E1217),
            title: Row(
              children: [
                Icon(Icons.circle, size: 10, color: statusColor),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    c.statusMessage,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500),
                  ),
                ),
              ],
            ),
            actions: [
              if (!c.isConnected)
                IconButton(
                  tooltip: 'Reconnect',
                  onPressed: c.phase == ConnectionPhase.authFailed
                      ? _openSettings
                      : () => c.connectSaved(),
                  icon: const Icon(Icons.refresh),
                ),
              IconButton(
                tooltip: 'Settings',
                onPressed: _openSettings,
                icon: const Icon(Icons.tune),
              ),
            ],
          ),
          body: SafeArea(
            child: isLandscape
                ? Row(
                    children: [
                      NavigationRail(
                        backgroundColor: const Color(0xFF0E1217),
                        selectedIndex: _tabIndex,
                        labelType: NavigationRailLabelType.all,
                        onDestinationSelected: (i) {
                          HapticFeedback.selectionClick();
                          setState(() => _tabIndex = i);
                        },
                        destinations: const [
                          NavigationRailDestination(
                            icon: Icon(Icons.mouse_outlined),
                            label: Text('Pad'),
                          ),
                          NavigationRailDestination(
                            icon: Icon(Icons.keyboard_outlined),
                            label: Text('Keys'),
                          ),
                          NavigationRailDestination(
                            icon: Icon(Icons.volume_up_outlined),
                            label: Text('Media'),
                          ),
                          NavigationRailDestination(
                            icon: Icon(Icons.grid_view_outlined),
                            label: Text('Quick'),
                          ),
                        ],
                      ),
                      const VerticalDivider(width: 1, color: Color(0xFF1E242E)),
                      Expanded(child: pages[_tabIndex]),
                    ],
                  )
                : pages[_tabIndex],
          ),
          bottomNavigationBar: isLandscape
              ? null
              : NavigationBar(
                  backgroundColor: const Color(0xFF0E1217),
                  selectedIndex: _tabIndex,
                  onDestinationSelected: (i) {
                    HapticFeedback.selectionClick();
                    setState(() => _tabIndex = i);
                  },
                  destinations: destinations,
                ),
        );
      },
    );
  }
}
