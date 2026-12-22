import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../providers/network_library.dart';
import '../providers/player_provider.dart';
import '../providers/settings_provider.dart';
import '../utils/network_resolver.dart';
import 'network_player_sheets.dart';
import 'playora_ui.dart';

const _subtitleExts = {'srt', 'ass', 'ssa', 'vtt', 'sub', 'smi', 'txt'};

String languageName(String? code) {
  if (code == null || code.isEmpty) return '';
  final c = code.toLowerCase();
  for (final e in kLanguages.entries) {
    if (e.value.contains(c)) return e.key;
  }
  return code.toUpperCase();
}

Widget _sheetTitle(BuildContext context, String title, {String? trailing}) {
  return Padding(
    padding: const EdgeInsets.only(bottom: 6),
    child: Row(
      children: [
        Expanded(
          child: Text(
            title,
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
          ),
        ),
        if (trailing != null)
          Text(
            trailing,
            style: TextStyle(fontSize: 12, color: mutedText(context)),
          ),
      ],
    ),
  );
}

/// Opens [next] after closing the current sheet.
void _switchTo(
  BuildContext sheetCtx,
  BuildContext screenCtx,
  void Function(BuildContext) next,
) {
  Navigator.pop(sheetCtx);
  Future.microtask(() {
    if (screenCtx.mounted) next(screenCtx);
  });
}

void _snack(BuildContext context, String text) {
  ScaffoldMessenger.maybeOf(context)
    ?..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text)));
}

// ── 06 Player options ──────────────────────────────────────────────────
void showPlayerOptionsSheet(
  BuildContext context, {
  required VoidCallback onOpenFile,
}) {
  showPlayoraSheet(
    context,
    builder: (ctx) => Consumer<PlayerProvider>(
      builder: (ctx, player, _) {
        final subValue = player.subtitleActive
            ? (player.externalSubtitleName ??
                  player.currentSubtitleTrack?.title ??
                  languageName(player.currentSubtitleTrack?.language))
            : 'Get online';
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _sheetTitle(ctx, 'Player options', trailing: 'This video only'),
            ValueRow(
              icon: Icons.folder_open_outlined,
              title: 'Open file',
              onTap: () {
                Navigator.pop(ctx);
                onOpenFile();
              },
            ),
            ValueRow(
              icon: Icons.closed_caption_outlined,
              title: 'Subtitles',
              value: subValue.isEmpty ? 'On' : subValue,
              onTap: () => _switchTo(ctx, context, showSubtitlesSheet),
            ),
            ValueRow(
              icon: Icons.sync_rounded,
              title: 'Synchronization',
              value: player.subtitleActive
                  ? '${(player.subtitleDelayMs / 1000).toStringAsFixed(1)} s'
                  : null,
              enabled: player.subtitleActive,
              onTap: () => _switchTo(ctx, context, showSyncSheet),
            ),
            if (player.qualities.isNotEmpty)
              ValueRow(
                icon: Icons.hd_outlined,
                title: 'Quality',
                value: player.qualityLabel,
                onTap: () => _switchTo(ctx, context, showQualitySheet),
              ),
            if (player.chapters.isNotEmpty)
              ValueRow(
                icon: Icons.format_list_bulleted_rounded,
                title: 'Chapters',
                value: player.currentChapter?.title,
                onTap: () => _switchTo(ctx, context, showChaptersSheet),
              ),
            if (player.isNetworkItem) ...[
              _SwitchLine(
                icon: Icons.headphones_rounded,
                title: 'Audio only',
                value: player.audioOnly,
                onChanged: player.setAudioOnly,
              ),
              ValueRow(
                icon: Icons.cast_rounded,
                title: 'Cast to TV',
                onTap: () => _switchTo(ctx, context, showCastSheet),
              ),
              ValueRow(
                icon: Icons.download_rounded,
                title: 'Download',
                onTap: () => _switchTo(ctx, context, showDownloadSheet),
              ),
              Builder(
                builder: (ctx) {
                  final lib = ctx.watch<NetworkLibrary>();
                  final url = player.currentItem!.path;
                  final fav = lib.isFavourite(url);
                  return ValueRow(
                    icon: fav ? Icons.star_rounded : Icons.star_outline_rounded,
                    title: fav ? 'In favourites' : 'Add to favourites',
                    onTap: () => lib.toggleFavourite(
                      url,
                      title: player.currentItem!.title,
                    ),
                  );
                },
              ),
            ],
            ValueRow(
              icon: Icons.speed_rounded,
              title: 'Speed',
              value: fmtSpeed(player.speed),
              onTap: () => _switchTo(ctx, context, showSpeedSheet),
            ),
            ValueRow(
              icon: Icons.music_note_outlined,
              title: 'Audio & decoder',
              value: player.isHardwareDecoder ? 'HW' : 'SW',
              onTap: () => _switchTo(ctx, context, showAudioDecoderSheet),
            ),
            ValueRow(
              icon: Icons.fit_screen_outlined,
              title: 'Display',
              value: player.zoom.label,
              onTap: () => _switchTo(ctx, context, showDisplaySheet),
            ),
            InkWell(
              onTap: () => player.setSidePanel(!player.sidePanel),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  children: [
                    Icon(
                      Icons.view_sidebar_outlined,
                      size: 21,
                      color: mutedText(ctx, 0.8),
                    ),
                    const SizedBox(width: 14),
                    const Expanded(
                      child: Text(
                        'Panel',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                    Switch(
                      value: player.sidePanel,
                      onChanged: player.setSidePanel,
                    ),
                  ],
                ),
              ),
            ),
            ValueRow(
              icon: Icons.tune_rounded,
              title: 'Video settings',
              value: 'Save as default',
              onTap: () {
                final sp = ctx.read<SettingsProvider>();
                sp.update(player.asDefaults(sp.settings));
                Navigator.pop(ctx);
                _snack(context, 'Saved as default for all videos');
              },
            ),
          ],
        );
      },
    ),
  );
}

