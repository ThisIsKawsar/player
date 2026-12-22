import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../providers/cast_controller.dart';
import '../providers/download_manager.dart';
import '../providers/network_library.dart';
import '../providers/player_provider.dart';
import '../utils/network_resolver.dart';
import 'playora_ui.dart';

void _snack(BuildContext context, String text) {
  ScaffoldMessenger.maybeOf(context)
    ?..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text)));
}

Widget _title(String text, {String? trailing, BuildContext? ctx}) => Padding(
  padding: const EdgeInsets.only(bottom: 6),
  child: Row(
    children: [
      Expanded(
        child: Text(
          text,
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
        ),
      ),
      if (trailing != null && ctx != null)
        Text(trailing, style: TextStyle(fontSize: 12, color: mutedText(ctx))),
    ],
  ),
);

// ── Chapters ───────────────────────────────────────────────────────────
void showChaptersSheet(BuildContext context) {
  showPlayoraSheet(
    context,
    builder: (ctx) => Consumer<PlayerProvider>(
      builder: (ctx, player, _) {
        final current = player.currentChapter;
        final accent = Theme.of(ctx).colorScheme.primary;
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _title('Chapters', trailing: '${player.chapters.length}', ctx: ctx),
            for (final c in player.chapters)
              InkWell(
                onTap: () {
                  player.seekTo(c.start);
                  Navigator.pop(ctx);
                },
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  child: Row(
                    children: [
                      SizedBox(
                        width: 64,
                        child: Text(
                          fmtDuration(c.start),
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: c == current ? accent : mutedText(ctx),
                          ),
                        ),
                      ),
                      Expanded(
                        child: Text(
                          c.title,
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: c == current
                                ? FontWeight.w700
                                : FontWeight.w500,
                            color: c == current ? accent : null,
                          ),
                        ),
                      ),
                      if (c == current)
                        Icon(Icons.graphic_eq_rounded, color: accent, size: 18),
                    ],
                  ),
                ),
              ),
          ],
        );
      },
    ),
  );
}

// ── Download ───────────────────────────────────────────────────────────
void showDownloadSheet(BuildContext context) {
  final player = context.read<PlayerProvider>();
  final item = player.currentItem;
  if (item == null) return;
  final r = player.resolvedStream;
  if (r?.isLive ?? false) {
    _snack(context, 'Live streams can\'t be downloaded');
    return;
  }
  final isYouTube = NetworkResolver.isYouTube(item.path);
  if (isYouTube && r == null) {
    _snack(context, 'Wait until the video has loaded');
    return;
  }
  final headers = isYouTube
      ? const <String, String>{}
      : context.read<NetworkLibrary>().headers.asMap;
  final dm = context.read<DownloadManager>();
  final title = r?.title ?? item.title;

  void start(String quality, String video, String? audio) {
    dm.add(
      title: title,
      sourceUrl: item.path,
      quality: quality,
      videoUrl: video,
      audioUrl: audio,
      thumbnailUrl: r?.thumbnailUrl,
      headers: headers,
    );
    _snack(context, 'Downloading "$title" · see Network › Downloads');
  }

  showPlayoraSheet(
    context,
    builder: (ctx) => Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _title('Download', trailing: 'Watch offline', ctx: ctx),
        if (r != null && r.qualities.isNotEmpty)
          for (final q in r.qualities)
            ValueRow(
              icon: Icons.movie_outlined,
              title: q.label == '${q.height}p'
                  ? q.label
                  : '${q.label} · ${q.height}p',
              subtitle: q.detail,
              onTap: () {
                Navigator.pop(ctx);
                start(q.label, q.videoUrl, q.audioUrl);
              },
            )
        else
          ValueRow(
            icon: Icons.movie_outlined,
            title: 'Video',
            subtitle: 'Best quality the link offers',
            onTap: () {
              Navigator.pop(ctx);
              start('Video', r?.fallbackUrl ?? r?.streamUrl ?? item.path, null);
            },
          ),
        if (r?.audioUrl != null)
          ValueRow(
            icon: Icons.music_note_outlined,
            title: 'Audio only',
            subtitle: 'Smallest file',
            onTap: () {
              Navigator.pop(ctx);
              start('Audio', r!.audioUrl!, null);
            },
          ),
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Text(
            'Files are kept in the app\'s storage and play from '
            'Network › Downloads. Only download videos you have the '
            'right to save.',
            style: TextStyle(fontSize: 12, color: mutedText(ctx)),
          ),
        ),
      ],
    ),
  );
}

// ── Cast ───────────────────────────────────────────────────────────────
void showCastSheet(BuildContext context) {
  final cast = context.read<CastController>();
  if (!cast.isCasting) cast.scan();
  showPlayoraSheet(
    context,
    builder: (ctx) => Consumer2<CastController, PlayerProvider>(
      builder: (ctx, cast, player, _) => cast.isCasting
          ? _CastRemote(cast: cast)
          : _devicePicker(ctx, context, cast, player),
    ),
  );
}

