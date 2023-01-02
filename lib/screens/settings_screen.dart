import 'package:flutter/material.dart';
import 'package:flutter_colorpicker/flutter_colorpicker.dart';
import 'package:provider/provider.dart';
import '../providers/settings_provider.dart';
import '../providers/theme_provider.dart';
import '../theme/app_theme.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(
        children: const [
          _SectionHeader('Appearance'),
          _ThemeSection(),
          _SectionHeader('Player'),
          _PlayerSection(),
          _SectionHeader('Decoder'),
          _DecoderSection(),
          _SectionHeader('Subtitles'),
          _SubtitleSection(),
          _SectionHeader('Audio'),
          _AudioSection(),
          _SectionHeader('Advanced'),
          _AdvancedSection(),
        ],
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  final String title;
  const _SectionHeader(this.title);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 6),
      child: Text(
        title.toUpperCase(),
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          letterSpacing: 1.2,
          color: Theme.of(context).colorScheme.secondary,
        ),
      ),
    );
  }
}

class _ThemeSection extends StatelessWidget {
  const _ThemeSection();

  @override
  Widget build(BuildContext context) {
    final themeProvider = context.watch<ThemeProvider>();
    return Column(
      children: [
        ListTile(
          leading: const Icon(Icons.brightness_6_rounded),
          title: const Text('App Theme'),
          subtitle: Text(themeProvider.themeMode.name),
          trailing: DropdownButton<ThemeMode>(
            value: themeProvider.themeMode,
            underline: const SizedBox.shrink(),
            items: ThemeMode.values
                .map((m) => DropdownMenuItem(
                      value: m,
                      child: Text(m.name),
                    ))
                .toList(),
            onChanged: (m) {
              if (m != null) themeProvider.setThemeMode(m);
            },
          ),
        ),
        ListTile(
          leading: const Icon(Icons.palette_rounded),
          title: const Text('Accent Color'),
          trailing: GestureDetector(
            onTap: () => _pickColor(context, themeProvider),
            child: Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(
                color: themeProvider.accentColor,
                shape: BoxShape.circle,
                border: Border.all(color: Theme.of(context).colorScheme.onSurface.withOpacity(0.25)),
              ),
            ),
          ),
        ),
        _ColorPresets(themeProvider: themeProvider),
      ],
    );
  }

  void _pickColor(BuildContext context, ThemeProvider provider) {
    Color picked = provider.accentColor;
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Pick Accent Color'),
        content: SingleChildScrollView(
          child: ColorPicker(
            pickerColor: picked,
            onColorChanged: (c) => picked = c,
            pickerAreaHeightPercent: 0.8,
          ),
        ),
        actions: [
          TextButton(
              onPressed: Navigator.of(context).pop,
              child: const Text('Cancel')),
          FilledButton(
            onPressed: () {
              provider.setAccentColor(picked);
              Navigator.of(context).pop();
            },
            child: const Text('Apply'),
          ),
        ],
      ),
    );
  }
}

class _ColorPresets extends StatelessWidget {
  final ThemeProvider themeProvider;
  const _ColorPresets({required this.themeProvider});

  static const presets = [
    Color(0xFF42A5F5), // Blue
    Color(0xFF66BB6A), // Green
    Color(0xFFFF7043), // Orange
    Color(0xFFAB47BC), // Purple
    Color(0xFFEF5350), // Red
    Color(0xFF26C6DA), // Cyan
    Color(0xFFFFCA28), // Yellow
    Color(0xFFEC407A), // Pink
  ];

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: Row(
        children: presets.map((c) {
          final selected =
              themeProvider.accentColor.toARGB32() == c.toARGB32();
          return GestureDetector(
            onTap: () => themeProvider.setAccentColor(c),
            child: Container(
              margin: const EdgeInsets.only(right: 8),
              width: 28,
              height: 28,
              decoration: BoxDecoration(
                color: c,
                shape: BoxShape.circle,
                border: selected
                    ? Border.all(color: Theme.of(context).colorScheme.onSurface, width: 2)
                    : null,
              ),
              child: selected
                  ? const Icon(Icons.check_rounded,
                      color: Colors.white, size: 16)
                  : null,
            ),
          );
        }).toList(),
      ),
    );
  }
}