// ── Quality (network streams) ──────────────────────────────────────────
void showQualitySheet(BuildContext context) {
  showPlayoraSheet(
    context,
    builder: (ctx) => Consumer2<PlayerProvider, SettingsProvider>(
      builder: (ctx, player, sp, _) {
        final options = player.qualities;
        final cap = player.qualityCap;
        final playing = player.playingHeight;
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _sheetTitle(ctx, 'Quality', trailing: 'This video only'),
            _RadioRow(
              title: 'Auto',
              subtitle: playing > 0
                  ? 'Best up to 1080p · now ${qualityName(playing)}'
                  : 'Best up to 1080p',
              selected: cap == 0,
              onTap: () => player.setQuality(0),
            ),
            for (final q in options)
              _RadioRow(
                title: q.label == '${q.height}p'
                    ? q.label
                    : '${q.label} · ${q.height}p',
                subtitle: q.detail,
                selected: cap != 0 && q.height == playing,
                onTap: () => player.setQuality(q.height),
              ),
            if (options.length == 1)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  'This link has a single resolution.',
                  style: TextStyle(fontSize: 12, color: mutedText(ctx)),
                ),
              ),
            const ThinDivider(),
            const SectionLabel('Default for network streams'),
            PillChoices<int>(
              values: kStreamQualityChoices,
              selected: sp.settings.streamQuality,
              label: qualityName,
              onSelected: (v) =>
                  sp.update(sp.settings.copyWith(streamQuality: v)),
            ),
          ],
        );
      },
    ),
  );
}

// ── 07 Speed ───────────────────────────────────────────────────────────
void showSpeedSheet(BuildContext context) {
  const presets = [0.5, 0.75, 1.0, 1.25, 1.5, 2.0];
  showPlayoraSheet(
    context,
    builder: (ctx) => Consumer2<PlayerProvider, SettingsProvider>(
      builder: (ctx, player, sp, _) {
        final accent = Theme.of(ctx).colorScheme.primary;
        final speed = player.speed;
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _sheetTitle(ctx, 'Playback speed'),
            Center(
              child: Text(
                fmtSpeed(speed),
                style: TextStyle(
                  fontSize: 38,
                  fontWeight: FontWeight.w800,
                  color: accent,
                ),
              ),
            ),
            Slider(
              value: speed.clamp(0.25, 4.0),
              min: 0.25,
              max: 4.0,
              divisions: 15,
              onChanged: player.setSpeed,
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                children: [
                  Text(
                    '0.25x',
                    style: TextStyle(fontSize: 11, color: mutedText(ctx)),
                  ),
                  const Spacer(),
                  Text(
                    '4.0x',
                    style: TextStyle(fontSize: 11, color: mutedText(ctx)),
                  ),
                ],
              ),
            ),
            const SectionLabel('Presets'),
            PillChoices<double>(
              values: presets,
              selected: presets.cast<double?>().firstWhere(
                (x) => (x! - speed).abs() < 0.01,
                orElse: () => null,
              ),
              label: fmtSpeed,
              onSelected: player.setSpeed,
            ),
            const SizedBox(height: 12),
            SwitchRow(
              title: 'Hold for 2x speed',
              subtitle: 'Press and hold on video',
              value: sp.settings.holdFor2x,
              onChanged: (v) => sp.update(sp.settings.copyWith(holdFor2x: v)),
            ),
          ],
        );
      },
    ),
  );
}

