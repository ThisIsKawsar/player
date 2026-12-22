import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../models/media_item.dart';
import '../providers/download_manager.dart';
import '../providers/network_library.dart';
import '../providers/resume_store.dart';
import '../providers/settings_provider.dart';
import '../utils/network_playlist.dart';
import '../utils/network_resolver.dart';
import '../widgets/playora_ui.dart';
import 'player_screen.dart';

/// Quality caps offered for mobile data (0 = same as Wi-Fi).
const List<int> kMobileQualityChoices = [0, 720, 480, 360];

MediaItem networkItem(String url, {String? title, Duration? duration}) {
  return MediaItem(
    id: url,
    title:
        title ??
        NetworkEntry(url: url, lastPlayed: DateTime.now()).displayTitle,
    path: url,
    type: MediaType.network,
    duration: duration,
  );
}

/// Opens [url] in the player and remembers it in the history. Playlist
/// links (YouTube `list=`, .m3u) open as a queue or a channel list.
Future<void> playNetworkUrl(
  BuildContext context,
  String url, {
  String? title,
}) async {
  final lib = context.read<NetworkLibrary>();
  context.read<SettingsProvider>().addRecentLink(url);

  if (NetworkPlaylistLoader.mayBePlaylist(url)) {
    final playlist = await _withProgress(
      context,
      'Loading playlist…',
      NetworkPlaylistLoader.load(url),
    );
    if (!context.mounted) return;
    if (playlist != null) {
      final pointsAtVideo =
          NetworkResolver.isYouTube(url) &&
          NetworkResolver.youTubeVideoId(url) != null;
      if (pointsAtVideo) {
        final e = playlist.entries[playlist.startIndex];
        lib.recordPlay(e.url, title: e.title);
        _openQueue(context, playlist.entries, playlist.startIndex);
      } else {
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => NetworkPlaylistScreen(playlist: playlist),
          ),
        );
      }
      return;
    }
  }

  lib.recordPlay(url, title: title);
  final known = lib.entryFor(url)?.title;
  Navigator.push(
    context,
    MaterialPageRoute(
      builder: (_) =>
          PlayerScreen(queue: [networkItem(url, title: title ?? known)]),
    ),
  );
}

void _openQueue(BuildContext context, List<PlaylistEntry> entries, int start) {
  Navigator.push(
    context,
    MaterialPageRoute(
      builder: (_) => PlayerScreen(
        queue: [
          for (final e in entries)
            networkItem(e.url, title: e.title, duration: e.duration),
        ],
        startIndex: start,
      ),
    ),
  );
}

Future<T?> _withProgress<T>(
  BuildContext context,
  String text,
  Future<T> work,
) async {
  showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => PopScope(
      canPop: false,
      child: AlertDialog(
        content: Row(
          children: [
            const SizedBox(
              width: 22,
              height: 22,
              child: CircularProgressIndicator(strokeWidth: 2.5),
            ),
            const SizedBox(width: 18),
            Text(text),
          ],
        ),
      ),
    ),
  );
  try {
    return await work;
  } finally {
    if (context.mounted) Navigator.of(context, rootNavigator: true).pop();
  }
}

bool _looksLikeLink(String t) {
  final uri = Uri.tryParse(t.trim());
  return uri != null &&
      const {
        'http',
        'https',
        'rtsp',
        'rtmp',
        'rtp',
        'udp',
        'mms',
      }.contains(uri.scheme.toLowerCase()) &&
      uri.host.isNotEmpty;
}

class NetworkStreamScreen extends StatefulWidget {
  /// True while the Network tab is the one shown (clipboard is only read
  /// then: Android tells the user each time an app reads it).
  final bool active;
  const NetworkStreamScreen({super.key, this.active = true});

  @override
  State<NetworkStreamScreen> createState() => _NetworkStreamScreenState();
}

