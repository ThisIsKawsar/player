import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../providers/cast_controller.dart';
import '../providers/player_provider.dart';
import 'playora_ui.dart';

/// Player overlay (design 05). Empty areas are transparent to touches so the
/// gesture layer underneath keeps working while controls are visible.
class PlayerControls extends StatefulWidget {
  final bool isFullscreen;
  final VoidCallback onBack;
  final VoidCallback onLock;
  final VoidCallback onToggleRotate;
  final VoidCallback onToggleFullscreen;
  final VoidCallback onOpenMenu;
  final VoidCallback onOpenDisplay;
  final VoidCallback onOpenDecoder;
  final VoidCallback onOpenSpeed;
  final VoidCallback onOpenSubtitles;
  final VoidCallback onOpenAudio;
  final VoidCallback onOpenQuality;
  final VoidCallback onOpenCast;
  final VoidCallback onOpenChapters;
  final VoidCallback onInteraction;

  const PlayerControls({
    super.key,
    required this.isFullscreen,
    required this.onBack,
    required this.onLock,
    required this.onToggleRotate,
    required this.onToggleFullscreen,
    required this.onOpenMenu,
    required this.onOpenDisplay,
    required this.onOpenDecoder,
    required this.onOpenSpeed,
    required this.onOpenSubtitles,
    required this.onOpenAudio,
    required this.onOpenQuality,
    required this.onOpenCast,
    required this.onOpenChapters,
    required this.onInteraction,
  });

  @override
  State<PlayerControls> createState() => _PlayerControlsState();
}

class _PlayerControlsState extends State<PlayerControls> {
  double? _dragValue;