// ── 08 Audio & decoder ─────────────────────────────────────────────────
void showAudioDecoderSheet(BuildContext context) {
  showPlayoraSheet(
    context,
    builder: (ctx) => Consumer<PlayerProvider>(
      builder: (ctx, player, _) {
        final tracks = player.audioTracks;
        final currentId = player.currentAudioTrack?.id;
        final disabled = player.audioDisabled;
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _sheetTitle(ctx, 'Audio & decoder'),
            const SectionLabel(
              'Audio track',
              padding: EdgeInsets.only(top: 4, bottom: 4),
            ),
            if (tracks.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: Text(
                  'No audio tracks detected yet',
                  style: TextStyle(color: mutedText(ctx)),
                ),
              ),
            for (var i = 0; i < tracks.length; i++)
              _RadioRow(
                title: [
                  'Track ${i + 1}',
                  if (languageName(tracks[i].language).isNotEmpty)
                    languageName(tracks[i].language),
                ].join(' · '),
                subtitle: tracks[i].title,
                selected:
                    !disabled &&
                    (tracks[i].id == currentId ||
                        (i == 0 && !tracks.any((t) => t.id == currentId))),
                onTap: () => player.selectAudioTrack(tracks[i]),
              ),
            const ThinDivider(),
            _RadioRow(
              title: 'Disable audio',
              subtitle: 'Mute this video',
              selected: disabled,
              onTap: player.disableAudio,
            ),
            const ThinDivider(),
            SwitchRow(
              title: 'SW audio decoder',
              subtitle: 'Use if sound has issues',
              value: player.swAudioDecoder,
              onChanged: player.setSwAudioDecoder,
            ),
            const SectionLabel('Video decoder'),
            SegmentedPills<bool>(
              values: const [true, false],
              selected: player.isHardwareDecoder,
              label: (hw) => hw ? 'HW · Hardware' : 'SW · Software',
              onSelected: player.setHardwareDecoder,
            ),
          ],
        );
      },
    ),
  );
}

// ── 09 Display ─────────────────────────────────────────────────────────
void showDisplaySheet(BuildContext context) {
  showPlayoraSheet(
    context,
    builder: (ctx) => Consumer<PlayerProvider>(
      builder: (ctx, player, _) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _sheetTitle(ctx, 'Display'),
          SwitchRow(
            title: 'Screen rotation',
            subtitle: 'Auto-rotate with device',
            value: player.autoRotate,
            onChanged: player.setAutoRotate,
          ),
          const ThinDivider(),
          const SectionLabel('Video zoom'),
          SegmentedPills<VideoZoom>(
            values: VideoZoom.values,
            selected: player.zoom,
            label: (z) => z.label,
            onSelected: player.setZoom,
          ),
          const SectionLabel('Aspect ratio'),
          PillChoices<VideoAspect>(
            values: VideoAspect.values,
            selected: player.aspect,
            label: (a) => a.label,
            onSelected: player.setAspect,
          ),
          const SizedBox(height: 6),
          const ThinDivider(),
          Builder(
            builder: (ctx) {
              final sp = ctx.watch<SettingsProvider>();
              return SwitchRow(
                title: 'Fill notch area',
                subtitle:
                    'Fullscreen video also uses the space beside '
                    'the camera cutout',
                value: sp.settings.fillNotch,
                onChanged: (v) => sp.update(sp.settings.copyWith(fillNotch: v)),
              );
            },
          ),
        ],
      ),
    ),
  );
}

