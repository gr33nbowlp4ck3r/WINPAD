import 'package:flutter/material.dart';
import 'screens/connect_screen.dart';
import 'screens/home_screen.dart';
import 'services/remote_client.dart';
import 'services/storage_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final storage = await StorageService.init();
  final client = RemoteClient(storage: storage);
  runApp(WinPadApp(storage: storage, client: client));
}

class WinPadApp extends StatelessWidget {
  const WinPadApp({
    super.key,
    required this.storage,
    required this.client,
  });

  final StorageService storage;
  final RemoteClient client;

  @override
  Widget build(BuildContext context) {
    final hasSavedPc =
        storage.savedHost != null && storage.savedToken != null;

    return MaterialApp(
      title: 'WinPad Remote',
      debugShowCheckedModeBanner: false,
      themeMode: ThemeMode.dark,
      darkTheme: ThemeData(
        useMaterial3: true,
        brightness: Brightness.dark,
        scaffoldBackgroundColor: const Color(0xFF0B0D10),
        colorScheme: const ColorScheme.dark(
          primary: Color(0xFF38BDF8),
          onPrimary: Color(0xFF07131D),
          surface: Color(0xFF11151B),
          onSurface: Color(0xFFE6E9EF),
          outline: Color(0xFF222831),
        ),
        cardTheme: CardThemeData(
          color: const Color(0xFF11151B),
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: const BorderSide(color: Color(0xFF222831)),
          ),
        ),
      ),
      home: hasSavedPc
          ? HomeScreen(storage: storage, client: client, autoConnect: true)
          : ConnectScreen(storage: storage, client: client),
    );
  }
}