Widget _devicePicker(
  BuildContext ctx,
  BuildContext screenCtx,
  CastController cast,
  PlayerProvider player,
) {
  final url = player.castUrl;
  return Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Row(
        children: [
          Expanded(child: _title('Cast to TV')),
          if (cast.scanning)
            const SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          else
            IconButton(
              tooltip: 'Search again',
              icon: const Icon(Icons.refresh_rounded),
              onPressed: cast.scan,
            ),
        ],
      ),
      if (url == null)
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Text(
            player.isNetworkItem && player.resolvedStream != null
                ? 'YouTube offers no single-file stream for this video, '
                      'so it can\'t be sent to a TV.'
                : player.isNetworkItem
                ? 'Wait until the stream has loaded.'
                : 'Only network streams can be cast: the TV opens the '
                      'link itself.',
            style: TextStyle(fontSize: 13, color: mutedText(ctx)),
          ),
        ),
      if (cast.error != null)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Text(
            cast.error!,
            style: const TextStyle(fontSize: 13, color: Colors.red),
          ),
        ),
      for (final d in cast.devices)
        ValueRow(
          icon: Icons.tv_rounded,
          title: d.name,
          subtitle: d.model.isEmpty ? null : d.model,
          enabled: url != null && !cast.starting,
          onTap: () async {
            final title =
                player.resolvedStream?.title ??
                player.currentItem?.title ??
                'Video';
            final at = player.position;
            await player.pause();
            final ok = await cast.cast(
              d,
              url!,
              title: title,
              start: at,
              audioOnly: player.audioOnly,
            );
            if (!ok && screenCtx.mounted) {
              _snack(screenCtx, 'Could not cast: ${cast.error ?? ''}');
            }
          },
        ),
      if (cast.devices.isEmpty && !cast.scanning)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Text(
            'No TVs found. The TV must be on the same Wi-Fi and support '
            'DLNA / UPnP (most smart TVs, Kodi, BubbleUPnP…).',
            style: TextStyle(fontSize: 13, color: mutedText(ctx)),
          ),
        ),
      if (cast.devices.isEmpty && cast.scanning)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Text(
            'Looking for TVs on this network…',
            style: TextStyle(fontSize: 13, color: mutedText(ctx)),
          ),
        ),
    ],
  );
}

class _CastRemote extends StatefulWidget {
  final CastController cast;
  const _CastRemote({required this.cast});

  @override
  State<_CastRemote> createState() => _CastRemoteState();
}

class _CastRemoteState extends State<_CastRemote> {
  double? _drag;

  @override
  Widget build(BuildContext context) {
    final cast = widget.cast;
    final st = cast.status;
    final durMs = st.duration.inMilliseconds;
    final value =
        _drag ??
        (durMs > 0 ? st.position.inMilliseconds / durMs : 0.0).clamp(0.0, 1.0);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            TintIcon(
              Icons.cast_connected_rounded,
              color: Theme.of(context).colorScheme.primary,
              size: 42,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Playing on ${cast.device?.name ?? 'TV'}',
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    cast.title ?? '',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 12, color: mutedText(context)),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Slider(
          value: value.toDouble(),
          onChanged: durMs <= 0 ? null : (v) => setState(() => _drag = v),
          onChangeEnd: durMs <= 0
              ? null
              : (v) {
                  cast.seek(Duration(milliseconds: (v * durMs).round()));
                  setState(() => _drag = null);
                },
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Row(
            children: [
              Text(fmtDuration(st.position)),
              const Spacer(),
              Text(fmtDuration(st.duration)),
            ],
          ),
        ),
        const SizedBox(height: 8),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: [
            IconButton(
              iconSize: 32,
              icon: const Icon(Icons.replay_10_rounded),
              onPressed: () =>
                  cast.seek(st.position - const Duration(seconds: 10)),
            ),
            IconButton.filled(
              iconSize: 36,
              icon: Icon(
                st.isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded,
              ),
              onPressed: cast.playPause,
            ),
            IconButton(
              iconSize: 32,
              icon: const Icon(Icons.forward_10_rounded),
              onPressed: () =>
                  cast.seek(st.position + const Duration(seconds: 10)),
            ),
          ],
        ),
        const SizedBox(height: 12),
        OutlinedButton.icon(
          icon: const Icon(Icons.cast_rounded),
          label: const Text('Stop casting · continue here'),
          onPressed: () async {
            final player = context.read<PlayerProvider>();
            final at = await cast.stop();
            if (at > Duration.zero) await player.seekTo(at);
            await player.play();
            if (context.mounted) Navigator.pop(context);
          },
        ),
      ],
    );
  }
}
