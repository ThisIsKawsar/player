import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/media_item.dart';
import '../providers/library_provider.dart';
import '../providers/resume_store.dart';
import '../widgets/playora_ui.dart';
import '../widgets/search_delegate.dart';
import 'player_screen.dart';
import 'playlist_tab.dart';

class HomeTab extends StatelessWidget {
  final VoidCallback onOpenLocal;
  final VoidCallback onOpenNetwork;

  const HomeTab({
    super.key,
    required this.onOpenLocal,
    required this.onOpenNetwork,
  });

  static String _greeting() {
    final h = DateTime.now().hour;
    if (h < 5) return 'Good night';
    if (h < 12) return 'Good morning';
    if (h < 17) return 'Good afternoon';
    return 'Good evening';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final accent = theme.colorScheme.primary;
    final lib = context.watch<LibraryProvider>();
    final resume = context.watch<ResumeStore>();
    final videos = lib.videos;
    final recent = lib.recentlyPlayed;

    // Library summary.
    final folderSet = <String>{};
    var totalBytes = 0;
    for (final v in videos) {
      final parts = v.path.split('/');
      folderSet.add(parts.length > 1 ? parts[parts.length - 2] : 'Videos');
      totalBytes += v.fileSize ?? 0;
    }
    final summary = videos.isEmpty
        ? (lib.isScanning ? 'Scanning your device...' : 'Your library is empty')
        : [
            '${videos.length} ${videos.length == 1 ? 'video' : 'videos'}',
            '${folderSet.length} ${folderSet.length == 1 ? 'folder' : 'folders'}',
            if (totalBytes > 0) fmtBytes(totalBytes),
          ].join(' · ');

    // Continue watching: most recent item with a saved position.
    final MediaItem? continueItem =
        recent
            .where((r) => resume.position(r.path) > Duration.zero)
            .firstOrNull ??
        recent.firstOrNull;

    // Recently added: newest files on the device.
    final added = [...videos.where((v) => !v.isNetwork)]
      ..sort(
        (a, b) => (b.lastModified ?? DateTime(0)).compareTo(
          a.lastModified ?? DateTime(0),
        ),
      );
    final recentlyAdded = added.take(10).toList();

    final list = recent.isNotEmpty ? recent : videos;
    final listTitle = recent.isNotEmpty ? 'Recent' : 'All videos';

    return SafeArea(
      bottom: false,
      child: CustomScrollView(
        slivers: [
          // Header
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 12, 6),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _greeting(),
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: accent,
                          ),
                        ),
                        Text(
                          'Home',
                          style: theme.textTheme.headlineSmall?.copyWith(
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.4,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          summary,
                          style: TextStyle(
                            fontSize: 12.5,
                            color: mutedText(context),
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.search_rounded),
                    onPressed: () => showSearch(
                      context: context,
                      delegate: MediaSearchDelegate(lib),
                    ),
                  ),
                ],
              ),
            ),
          ),
          // Quick actions
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 10, 20, 6),
              child: Row(
                children: [
                  Expanded(
                    child: _QuickActionCard(
                      icon: Icons.folder_outlined,
                      title: 'Local',
                      subtitle: videos.isEmpty
                          ? 'On this device'
                          : '${folderSet.length} folders',
                      color: accent,
                      onTap: onOpenLocal,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _QuickActionCard(
                      icon: Icons.wifi_rounded,
                      title: 'Network',
                      subtitle: 'URL & servers',
                      color: PlayoraColors.blue,
                      onTap: onOpenNetwork,
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (continueItem != null) ...[
            const SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.fromLTRB(20, 12, 20, 0),
                child: SectionLabel('Continue watching'),
              ),
            ),
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: _ContinueWatchingCard(
                  item: continueItem,
                  position: resume.position(continueItem.path),
                  duration:
                      resume.duration(continueItem.path) ??
                      continueItem.duration,
                  accent: accent,
                  onTap: () => _playItem(context, continueItem, recent),
                ),
              ),
            ),
          ],
          if (recentlyAdded.length >= 2) ...[
            const SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.fromLTRB(20, 14, 20, 0),
                child: SectionLabel('Recently added'),
              ),
            ),
            SliverToBoxAdapter(
              child: SizedBox(
                height: 148,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  itemCount: recentlyAdded.length,
                  separatorBuilder: (_, __) => const SizedBox(width: 12),
                  itemBuilder: (context, i) {
                    final item = recentlyAdded[i];
                    return _AddedCard(
                      item: item,
                      onTap: () => _playItem(context, item, recentlyAdded),
                    );
                  },
                ),
              ),
            ),
          ],
          // Recent / all videos
          if (list.isNotEmpty)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 8, 0),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    SectionLabel(
                      listTitle,
                      padding: const EdgeInsets.symmetric(vertical: 8),
                    ),
                    if (recent.isNotEmpty)
                      TextButton(
                        onPressed: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => const PlaylistScreen(),
                          ),
                        ),
                        child: const Text('See all'),
                      ),
                  ],
                ),
              ),
            ),
          if (list.isEmpty)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.only(top: 24),
                child: lib.isScanning
                    ? const EmptyState(
                        compact: true,
                        icon: Icons.video_library_outlined,
                        title: 'Loading your videos...',
                        message: 'Looking for videos on this device',
                      )
                    : lib.permissionDenied
                    ? EmptyState(
                        compact: true,
                        icon: Icons.lock_open_rounded,
                        title: 'Allow access to your videos',
                        message:
                            'Playora needs permission to find and play '
                            'the videos on this device.',
                        actionLabel: 'Allow access',
                        actionIcon: Icons.check_rounded,
                        onAction: lib.scanDevice,
                      )
                    : EmptyState(
                        compact: true,
                        icon: Icons.video_library_outlined,
                        title: 'No videos yet',
                        message:
                            'Videos you record or download will show up '
                            'here. You can also play a link from Network.',
                        actionLabel: 'Scan again',
                        actionIcon: Icons.refresh_rounded,
                        onAction: lib.scanDevice,
                      ),
              ),
            )
          else
            SliverList(
              delegate: SliverChildBuilderDelegate((context, index) {
                final item = list[index];
                return _RecentVideoTile(
                  item: item,
                  progress: resume.progress(item.path),
                  accent: accent,
                  onTap: () => _playItem(context, item, list),
                );
              }, childCount: list.length.clamp(0, 6)),
            ),
          const SliverToBoxAdapter(child: SizedBox(height: 110)),
        ],
      ),
    );
  }

  void _playItem(BuildContext context, MediaItem item, List<MediaItem> queue) {
    final idx = queue.indexWhere((e) => e.path == item.path);
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => PlayerScreen(
          queue: idx >= 0 ? queue : [item],
          startIndex: idx >= 0 ? idx : 0,
        ),
      ),
    );
  }
}

