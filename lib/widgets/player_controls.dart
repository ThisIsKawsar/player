import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../providers/player_provider.dart';
import '../providers/settings_provider.dart';

class PlayerControls extends StatefulWidget {
  final VoidCallback onToggleControls;
  final VoidCallback onLock;
  final VoidCallback onPickSubtitle;
  final VoidCallback onPickFile;

  const PlayerControls({
    super.key,
    required this.onToggleControls,
    required this.onLock,
    required this.onPickSubtitle,
    required this.onPickFile,
  });

  @override
  State<PlayerControls> createState() => _PlayerControlsState();
}

class _PlayerControlsState extends State<PlayerControls>
    with SingleTickerProviderStateMixin {
  late AnimationController _fadeCtrl;
  late Animation<double> _fadeAnim;
  bool _isFullscreen = false;

  @override
  void initState() {
    super.initState();
    _fadeCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 200),
    );
    _fadeAnim = CurvedAnimation(parent: _fadeCtrl, curve: Curves.easeInOut);
    _fadeCtrl.forward();
  }

  @override
  void dispose() {
    _fadeCtrl.dispose();
    super.dispose();
  }

  void _toggleFullscreen() {
    setState(() => _isFullscreen = !_isFullscreen);
    if (_isFullscreen) {
      SystemChrome.setPreferredOrientations([
        DeviceOrientation.landscapeLeft,
        DeviceOrientation.landscapeRight,
      ]);
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    } else {
      SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    }
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: _fadeAnim,
      child: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              Color(0xD0000000),
              Colors.transparent,
              Colors.transparent,
              Color(0xD0000000),
            ],
            stops: [0.0, 0.25, 0.72, 1.0],
          ),
        ),
        child: Column(
          children: [
            _buildTopBar(context),
            const Spacer(),
            _buildCenterControls(context),
            const Spacer(),
            _buildBottomBar(context),
          ],
        ),
      ),
    );
  }

  // ── Top bar ─────────────────────────────────────────────────────────
  Widget _buildTopBar(BuildContext context) {
    final player = context.watch<PlayerProvider>();
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 4, 4, 0),
      child: Row(
        children: [
          IconButton(
            icon: const Icon(Icons.arrow_back_rounded, color: Colors.white),
            onPressed: () => Navigator.pop(context),
          ),
          Expanded(
            child: Text(
              player.currentItem?.title ?? '',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 15,
                fontWeight: FontWeight.w600,
                shadows: [Shadow(blurRadius: 4)],
              ),
            ),
          ),
          // Lock button
          IconButton(
            icon: const Icon(Icons.lock_outline_rounded, color: Colors.white),
            onPressed: widget.onLock,
            tooltip: 'Lock screen',
          ),
          // Subtitles
          IconButton(
            icon: const Icon(Icons.subtitles_outlined, color: Colors.white),
            onPressed: widget.onPickSubtitle,
            tooltip: 'Subtitles',
          ),
          // More options
          _buildMoreMenu(context, player),
        ],
      ),
    );
  }

  Widget _buildMoreMenu(BuildContext context, PlayerProvider player) {
    return PopupMenuButton<String>(
      icon: const Icon(Icons.more_vert_rounded, color: Colors.white),
      color: const Color(0xFF2A2A2A),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      onSelected: (v) {
        switch (v) {
          case 'speed':
            _showSpeedDialog(context);
          case 'aspect':
            _showAspectDialog(context);
          case 'audio_track':
            _showAudioTrackDialog(context);
          case 'decoder':
            _showDecoderDialog(context);
          case 'loop':
            player.toggleRepeat();
          case 'shuffle':
            player.toggleShuffle();
        }
      },
      itemBuilder: (_) => [
        _menuItem('speed', Icons.speed_rounded, 'Playback Speed'),
        _menuItem('aspect', Icons.aspect_ratio_rounded, 'Aspect Ratio'),
        _menuItem('audio_track', Icons.audiotrack_rounded, 'Audio Track'),
        _menuItem('decoder', Icons.memory_rounded, 'Decoder'),
        PopupMenuItem(
          value: 'loop',
          child: _MenuRow(
            icon: player.repeat ? Icons.repeat_one_rounded : Icons.repeat_rounded,
            label: player.repeat ? 'Disable Loop' : 'Enable Loop',
          ),
        ),
      ],
    );
  }

  PopupMenuItem<String> _menuItem(String value, IconData icon, String label) =>
      PopupMenuItem(
        value: value,
        child: _MenuRow(icon: icon, label: label),
      );

  // ── Center controls ─────────────────────────────────────────────────
  Widget _buildCenterControls(BuildContext context) {
    final player = context.watch<PlayerProvider>();
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
      children: [
        _CtrlBtn(
          icon: Icons.skip_previous_rounded,
          size: 30,
          onTap: player.playPrevious,
        ),
        _CtrlBtn(
          icon: Icons.replay_10_rounded,
          size: 38,
          onTap: () => player.seekRelative(const Duration(seconds: -10)),
        ),
        // Main play/pause button — larger, no background circle (MX style)
        GestureDetector(
          onTap: player.playPause,
          child: Container(
            width: 72,
            height: 72,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: Colors.white.withOpacity(0.15),
              border: Border.all(color: Colors.white54, width: 2),
            ),
            child: Icon(
              player.isPlaying
                  ? Icons.pause_rounded
                  : Icons.play_arrow_rounded,
              color: Colors.white,
              size: 42,
            ),
          ),
        ),
        _CtrlBtn(
          icon: Icons.forward_10_rounded,
          size: 38,
          onTap: () => player.seekRelative(const Duration(seconds: 10)),
        ),
        _CtrlBtn(
          icon: Icons.skip_next_rounded,
          size: 30,
          onTap: player.playNext,
        ),
      ],
    );
  }

  // ── Bottom bar ───────────────────────────────────────────────────────
  Widget _buildBottomBar(BuildContext context) {
    final player = context.watch<PlayerProvider>();
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        // Progress slider — full width, no horizontal padding
        SliderTheme(
          data: SliderThemeData(
            trackHeight: 3.5,
            activeTrackColor: Colors.white,
            inactiveTrackColor: Colors.white30,
            thumbColor: Colors.white,
            thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
            overlayShape: const RoundSliderOverlayShape(overlayRadius: 14),
            overlayColor: Colors.white24,
          ),
          child: Slider(
            value: player.progress.clamp(0.0, 1.0),
            onChanged: (v) {
              final ms = (v * player.duration.inMilliseconds).toInt();
              player.seekTo(Duration(milliseconds: ms));
            },
          ),
        ),
        // Time + volume + fullscreen row
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 8, 8),
          child: Row(
            children: [
              Text(
                player.position.toDisplay(),
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                ),
              ),
              const Text(
                '  /  ',
                style: TextStyle(color: Colors.white38, fontSize: 12),
              ),
              Text(
                player.duration.toDisplay(),
                style: const TextStyle(color: Colors.white54, fontSize: 12),
              ),
              const Spacer(),
              // Speed indicator
              if (player.speed != 1.0)
                Container(
                  margin: const EdgeInsets.only(right: 4),
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: Colors.white24,
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Text(
                    '${player.speed}x',
                    style: const TextStyle(color: Colors.white, fontSize: 11),
                  ),
                ),
              IconButton(
                icon: Icon(
                  player.isMuted
                      ? Icons.volume_off_rounded
                      : Icons.volume_up_rounded,
                  color: Colors.white,
                  size: 22,
                ),
                onPressed: player.toggleMute,
                visualDensity: VisualDensity.compact,
              ),
              IconButton(
                icon: Icon(
                  _isFullscreen
                      ? Icons.fullscreen_exit_rounded
                      : Icons.fullscreen_rounded,
                  color: Colors.white,
                  size: 22,
                ),
                onPressed: _toggleFullscreen,
                visualDensity: VisualDensity.compact,
              ),
            ],
          ),
        ),
      ],
    );
  }

  // ── Dialogs ──────────────────────────────────────────────────────────
  void _showSpeedDialog(BuildContext context) {
    final speeds = [0.25, 0.5, 0.75, 1.0, 1.25, 1.5, 1.75, 2.0, 3.0, 4.0];
    final player = context.read<PlayerProvider>();
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        backgroundColor: const Color(0xFF2A2A2A),
        title: const Text('Playback Speed',
            style: TextStyle(color: Colors.white)),
        content: SizedBox(
          width: 260,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: speeds.map((s) {
              final selected = (player.speed - s).abs() < 0.01;
              return ListTile(
                dense: true,
                title: Text('${s}x',
                    style: TextStyle(
                      color: selected ? Colors.blue : Colors.white,
                      fontWeight: selected
                          ? FontWeight.bold
                          : FontWeight.normal,
                    )),
                trailing: selected
                    ? const Icon(Icons.check_rounded,
                        color: Colors.blue, size: 18)
                    : null,
                onTap: () {
                  player.setSpeed(s);
                  Navigator.pop(context);
                },
              );
            }).toList(),
          ),
        ),
      ),
    );
  }

  void _showAspectDialog(BuildContext context) {
    final ratios = ['Fit', 'Fill', '16:9', '4:3', '21:9'];
    showDialog(
      context: context,
      builder: (_) => SimpleDialog(
        backgroundColor: const Color(0xFF2A2A2A),
        title: const Text('Aspect Ratio',
            style: TextStyle(color: Colors.white)),
        children: ratios
            .map((r) => SimpleDialogOption(
                  child: Text(r,
                      style: const TextStyle(color: Colors.white)),
                  onPressed: () => Navigator.pop(context),
                ))
            .toList(),
      ),
    );
  }

  void _showAudioTrackDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        backgroundColor: const Color(0xFF2A2A2A),
        title: const Text('Audio Track',
            style: TextStyle(color: Colors.white)),
        content: const Text(
          'Audio track switching requires media with multiple tracks.',
          style: TextStyle(color: Colors.white70),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }

  void _showDecoderDialog(BuildContext context) {
    final sp = context.read<SettingsProvider>();
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        backgroundColor: const Color(0xFF2A2A2A),
        title: const Text('Decoder', style: TextStyle(color: Colors.white)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: DecoderType.values.map((d) {
            final selected = sp.settings.decoder == d;
            return ListTile(
              dense: true,
              title: Text(d.name.toUpperCase(),
                  style: TextStyle(
                    color: selected ? Colors.blue : Colors.white,
                    fontWeight: selected ? FontWeight.bold : FontWeight.normal,
                  )),
              trailing: selected
                  ? const Icon(Icons.check_rounded,
                      color: Colors.blue, size: 18)
                  : null,
              onTap: () {
                sp.update(sp.settings.copyWith(decoder: d));
                Navigator.pop(context);
              },
            );
          }).toList(),
        ),
      ),
    );
  }
}

// ── Helper widgets ───────────────────────────────────────────────────────

class _CtrlBtn extends StatelessWidget {
  final IconData icon;
  final double size;
  final VoidCallback onTap;

  const _CtrlBtn({required this.icon, required this.size, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return IconButton(
      icon: Icon(icon, color: Colors.white, size: size),
      onPressed: onTap,
    );
  }
}

class _MenuRow extends StatelessWidget {
  final IconData icon;
  final String label;
  const _MenuRow({required this.icon, required this.label});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, color: Colors.white70, size: 20),
        const SizedBox(width: 12),
        Text(label, style: const TextStyle(color: Colors.white, fontSize: 14)),
      ],
    );
  }
}

extension on Duration {
  String toDisplay() {
    final h = inHours;
    final m = inMinutes.remainder(60);
    final s = inSeconds.remainder(60);
    if (h > 0) {
      return '${h.toString().padLeft(2, '0')}:${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
    }
    return '${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
  }
}