// ── Subtitles ──────────────────────────────────────────────────────────
void showSubtitlesSheet(BuildContext context) {
  showPlayoraSheet(
    context,
    builder: (ctx) => Consumer<PlayerProvider>(
      builder: (ctx, player, _) {
        final tracks = player.subtitleTracks;
        final currentId = player.currentSubtitleTrack?.id;
        final external = player.externalSubtitleName;
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _sheetTitle(ctx, 'Subtitles'),
            _RadioRow(
              title: 'Off',
              selected: !player.subtitleActive,
              onTap: player.disableSubtitles,
            ),
            for (var i = 0; i < tracks.length; i++)
              _RadioRow(
                title:
                    tracks[i].title ??
                    (languageName(tracks[i].language).isNotEmpty
                        ? languageName(tracks[i].language)
                        : 'Subtitle ${i + 1}'),
                subtitle: languageName(tracks[i].language),
                selected: external == null && tracks[i].id == currentId,
                onTap: () => player.selectSubtitle(tracks[i]),
              ),
            if (external != null)
              _RadioRow(title: external, subtitle: 'From file', selected: true),
            const ThinDivider(),
            ValueRow(
              icon: Icons.file_open_outlined,
              title: 'Load from device',
              subtitle: '.srt, .ass, .vtt …',
              onTap: () => pickSubtitleFile(ctx, player),
            ),
            ValueRow(
              icon: Icons.public_rounded,
              title: 'Get online',
              subtitle: 'Search OpenSubtitles for this video',
              onTap: () => searchSubtitlesOnline(ctx, player),
            ),
            ValueRow(
              icon: Icons.sync_rounded,
              title: 'Synchronization',
              value: '${(player.subtitleDelayMs / 1000).toStringAsFixed(1)} s',
              enabled: player.subtitleActive,
              onTap: () => _switchTo(ctx, context, showSyncSheet),
            ),
          ],
        );
      },
    ),
  );
}

Future<void> pickSubtitleFile(
  BuildContext context,
  PlayerProvider player,
) async {
  try {
    final result = await FilePicker.platform.pickFiles(type: FileType.any);
    final path = result?.files.single.path;
    if (path == null) return;
    final ext = p.extension(path).replaceAll('.', '').toLowerCase();
    if (!_subtitleExts.contains(ext)) {
      if (context.mounted) _snack(context, 'Not a subtitle file (.$ext)');
      return;
    }
    await player.loadExternalSubtitle(path);
    if (context.mounted) _snack(context, 'Subtitle loaded');
  } catch (e) {
    if (context.mounted) _snack(context, 'Could not open file: $e');
  }
}

Future<void> searchSubtitlesOnline(
  BuildContext context,
  PlayerProvider player,
) async {
  final title = player.currentItem?.title ?? '';
  final lang = context.read<SettingsProvider>().settings.subtitleLanguage;
  final codes = kLanguages[lang] ?? const [];
  final langId = codes.length > 1 ? codes[1] : 'all';
  final query = Uri.encodeComponent(
    title.replaceAll(RegExp(r'[._]+'), ' ').trim(),
  );
  final url = Uri.parse(
    'https://www.opensubtitles.org/en/search2/sublanguageid-$langId/moviename-$query',
  );
  var ok = false;
  try {
    ok = await launchUrl(url, mode: LaunchMode.externalApplication);
  } catch (_) {}
  if (!ok && context.mounted) _snack(context, 'Could not open browser');
  if (ok && context.mounted) {
    _snack(
      context,
      'Download a subtitle, then use "Load from device" to add it',
    );
  }
}

