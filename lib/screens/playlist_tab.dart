import 'dart:math';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/media_item.dart';
import '../providers/library_provider.dart';
import '../providers/player_provider.dart';
import '../widgets/playora_ui.dart';
import 'player_screen.dart';

/// Playlist (design 04): recently played queue with Play all / clear.
class PlaylistScreen extends StatelessWidget {
  const PlaylistScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final accent = theme.colorScheme.primary;
    final lib = context.watch<LibraryProvider>();
    final player = context.watch<PlayerProvider>();
    final isHistory = lib.recentlyPlayed.isNotEmpty;
    final items = isHistory ? lib.recentlyPlayed : lib.videos;

    void play(int index, {bool shuffle = false}) {
      player.setShuffle(shuffle);
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => PlayerScreen(queue: items, startIndex: index),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Playlist'),
        titleSpacing: 0,
        actions: [
          PopupMenuButton<String>(
            icon: const Icon(Icons.more_vert_rounded),
            onSelected: (v) {
              switch (v) {
                case 'shuffle':
                  if (items.isNotEmpty) {
                    play(Random().nextInt(items.length), shuffle: true);
                  }
                case 'clear':
                  _confirmClear(context, lib);
              }
            },
            itemBuilder: (_) => [
              const PopupMenuItem(
                value: 'shuffle',
                child: ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.shuffle_rounded),
                  title: Text('Shuffle play'),
                ),
              ),
              if (isHistory)
                const PopupMenuItem(
                  value: 'clear',
                  child: ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(Icons.delete_outline_rounded),
                    title: Text('Clear list'),
                  ),
                ),
            ],
          ),
        ],
      ),
      body: WaveBackground(
        child: Column(
          children: [
            Expanded(
              child: items.isEmpty
                  ? EmptyState(
                      icon: Icons.playlist_play_rounded,
                      title: 'Your playlist is empty',
                      message:
                          'Videos you watch are added here so you can '
                          'pick up where you left off.',
                      actionLabel: 'Back to Home',
                      actionIcon: Icons.home_outlined,
                      onAction: () => Navigator.maybePop(context),
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      itemCount: items.length,
                      itemBuilder: (context, index) {
                        final item = items[index];
                        final isCurrent = player.currentItem?.path == item.path;
                        final row = _PlaylistRow(
                          item: item,
                          isCurrent: isCurrent,
                          accent: accent,
                          onTap: () => play(index),
                        );
                        if (!isHistory) return row;
                        return Dismissible(
                          key: ValueKey(item.path),
                          direction: DismissDirection.endToStart,
                          background: Container(
                            alignment: Alignment.centerRight,
                            padding: const EdgeInsets.only(right: 24),
                            color: Colors.red.withValues(alpha: 0.12),
                            child: const Icon(
                              Icons.delete_outline_rounded,
                              color: Colors.red,
                            ),
                          ),
                          onDismissed: (_) => lib.removeFromRecent(item.path),
                          child: row,
                        );
                      },
                    ),
            ),
            if (items.isNotEmpty)
              SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
                  child: Row(
                    children: [
                      Expanded(
                        child: SizedBox(
                          height: 50,
                          child: FilledButton.icon(
                            onPressed: () => play(0),
                            style: FilledButton.styleFrom(
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14),
                              ),
                            ),
                            icon: const Icon(Icons.play_arrow_rounded),
                            label: const Text('Play all'),
                          ),
                        ),
                      ),
                      if (isHistory) ...[
                        const SizedBox(width: 12),
                        SizedBox(
                          width: 50,
                          height: 50,
                          child: Material(
                            color: accent.withValues(alpha: 0.10),
                            borderRadius: BorderRadius.circular(14),
                            child: IconButton(
                              tooltip: 'Clear list',
                              icon: Icon(
                                Icons.delete_outline_rounded,
                                color: accent,
                              ),
                              onPressed: () => _confirmClear(context, lib),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _confirmClear(BuildContext context, LibraryProvider lib) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Clear playlist?'),
        content: const Text(
          'This removes all videos from the list. '
          'Your files are not deleted.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Clear'),
          ),
        ],
      ),
    );
    if (ok == true) lib.clearRecent();
  }
}

class _PlaylistRow extends StatelessWidget {
  final MediaItem item;
  final bool isCurrent;
  final Color accent;
  final VoidCallback onTap;

  const _PlaylistRow({
    required this.item,
    required this.isCurrent,
    required this.accent,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Container(
        decoration: BoxDecoration(
          color: isCurrent ? accent.withValues(alpha: 0.08) : null,
          border: Border(
            left: BorderSide(
              color: isCurrent ? accent : Colors.transparent,
              width: 3,
            ),
          ),
        ),
        padding: const EdgeInsets.fromLTRB(17, 8, 20, 8),
        child: Row(
          children: [
            VideoThumb(item: item, width: 72, height: 46, radius: 8),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: isCurrent ? accent : null,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    isCurrent
                        ? 'Now playing'
                        : (item.duration != null
                              ? item.formattedDuration
                              : 'Video'),
                    style: TextStyle(fontSize: 12, color: mutedText(context)),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