class _QuickActionCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final Color color;
  final VoidCallback onTap;

  const _QuickActionCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return SoftCard(
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              TintIcon(icon, color: color, size: 42, radius: 13),
              const Spacer(),
              Icon(
                Icons.arrow_outward_rounded,
                size: 18,
                color: mutedText(context, 0.3),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Text(
            title,
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 2),
          Text(
            subtitle,
            style: TextStyle(fontSize: 12, color: mutedText(context)),
          ),
        ],
      ),
    );
  }
}

class _ContinueWatchingCard extends StatelessWidget {
  final MediaItem item;
  final Duration position;
  final Duration? duration;
  final Color accent;
  final VoidCallback onTap;

  const _ContinueWatchingCard({
    required this.item,
    required this.position,
    required this.duration,
    required this.accent,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final dur = duration;
    final progress = dur == null || dur.inMilliseconds <= 0
        ? 0.0
        : (position.inMilliseconds / dur.inMilliseconds).clamp(0.0, 1.0);
    final timeText = dur == null
        ? fmtDuration(position)
        : '${fmtDuration(position)} / ${fmtDuration(dur)}';
    final left = dur == null ? null : dur - position;
    final leftText = left == null || left.inSeconds <= 0
        ? null
        : left.inMinutes >= 1
        ? '${left.inMinutes} min left'
        : '${left.inSeconds} sec left';

    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.16),
            blurRadius: 22,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: GestureDetector(
        onTap: onTap,
        child: SizedBox(
          height: 180,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(20),
            child: Stack(
              fit: StackFit.expand,
              children: [
                VideoThumb(
                  item: item,
                  width: double.infinity,
                  height: 180,
                  radius: 0,
                  showDuration: false,
                ),
                const DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: [Color(0x22000000), Color(0xD0000000)],
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                    ),
                  ),
                ),
                if (leftText != null)
                  Positioned(
                    top: 12,
                    left: 12,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.45),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.schedule_rounded,
                            size: 13,
                            color: Colors.white,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            leftText,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                Positioned(
                  left: 14,
                  right: 14,
                  bottom: 12,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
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
                                color: Colors.white,
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              timeText,
                              style: const TextStyle(
                                color: Colors.white70,
                                fontSize: 12,
                              ),
                            ),
                            const SizedBox(height: 8),
                            ClipRRect(
                              borderRadius: BorderRadius.circular(2),
                              child: LinearProgressIndicator(
                                value: progress,
                                minHeight: 4,
                                color: accent,
                                backgroundColor: Colors.white24,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 14),
                      Container(
                        width: 46,
                        height: 46,
                        decoration: BoxDecoration(
                          color: accent,
                          shape: BoxShape.circle,
                          boxShadow: [
                            BoxShadow(
                              color: accent.withValues(alpha: 0.5),
                              blurRadius: 14,
                            ),
                          ],
                        ),
                        child: const Icon(
                          Icons.play_arrow_rounded,
                          color: Colors.white,
                          size: 28,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _AddedCard extends StatelessWidget {
  final MediaItem item;
  final VoidCallback onTap;

  const _AddedCard({required this.item, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final ago = fmtAgo(item.lastModified);
    return SizedBox(
      width: 150,
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(14),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.10),
                    blurRadius: 12,
                    offset: const Offset(0, 5),
                  ),
                ],
              ),
              child: VideoThumb(item: item, width: 150, height: 92, radius: 14),
            ),
            const SizedBox(height: 8),
            Text(
              item.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
            ),
            if (ago.isNotEmpty)
              Text(
                ago,
                style: TextStyle(fontSize: 11.5, color: mutedText(context)),
              ),
          ],
        ),
      ),
    );
  }
}

class _RecentVideoTile extends StatelessWidget {
  final MediaItem item;
  final double progress;
  final Color accent;
  final VoidCallback onTap;

  const _RecentVideoTile({
    required this.item,
    required this.progress,
    required this.accent,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final meta = [
      if (item.duration != null)
        item.formattedDuration
      else if (item.isNetwork)
        'Network stream'
      else
        'Video',
      if (item.formattedFileSize.isNotEmpty) item.formattedFileSize,
    ].join(' · ');

    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 7),
        child: Row(
          children: [
            SizedBox(
              width: 80,
              height: 50,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    VideoThumb(item: item, width: 80, height: 50, radius: 0),
                    if (progress > 0)
                      Align(
                        alignment: Alignment.bottomCenter,
                        child: LinearProgressIndicator(
                          value: progress,
                          minHeight: 3,
                          color: accent,
                          backgroundColor: Colors.black38,
                        ),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 14),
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
                      fontSize: 14.5,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    meta,
                    style: TextStyle(fontSize: 12, color: mutedText(context)),
                  ),
                ],
              ),
            ),
            Icon(
              Icons.play_circle_outline_rounded,
              color: mutedText(context, 0.3),
            ),
          ],
        ),
      ),
    );
  }
}
