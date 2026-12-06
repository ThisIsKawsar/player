import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/library_provider.dart';
import '../models/media_item.dart';
import '../widgets/media_tile.dart';
import 'player_screen.dart';

class AudioTab extends StatelessWidget {
  const AudioTab({super.key});

  @override
  Widget build(BuildContext context) {
    return Consumer<LibraryProvider>(
      builder: (context, lib, _) {
        if (lib.isScanning && lib.audios.isEmpty) {
          return const Center(child: CircularProgressIndicator());
        }
        if (lib.permissionDenied) {
          return Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.folder_off_rounded,
                  size: 72,
                  color: Colors.red,
                ),
                const SizedBox(height: 16),
                const Text('Storage Permission Denied'),
                const SizedBox(height: 16),
                FilledButton.icon(
                  onPressed: lib.scanDevice,
                  icon: const Icon(Icons.refresh_rounded),
                  label: const Text('Try Again'),
                ),
              ],
            ),
          );
        }
        if (lib.audios.isEmpty) {
          return _emptyState(context, lib);
        }
        return _AudioList(audios: lib.audios);
      },
    );
  }

  Widget _emptyState(BuildContext context, LibraryProvider lib) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.audio_file_outlined,
            size: 72,
            color: Theme.of(context).colorScheme.onSurface.withOpacity(0.25),
          ),
          const SizedBox(height: 16),
          Text(
            'No audio files found',
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
              color: Theme.of(context).colorScheme.onSurface.withOpacity(0.55),
            ),
          ),
          const SizedBox(height: 24),
          FilledButton.icon(
            onPressed: lib.scanDevice,
            icon: const Icon(Icons.refresh_rounded),
            label: const Text('Scan Device'),
          ),
        ],
      ),
    );
  }
}

class _AudioList extends StatefulWidget {
  final List<MediaItem> audios;
  const _AudioList({required this.audios});

  @override
  State<_AudioList> createState() => _AudioListState();
}

class _AudioListState extends State<_AudioList> {
  String _groupBy = 'all';
  String _sortBy = 'name';

  Map<String, List<MediaItem>> get _grouped {
    final list = List<MediaItem>.from(widget.audios);
    list.sort(
      (a, b) => _sortBy == 'name'
          ? a.title.compareTo(b.title)
          : (b.fileSize ?? 0).compareTo(a.fileSize ?? 0),
    );

    if (_groupBy == 'artist') {
      final map = <String, List<MediaItem>>{};
      for (final a in list) {
        final key = a.artist ?? 'Unknown Artist';
        map.putIfAbsent(key, () => []).add(a);
      }
      return map;
    }
    if (_groupBy == 'album') {
      final map = <String, List<MediaItem>>{};
      for (final a in list) {
        final key = a.album ?? 'Unknown Album';
        map.putIfAbsent(key, () => []).add(a);
      }
      return map;
    }
    return {'All Audio': list};
  }

  @override
  Widget build(BuildContext context) {
    final grouped = _grouped;
    return Column(
      children: [
        _buildToolbar(context),
        Expanded(
          child: ListView(
            children: grouped.entries.map((entry) {
              return ExpansionTile(
                initiallyExpanded: grouped.length == 1,
                title: Row(
                  children: [
                    Text(
                      entry.key,
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      '${entry.value.length}',
                      style: TextStyle(
                        color: Theme.of(
                          context,
                        ).colorScheme.onSurface.withOpacity(0.4),
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
                children: entry.value.asMap().entries.map((e) {
                  return MediaTile(
                    item: e.value,
                    onTap: () => _play(context, entry.value, e.key),
                    showArtist: true,
                    leading: Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: Theme.of(
                          context,
                        ).colorScheme.primary.withValues(alpha: 0.2),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Icon(
                        Icons.music_note_rounded,
                        color: Theme.of(context).colorScheme.primary,
                      ),
                    ),
                  );
                }).toList(),
              );
            }).toList(),
          ),
        ),
      ],
    );
  }

  Widget _buildToolbar(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      child: Row(
        children: [
          SegmentedButton<String>(
            segments: const [
              ButtonSegment(value: 'all', label: Text('All')),
              ButtonSegment(value: 'artist', label: Text('Artist')),
              ButtonSegment(value: 'album', label: Text('Album')),
            ],
            selected: {_groupBy},
            onSelectionChanged: (s) => setState(() => _groupBy = s.first),
            style: const ButtonStyle(
              visualDensity: VisualDensity(horizontal: -2, vertical: -2),
            ),
          ),
          const Spacer(),
          PopupMenuButton<String>(
            initialValue: _sortBy,
            onSelected: (v) => setState(() => _sortBy = v),
            icon: const Icon(Icons.sort_rounded, size: 20),
            itemBuilder: (_) => [
              const PopupMenuItem(value: 'name', child: Text('Name')),
              const PopupMenuItem(value: 'size', child: Text('Size')),
            ],
          ),
        ],
      ),
    );
  }

  void _play(BuildContext context, List<MediaItem> queue, int index) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => PlayerScreen(queue: queue, startIndex: index),
      ),
    );
  }
}