class _PlayerSection extends StatelessWidget {
  const _PlayerSection();

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsProvider>().settings;
    final sp = context.read<SettingsProvider>();
    return Column(
      children: [
        SwitchListTile(
          secondary: const Icon(Icons.touch_app_rounded),
          title: const Text('Gesture Controls'),
          subtitle: const Text('Swipe to adjust brightness/volume'),
          value: settings.gesturesEnabled,
          onChanged: (v) =>
              sp.update(settings.copyWith(gesturesEnabled: v)),
        ),
        SwitchListTile(
          secondary: const Icon(Icons.double_arrow_rounded),
          title: const Text('Double-tap to Seek'),
          value: settings.doubleTapSeek,
          onChanged: (v) =>
              sp.update(settings.copyWith(doubleTapSeek: v)),
        ),
        ListTile(
          leading: const Icon(Icons.fast_forward_rounded),
          title: const Text('Seek Duration'),
          subtitle: Text('${settings.seekDuration} seconds'),
          trailing: DropdownButton<int>(
            value: settings.seekDuration,
            underline: const SizedBox.shrink(),
            items: [5, 10, 15, 20, 30, 60]
                .map((s) => DropdownMenuItem(
                      value: s,
                      child: Text('${s}s'),
                    ))
                .toList(),
            onChanged: (v) {
              if (v != null) sp.update(settings.copyWith(seekDuration: v));
            },
          ),
        ),
        SwitchListTile(
          secondary: const Icon(Icons.skip_next_rounded),
          title: const Text('Auto-play Next'),
          value: settings.autoPlayNext,
          onChanged: (v) =>
              sp.update(settings.copyWith(autoPlayNext: v)),
        ),
        SwitchListTile(
          secondary: const Icon(Icons.repeat_rounded),
          title: const Text('Loop Playback'),
          value: settings.loopPlayback,
          onChanged: (v) =>
              sp.update(settings.copyWith(loopPlayback: v)),
        ),
        SwitchListTile(
          secondary: const Icon(Icons.history_rounded),
          title: const Text('Remember Position'),
          subtitle: const Text('Resume where you left off'),
          value: settings.rememberPosition,
          onChanged: (v) =>
              sp.update(settings.copyWith(rememberPosition: v)),
        ),
        SwitchListTile(
          secondary: const Icon(Icons.play_circle_rounded),
          title: const Text('Background Play'),
          subtitle: const Text('Continue playing when app is minimized'),
          value: settings.backgroundPlay,
          onChanged: (v) =>
              sp.update(settings.copyWith(backgroundPlay: v)),
        ),
        SwitchListTile(
          secondary: const Icon(Icons.screen_lock_portrait_rounded),
          title: const Text('Play Audio When Screen Off'),
          subtitle: const Text(
              'Video pauses but audio continues when screen turns off'),
          value: settings.screenOffAudio,
          onChanged: (v) =>
              sp.update(settings.copyWith(screenOffAudio: v)),
        ),
        ListTile(
          leading: const Icon(Icons.speed_rounded),
          title: const Text('Default Playback Speed'),
          subtitle: Text('${settings.playbackSpeed}x'),
          trailing: DropdownButton<double>(
            value: settings.playbackSpeed,
            underline: const SizedBox.shrink(),
            items: [0.5, 0.75, 1.0, 1.25, 1.5, 2.0]
                .map((s) => DropdownMenuItem(
                      value: s,
                      child: Text('${s}x'),
                    ))
                .toList(),
            onChanged: (v) {
              if (v != null) sp.update(settings.copyWith(playbackSpeed: v));
            },
          ),
        ),
      ],
    );
  }
}

