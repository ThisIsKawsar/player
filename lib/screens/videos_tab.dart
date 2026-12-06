import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:provider/provider.dart';
import '../providers/library_provider.dart';
import '../models/media_item.dart';
import '../widgets/media_tile.dart';
import 'player_screen.dart';

class VideosTab extends StatelessWidget {
  const VideosTab({super.key});

  @override
  Widget build(BuildContext context) {
    return Consumer<LibraryProvider>(
      builder: (context, lib, _) {
        if (lib.isScanning && lib.videos.isEmpty) {
          return Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const CircularProgressIndicator(),
                const SizedBox(height: 16),
                Text(
                  lib.scanStatus,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
          );
        }
        if (lib.permissionDenied) {
          return _permissionDeniedState(context, lib);
        }
        if (lib.videos.isEmpty) {
          return _emptyState(context, lib);
        }
        return _VideoList(videos: lib.videos);
      },
    );
  }

  Widget _permissionDeniedState(BuildContext context, LibraryProvider lib) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.folder_off_rounded, size: 72, color: Colors.red),
            const SizedBox(height: 16),
            Text(
              'Storage Permission Denied',
              style: Theme.of(
                context,
              ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            Text(
              'Playora needs storage permission to find your videos.',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: Theme.of(
                  context,
                ).colorScheme.onSurface.withOpacity(0.55),
              ),
            ),
            const SizedBox(height: 24),
            FilledButton.icon(
              onPressed: () async {
                await openAppSettings();
                lib.scanDevice();
              },
              icon: const Icon(Icons.settings_rounded),
              label: const Text('Open Settings'),
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: lib.scanDevice,
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('Try Again'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _emptyState(BuildContext context, LibraryProvider lib) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.video_library_outlined,
            size: 72,
            color: Theme.of(context).colorScheme.onSurface.withOpacity(0.25),
          ),
          const SizedBox(height: 16),
          Text(
            'No videos found',
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
              color: Theme.of(context).colorScheme.onSurface.withOpacity(0.55),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Scan your device or pick files',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: Theme.of(context).colorScheme.onSurface.withOpacity(0.4),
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

class _VideoList extends StatefulWidget {
  final List<MediaItem> videos;
  const _VideoList({required this.videos});

  @override
  State<_VideoList> createState() => _VideoListState();
}

class _VideoListState extends State<_VideoList> {
  bool _isGrid = false;
  String _sortBy = 'name';

  List<MediaItem> get _sorted {
    final list = List<MediaItem>.from(widget.videos);
    switch (_sortBy) {
      case 'name':
        list.sort((a, b) => a.title.compareTo(b.title));
      case 'date':
        list.sort(
          (a, b) => (b.lastModified ?? DateTime(0)).compareTo(
            a.lastModified ?? DateTime(0),
          ),
        );
      case 'size':
        list.sort((a, b) => (b.fileSize ?? 0).compareTo(a.fileSize ?? 0));
    }
    return list;
  }

  @override
  Widget build(BuildContext context) {
    final sorted = _sorted;
    return Column(
      children: [
        _buildToolbar(context, sorted.length),
        Expanded(child: _isGrid ? _buildGrid(sorted) : _buildList(sorted)),
      ],
    );
  }

  Widget _buildToolbar(BuildContext context, int count) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Row(
        children: [
          Text(
            '$count videos',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: Theme.of(context).colorScheme.onSurface.withOpacity(0.55),
            ),
          ),
          const Spacer(),
          PopupMenuButton<String>(
            initialValue: _sortBy,
            onSelected: (v) => setState(() => _sortBy = v),
            icon: const Icon(Icons.sort_rounded, size: 20),
            itemBuilder: (_) => [
              const PopupMenuItem(value: 'name', child: Text('Name')),
              const PopupMenuItem(value: 'date', child: Text('Date')),
              const PopupMenuItem(value: 'size', child: Text('Size')),
            ],
          ),
          IconButton(
            icon: Icon(
              _isGrid ? Icons.view_list_rounded : Icons.grid_view_rounded,
              size: 20,
            ),
            onPressed: () => setState(() => _isGrid = !_isGrid),
          ),
        ],
      ),
    );
  }

  Widget _buildList(List<MediaItem> items) {
    return ListView.builder(
      itemCount: items.length,
      itemBuilder: (context, i) => MediaTile(
        item: items[i],
        onTap: () => _play(context, items, i),
        showDuration: true,
      ),
    );
  }

  Widget _buildGrid(List<MediaItem> items) {
    return GridView.builder(
      padding: const EdgeInsets.all(8),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        childAspectRatio: 16 / 10,
        crossAxisSpacing: 8,
        mainAxisSpacing: 8,
      ),
      itemCount: items.length,
      itemBuilder: (context, i) => MediaTile(
        item: items[i],
        isGrid: true,
        onTap: () => _play(context, items, i),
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
