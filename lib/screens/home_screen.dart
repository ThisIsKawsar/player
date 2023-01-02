import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/library_provider.dart';
import '../providers/theme_provider.dart';
import '../theme/app_theme.dart';
import 'videos_tab.dart';
import 'audio_tab.dart';
import 'network_stream_screen.dart';
import 'playlist_tab.dart';
import 'settings_screen.dart';
import '../widgets/search_delegate.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _navIndex = 0;

  final List<_NavItem> _navItems = const [
    _NavItem(icon: Icons.video_library_rounded, label: 'Videos'),
    _NavItem(icon: Icons.audio_file_rounded, label: 'Audio'),
    _NavItem(icon: Icons.wifi_rounded, label: 'Network'),
    _NavItem(icon: Icons.queue_music_rounded, label: 'Playlist'),
  ];

  final List<Widget> _pages = const [
    VideosTab(),
    AudioTab(),
    NetworkStreamScreen(),
    PlaylistTab(),
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<LibraryProvider>().scanDevice();
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: _buildAppBar(),
      body: IndexedStack(
        index: _navIndex,
        children: _pages,
      ),
      bottomNavigationBar: _buildBottomNav(),
    );
  }

  PreferredSizeWidget _buildAppBar() {
    return AppBar(
      title: Row(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: Image.asset(
              'assets/icons/app_icon.png',
              width: 32,
              height: 32,
              fit: BoxFit.cover,
              errorBuilder: (_, __, ___) => Container(
                width: 32,
                height: 32,
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    colors: [AppTheme.primaryBlue, AppTheme.accentBlue],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.all(Radius.circular(8)),
                ),
                child: const Icon(Icons.play_arrow_rounded,
                    color: Colors.white, size: 20),
              ),
            ),
          ),
          const SizedBox(width: 10),
          const Text('Encore'),
        ],
      ),
      actions: [
        IconButton(
          icon: const Icon(Icons.search_rounded),
          onPressed: () => showSearch(
            context: context,
            delegate: MediaSearchDelegate(context.read<LibraryProvider>()),
          ),
        ),
        IconButton(
          icon: const Icon(Icons.refresh_rounded),
          onPressed: () => context.read<LibraryProvider>().scanDevice(),
          tooltip: 'Scan for media',
        ),
        _buildThemeToggle(),
        IconButton(
          icon: const Icon(Icons.settings_rounded),
          onPressed: () => Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const SettingsScreen()),
          ),
        ),
      ],
    );
  }

  Widget _buildThemeToggle() {
    final themeProvider = context.watch<ThemeProvider>();
    return IconButton(
      icon: Icon(
        themeProvider.isDark
            ? Icons.light_mode_rounded
            : Icons.dark_mode_rounded,
      ),
      onPressed: () => themeProvider.setThemeMode(
        themeProvider.isDark ? ThemeMode.light : ThemeMode.dark,
      ),
    );
  }

  Widget _buildBottomNav() {
    return BottomNavigationBar(
      currentIndex: _navIndex,
      onTap: (i) => setState(() => _navIndex = i),
      items: _navItems
          .map((n) => BottomNavigationBarItem(
                icon: Icon(n.icon),
                label: n.label,
              ))
          .toList(),
    );
  }
}

class _NavItem {
  final IconData icon;
  final String label;
  const _NavItem({required this.icon, required this.label});
}
