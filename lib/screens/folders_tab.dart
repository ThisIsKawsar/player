import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:share_plus/share_plus.dart';

import '../models/media_item.dart';
import '../providers/library_provider.dart';
import '../widgets/playora_ui.dart';
import '../widgets/search_delegate.dart';
import 'player_screen.dart';

Future<void> shareMediaFiles(
  BuildContext context,
  List<MediaItem> items,
) async {
  final files = items.where((i) => !i.isNetwork).map((i) => XFile(i.path));
  if (files.isEmpty) return;
  final box = context.findRenderObject() as RenderBox?;
  try {
    await Share.shareXFiles(
      files.toList(),
      sharePositionOrigin: box == null
          ? null
          : box.localToGlobal(Offset.zero) & box.size,
    );
  } catch (e) {
    if (context.mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Could not share: $e')));
    }
  }
}

void _openPlayer(BuildContext context, List<MediaItem> queue, int index) {
  Navigator.push(
    context,
    MaterialPageRoute(
      builder: (_) => PlayerScreen(queue: queue, startIndex: index),
    ),
  );
}

class FoldersTab extends StatefulWidget {
  const FoldersTab({super.key});

  @override
  State<FoldersTab> createState() => _FoldersTabState();
}

class _FoldersTabState extends State<FoldersTab> {
  bool _grid = false;

  @override
  void initState() {
    super.initState();
    SharedPreferences.getInstance().then((p) {
      if (mounted) setState(() => _grid = p.getBool('folders_grid') ?? false);
    });
  }

  void _toggleGrid() {
    setState(() => _grid = !_grid);
    SharedPreferences.getInstance().then(
      (p) => p.setBool('folders_grid', _grid),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final lib = context.watch<LibraryProvider>();

    final Map<String, List<MediaItem>> folders = {};
    for (final v in lib.videos) {
      final parts = v.path.split('/');
      final folder = parts.length > 1 ? parts[parts.length - 2] : 'Videos';
      folders.putIfAbsent(folder, () => []).add(v);
    }
    // Newest video first inside each folder: it becomes the folder cover.
    for (final l in folders.values) {
      l.sort(
        (a, b) => (b.lastModified ?? DateTime(0)).compareTo(
          a.lastModified ?? DateTime(0),
        ),
      );
    }
    final folderNames = folders.keys.toList()
      ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));

    void push(Widget page) =>
        Navigator.push(context, MaterialPageRoute(builder: (_) => page));

