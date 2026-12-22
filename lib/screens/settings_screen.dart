import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../providers/settings_provider.dart';
import '../providers/theme_provider.dart';
import '../widgets/playora_player_sheets.dart' show showGestureGuide;
import '../widgets/playora_ui.dart';
import 'folders_tab.dart' show PrivacyFolderScreen;
import '../providers/network_library.dart';
import '../utils/network_resolver.dart';
import 'network_stream_screen.dart'
    show playNetworkUrl, showHeadersSheet, kMobileQualityChoices;

class _SettingsEntry {
  final IconData icon;
  final Color? color;
  final String title;
  final String subtitle;
  final String keywords;
  final WidgetBuilder? page;
  final void Function(BuildContext)? action;

  const _SettingsEntry({
    required this.icon,
    this.color,
    required this.title,
    required this.subtitle,
    this.keywords = '',
    this.page,
    this.action,
  });

  void open(BuildContext context) {
    if (action != null) {
      action!(context);
    } else if (page != null) {
      Navigator.push(context, MaterialPageRoute(builder: page!));
    }
  }
}

final List<_SettingsEntry> _entries = [
  _SettingsEntry(
    icon: Icons.wb_sunny_outlined,
    color: PlayoraColors.orange,
    title: 'Appearance',
    subtitle: 'Theme, accent color',
    keywords: 'dark light system color accent theme',
    page: (_) => const AppearanceSettingsScreen(),
  ),
  _SettingsEntry(
    icon: Icons.speed_rounded,
    color: PlayoraColors.blue,
    title: 'Video & playback',
    subtitle: 'Speed, decoder, display',
    keywords:
        'speed decoder hardware software hw sw zoom aspect ratio '
        'rotation hold 2x fit crop stretch',
    page: (_) => const VideoSettingsScreen(),
  ),
  _SettingsEntry(
    icon: Icons.music_note_outlined,
    color: PlayoraColors.purple,
    title: 'Audio & subtitles',
    subtitle: 'Track, SW decoder, subtitles',
    keywords:
        'audio track language subtitle sync synchronization delay '
        'text size online panel',
    page: (_) => const AudioSettingsScreen(),
  ),
  _SettingsEntry(
    icon: Icons.touch_app_outlined,
    color: PlayoraColors.teal,
    title: 'Gestures',
    subtitle: 'Brightness, volume, seek...',
    keywords: 'brightness volume seek swipe pinch zoom speed hold guide',
    page: (_) => const GesturesSettingsScreen(),
  ),
  _SettingsEntry(
    icon: Icons.lock_outline_rounded,
    color: PlayoraColors.rose,
    title: 'Privacy folder',
    subtitle: 'Hidden videos',
    keywords: 'hide hidden private secret',
    page: (_) => const PrivacyFolderScreen(),
  ),
  _SettingsEntry(
    icon: Icons.wifi_rounded,
    color: PlayoraColors.green,
    title: 'Network streams',
    subtitle: 'History, data saver, headers',
    keywords:
        'url link stream http rtsp history favourites youtube sponsor '
        'data saver mobile headers user agent cookie download cast',
    page: (_) => const NetworkStreamsSettingsScreen(),
  ),
  _SettingsEntry(
    icon: Icons.info_outline_rounded,
    color: PlayoraColors.slate,
    title: 'About',
    subtitle: 'Playora v1.0',
    keywords: 'version licenses',
    action: (context) => showAboutDialog(
      context: context,
      applicationName: 'Playora',
      applicationVersion: '1.0.0',
      applicationLegalese: 'Play anything. Simply.',
    ),
  ),
];

// ── 12 Settings ────────────────────────────────────────────────────────
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SafeArea(
      bottom: false,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 110),
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Settings',
                style: theme.textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              IconButton(
                icon: const Icon(Icons.search_rounded),
                onPressed: () => showSearch(
                  context: context,
                  delegate: _SettingsSearchDelegate(),
                ),
              ),
            ],
          ),
          Text(
            'Every option in one place',
            style: TextStyle(fontSize: 13, color: mutedText(context)),
          ),
          const SizedBox(height: 10),
          _SettingsGroup(label: 'Player', entries: _entries.sublist(0, 4)),
          _SettingsGroup(label: 'Library', entries: _entries.sublist(4, 6)),
          _SettingsGroup(label: 'App', entries: _entries.sublist(6)),
        ],
      ),
    );
  }
}

