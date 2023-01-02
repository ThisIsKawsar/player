import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/library_provider.dart';
import '../models/media_item.dart';
import '../widgets/media_tile.dart';
import 'player_screen.dart';

class PlaylistTab extends StatelessWidget {
  const PlaylistTab({super.key});

  @override
  Widget build(BuildContext context) {
    return Consumer<LibraryProvider>(
      builder: (context, lib, _) {
        if (lib.playlists.isEmpty) {
          return _emptyState(context, lib);
        }
        return _PlaylistView(lib: lib);
      },
    );
  }

  Widget _emptyState(BuildContext context, LibraryProvider lib) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.queue_music_outlined,
              size: 72, color: Theme.of(context).colorScheme.onSurface.withOpacity(0.25)),
          const SizedBox(height: 16),
          Text('No playlists yet',
              style: Theme.of(context)
                  .textTheme
                  .titleMedium
                  ?.copyWith(color: Theme.of(context).colorScheme.onSurface.withOpacity(0.55))),
          const SizedBox(height: 24),
          FilledButton.icon(
            onPressed: () => _createPlaylist(context, lib),
            icon: const Icon(Icons.add_rounded),
            label: const Text('New Playlist'),
          ),
        ],
      ),
    );
  }

  void _createPlaylist(BuildContext context, LibraryProvider lib) async {
    final ctrl = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('New Playlist'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          decoration:
              const InputDecoration(hintText: 'Playlist name'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, ctrl.text.trim()),
            child: const Text('Create'),
          ),
        ],
      ),
    );
    if (name != null && name.isNotEmpty) {
      lib.createPlaylist(name);
    }
  }
}

class _PlaylistView extends StatelessWidget {
  final LibraryProvider lib;
  const _PlaylistView({required this.lib});

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              Text('${lib.playlists.length} playlists',
                  style: TextStyle(color: Theme.of(context).colorScheme.onSurface.withOpacity(0.55), fontSize: 13)),
              const Spacer(),
              FilledButton.tonalIcon(
                onPressed: () => _create(context),
                icon: const Icon(Icons.add_rounded, size: 18),
                label: const Text('New'),
              ),
            ],
          ),
        ),
        Expanded(
          child: ListView.builder(
            itemCount: lib.playlists.length,
            itemBuilder: (context, i) {
              final pl = lib.playlists[i];
              return Card(
                margin:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                child: ExpansionTile(
                  leading: Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [Color(0xFF1565C0), Color(0xFF42A5F5)],
                      ),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(Icons.queue_music_rounded,
                        color: Colors.white),
                  ),
                  title: Text(pl.name,
                      style:
                          const TextStyle(fontWeight: FontWeight.w600)),
                  subtitle: Text('${pl.items.length} items',
                      style: TextStyle(color: Theme.of(context).colorScheme.onSurface.withOpacity(0.4), fontSize: 12)),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (pl.items.isNotEmpty)
                        IconButton(
                          icon: const Icon(Icons.play_circle_rounded,
                              color: Color(0xFF42A5F5)),
                          onPressed: () => _playAll(context, pl.items),
                        ),
                      IconButton(
                        icon: const Icon(Icons.delete_rounded,
                            color: Colors.red),
                        onPressed: () => lib.deletePlaylist(pl.id),
                      ),
                    ],
                  ),
                  children: pl.items.isEmpty
                      ? [
                          Padding(
                            padding: const EdgeInsets.all(16),
                            child: Text('No items in this playlist',
                                style:
                                    TextStyle(color: Theme.of(context).colorScheme.onSurface.withOpacity(0.4))),
                          )
                        ]
                      : pl.items.asMap().entries.map((e) {
                          return MediaTile(
                            item: e.value,
                            onTap: () =>
                                _playAll(context, pl.items, e.key),
                            trailing: IconButton(
                              icon: const Icon(
                                  Icons.remove_circle_rounded,
                                  color: Colors.red,
                                  size: 20),
                              onPressed: () =>
                                  lib.removeFromPlaylist(pl.id, e.value.id),
                            ),
                          );
                        }).toList(),
                ),
              );
            },
          ),
        ),
      ],
    );
  }

  void _playAll(BuildContext context, List<MediaItem> items,
      [int start = 0]) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => PlayerScreen(queue: items, startIndex: start),
      ),
    );
  }

  void _create(BuildContext context) async {
    final ctrl = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('New Playlist'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          decoration: const InputDecoration(hintText: 'Playlist name'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, ctrl.text.trim()),
            child: const Text('Create'),
          ),
        ],
      ),
    );
    if (name != null && name.isNotEmpty) {
      lib.createPlaylist(name);
    }
  }
}