    return SafeArea(
      bottom: false,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 12, 0),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Folders',
                        style: theme.textTheme.headlineSmall?.copyWith(
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.4,
                        ),
                      ),
                      if (folderNames.isNotEmpty)
                        Text(
                          '${folderNames.length} folders · '
                          '${lib.videos.length} videos',
                          style: TextStyle(
                            fontSize: 12.5,
                            color: mutedText(context),
                          ),
                        ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: _grid ? 'List view' : 'Grid view',
                  icon: Icon(
                    _grid ? Icons.view_list_rounded : Icons.grid_view_rounded,
                  ),
                  onPressed: _toggleGrid,
                ),
                IconButton(
                  tooltip: 'Search',
                  icon: const Icon(Icons.search_rounded),
                  onPressed: () => showSearch(
                    context: context,
                    delegate: MediaSearchDelegate(lib),
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 10, 20, 6),
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _QuickChip(
                  icon: Icons.music_note_rounded,
                  label: 'Music',
                  color: PlayoraColors.purple,
                  onTap: () => push(
                    const FolderDetailScreen(
                      folderName: 'Music',
                      source: FolderSource.music,
                    ),
                  ),
                ),
                _QuickChip(
                  icon: Icons.lock_rounded,
                  label: 'Privacy',
                  color: PlayoraColors.rose,
                  onTap: () => push(const PrivacyFolderScreen()),
                ),
                _QuickChip(
                  icon: Icons.share_rounded,
                  label: 'Share',
                  color: PlayoraColors.blue,
                  onTap: () => push(const ShareVideosScreen()),
                ),
                _QuickChip(
                  icon: Icons.download_rounded,
                  label: 'Downloads',
                  color: PlayoraColors.orange,
                  onTap: () => push(
                    const FolderDetailScreen(
                      folderName: 'Downloads',
                      source: FolderSource.downloads,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 6),
          Expanded(
            child: lib.isScanning && folderNames.isEmpty
                ? const EmptyState(
                    icon: Icons.folder_open_rounded,
                    title: 'Finding your folders...',
                    message: 'Scanning this device for videos',
                  )
                : folderNames.isEmpty
                ? _empty(context, lib)
                : _grid
                ? GridView.builder(
                    padding: const EdgeInsets.fromLTRB(20, 6, 20, 110),
                    gridDelegate:
                        const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 2,
                          mainAxisSpacing: 16,
                          crossAxisSpacing: 14,
                          childAspectRatio: 1.05,
                        ),
                    itemCount: folderNames.length,
                    itemBuilder: (context, i) {
                      final name = folderNames[i];
                      return _FolderGridTile(
                        name: name,
                        items: folders[name]!,
                        onTap: () => _openFolder(context, name),
                      );
                    },
                  )
                : ListView.builder(
                    padding: const EdgeInsets.only(top: 2, bottom: 110),
                    itemCount: folderNames.length,
                    itemBuilder: (context, index) {
                      final name = folderNames[index];
                      return _FolderListTile(
                        name: name,
                        items: folders[name]!,
                        onTap: () => _openFolder(context, name),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  Widget _empty(BuildContext context, LibraryProvider lib) {
    return lib.permissionDenied
        ? EmptyState(
            icon: Icons.lock_open_rounded,
            title: 'Allow access to your videos',
            message: 'Playora needs permission to show your video folders.',
            actionLabel: 'Allow access',
            actionIcon: Icons.check_rounded,
            onAction: lib.scanDevice,
          )
        : EmptyState(
            icon: Icons.folder_open_rounded,
            title: 'No folders found',
            message: 'Folders with videos will appear here automatically.',
            actionLabel: 'Scan videos',
            actionIcon: Icons.refresh_rounded,
            onAction: lib.scanDevice,
          );
  }

  void _openFolder(BuildContext context, String folderName) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => FolderDetailScreen(
          folderName: folderName,
          source: FolderSource.folder,
        ),
      ),
    );
  }
}

String _folderMeta(List<MediaItem> items) {
  final n = items.length;
  final bytes = items.fold<int>(0, (s, i) => s + (i.fileSize ?? 0));
  return [
    '$n ${n == 1 ? 'video' : 'videos'}',
    if (bytes > 0) fmtBytes(bytes),
  ].join(' · ');
}

/// Cover image (newest video) with a coloured folder badge.
class _FolderCover extends StatelessWidget {
  final String name;
  final MediaItem cover;
  final double width;
  final double height;
  final double radius;
  final double badge;

  const _FolderCover({
    required this.name,
    required this.cover,
    required this.width,
    required this.height,
    required this.radius,
    required this.badge,
  });

  @override
  Widget build(BuildContext context) {
    final color = PlayoraColors.forName(name);
    return SizedBox(
      width: width,
      height: height,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          VideoThumb(
            item: cover,
            width: width,
            height: height,
            radius: radius,
            showDuration: false,
          ),
          Positioned(
            left: 6,
            bottom: 6,
            child: Container(
              width: badge,
              height: badge,
              decoration: BoxDecoration(
                color: color,
                borderRadius: BorderRadius.circular(badge * 0.3),
                border: Border.all(color: Colors.white, width: 1.5),
              ),
              child: Icon(
                Icons.folder_rounded,
                color: Colors.white,
                size: badge * 0.6,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _FolderListTile extends StatelessWidget {
  final String name;
  final List<MediaItem> items;
  final VoidCallback onTap;

  const _FolderListTile({
    required this.name,
    required this.items,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
        child: Row(
          children: [
            _FolderCover(
              name: name,
              cover: items.first,
              width: 76,
              height: 52,
              radius: 12,
              badge: 20,
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: 15,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    _folderMeta(items),
                    style: TextStyle(fontSize: 12, color: mutedText(context)),
                  ),
                ],
              ),
            ),
            Icon(Icons.chevron_right_rounded, color: mutedText(context, 0.4)),
          ],
        ),
      ),
    );
  }
}

class _FolderGridTile extends StatelessWidget {
  final String name;
  final List<MediaItem> items;
  final VoidCallback onTap;

  const _FolderGridTile({
    required this.name,
    required this.items,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(16),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.10),
                    blurRadius: 14,
                    offset: const Offset(0, 6),
                  ),
                ],
              ),
              child: LayoutBuilder(
                builder: (context, c) => _FolderCover(
                  name: name,
                  cover: items.first,
                  width: c.maxWidth,
                  height: c.maxHeight,
                  radius: 16,
                  badge: 26,
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
          ),
          Text(
            _folderMeta(items),
            maxLines: 1,
            style: TextStyle(fontSize: 11.5, color: mutedText(context)),
          ),
        ],
      ),
    );
  }
}