class _SettingsGroup extends StatelessWidget {
  final String label;
  final List<_SettingsEntry> entries;
  const _SettingsGroup({required this.label, required this.entries});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SectionLabel(label, padding: const EdgeInsets.fromLTRB(4, 14, 0, 8)),
        SoftCard(
          padding: EdgeInsets.zero,
          child: Column(
            children: [
              for (var i = 0; i < entries.length; i++) ...[
                if (i > 0)
                  Padding(
                    padding: const EdgeInsets.only(left: 66),
                    child: Divider(height: 1, color: mutedText(context, 0.08)),
                  ),
                _SettingsTile(entry: entries[i], inCard: true),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _SettingsTile extends StatelessWidget {
  final _SettingsEntry entry;
  final bool inCard;
  const _SettingsTile({required this.entry, this.inCard = false});

  @override
  Widget build(BuildContext context) {
    final accent = Theme.of(context).colorScheme.primary;
    return InkWell(
      onTap: () => entry.open(context),
      child: Padding(
        padding: EdgeInsets.symmetric(
          horizontal: inCard ? 14 : 0,
          vertical: inCard ? 12 : 10,
        ),
        child: Row(
          children: [
            TintIcon(entry.icon, color: entry.color ?? accent, size: 38),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    entry.title,
                    style: const TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: 15,
                    ),
                  ),
                  const SizedBox(height: 1),
                  Text(
                    entry.subtitle,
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

class _SettingsSearchDelegate extends SearchDelegate<void> {
  @override
  String get searchFieldLabel => 'Search settings';

  @override
  List<Widget> buildActions(BuildContext context) => [
    if (query.isNotEmpty)
      IconButton(
        icon: const Icon(Icons.clear_rounded),
        onPressed: () => query = '',
      ),
  ];

  @override
  Widget buildLeading(BuildContext context) => IconButton(
    icon: const Icon(Icons.arrow_back_rounded),
    onPressed: () => close(context, null),
  );

  @override
  Widget buildResults(BuildContext context) => _results(context);

  @override
  Widget buildSuggestions(BuildContext context) => _results(context);

  Widget _results(BuildContext context) {
    final q = query.trim().toLowerCase();
    final matches = q.isEmpty
        ? _entries
        : _entries
              .where(
                (e) => '${e.title} ${e.subtitle} ${e.keywords}'
                    .toLowerCase()
                    .contains(q),
              )
              .toList();
    if (matches.isEmpty) {
      return EmptyState(
        icon: Icons.search_off_rounded,
        title: 'No results',
        message: 'No settings match "$query"',
      );
    }
    return ListView(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
      children: [
        for (final e in matches)
          _SettingsTile(
            entry: _SettingsEntry(
              icon: e.icon,
              color: e.color,
              title: e.title,
              subtitle: e.subtitle,
              action: (ctx) {
                close(ctx, null);
                e.open(ctx);
              },
            ),
          ),
      ],
    );
  }
}

// ── 16 Settings · Appearance ───────────────────────────────────────────
class AppearanceSettingsScreen extends StatefulWidget {
  const AppearanceSettingsScreen({super.key});

  @override
  State<AppearanceSettingsScreen> createState() =>
      _AppearanceSettingsScreenState();
}

class _AppearanceSettingsScreenState extends State<AppearanceSettingsScreen> {
  late ThemeMode _mode;
  late Color _accent;

  static const List<Color> _accentColors = [
    ThemeProvider.defaultAccent, // Blue (default)
    Color(0xFF16A34A), // Green
    Color(0xFF8B5CF6), // Purple
    Color(0xFFF59E0B), // Orange
    Color(0xFFEF4444), // Red
    Color(0xFF14B8A6), // Teal
  ];

  @override
  void initState() {
    super.initState();
    final tp = context.read<ThemeProvider>();
    _mode = tp.themeMode;
    _accent = tp.accentColor;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Scaffold(
      appBar: AppBar(title: const Text('Appearance'), titleSpacing: 0),
      body: WaveBackground(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
          children: [
            const SectionLabel('Theme', padding: EdgeInsets.only(bottom: 8)),
            SegmentedPills<ThemeMode>(
              values: const [ThemeMode.light, ThemeMode.dark, ThemeMode.system],
              selected: _mode,
              label: (m) => switch (m) {
                ThemeMode.light => 'Light',
                ThemeMode.dark => 'Dark',
                ThemeMode.system => 'System',
              },
              onSelected: (m) => setState(() => _mode = m),
            ),
            const SectionLabel('Accent color'),
            Wrap(
              spacing: 12,
              runSpacing: 12,
              children: _accentColors.map((c) {
                final selected = c.toARGB32() == _accent.toARGB32();
                return GestureDetector(
                  onTap: () => setState(() => _accent = c),
                  child: Container(
                    width: 38,
                    height: 38,
                    padding: const EdgeInsets.all(3),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: selected ? c : Colors.transparent,
                        width: 2,
                      ),
                    ),
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: c,
                        shape: BoxShape.circle,
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
            const SectionLabel('Preview'),
            Container(
              padding: const EdgeInsets.fromLTRB(10, 10, 10, 6),
              decoration: BoxDecoration(
                color: isDark ? const Color(0xFF1E1E1E) : Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: theme.colorScheme.onSurface.withValues(alpha: 0.08),
                ),
              ),
              child: Row(
                children: [
                  Container(
                    width: 58,
                    height: 40,
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: [
                          _accent.withValues(alpha: 0.35),
                          _accent.withValues(alpha: 0.12),
                        ],
                      ),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Icon(Icons.movie_rounded, color: _accent, size: 20),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Nature Beauty.mp4',
                          style: TextStyle(
                            fontWeight: FontWeight.w600,
                            fontSize: 13,
                          ),
                        ),
                        SliderTheme(
                          data: SliderThemeData(
                            trackHeight: 3,
                            activeTrackColor: _accent,
                            inactiveTrackColor: _accent.withValues(alpha: 0.18),
                            thumbColor: Colors.white,
                            thumbShape: const RoundSliderThumbShape(
                              enabledThumbRadius: 6,
                              elevation: 2,
                            ),
                            overlayShape: SliderComponentShape.noOverlay,
                          ),
                          child: SizedBox(
                            height: 22,
                            child: Slider(value: 0.36, onChanged: (_) {}),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    width: 32,
                    height: 32,
                    decoration: BoxDecoration(
                      color: _accent,
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.play_arrow_rounded,
                      color: Colors.white,
                      size: 20,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),
            SizedBox(
              height: 50,
              child: FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: _accent,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                onPressed: () async {
                  final tp = context.read<ThemeProvider>();
                  await tp.setThemeMode(_mode);
                  await tp.setAccentColor(_accent);
                  if (context.mounted) Navigator.pop(context);
                },
                child: const Text('Apply changes'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── 13 Settings · Video & playback ─────────────────────────────────────
class VideoSettingsScreen extends StatelessWidget {
  const VideoSettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final sp = context.watch<SettingsProvider>();
    final s = sp.settings;
    const speeds = [0.5, 0.75, 1.0, 1.25, 1.5, 2.0];

    return Scaffold(
      appBar: AppBar(title: const Text('Video & playback'), titleSpacing: 0),
      body: WaveBackground(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
          children: [
            const SectionLabel(
              'Default speed',
              padding: EdgeInsets.only(bottom: 8),
            ),
            PillChoices<double>(
              values: speeds,
              selected: speeds.contains(s.playbackSpeed)
                  ? s.playbackSpeed
                  : null,
              label: fmtSpeed,
              onSelected: (v) => sp.update(s.copyWith(playbackSpeed: v)),
            ),
            const SizedBox(height: 6),
            SwitchRow(
              title: 'Hold for 2x speed',
              subtitle: 'Press and hold on video',
              value: s.holdFor2x,
              onChanged: (v) => sp.update(s.copyWith(holdFor2x: v)),
            ),
            const ThinDivider(),
            const SectionLabel('Video decoder'),
            SegmentedPills<bool>(
              values: const [true, false],
              selected: s.hardwareDecoder,
              label: (hw) => hw ? 'HW · Hardware' : 'SW · Software',
              onSelected: (hw) => sp.update(
                s.copyWith(
                  decoder: hw ? DecoderType.hardware : DecoderType.software,
                ),
              ),
            ),
            const SizedBox(height: 6),
            SwitchRow(
              title: 'Screen rotation',
              subtitle: 'Auto-rotate with device',
              value: !s.lockOrientation,
              onChanged: (v) => sp.update(s.copyWith(lockOrientation: !v)),
            ),
            SwitchRow(
              title: 'Fill notch area',
              subtitle:
                  'Fullscreen video also uses the space beside the '
                  'camera cutout',
              value: s.fillNotch,
              onChanged: (v) => sp.update(s.copyWith(fillNotch: v)),
            ),
            const ThinDivider(),
            const SectionLabel('Video zoom'),
            SegmentedPills<VideoZoom>(
              values: VideoZoom.values,
              selected: s.videoZoom,
              label: (z) => z.label,
              onSelected: (z) => sp.update(s.copyWith(videoZoom: z)),
            ),
            const SectionLabel('Aspect ratio'),
            PillChoices<VideoAspect>(
              values: VideoAspect.values,
              selected: s.videoAspect,
              label: (a) => a.label,
              onSelected: (a) => sp.update(s.copyWith(videoAspect: a)),
            ),
            const SizedBox(height: 10),
            const ThinDivider(),
            SwitchRow(
              title: 'Play next automatically',
              subtitle: 'Continue with the next video in the list',
              value: s.autoPlayNext,
              onChanged: (v) => sp.update(s.copyWith(autoPlayNext: v)),
            ),
            SwitchRow(
              title: 'Resume where you left off',
              subtitle: 'Remember playback position',
              value: s.rememberPosition,
              onChanged: (v) => sp.update(s.copyWith(rememberPosition: v)),
            ),
            SwitchRow(
              title: 'Background play',
              subtitle: 'Keep playing audio when the app is closed',
              value: s.backgroundPlay,
              onChanged: (v) => sp.update(s.copyWith(backgroundPlay: v)),
            ),
          ],
        ),
      ),
    );
  }
}

// ── 14 Settings · Audio & subtitles ────────────────────────────────────
class AudioSettingsScreen extends StatelessWidget {
  const AudioSettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final sp = context.watch<SettingsProvider>();
    final s = sp.settings;
    final delay = (s.subtitleDelay / 1000).toStringAsFixed(1);

    return Scaffold(
      appBar: AppBar(title: const Text('Audio & subtitles'), titleSpacing: 0),
      body: WaveBackground(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
          children: [
            const SectionLabel('Audio', padding: EdgeInsets.only(bottom: 2)),
            ValueRow(
              title: 'Preferred audio track',
              value: s.preferredAudioLanguage,
              onTap: () => _pickOption<String>(
                context,
                title: 'Preferred audio track',
                values: kLanguages.keys.toList(),
                selected: s.preferredAudioLanguage,
                label: (v) => v,
                onSelected: (v) =>
                    sp.update(sp.settings.copyWith(preferredAudioLanguage: v)),
              ),
            ),
            const ThinDivider(),
            SwitchRow(
              title: 'SW audio decoder',
              subtitle: 'Use if sound has issues',
              value: s.swAudioDecoder,
              onChanged: (v) => sp.update(s.copyWith(swAudioDecoder: v)),
            ),
            const SectionLabel('Subtitles'),
            SwitchRow(
              title: 'Get subtitles online',
              subtitle: 'Search when a video opens',
              value: s.subtitlesOnline,
              onChanged: (v) => sp.update(s.copyWith(subtitlesOnline: v)),
            ),
            const ThinDivider(),
            ValueRow(
              title: 'Subtitle language',
              value: s.subtitleLanguage,
              onTap: () => _pickOption<String>(
                context,
                title: 'Subtitle language',
                values: kLanguages.keys.toList(),
                selected: s.subtitleLanguage,
                label: (v) => v,
                onSelected: (v) =>
                    sp.update(sp.settings.copyWith(subtitleLanguage: v)),
              ),
            ),
            const ThinDivider(),
            ValueRow(
              title: 'Synchronization',
              value: '$delay s',
              onTap: () => _editDelay(context),
            ),
            const ThinDivider(),
            ValueRow(
              title: 'Text size & style',
              value: s.subtitleSize.label,
              onTap: () => _editTextStyle(context),
            ),
            const SectionLabel('Player'),
            SwitchRow(
              title: 'Show side panel',
              subtitle: 'Quick access while playing',
              value: s.showSidePanel,
              onChanged: (v) => sp.update(s.copyWith(showSidePanel: v)),
            ),
          ],
        ),
      ),
    );
  }

  void _editDelay(BuildContext context) {
    showPlayoraSheet(
      context,
      builder: (ctx) => Consumer<SettingsProvider>(
        builder: (ctx, sp, _) {
          final ms = sp.settings.subtitleDelay;
          final accent = Theme.of(ctx).colorScheme.primary;
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Default subtitle delay',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 4),
              Text(
                'Positive delay shows subtitles later',
                style: TextStyle(fontSize: 12, color: mutedText(ctx)),
              ),
              const SizedBox(height: 14),
              Center(
                child: Text(
                  '${ms >= 0 ? '+' : ''}${(ms / 1000).toStringAsFixed(1)} s',
                  style: TextStyle(
                    fontSize: 32,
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
                  onSelected: (v) =>
                      sp.update(sp.settings.copyWith(subtitleDelay: ms + v)),
                ),
              ),
              Center(
                child: TextButton(
                  onPressed: () =>
                      sp.update(sp.settings.copyWith(subtitleDelay: 0)),
                  child: const Text('Reset'),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  void _editTextStyle(BuildContext context) {
    showPlayoraSheet(
      context,
      builder: (ctx) => Consumer<SettingsProvider>(
        builder: (ctx, sp, _) {
          final s = sp.settings;
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Text size & style',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
              ),
              const SectionLabel('Size'),
              SegmentedPills<SubtitleSize>(
                values: SubtitleSize.values,
                selected: s.subtitleSize,
                label: (v) => v == SubtitleSize.extraLarge ? 'XL' : v.label,
                onSelected: (v) => sp.update(s.copyWith(subtitleSize: v)),
              ),
              const SizedBox(height: 8),
              SwitchRow(
                title: 'Bold text',
                value: s.subtitleBold,
                onChanged: (v) => sp.update(s.copyWith(subtitleBold: v)),
              ),
              const SectionLabel('Preview'),
              Container(
                width: double.infinity,
                height: 90,
                alignment: Alignment.bottomCenter,
                padding: const EdgeInsets.only(bottom: 12),
                decoration: BoxDecoration(
                  color: const Color(0xFF263238),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  'The quick brown fox',
                  style: TextStyle(
                    color: Colors.white,
                    backgroundColor: const Color(0xAA000000),
                    fontSize: s.subtitleSize.fontSize * 0.4,
                    fontWeight: s.subtitleBold
                        ? FontWeight.w700
                        : FontWeight.w500,
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

// ── 15 Settings · Gestures ─────────────────────────────────────────────
class GesturesSettingsScreen extends StatelessWidget {
  const GesturesSettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final sp = context.watch<SettingsProvider>();
    final s = sp.settings;
    return Scaffold(
      appBar: AppBar(title: const Text('Gestures'), titleSpacing: 0),
      body: WaveBackground(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
          children: [
            const SectionLabel(
              'Swipe & touch',
              padding: EdgeInsets.only(bottom: 2),
            ),
            SwitchRow(
              title: 'Brightness',
              subtitle: 'Swipe left half',
              value: s.gestureBrightness,
              onChanged: (v) => sp.update(s.copyWith(gestureBrightness: v)),
            ),
            const ThinDivider(),
            SwitchRow(
              title: 'Volume',
              subtitle: 'Swipe right half',
              value: s.gestureVolume,
              onChanged: (v) => sp.update(s.copyWith(gestureVolume: v)),
            ),
            const ThinDivider(),
            SwitchRow(
              title: 'Seek',
              subtitle: 'Swipe left / right',
              value: s.gestureSeek,
              onChanged: (v) => sp.update(s.copyWith(gestureSeek: v)),
            ),
            const ThinDivider(),
            SwitchRow(
              title: 'Zoom & pan',
              subtitle: 'Pinch and drag',
              value: s.gestureZoom,
              onChanged: (v) => sp.update(s.copyWith(gestureZoom: v)),
            ),
            const ThinDivider(),
            SwitchRow(
              title: '2x speed',
              subtitle: 'Press and hold',
              value: s.holdFor2x,
              onChanged: (v) => sp.update(s.copyWith(holdFor2x: v)),
            ),
            const ThinDivider(),
            SwitchRow(
              title: 'Double tap to seek',
              subtitle: '${s.seekDuration} seconds',
              value: s.doubleTapSeek,
              onChanged: (v) => sp.update(s.copyWith(doubleTapSeek: v)),
            ),
            const SectionLabel('Help'),
            ValueRow(
              title: 'Show gesture guide',
              value: 'Open',
              onTap: () => showGestureGuide(context),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Settings · Network streams ─────────────────────────────────────────
class NetworkStreamsSettingsScreen extends StatelessWidget {
  const NetworkStreamsSettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final sp = context.watch<SettingsProvider>();
    final s = sp.settings;
    final lib = context.watch<NetworkLibrary>();
    final links = lib.history;
    final accent = Theme.of(context).colorScheme.primary;

    return Scaffold(
      appBar: AppBar(title: const Text('Network streams'), titleSpacing: 0),
      body: WaveBackground(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
          children: [
            const SectionLabel(
              'Quality on Wi-Fi',
              padding: EdgeInsets.only(bottom: 8),
            ),
            PillChoices<int>(
              values: kStreamQualityChoices,
              selected: s.streamQuality,
              label: qualityName,
              onSelected: (v) => sp.update(s.copyWith(streamQuality: v)),
            ),
            const SectionLabel('Quality on mobile data'),
            PillChoices<int>(
              values: kMobileQualityChoices,
              selected: s.mobileDataQuality,
              label: (v) => v == 0 ? 'Same' : qualityName(v),
              onSelected: (v) => sp.update(s.copyWith(mobileDataQuality: v)),
            ),
            const SizedBox(height: 10),
            const ThinDivider(),
            SwitchRow(
              title: 'Audio only',
              subtitle: 'Start network streams without video',
              value: s.networkAudioOnly,
              onChanged: (v) => sp.update(s.copyWith(networkAudioOnly: v)),
            ),
            SwitchRow(
              title: 'Skip sponsors',
              subtitle:
                  'YouTube sponsor, intro & outro segments '
                  '(SponsorBlock)',
              value: s.sponsorBlock,
              onChanged: (v) => sp.update(s.copyWith(sponsorBlock: v)),
            ),
            ValueRow(
              title: 'Custom headers',
              subtitle: 'User-Agent, Referer, cookies',
              value: lib.headers.isEmpty ? 'Off' : 'On',
              onTap: () => showHeadersSheet(context),
            ),
            const ThinDivider(),
            Row(
              children: [
                const Expanded(child: SectionLabel('History')),
                if (links.isNotEmpty)
                  TextButton(
                    onPressed: () async {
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
                      if (ok == true) {
                        lib.clearHistory();
                        sp.clearRecentLinks();
                      }
                    },
                    child: const Text('Clear'),
                  ),
              ],
            ),
            if (links.isEmpty)
              Text(
                'Links you play from the Network tab are saved here.',
                style: TextStyle(fontSize: 13, color: mutedText(context)),
              ),
            for (final e in links)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(
                  e.favourite ? Icons.star_rounded : Icons.link_rounded,
                  color: e.favourite ? PlayoraColors.orange : accent,
                ),
                title: Text(
                  e.displayTitle,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 14),
                ),
                subtitle: Text(
                  e.url,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 11, color: mutedText(context)),
                ),
                onTap: () => playNetworkUrl(context, e.url, title: e.title),
                trailing: IconButton(
                  tooltip: 'Remove',
                  icon: Icon(
                    Icons.delete_outline_rounded,
                    color: mutedText(context, 0.6),
                  ),
                  onPressed: () {
                    lib.remove(e.url);
                    sp.removeRecentLink(e.url);
                  },
                ),
              ),
          ],
        ),
      ),
    );
  }
}

void _pickOption<T>(
  BuildContext context, {
  required String title,
  required List<T> values,
  required T selected,
  required String Function(T) label,
  required ValueChanged<T> onSelected,
}) {
  final accent = Theme.of(context).colorScheme.primary;
  showPlayoraSheet(
    context,
    builder: (ctx) => Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Text(
            title,
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
          ),
        ),
        for (final v in values)
          InkWell(
            onTap: () {
              onSelected(v);
              Navigator.pop(ctx);
            },
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      label(v),
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                  Icon(
                    v == selected
                        ? Icons.radio_button_checked_rounded
                        : Icons.radio_button_unchecked_rounded,
                    color: v == selected ? accent : mutedText(ctx, 0.3),
                  ),
                ],
              ),
            ),
          ),
      ],
    ),
  );
}