// ── Synchronization ────────────────────────────────────────────────────
void showSyncSheet(BuildContext context) {
  showPlayoraSheet(
    context,
    builder: (ctx) => Consumer<PlayerProvider>(
      builder: (ctx, player, _) {
        final accent = Theme.of(ctx).colorScheme.primary;
        final ms = player.subtitleDelayMs;
        void add(int delta) => player.setSubtitleDelay(ms + delta);
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _sheetTitle(ctx, 'Synchronization'),
            Text(
              'Positive delay shows subtitles later',
              style: TextStyle(fontSize: 12, color: mutedText(ctx)),
            ),
            const SizedBox(height: 12),
            Center(
              child: Text(
                '${ms >= 0 ? '+' : ''}${(ms / 1000).toStringAsFixed(1)} s',
                style: TextStyle(
                  fontSize: 34,
                  fontWeight: FontWeight.w800,
                  color: accent,
                ),
              ),
            ),
            const SizedBox(height: 14),
            Center(
              child: PillChoices<int>(
                values: const [-500, -100, 100, 500],
                selected: null,
                label: (v) => '${v > 0 ? '+' : ''}${v / 1000} s',
                onSelected: add,
              ),
            ),
            const SizedBox(height: 8),
            Center(
              child: TextButton(
                onPressed: () => player.setSubtitleDelay(0),
                child: const Text('Reset'),
              ),
            ),
          ],
        );
      },
    ),
  );
}

// ── 10 Gesture guide ───────────────────────────────────────────────────
Future<void> showGestureGuide(BuildContext context) {
  const items = [
    (Icons.wb_sunny_outlined, 'Brightness', 'Swipe left side'),
    (Icons.volume_up_outlined, 'Volume', 'Swipe right side'),
    (Icons.swap_horiz_rounded, 'Seek', 'Swipe left / right'),
    (Icons.speed_rounded, 'Speed', 'Swipe center'),
    (Icons.open_in_full_rounded, 'Zoom & pan', 'Pinch and drag'),
    (Icons.fast_forward_rounded, '2x speed', 'Press and hold'),
  ];
  return showGeneralDialog(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Gestures',
    barrierColor: Colors.black54,
    pageBuilder: (ctx, _, __) {
      final accent = Theme.of(ctx).colorScheme.primary;
      return Material(
        color: Colors.transparent,
        child: Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0xE6202228), Color(0xF22B2520)],
            ),
          ),
          child: SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 24, 20, 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Gestures',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 24,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    'Control playback with a swipe',
                    style: TextStyle(color: Colors.white60, fontSize: 13),
                  ),
                  const SizedBox(height: 20),
                  Expanded(
                    child: GridView.count(
                      crossAxisCount: 2,
                      mainAxisSpacing: 12,
                      crossAxisSpacing: 12,
                      childAspectRatio: 1.05,
                      children: items.map((e) {
                        return Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.07),
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.10),
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Container(
                                width: 40,
                                height: 40,
                                decoration: BoxDecoration(
                                  color: accent.withValues(alpha: 0.18),
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Icon(e.$1, color: accent, size: 22),
                              ),
                              const SizedBox(height: 12),
                              Text(
                                e.$2,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w700,
                                  fontSize: 15,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                e.$3,
                                style: const TextStyle(
                                  color: Colors.white54,
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ),
                        );
                      }).toList(),
                    ),
                  ),
                  SizedBox(
                    width: double.infinity,
                    height: 50,
                    child: FilledButton(
                      onPressed: () => Navigator.pop(ctx),
                      style: FilledButton.styleFrom(
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      child: const Text('Got it'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    },
  );
}

class _RadioRow extends StatelessWidget {
  final String title;
  final String? subtitle;
  final bool selected;
  final VoidCallback? onTap;

  const _RadioRow({
    required this.title,
    this.subtitle,
    required this.selected,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final accent = Theme.of(context).colorScheme.primary;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  if (subtitle != null && subtitle!.isNotEmpty)
                    Text(
                      subtitle!,
                      style: TextStyle(fontSize: 12, color: mutedText(context)),
                    ),
                ],
              ),
            ),
            Icon(
              selected
                  ? Icons.radio_button_checked_rounded
                  : Icons.radio_button_unchecked_rounded,
              color: selected ? accent : mutedText(context, 0.3),
            ),
          ],
        ),
      ),
    );
  }
}

/// Icon + title + switch, in the style of the options list.
class _SwitchLine extends StatelessWidget {
  final IconData icon;
  final String title;
  final bool value;
  final ValueChanged<bool> onChanged;
  const _SwitchLine({
    required this.icon,
    required this.title,
    required this.value,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: () => onChanged(!value),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          children: [
            Icon(icon, size: 21, color: mutedText(context, 0.8)),
            const SizedBox(width: 14),
            Expanded(
              child: Text(
                title,
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
            Switch(value: value, onChanged: onChanged),
          ],
        ),
      ),
    );
  }
}