class _QuickChip extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;

  const _QuickChip({
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Material(
      color: color.withValues(alpha: isDark ? 0.16 : 0.09),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: color.withValues(alpha: 0.18)),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 16, color: color),
              const SizedBox(width: 6),
              Text(
                label,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: mutedText(context, 0.85),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

enum FolderSource { folder, music, downloads }

/// Lists the videos of one folder (or Music / Downloads). Reads the library
/// live so hiding a video removes it immediately.
class FolderDetailScreen extends StatelessWidget {
  final String folderName;
  final FolderSource source;

  const FolderDetailScreen({
    super.key,
    required this.folderName,
    required this.source,
  });

  List<MediaItem> _items(LibraryProvider lib) {
    switch (source) {
      case FolderSource.music:
        return lib.audios;
      case FolderSource.downloads:
        return lib.downloads;
      case FolderSource.folder:
        return lib.videos.where((v) {
          final parts = v.path.split('/');
          final f = parts.length > 1 ? parts[parts.length - 2] : 'Videos';
          return f == folderName;
        }).toList();
    }
  }

  @override
  Widget build(BuildContext context) {
    final lib = context.watch<LibraryProvider>();
    final items = _items(lib);
    final isMusic = source == FolderSource.music;

    return Scaffold(
      appBar: AppBar(title: Text(folderName), titleSpacing: 0),
      body: WaveBackground(
        child: items.isEmpty
            ? EmptyState(
                icon: isMusic
                    ? Icons.music_note_rounded
                    : source == FolderSource.downloads
                    ? Icons.download_rounded
                    : Icons.folder_open_rounded,
                color: isMusic
                    ? PlayoraColors.purple
                    : source == FolderSource.downloads
                    ? PlayoraColors.orange
                    : null,
                title: isMusic
                    ? 'No music found'
                    : source == FolderSource.downloads
                    ? 'No downloaded videos'
                    : 'This folder is empty',
                message: isMusic
                    ? 'Audio files on this device will show up here.'
                    : source == FolderSource.downloads
                    ? 'Videos saved to your Download folder appear here.'
                    : 'Videos in this folder were moved or hidden.',
                actionLabel: 'Scan again',
                actionIcon: Icons.refresh_rounded,
                onAction: lib.scanDevice,
              )
            : ListView.builder(
                padding: const EdgeInsets.symmetric(vertical: 6),
                itemCount: items.length,
                itemBuilder: (context, index) {
                  final item = items[index];
                  return MediaRow(
                    item: item,
                    onTap: () => _openPlayer(context, items, index),
                    trailing: PopupMenuButton<String>(
                      icon: Icon(
                        Icons.more_vert_rounded,
                        color: mutedText(context, 0.6),
                      ),
                      onSelected: (v) {
                        if (v == 'share') shareMediaFiles(context, [item]);
                        if (v == 'hide') {
                          lib.hideVideo(item.path);
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: const Text('Moved to Privacy folder'),
                              action: SnackBarAction(
                                label: 'Undo',
                                onPressed: () => lib.unhideVideo(item.path),
                              ),
                            ),
                          );
                        }
                      },
                      itemBuilder: (_) => [
                        const PopupMenuItem(
                          value: 'share',
                          child: Text('Share'),
                        ),
                        if (!isMusic)
                          const PopupMenuItem(
                            value: 'hide',
                            child: Text('Move to Privacy folder'),
                          ),
                      ],
                    ),
                  );
                },
              ),
      ),
    );
  }
}

