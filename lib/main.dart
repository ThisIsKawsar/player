import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:media_kit/media_kit.dart';
import 'package:provider/provider.dart';
import 'package:receive_sharing_intent/receive_sharing_intent.dart';

import 'providers/player_provider.dart';
import 'providers/library_provider.dart';
import 'providers/settings_provider.dart';
import 'providers/theme_provider.dart';
import 'screens/home_screen.dart';
import 'screens/player_screen.dart';
import 'theme/app_theme.dart';
import 'utils/background_service.dart';
import 'models/media_item.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  MediaKit.ensureInitialized();
  BackgroundAudioService.init();

  SystemChrome.setPreferredOrientations([
    DeviceOrientation.portraitUp,
    DeviceOrientation.landscapeLeft,
    DeviceOrientation.landscapeRight,
  ]);

  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => ThemeProvider()),
        ChangeNotifierProvider(create: (_) => SettingsProvider()),
        ChangeNotifierProvider(create: (_) => LibraryProvider()),
        ChangeNotifierProvider(create: (_) => PlayerProvider()),
      ],
      child: const PlayerApp(),
    ),
  );
}

class PlayerApp extends StatefulWidget {
  const PlayerApp({super.key});

  @override
  State<PlayerApp> createState() => _PlayerAppState();
}

class _PlayerAppState extends State<PlayerApp> {
  final _navigatorKey = GlobalKey<NavigatorState>();

  @override
  void initState() {
    super.initState();
    _handleIncomingIntents();
  }

  void _handleIncomingIntents() {
    // App opened via "Open with" while already running
    ReceiveSharingIntent.instance.getMediaStream().listen((files) {
      if (files.isNotEmpty) _playSharedFile(files.first.path);
    });

    // App launched via "Open with" from cold start
    ReceiveSharingIntent.instance.getInitialMedia().then((files) {
      if (files.isNotEmpty) {
        ReceiveSharingIntent.instance.reset();
        _playSharedFile(files.first.path);
      }
    });
  }

  void _playSharedFile(String path) {
    final lib = context.read<LibraryProvider>();
    final item = lib.addSingleFile(path);
    if (item == null) return;
    lib.addToRecent(item);
    _navigatorKey.currentState?.push(
      MaterialPageRoute(
        builder: (_) => PlayerScreen(queue: [item]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final themeProvider = context.watch<ThemeProvider>();
    final accent = themeProvider.accentColor;
    return MaterialApp(
      navigatorKey: _navigatorKey,
      title: 'Encore',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.customTheme(accent, Brightness.light),
      darkTheme: AppTheme.customTheme(accent, Brightness.dark),
      themeMode: themeProvider.themeMode,
      home: const HomeScreen(),
    );
  }
}
