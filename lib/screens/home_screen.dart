import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../providers/library_provider.dart';
import '../providers/player_provider.dart';
import '../widgets/playora_ui.dart';
import 'folders_tab.dart';
import 'home_tab.dart';
import 'network_stream_screen.dart';
import 'player_screen.dart';
import 'settings_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _navIndex = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<LibraryProvider>().scanDevice();
    });
  }

  void _goTo(int i) => setState(() => _navIndex = i);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      body: Stack(
        children: [
          WaveBackground(
            child: IndexedStack(
              index: _navIndex,
              children: [
                HomeTab(
                  onOpenLocal: () => _goTo(1),
                  onOpenNetwork: () => _goTo(2),
                ),
                const FoldersTab(),
                NetworkStreamScreen(active: _navIndex == 2),
                const SettingsScreen(),
              ],
            ),
          ),
          const Positioned(
            left: 12,
            right: 12,
            bottom: 10,
            child: MiniPlayer(),
          ),
        ],
      ),
      bottomNavigationBar: DecoratedBox(
        decoration: BoxDecoration(
          border: Border(
            top: BorderSide(
              color: theme.colorScheme.onSurface.withValues(alpha: 0.06),
            ),
          ),
        ),
        child: BottomNavigationBar(
          currentIndex: _navIndex,
          onTap: _goTo,
          elevation: 0,
          selectedFontSize: 11,
          unselectedFontSize: 11,
          items: const [
            BottomNavigationBarItem(
              icon: Icon(Icons.home_outlined),
              activeIcon: Icon(Icons.home_rounded),
              label: 'Home',
            ),
            BottomNavigationBarItem(
              icon: Icon(Icons.folder_outlined),
              activeIcon: Icon(Icons.folder_rounded),
              label: 'Folders',
            ),
            BottomNavigationBarItem(
              icon: Icon(Icons.wifi_rounded),
              label: 'Network',
            ),
            BottomNavigationBarItem(
              icon: Icon(Icons.settings_outlined),
              activeIcon: Icon(Icons.settings_rounded),
              label: 'Settings',
            ),
          ],
        ),
      ),
    );
  }
}

/// Floating mini player (design 02). Hidden when nothing is loaded.
class MiniPlayer extends StatelessWidget {
  const MiniPlayer({super.key});

  @override
  Widget build(BuildContext context) {
    final player = context.watch<PlayerProvider>();
    final item = player.currentItem;
    if (item == null) return const SizedBox.shrink();

    final theme = Theme.of(context);
    final accent = theme.colorScheme.primary;
    final isDark = theme.brightness == Brightness.dark;

    return Material(
      elevation: 8,
      shadowColor: Colors.black26,
      borderRadius: BorderRadius.circular(16),
      color: isDark ? const Color(0xFF1F242D) : Colors.white,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () {
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => PlayerScreen(
                queue: player.queue,
                startIndex: player.currentIndex,
              ),
            ),
          );
        },
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 8, 4, 6),
              child: Row(
                children: [
                  VideoThumb(
                    item: item,
                    width: 52,
                    height: 36,
                    radius: 8,
                    showDuration: false,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          item.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        Text(
                          '${fmtDuration(player.position)} / ${fmtDuration(player.duration)}',
                          style: TextStyle(
                            fontSize: 11,
                            color: mutedText(context),
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: player.isPlaying ? 'Pause' : 'Play',
                    onPressed: player.playPause,
                    icon: Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                        color: accent,
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        player.isPlaying
                            ? Icons.pause_rounded
                            : Icons.play_arrow_rounded,
                        color: theme.colorScheme.onPrimary,
                        size: 20,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Close',
                    onPressed: player.stop,
                    icon: Icon(
                      Icons.close_rounded,
                      size: 20,
                      color: mutedText(context, 0.5),
                    ),
                  ),
                ],
              ),
            ),
            LinearProgressIndicator(
              value: player.progress,
              minHeight: 3,
              color: accent,
              backgroundColor: accent.withValues(alpha: 0.12),
            ),
          ],
        ),
      ),
    );
  }
}