  @override
  Widget build(BuildContext context) {
    final player = context.watch<PlayerProvider>();
    return Listener(
      onPointerDown: (_) => widget.onInteraction(),
      child: Stack(
        fit: StackFit.expand,
        children: [
          const IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Color(0xB0000000),
                    Colors.transparent,
                    Colors.transparent,
                    Color(0xC0000000),
                  ],
                  stops: [0.0, 0.22, 0.68, 1.0],
                ),
              ),
            ),
          ),
          SafeArea(
            child: Column(
              children: [
                _topBar(player),
                Expanded(
                  child: Stack(
                    children: [
                      // Rotation toggle (left, like design)
                      Align(
                        alignment: const Alignment(-1, 0.45),
                        child: Padding(
                          padding: const EdgeInsets.only(left: 12),
                          child: _RoundButton(
                            icon: player.autoRotate
                                ? Icons.screen_rotation_rounded
                                : Icons.screen_lock_rotation_rounded,
                            tooltip: player.autoRotate
                                ? 'Lock rotation'
                                : 'Auto-rotate',
                            onTap: widget.onToggleRotate,
                          ),
                        ),
                      ),
                      if (player.sidePanel)
                        Align(
                          alignment: Alignment.centerRight,
                          child: Padding(
                            padding: const EdgeInsets.only(right: 12),
                            child: _sidePanel(player),
                          ),
                        ),
                    ],
                  ),
                ),
                _bottomBar(player),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _topBar(PlayerProvider player) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 4, 4, 0),
      child: Row(
        children: [
          IconButton(
            icon: const Icon(Icons.arrow_back_rounded, color: Colors.white),
            onPressed: widget.onBack,
          ),
          Expanded(
            child: Text(
              player.currentItem?.title ?? '',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 16,
                fontWeight: FontWeight.w600,
                shadows: [Shadow(blurRadius: 4)],
              ),
            ),
          ),
          const SizedBox(width: 8),
          if (player.qualities.isNotEmpty) ...[
            GestureDetector(
              onTap: widget.onOpenQuality,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  border: Border.all(color: Colors.white, width: 1.4),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  player.qualityLabel.toUpperCase(),
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
          ],
          GestureDetector(
            onTap: widget.onOpenDecoder,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                border: Border.all(color: Colors.white, width: 1.4),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                player.isHardwareDecoder ? 'HW' : 'SW',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 10,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ),
          if (player.isNetworkItem)
            IconButton(
              tooltip: 'Cast to TV',
              icon: Icon(
                context.watch<CastController>().isCasting
                    ? Icons.cast_connected_rounded
                    : Icons.cast_rounded,
                color: Colors.white,
                size: 22,
              ),
              onPressed: widget.onOpenCast,
            ),
          IconButton(
            tooltip: 'Display',
            icon: const Icon(
              Icons.desktop_windows_outlined,
              color: Colors.white,
              size: 22,
            ),
            onPressed: widget.onOpenDisplay,
          ),
          IconButton(
            tooltip: 'Player options',
            icon: const Icon(Icons.more_vert_rounded, color: Colors.white),
            onPressed: widget.onOpenMenu,
          ),
        ],
      ),
    );
  }

  Widget _sidePanel(PlayerProvider player) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.35),
        borderRadius: BorderRadius.circular(24),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _PanelButton(
            icon: Icons.speed_rounded,
            label: fmtSpeed(player.speed),
            onTap: widget.onOpenSpeed,
          ),
          _PanelButton(
            icon: Icons.closed_caption_outlined,
            label: player.subtitleActive ? 'On' : 'Subs',
            onTap: widget.onOpenSubtitles,
          ),
          _PanelButton(
            icon: Icons.audiotrack_rounded,
            label: player.audioDisabled ? 'Off' : 'Audio',
            onTap: widget.onOpenAudio,
          ),
        ],
      ),
    );
  }

  Widget _bottomBar(PlayerProvider player) {
    final accent = Theme.of(context).colorScheme.primary;
    final durMs = player.duration.inMilliseconds;
    final value = (_dragValue ?? player.progress).clamp(0.0, 1.0);
    final shownPos = _dragValue != null && durMs > 0
        ? Duration(milliseconds: (_dragValue! * durMs).round())
        : player.position;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SliderTheme(
            data: SliderThemeData(
              trackHeight: 3.5,
              activeTrackColor: accent,
              inactiveTrackColor: Colors.white30,
              thumbColor: Colors.white,
              thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 7),
              overlayShape: const RoundSliderOverlayShape(overlayRadius: 16),
              overlayColor: accent.withValues(alpha: 0.25),
              trackShape: const RoundedRectSliderTrackShape(),
            ),
            child: SizedBox(
              height: 28,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  Slider(
                    value: value,
                    onChanged: durMs <= 0
                        ? null
                        : (v) => setState(() => _dragValue = v),
                    onChangeEnd: durMs <= 0
                        ? null
                        : (v) {
                            player.seekTo(
                              Duration(milliseconds: (v * durMs).round()),
                            );
                            setState(() => _dragValue = null);
                          },
                  ),
                  if (player.chapters.length > 1 && durMs > 0)
                    Positioned.fill(
                      child: IgnorePointer(
                        child: CustomPaint(
                          painter: _ChapterTicks([
                            for (final c in player.chapters.skip(1))
                              c.start.inMilliseconds / durMs,
                          ]),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Row(
              children: [
                Text(fmtDuration(shownPos), style: _timeStyle),
                if (player.currentChapter != null)
                  Expanded(
                    child: GestureDetector(
                      onTap: widget.onOpenChapters,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        child: Text(
                          '• ${player.currentChapter!.title}  ›',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: _timeStyle,
                        ),
                      ),
                    ),
                  )
                else
                  const Spacer(),
                if (player.speed != 1.0)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: Text(fmtSpeed(player.speed), style: _timeStyle),
                  ),
                Text(fmtDuration(player.duration), style: _timeStyle),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              _iconBtn(Icons.lock_outline_rounded, widget.onLock, 'Lock'),
              _iconBtn(
                Icons.skip_previous_rounded,
                player.playPrevious,
                'Previous',
                size: 30,
              ),
              GestureDetector(
                onTap: player.playPause,
                child: Container(
                  width: 58,
                  height: 58,
                  decoration: const BoxDecoration(
                    color: Colors.white,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    player.isPlaying
                        ? Icons.pause_rounded
                        : Icons.play_arrow_rounded,
                    color: const Color(0xFF1A1A1A),
                    size: 32,
                  ),
                ),
              ),
              _iconBtn(
                Icons.skip_next_rounded,
                player.hasNext ? player.playNext : null,
                'Next',
                size: 30,
              ),
              _iconBtn(
                widget.isFullscreen
                    ? Icons.fullscreen_exit_rounded
                    : Icons.fullscreen_rounded,
                widget.onToggleFullscreen,
                'Fullscreen',
              ),
            ],
          ),
        ],
      ),
    );
  }

  static const _timeStyle = TextStyle(
    color: Colors.white,
    fontSize: 12,
    fontWeight: FontWeight.w500,
  );

  Widget _iconBtn(
    IconData icon,
    VoidCallback? onTap,
    String tooltip, {
    double size = 24,
  }) {
    return IconButton(
      tooltip: tooltip,
      onPressed: onTap,
      icon: Icon(
        icon,
        color: onTap == null ? Colors.white38 : Colors.white,
        size: size,
      ),
    );
  }
}

class _RoundButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;
  const _RoundButton({
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: Colors.black.withValues(alpha: 0.4),
        shape: const CircleBorder(),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Icon(icon, color: Colors.white, size: 20),
          ),
        ),
      ),
    );
  }
}

class _PanelButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  const _PanelButton({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 7, horizontal: 6),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: Colors.white, size: 20),
            const SizedBox(height: 2),
            Text(
              label,
              style: const TextStyle(color: Colors.white70, fontSize: 9),
            ),
          ],
        ),
      ),
    );
  }
}

/// Small gaps in the seek bar where chapters start.
class _ChapterTicks extends CustomPainter {
  final List<double> fractions;
  _ChapterTicks(this.fractions);

  @override
  void paint(Canvas canvas, Size size) {
    // Slider track is inset by the overlay radius (16) on each side.
    const inset = 16.0;
    final w = size.width - inset * 2;
    final paint = Paint()
      ..color = Colors.black
      ..strokeWidth = 2.5;
    for (final f in fractions) {
      if (f <= 0 || f >= 1) continue;
      final x = inset + w * f;
      canvas.drawLine(
        Offset(x, size.height / 2 - 2.5),
        Offset(x, size.height / 2 + 2.5),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_ChapterTicks old) => old.fractions != fractions;
}