/// Privacy folder: videos hidden from Home, Folders and Search.
class PrivacyFolderScreen extends StatelessWidget {
  const PrivacyFolderScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final lib = context.watch<LibraryProvider>();
    final items = lib.hiddenVideos;

    return Scaffold(
      appBar: AppBar(title: const Text('Privacy folder'), titleSpacing: 0),
      body: WaveBackground(
        child: items.isEmpty
            ? const EmptyState(
                icon: Icons.lock_rounded,
                color: PlayoraColors.rose,
                title: 'No hidden videos',
                message:
                    'In any folder, tap ⋮ on a video and choose '
                    '"Move to Privacy folder" to hide it from your library.',
              )
            : ListView.builder(
                padding: const EdgeInsets.symmetric(vertical: 6),
                itemCount: items.length,
                itemBuilder: (context, index) {
                  final item = items[index];
                  return MediaRow(
                    item: item,
                    onTap: () => _openPlayer(context, items, index),
                    trailing: IconButton(
                      tooltip: 'Remove from Privacy folder',
                      icon: Icon(
                        Icons.lock_open_rounded,
                        color: mutedText(context, 0.6),
                      ),
                      onPressed: () => lib.unhideVideo(item.path),
                    ),
                  );
                },
              ),
      ),
    );
  }
}

/// Pick videos and share them through the system share sheet.
class ShareVideosScreen extends StatefulWidget {
  const ShareVideosScreen({super.key});

  @override
  State<ShareVideosScreen> createState() => _ShareVideosScreenState();
}

class _ShareVideosScreenState extends State<ShareVideosScreen> {
  final Set<String> _selected = {};

  @override
  Widget build(BuildContext context) {
    final lib = context.watch<LibraryProvider>();
    final items = lib.videos;
    final accent = Theme.of(context).colorScheme.primary;

    return Scaffold(
      appBar: AppBar(
        title: Text(
          _selected.isEmpty ? 'Share videos' : '${_selected.length} selected',
        ),
        titleSpacing: 0,
      ),
      body: WaveBackground(
        child: items.isEmpty
            ? const EmptyState(
                icon: Icons.share_rounded,
                color: PlayoraColors.blue,
                title: 'No videos to share',
                message: 'Videos on this device will appear here to share.',
              )
            : ListView.builder(
                padding: const EdgeInsets.only(top: 6, bottom: 100),
                itemCount: items.length,
                itemBuilder: (context, index) {
                  final item = items[index];
                  final sel = _selected.contains(item.path);
                  return MediaRow(
                    item: item,
                    onTap: () => setState(
                      () => sel
                          ? _selected.remove(item.path)
                          : _selected.add(item.path),
                    ),
                    trailing: Icon(
                      sel
                          ? Icons.check_circle_rounded
                          : Icons.radio_button_unchecked_rounded,
                      color: sel ? accent : mutedText(context, 0.3),
                    ),
                  );
                },
              ),
      ),
      bottomNavigationBar: _selected.isEmpty
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
                child: Builder(
                  builder: (btnCtx) => SizedBox(
                    height: 50,
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      onPressed: () => shareMediaFiles(
                        btnCtx,
                        items.where((i) => _selected.contains(i.path)).toList(),
                      ),
                      icon: const Icon(Icons.share_outlined),
                      label: Text('Share ${_selected.length}'),
                    ),
                  ),
                ),
              ),
            ),
    );
  }
}

/// Thumbnail + title + duration row used across lists.
class MediaRow extends StatelessWidget {
  final MediaItem item;
  final VoidCallback onTap;
  final Widget? trailing;

  const MediaRow({
    super.key,
    required this.item,
    required this.onTap,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 7, 8, 7),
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
                    style: const TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: 14,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    [
                      if (item.duration != null) item.formattedDuration,
                      if (item.formattedFileSize.isNotEmpty)
                        item.formattedFileSize,
                    ].join(' · '),
                    style: TextStyle(fontSize: 12, color: mutedText(context)),
                  ),
                ],
              ),
            ),
            if (trailing != null) trailing!,
          ],
        ),
      ),
    );
  }
}