class _NetworkStreamScreenState extends State<NetworkStreamScreen>
    with WidgetsBindingObserver {
  final TextEditingController _urlController = TextEditingController();
  String? _clipLink;
  String? _dismissedClip;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (widget.active) _checkClipboard();
  }

  @override
  void didUpdateWidget(NetworkStreamScreen old) {
    super.didUpdateWidget(old);
    if (widget.active && !old.active) _checkClipboard();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && widget.active) {
      _checkClipboard();
    }
  }

  Future<void> _checkClipboard() async {
    try {
      if (!(await Clipboard.hasStrings())) return;
      final data = await Clipboard.getData('text/plain');
      final t = data?.text?.trim();
      if (!mounted || t == null || !_looksLikeLink(t)) return;
      if (t == _dismissedClip || t == _urlController.text.trim()) return;
      final lib = context.read<NetworkLibrary>();
      if (lib.history.isNotEmpty && lib.history.first.url == t) return;
      setState(() => _clipLink = t);
    } catch (_) {}
  }

  void _playUrl([String? overrideUrl]) {
    final url = (overrideUrl ?? _urlController.text).trim();
    if (url.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please enter a stream URL')),
      );
      return;
    }
    if (!url.contains('://')) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Enter a full link, e.g. http://… or rtsp://…'),
        ),
      );
      return;
    }
    FocusScope.of(context).unfocus();
    if (url == _clipLink) setState(() => _clipLink = null);
    playNetworkUrl(context, url);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _urlController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final accent = theme.colorScheme.primary;
    final sp = context.watch<SettingsProvider>();
    final s = sp.settings;
    final lib = context.watch<NetworkLibrary>();
    final downloads = context.watch<DownloadManager>().tasks;
    final favourites = lib.favourites;
    final history = lib.history.where((e) => !e.favourite).toList();

    return SafeArea(
      bottom: false,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 96),
        children: [
          Text(
            'Network',
            style: theme.textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 16),
          if (_clipLink != null) ...[
            _ClipboardCard(
              link: _clipLink!,
              onPlay: () {
                final l = _clipLink!;
                _urlController.text = l;
                _playUrl(l);
              },
              onDismiss: () => setState(() {
                _dismissedClip = _clipLink;
                _clipLink = null;
              }),
            ),
            const SizedBox(height: 14),
          ],
          SoftCard(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    TintIcon(Icons.link_rounded, color: accent, size: 40),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Play a network stream',
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          Text(
                            'Links, YouTube videos & playlists, M3U lists',
                            style: TextStyle(
                              fontSize: 12,
                              color: mutedText(context),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: _urlController,
                  keyboardType: TextInputType.url,
                  textInputAction: TextInputAction.go,
                  onSubmitted: (_) => _playUrl(),
                  decoration: InputDecoration(
                    hintText: 'https://, rtsp:// or a YouTube link',
                    prefixIcon: const Icon(Icons.link_rounded),
                    suffixIcon: IconButton(
                      tooltip: 'Paste',
                      icon: const Icon(Icons.content_paste_rounded, size: 20),
                      onPressed: () async {
                        final data = await Clipboard.getData('text/plain');
                        final t = data?.text?.trim();
                        if (t != null && t.isNotEmpty) {
                          _urlController.text = t;
                          setState(() => _clipLink = null);
                        }
                      },
                    ),
                    filled: true,
                    fillColor: theme.colorScheme.onSurface.withValues(
                      alpha: 0.03,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: BorderSide(
                        color: theme.colorScheme.onSurface.withValues(
                          alpha: 0.12,
                        ),
                      ),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: BorderSide(
                        color: theme.colorScheme.onSurface.withValues(
                          alpha: 0.12,
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 4),
                SwitchRow(
                  title: 'Audio only',
                  subtitle:
                      'Sound without video: saves data, plays in '
                      'the background',
                  value: s.networkAudioOnly,
                  onChanged: (v) => sp.update(s.copyWith(networkAudioOnly: v)),
                ),
                const SizedBox(height: 4),
                SizedBox(
                  height: 48,
                  child: FilledButton.icon(
                    onPressed: () => _playUrl(),
                    style: FilledButton.styleFrom(
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    icon: Icon(
                      s.networkAudioOnly
                          ? Icons.headphones_rounded
                          : Icons.play_arrow_rounded,
                    ),
                    label: Text(s.networkAudioOnly ? 'Listen' : 'Play'),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final (label, color) in const [
                ('HTTP / HTTPS', PlayoraColors.blue),
                ('HLS · m3u8', PlayoraColors.purple),
                ('M3U · IPTV', PlayoraColors.green),
                ('RTSP / RTP', PlayoraColors.orange),
                ('RTMP', PlayoraColors.teal),
                ('YouTube', PlayoraColors.rose),
              ])
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.10),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    label,
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: color,
                    ),
                  ),
                ),
            ],
          ),
          if (favourites.isNotEmpty) ...[
            const SizedBox(height: 24),
            const SectionLabel(
              'Favourites',
              padding: EdgeInsets.fromLTRB(4, 0, 0, 8),
            ),
            _EntryList(
              entries: favourites,
              onPlay: (e) => playNetworkUrl(context, e.url, title: e.title),
            ),
          ],
          const SizedBox(height: 24),
          Row(
            children: [
              const Expanded(
                child: SectionLabel(
                  'History',
                  padding: EdgeInsets.fromLTRB(4, 0, 0, 8),
                ),
              ),
              if (history.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: TextButton(
                    onPressed: () => _confirmClear(context, lib),
                    style: TextButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                    ),
                    child: const Text('Clear'),
                  ),
                ),
            ],
          ),
          if (history.isEmpty)
            SoftCard(
              padding: const EdgeInsets.all(18),
              child: Row(
                children: [
                  const TintIcon(
                    Icons.history_rounded,
                    color: PlayoraColors.slate,
                    size: 42,
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Text(
                      'Streams you play show up here with where you '
                      'stopped. Tap the star to keep one in Favourites.',
                      style: TextStyle(
                        fontSize: 13,
                        height: 1.35,
                        color: mutedText(context),
                      ),
                    ),
                  ),
                ],
              ),
            )
          else
            _EntryList(
              entries: history.take(15).toList(),
              onPlay: (e) => playNetworkUrl(context, e.url, title: e.title),
            ),
          if (downloads.isNotEmpty) ...[
            const SizedBox(height: 24),
            const SectionLabel(
              'Downloads',
              padding: EdgeInsets.fromLTRB(4, 0, 0, 8),
            ),
            const _DownloadList(),
          ],
          const SizedBox(height: 24),
          const SectionLabel(
            'Quality',
            padding: EdgeInsets.fromLTRB(4, 0, 0, 8),
          ),
          SoftCard(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.wifi_rounded, size: 18, color: accent),
                    const SizedBox(width: 8),
                    const Text(
                      'On Wi-Fi',
                      style: TextStyle(fontWeight: FontWeight.w600),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                PillChoices<int>(
                  values: kStreamQualityChoices,
                  selected: s.streamQuality,
                  label: qualityName,
                  onSelected: (v) => sp.update(s.copyWith(streamQuality: v)),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Icon(
                      Icons.signal_cellular_alt_rounded,
                      size: 18,
                      color: accent,
                    ),
                    const SizedBox(width: 8),
                    const Text(
                      'On mobile data',
                      style: TextStyle(fontWeight: FontWeight.w600),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                PillChoices<int>(
                  values: kMobileQualityChoices,
                  selected: s.mobileDataQuality,
                  label: (v) => v == 0 ? 'Same' : qualityName(v),
                  onSelected: (v) =>
                      sp.update(s.copyWith(mobileDataQuality: v)),
                ),
                const SizedBox(height: 8),
                Text(
                  s.mobileDataQuality == 0
                      ? 'Mobile data uses the Wi-Fi choice.'
                      : 'Data saver: at most '
                            '${qualityName(s.mobileDataQuality)} on mobile '
                            'data. Change it any time from the player.',
                  style: TextStyle(fontSize: 12, color: mutedText(context)),
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),
          const SectionLabel(
            'Advanced',
            padding: EdgeInsets.fromLTRB(4, 0, 0, 8),
          ),
          SoftCard(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
            child: Column(
              children: [
                ValueRow(
                  icon: Icons.http_rounded,
                  title: 'Custom headers',
                  subtitle: 'User-Agent, Referer, cookies',
                  value: lib.headers.isEmpty ? 'Off' : 'On',
                  onTap: () => showHeadersSheet(context),
                ),
                const ThinDivider(),
                SwitchRow(
                  title: 'Skip sponsors',
                  subtitle:
                      'YouTube sponsor, intro & outro segments '
                      '(SponsorBlock)',
                  value: s.sponsorBlock,
                  onChanged: (v) => sp.update(s.copyWith(sponsorBlock: v)),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _confirmClear(BuildContext context, NetworkLibrary lib) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Clear history?'),
        content: const Text('Favourites are kept.'),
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
    if (ok == true) lib.clearHistory();
  }
}

class _ClipboardCard extends StatelessWidget {
  final String link;
  final VoidCallback onPlay;
  final VoidCallback onDismiss;
  const _ClipboardCard({
    required this.link,
    required this.onPlay,
    required this.onDismiss,
  });

  @override
  Widget build(BuildContext context) {
    final accent = Theme.of(context).colorScheme.primary;
    final yt = NetworkResolver.isYouTube(link);
    return SoftCard(
      padding: const EdgeInsets.fromLTRB(14, 10, 6, 10),
      child: Row(
        children: [
          TintIcon(
            yt ? Icons.smart_display_rounded : Icons.content_paste_go_rounded,
            color: yt ? PlayoraColors.rose : accent,
            size: 40,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Link copied',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
                Text(
                  link,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 12, color: mutedText(context)),
                ),
              ],
            ),
          ),
          FilledButton(
            onPressed: onPlay,
            style: FilledButton.styleFrom(visualDensity: VisualDensity.compact),
            child: const Text('Play'),
          ),
          IconButton(
            tooltip: 'Dismiss',
            icon: const Icon(Icons.close_rounded, size: 20),
            onPressed: onDismiss,
          ),
        ],
      ),
    );
  }
}

/// History / favourites rows with thumbnail, progress and a star.
class _EntryList extends StatelessWidget {
  final List<NetworkEntry> entries;
  final ValueChanged<NetworkEntry> onPlay;
  const _EntryList({required this.entries, required this.onPlay});

  @override
  Widget build(BuildContext context) {
    final lib = context.read<NetworkLibrary>();
    final resume = context.watch<ResumeStore>();
    return SoftCard(
      padding: EdgeInsets.zero,
      child: Column(
        children: [
          for (final (i, e) in entries.indexed) ...[
            if (i > 0)
              Divider(height: 1, indent: 104, color: mutedText(context, 0.08)),
            Dismissible(
              key: ValueKey('net-${e.url}'),
              direction: DismissDirection.endToStart,
              background: Container(
                alignment: Alignment.centerRight,
                padding: const EdgeInsets.only(right: 20),
                color: Colors.red.withValues(alpha: 0.12),
                child: const Icon(Icons.delete_outline, color: Colors.red),
              ),
              onDismissed: (_) => lib.remove(e.url),
              child: InkWell(
                onTap: () => onPlay(e),
                onLongPress: () => _entryMenu(context, e),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 10, 4, 10),
                  child: Row(
                    children: [
                      _Thumb(
                        url: e.thumbnailUrl,
                        isLive: e.isLive,
                        progress: resume.progress(e.url),
                        youtube: NetworkResolver.isYouTube(e.url),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              e.displayTitle,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              [
                                if (e.author?.isNotEmpty ?? false) e.author!,
                                if (e.author?.isEmpty ?? true)
                                  Uri.tryParse(e.url)?.host ?? '',
                                if (resume.position(e.url) > Duration.zero)
                                  'at ${fmtDuration(resume.position(e.url))}',
                              ].join(' · '),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 11.5,
                                color: mutedText(context),
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip: e.favourite
                            ? 'Remove from favourites'
                            : 'Add to favourites',
                        icon: Icon(
                          e.favourite
                              ? Icons.star_rounded
                              : Icons.star_outline_rounded,
                          color: e.favourite
                              ? PlayoraColors.orange
                              : mutedText(context, 0.4),
                        ),
                        onPressed: () => lib.toggleFavourite(e.url),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  void _entryMenu(BuildContext context, NetworkEntry e) {
    final lib = context.read<NetworkLibrary>();
    showPlayoraSheet(
      context,
      builder: (ctx) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            e.displayTitle,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
          ValueRow(
            icon: Icons.play_arrow_rounded,
            title: 'Play',
            onTap: () {
              Navigator.pop(ctx);
              onPlay(e);
            },
          ),
          ValueRow(
            icon: e.favourite ? Icons.star_rounded : Icons.star_outline_rounded,
            title: e.favourite ? 'Remove from favourites' : 'Add to favourites',
            onTap: () {
              Navigator.pop(ctx);
              lib.toggleFavourite(e.url);
            },
          ),
          ValueRow(
            icon: Icons.copy_rounded,
            title: 'Copy link',
            onTap: () {
              Clipboard.setData(ClipboardData(text: e.url));
              Navigator.pop(ctx);
            },
          ),
          ValueRow(
            icon: Icons.delete_outline_rounded,
            title: 'Remove',
            onTap: () {
              Navigator.pop(ctx);
              lib.remove(e.url);
            },
          ),
        ],
      ),
    );
  }
}

class _Thumb extends StatelessWidget {
  final String? url;
  final bool isLive;
  final double progress;
  final bool youtube;
  const _Thumb({
    required this.url,
    required this.isLive,
    required this.progress,
    required this.youtube,
  });

  @override
  Widget build(BuildContext context) {
    final accent = Theme.of(context).colorScheme.primary;
    final fallback = Container(
      color: (youtube ? PlayoraColors.rose : accent).withValues(alpha: 0.12),
      child: Icon(
        youtube ? Icons.smart_display_rounded : Icons.live_tv_rounded,
        color: youtube ? PlayoraColors.rose : accent,
      ),
    );
    return ClipRRect(
      borderRadius: BorderRadius.circular(10),
      child: SizedBox(
        width: 80,
        height: 46,
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (url != null)
              CachedNetworkImage(
                imageUrl: url!,
                fit: BoxFit.cover,
                placeholder: (_, __) => fallback,
                errorWidget: (_, __, ___) => fallback,
              )
            else
              fallback,
            if (isLive)
              Positioned(
                left: 4,
                top: 4,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 4,
                    vertical: 1,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.red,
                    borderRadius: BorderRadius.circular(3),
                  ),
                  child: const Text(
                    'LIVE',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 8,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ),
            if (progress > 0)
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: LinearProgressIndicator(
                  value: progress,
                  minHeight: 3,
                  backgroundColor: Colors.black38,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _DownloadList extends StatelessWidget {
  const _DownloadList();

  @override
  Widget build(BuildContext context) {
    final dm = context.watch<DownloadManager>();
    final tasks = dm.tasks;
    return SoftCard(
      padding: EdgeInsets.zero,
      child: Column(
        children: [
          for (final (i, t) in tasks.indexed) ...[
            if (i > 0)
              Divider(height: 1, indent: 62, color: mutedText(context, 0.08)),
            ListTile(
              contentPadding: const EdgeInsets.only(left: 14, right: 4),
              leading: TintIcon(
                switch (t.status) {
                  DownloadStatus.done => Icons.download_done_rounded,
                  DownloadStatus.failed => Icons.error_outline_rounded,
                  DownloadStatus.canceled => Icons.block_rounded,
                  _ => Icons.downloading_rounded,
                },
                color: switch (t.status) {
                  DownloadStatus.done => PlayoraColors.green,
                  DownloadStatus.failed => Colors.red,
                  DownloadStatus.canceled => PlayoraColors.slate,
                  _ => PlayoraColors.blue,
                },
                size: 36,
              ),
              title: Text(
                t.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                ),
              ),
              subtitle: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    [
                      t.quality,
                      switch (t.status) {
                        DownloadStatus.queued => 'Waiting',
                        DownloadStatus.running =>
                          '${(t.progress * 100).toStringAsFixed(0)}%',
                        DownloadStatus.done => _size(t.bytes),
                        DownloadStatus.failed => t.error ?? 'Failed',
                        DownloadStatus.canceled => 'Canceled',
                      },
                    ].where((x) => x.isNotEmpty).join(' · '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 11.5, color: mutedText(context)),
                  ),
                  if (t.status == DownloadStatus.running)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: LinearProgressIndicator(
                        value: t.progress,
                        minHeight: 3,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                ],
              ),
              onTap: t.playPath == null
                  ? null
                  : () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => PlayerScreen(
                          queue: [
                            MediaItem(
                              id: t.playPath!,
                              title: t.title,
                              path: t.playPath!,
                              type: t.quality == 'Audio'
                                  ? MediaType.audio
                                  : MediaType.video,
                            ),
                          ],
                        ),
                      ),
                    ),
              trailing: t.isActive
                  ? IconButton(
                      tooltip: 'Cancel',
                      icon: const Icon(Icons.close_rounded),
                      onPressed: () => dm.cancel(t),
                    )
                  : PopupMenuButton<String>(
                      onSelected: (v) {
                        if (v == 'retry') dm.retry(t);
                        if (v == 'delete') dm.remove(t);
                      },
                      itemBuilder: (_) => [
                        if (t.status != DownloadStatus.done)
                          const PopupMenuItem(
                            value: 'retry',
                            child: Text('Try again'),
                          ),
                        const PopupMenuItem(
                          value: 'delete',
                          child: Text('Delete'),
                        ),
                      ],
                    ),
            ),
          ],
        ],
      ),
    );
  }

  static String _size(int bytes) {
    if (bytes <= 0) return '';
    final mb = bytes / (1024 * 1024);
    return mb >= 1024
        ? '${(mb / 1024).toStringAsFixed(2)} GB'
        : '${mb.toStringAsFixed(1)} MB';
  }
}

/// Editor for the headers sent with network streams.
void showHeadersSheet(BuildContext context) {
  final lib = context.read<NetworkLibrary>();
  final h = lib.headers;
  final ua = TextEditingController(text: h.userAgent);
  final ref = TextEditingController(text: h.referer);
  final cookie = TextEditingController(text: h.cookies);
  final extra = TextEditingController(text: h.extra);
  InputDecoration deco(String label, String hint) => InputDecoration(
    labelText: label,
    hintText: hint,
    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
    isDense: true,
  );
  showPlayoraSheet(
    context,
    builder: (ctx) => Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(ctx).bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'Custom headers',
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 4),
          Text(
            'Sent with every network stream except YouTube. Some IPTV and '
            'protected links need them.',
            style: TextStyle(fontSize: 12, color: mutedText(ctx)),
          ),
          const SizedBox(height: 14),
          TextField(controller: ua, decoration: deco('User-Agent', 'VLC/3.0')),
          const SizedBox(height: 10),
          TextField(
            controller: ref,
            keyboardType: TextInputType.url,
            decoration: deco('Referer', 'https://example.com/'),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: cookie,
            decoration: deco('Cookies', 'name=value; other=value'),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: extra,
            minLines: 2,
            maxLines: 4,
            decoration: deco('Other headers', 'Origin: https://example.com'),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              TextButton(
                onPressed: () {
                  lib.setHeaders(const StreamHeaders());
                  Navigator.pop(ctx);
                },
                child: const Text('Reset'),
              ),
              const Spacer(),
              FilledButton(
                onPressed: () {
                  lib.setHeaders(
                    StreamHeaders(
                      userAgent: ua.text,
                      referer: ref.text,
                      cookies: cookie.text,
                      extra: extra.text,
                    ),
                  );
                  Navigator.pop(ctx);
                },
                child: const Text('Save'),
              ),
            ],
          ),
        ],
      ),
    ),
  );
}

/// The entries of a YouTube playlist or an M3U channel list.
class NetworkPlaylistScreen extends StatefulWidget {
  final NetworkPlaylist playlist;
  const NetworkPlaylistScreen({super.key, required this.playlist});

  @override
  State<NetworkPlaylistScreen> createState() => _NetworkPlaylistScreenState();
}

class _NetworkPlaylistScreenState extends State<NetworkPlaylistScreen> {
  String _query = '';
  String? _group;

  @override
  Widget build(BuildContext context) {
    final all = widget.playlist.entries;
    final groups = {
      for (final e in all)
        if (e.group != null) e.group!,
    }.toList()..sort();
    final q = _query.toLowerCase();
    final shown = [
      for (final e in all)
        if ((_group == null || e.group == _group) &&
            (q.isEmpty || e.title.toLowerCase().contains(q)))
          e,
    ];

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.playlist.title),
        titleSpacing: 0,
        bottom: PreferredSize(
          preferredSize: Size.fromHeight(groups.length > 1 ? 104 : 60),
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: TextField(
                  onChanged: (v) => setState(() => _query = v),
                  decoration: InputDecoration(
                    hintText: 'Search ${all.length} items',
                    prefixIcon: const Icon(Icons.search_rounded),
                    isDense: true,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                ),
              ),
              if (groups.length > 1)
                SizedBox(
                  height: 44,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    children: [
                      for (final g in [null, ...groups])
                        Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 4,
                            vertical: 4,
                          ),
                          child: ChoiceChip(
                            label: Text(g ?? 'All'),
                            selected: _group == g,
                            onSelected: (_) => setState(() => _group = g),
                          ),
                        ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
      floatingActionButton: shown.isEmpty
          ? null
          : FloatingActionButton.extended(
              onPressed: () => _play(shown, 0),
              icon: const Icon(Icons.play_arrow_rounded),
              label: const Text('Play all'),
            ),
      body: ListView.builder(
        padding: const EdgeInsets.only(bottom: 96),
        itemCount: shown.length,
        itemBuilder: (context, i) {
          final e = shown[i];
          return ListTile(
            leading: _Thumb(
              url: e.thumbnailUrl,
              isLive: false,
              progress: context.watch<ResumeStore>().progress(e.url),
              youtube: NetworkResolver.isYouTube(e.url),
            ),
            title: Text(
              e.title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500),
            ),
            subtitle: Text(
              [
                if (e.group != null) e.group!,
                if (e.duration != null) fmtDuration(e.duration!),
              ].join(' · '),
              style: TextStyle(fontSize: 12, color: mutedText(context)),
            ),
            onTap: () => _play(shown, i),
          );
        },
      ),
    );
  }

  void _play(List<PlaylistEntry> entries, int index) {
    context.read<NetworkLibrary>().recordPlay(
      entries[index].url,
      title: entries[index].title,
    );
    _openQueue(context, entries, index);
  }
}