class _DecoderSection extends StatelessWidget {
  const _DecoderSection();

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsProvider>().settings;
    final sp = context.read<SettingsProvider>();
    return Column(
      children: [
        ListTile(
          leading: const Icon(Icons.memory_rounded),
          title: const Text('Decoder'),
          subtitle: const Text('Choose between hardware and software decoding'),
        ),
        ...DecoderType.values.map((d) {
          return ListTile(
            leading: Icon(_decoderIcon(d),
                color: settings.decoder == d ? AppTheme.accentBlue : null),
            title: Text(_decoderLabel(d)),
            subtitle: Text(_decoderDesc(d)),
            trailing: Radio<DecoderType>(
              value: d,
              groupValue: settings.decoder,
              onChanged: (v) {
                if (v != null) sp.update(settings.copyWith(decoder: v));
              },
            ),
            onTap: () => sp.update(settings.copyWith(decoder: d)),
          );
        }),
        SwitchListTile(
          secondary: const Icon(Icons.hardware_rounded),
          title: const Text('Hardware Acceleration'),
          subtitle: const Text('Use GPU for decoding (recommended)'),
          value: settings.hardwareAcceleration,
          onChanged: (v) =>
              sp.update(settings.copyWith(hardwareAcceleration: v)),
        ),
      ],
    );
  }

  String _decoderLabel(DecoderType d) {
    switch (d) {
      case DecoderType.hardware:
        return 'Hardware (HW)';
      case DecoderType.software:
        return 'Software (SW)';
      case DecoderType.auto:
        return 'Auto (Recommended)';
    }
  }

  String _decoderDesc(DecoderType d) {
    switch (d) {
      case DecoderType.hardware:
        return 'Fastest, lower battery usage';
      case DecoderType.software:
        return 'Most compatible, higher CPU usage';
      case DecoderType.auto:
        return 'Try HW first, fall back to SW';
    }
  }

  IconData _decoderIcon(DecoderType d) {
    switch (d) {
      case DecoderType.hardware:
        return Icons.developer_board_rounded;
      case DecoderType.software:
        return Icons.code_rounded;
      case DecoderType.auto:
        return Icons.auto_awesome_rounded;
    }
  }
}

class _SubtitleSection extends StatelessWidget {
  const _SubtitleSection();

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsProvider>().settings;
    final sp = context.read<SettingsProvider>();
    return Column(
      children: [
        ListTile(
          leading: const Icon(Icons.text_fields_rounded),
          title: const Text('Subtitle Size'),
          trailing: DropdownButton<SubtitleSize>(
            value: settings.subtitleSize,
            underline: const SizedBox.shrink(),
            items: SubtitleSize.values
                .map((s) => DropdownMenuItem(
                      value: s,
                      child: Text(s.name),
                    ))
                .toList(),
            onChanged: (v) {
              if (v != null) sp.update(settings.copyWith(subtitleSize: v));
            },
          ),
        ),
        SwitchListTile(
          secondary: const Icon(Icons.format_bold_rounded),
          title: const Text('Bold Subtitles'),
          value: settings.subtitleBold,
          onChanged: (v) => sp.update(settings.copyWith(subtitleBold: v)),
        ),
        ListTile(
          leading: const Icon(Icons.translate_rounded),
          title: const Text('Subtitle Encoding'),
          subtitle: Text(settings.subtitleEncoding),
          trailing: DropdownButton<String>(
            value: settings.subtitleEncoding,
            underline: const SizedBox.shrink(),
            items: ['UTF-8', 'UTF-16', 'ISO-8859-1', 'Windows-1252']
                .map((e) => DropdownMenuItem(value: e, child: Text(e)))
                .toList(),
            onChanged: (v) {
              if (v != null) sp.update(settings.copyWith(subtitleEncoding: v));
            },
          ),
        ),
        ListTile(
          leading: const Icon(Icons.timer_rounded),
          title: const Text('Subtitle Delay'),
          subtitle: Text('${settings.subtitleDelay} ms'),
          trailing: SizedBox(
            width: 150,
            child: Slider(
              value: settings.subtitleDelay.toDouble().clamp(-5000, 5000),
              min: -5000,
              max: 5000,
              divisions: 100,
              label: '${settings.subtitleDelay}ms',
              onChanged: (v) =>
                  sp.update(settings.copyWith(subtitleDelay: v.toInt())),
            ),
          ),
        ),
      ],
    );
  }
}

