import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:media_kit/media_kit.dart';
import 'package:provider/provider.dart';
import 'package:receive_sharing_intent/receive_sharing_intent.dart';

import 'providers/cast_controller.dart';
import 'providers/download_manager.dart';
import 'providers/library_provider.dart';
import 'providers/network_library.dart';
import 'providers/player_provider.dart';
import 'providers/resume_store.dart';
import 'providers/settings_provider.dart';
import 'providers/theme_provider.dart';
import 'screens/player_screen.dart';
import 'screens/home_screen.dart';
import 'theme/app_theme.dart';
import 'utils/background_service.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    MediaKit.ensureInitialized();
  } catch (e) {
    debugPrint('MediaKit init error: $e');
  }
  try {
    BackgroundAudioService.init();
  } catch (e) {
    debugPrint('BackgroundAudioService init error: $e');
  }

  // App screens are portrait; the player manages its own orientation.
  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);

  final resume = ResumeStore();
  final network = NetworkLibrary();
  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => ThemeProvider()),
        ChangeNotifierProvider(create: (_) => SettingsProvider()),
        ChangeNotifierProvider(create: (_) => LibraryProvider()),
        ChangeNotifierProvider.value(value: resume),
        ChangeNotifierProvider.value(value: network),
        ChangeNotifierProvider(create: (_) => DownloadManager()),
        ChangeNotifierProvider(create: (_) => CastController()),
        ChangeNotifierProvider(create: (_) => PlayerProvider(resume, network)),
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

class _PlayerAppState extends State<PlayerApp> with WidgetsBindingObserver {
  final _navigatorKey = GlobalKey<NavigatorState>();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _handleIncomingIntents();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final player = context.read<PlayerProvider>();
    final settings = context.read<SettingsProvider>().settings;
    final item = player.currentItem;

    switch (state) {
      case AppLifecycleState.paused:
      case AppLifecycleState.detached:
        player.saveProgress();
        if (item == null) return;
        // Audio-only network streams keep playing like a music app.
        if (settings.backgroundPlay || player.audioOnly) {
          if (player.isPlaying) BackgroundAudioService.start(item.title);
        } else {
          player.pause(); // explicit pause, never a toggle
        }
      case AppLifecycleState.resumed:
        BackgroundAudioService.stop();
      default:
        break;
    }
  }

  void _handleIncomingIntents() {
    try {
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
    } catch (e) {
      debugPrint('Sharing intent error: $e');
    }
  }

  void _playSharedFile(String path) {
    final lib = context.read<LibraryProvider>();
    final item = lib.addSingleFile(path);
    if (item == null) return;
    _navigatorKey.currentState?.push(
      MaterialPageRoute(builder: (_) => PlayerScreen(queue: [item])),
    );
  }

  @override
  Widget build(BuildContext context) {
    final themeProvider = context.watch<ThemeProvider>();
    final accent = themeProvider.accentColor;
    return MaterialApp(
      navigatorKey: _navigatorKey,
      title: 'Playora',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.customTheme(accent, Brightness.light),
      darkTheme: AppTheme.customTheme(accent, Brightness.dark),
      themeMode: themeProvider.themeMode,
      home: const HomeScreen(),
    );
  }
}