class _AudioSection extends StatelessWidget {
  const _AudioSection();

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsProvider>().settings;
    final sp = context.read<SettingsProvider>();
    return Column(
      children: [
        ListTile(
          leading: const Icon(Icons.volume_up_rounded),
          title: const Text('Audio Boost'),
          subtitle: Text('${(settings.audioBoost * 100).toInt()}%'),
          trailing: SizedBox(
            width: 150,
            child: Slider(
              value: settings.audioBoost,
              min: 0.5,
              max: 2.0,
              divisions: 15,
              label: '${(settings.audioBoost * 100).toInt()}%',
              onChanged: (v) =>
                  sp.update(settings.copyWith(audioBoost: v)),
            ),
          ),
        ),
        ListTile(
          leading: const Icon(Icons.timer_outlined),
          title: const Text('Audio Delay'),
          subtitle: Text('${settings.audioDelay} ms'),
          trailing: SizedBox(
            width: 150,
            child: Slider(
              value: settings.audioDelay.toDouble().clamp(-5000, 5000),
              min: -5000,
              max: 5000,
              divisions: 100,
              label: '${settings.audioDelay}ms',
              onChanged: (v) =>
                  sp.update(settings.copyWith(audioDelay: v.toInt())),
            ),
          ),
        ),
        SwitchListTile(
          secondary: const Icon(Icons.equalizer_rounded),
          title: const Text('Equalizer'),
          subtitle: const Text('Adjust audio frequency bands'),
          value: settings.equalizer,
          onChanged: (v) => sp.update(settings.copyWith(equalizer: v)),
        ),
      ],
    );
  }
}

class _AdvancedSection extends StatelessWidget {
  const _AdvancedSection();

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsProvider>().settings;
    final sp = context.read<SettingsProvider>();
    return Column(
      children: [
        SwitchListTile(
          secondary: const Icon(Icons.screen_lock_rotation_rounded),
          title: const Text('Lock Orientation'),
          value: settings.lockOrientation,
          onChanged: (v) =>
              sp.update(settings.copyWith(lockOrientation: v)),
        ),
        SwitchListTile(
          secondary: const Icon(Icons.preview_rounded),
          title: const Text('Seek Thumbnail Preview'),
          value: settings.showThumbnailOnSeek,
          onChanged: (v) =>
              sp.update(settings.copyWith(showThumbnailOnSeek: v)),
        ),
        ListTile(
          leading: const Icon(Icons.delete_sweep_rounded),
          title: const Text('Clear Watch History'),
          subtitle: const Text('Remove all recently played entries'),
          onTap: () {
            showDialog(
              context: context,
              builder: (_) => AlertDialog(
                title: const Text('Clear History'),
                content: const Text(
                    'This will remove all recently played entries. Continue?'),
                actions: [
                  TextButton(
                      onPressed: Navigator.of(context).pop,
                      child: const Text('Cancel')),
                  FilledButton(
                    onPressed: () {
                      Navigator.of(context).pop();
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Watch history cleared')),
                      );
                    },
                    child: const Text('Clear'),
                  ),
                ],
              ),
            );
          },
        ),
        const Divider(),
        const ListTile(
          leading: Icon(Icons.info_rounded),
          title: Text('Version'),
          subtitle: Text('Encore v1.0.0'),
        ),
        const ListTile(
          leading: Icon(Icons.video_settings_rounded),
          title: Text('Supported Formats'),
          subtitle: Text(
              'MP4, MKV, AVI, MOV, WMV, FLV, WEBM, TS, 3GP\nMP3, AAC, FLAC, OGG, WAV, M4A, OPUS, WMA'),
          isThreeLine: true,
        ),
      ],
    );
  }
}
