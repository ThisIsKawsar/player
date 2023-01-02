import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:media_kit_video/media_kit_video.dart';
import 'package:provider/provider.dart';
import 'package:screen_brightness/screen_brightness.dart';
import 'package:wakelock_plus/wakelock_plus.dart';
import '../models/media_item.dart';
import '../providers/player_provider.dart';
import '../providers/settings_provider.dart';
import '../utils/network_resolver.dart';
import '../utils/background_service.dart';
import '../widgets/player_controls.dart';
import '../widgets/player_gestures.dart';

class PlayerScreen extends StatefulWidget {
  final List<MediaItem> queue;
  final int startIndex;

  const PlayerScreen({
    super.key,
    required this.queue,
    this.startIndex = 0,
  });

  @override
  State<PlayerScreen> createState() => _PlayerScreenState();
}

class _PlayerScreenState extends State<PlayerScreen>
    with WidgetsBindingObserver {
  late PlayerProvider _playerProvider;
  VideoController? _videoController;

  // Controls visibility
  bool _showControls = true;
  Timer? _hideTimer;

  // Lock screen
  bool _isLocked = false;

  // Seek preview
  bool _showSeekPreview = false;
  double _seekPreviewMs = 0;
  double _seekStartMs = 0;
  double _totalDragDx = 0;

  // Brightness indicator (left)
  bool _showBrightnessBar = false;
  double _brightnessValue = 0.5;
  Timer? _brightnessTimer;

  // Volume indicator (right)
  bool _showVolumeBar = false;
  double _volumeValue = 0.7;
  Timer? _volumeTimer;

  // Stream resolving
  bool _isResolving = false;
  String _resolveStatus = '';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    final settings = context.read<SettingsProvider>().settings;
    if (!settings.screenOffAudio) WakelockPlus.enable();
    _initPlayer();
    _startHideTimer();
  }

  Future<void> _initPlayer() async {
    _playerProvider = context.read<PlayerProvider>();
    final settingsProvider = context.read<SettingsProvider>();
    _playerProvider.initPlayer();
    _videoController = VideoController(_playerProvider.player!);

    // Read initial brightness/volume
    _brightnessValue = _playerProvider.brightness;
    _volumeValue = _playerProvider.volume;

    final item = widget.queue[widget.startIndex];
    String playUrl = item.path;

    if (item.type == MediaType.network || item.isNetwork) {
      setState(() {
        _isResolving = true;
        _resolveStatus = 'Resolving stream...';
      });
      try {
        final resolved = await NetworkResolver.resolve(item.path);
        if (resolved != null) {
          playUrl = resolved.streamUrl;
          if (resolved.title != null) _resolveStatus = resolved.title!;
        }
      } catch (_) {
        _resolveStatus = 'Using direct URL';
      }
      if (mounted) setState(() => _isResolving = false);
    }

    final resolvedItem = playUrl != item.path
        ? MediaItem(
            id: item.id,
            title: item.title,
            path: playUrl,
            type: item.type,
          )
        : item;

    await _playerProvider.open(resolvedItem,
        queue: widget.queue, index: widget.startIndex);

    final settings = settingsProvider.settings;
    if (settings.rememberPosition) {
      final pos = await settingsProvider.getPosition(item.path);
      if (pos > 0) {
        await _playerProvider.seekTo(Duration(milliseconds: pos));
      }
    }

    if (settings.screenOffAudio || settings.backgroundPlay) {
      await BackgroundAudioService.start(item.title);
    }
  }

  void _startHideTimer() {
    _hideTimer?.cancel();
    _hideTimer = Timer(const Duration(seconds: 4), () {
      if (mounted) setState(() => _showControls = false);
    });
  }

  void _toggleControls() {
    setState(() => _showControls = !_showControls);
    if (_showControls) _startHideTimer();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final settings = context.read<SettingsProvider>().settings;
    if (state == AppLifecycleState.paused) {
      if (settings.screenOffAudio) {
        _savePosition();
        return;
      }
      if (!settings.backgroundPlay) _playerProvider.playPause();
      _savePosition();
    }
    if (state == AppLifecycleState.resumed) {
      if (!settings.screenOffAudio) WakelockPlus.enable();
    }
  }

  void _savePosition() {
    final item = _playerProvider.currentItem;
    if (item != null) {
      context.read<SettingsProvider>().savePosition(
            item.path,
            _playerProvider.position.inMilliseconds,
          );
    }
  }

  @override
  void dispose() {
    _hideTimer?.cancel();
    _brightnessTimer?.cancel();
    _volumeTimer?.cancel();
    WakelockPlus.disable();
    BackgroundAudioService.stop();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
    _savePosition();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  // ── Gesture handlers ─────────────────────────────────────────────────

  void _adjustBrightness(double delta) {
    final newVal = (_playerProvider.brightness + delta).clamp(0.0, 1.0);
    _playerProvider.setBrightness(newVal);
    try {
      ScreenBrightness().setScreenBrightness(newVal);
    } catch (_) {}
    _brightnessTimer?.cancel();
    setState(() {
      _brightnessValue = newVal;
      _showBrightnessBar = true;
    });
    _brightnessTimer = Timer(const Duration(seconds: 2), () {
      if (mounted) setState(() => _showBrightnessBar = false);
    });
  }

  void _adjustVolume(double delta) {
    final newVal = (_playerProvider.volume + delta).clamp(0.0, 1.0);
    _playerProvider.setVolume(newVal);
    _volumeTimer?.cancel();
    setState(() {
      _volumeValue = newVal;
      _showVolumeBar = true;
    });
    _volumeTimer = Timer(const Duration(seconds: 2), () {
      if (mounted) setState(() => _showVolumeBar = false);
    });
  }

  void _onSeekDragStart() {
    _seekStartMs = _playerProvider.position.inMilliseconds.toDouble();
    _totalDragDx = 0;
  }

  void _handleSeekDrag(double dx) {
    _totalDragDx += dx;
    final screenWidth = MediaQuery.sizeOf(context).width;
    final durationMs = _playerProvider.duration.inMilliseconds;
    if (durationMs == 0) return;
    // Full screen width swipe = 15% of total duration
    final seekRange = durationMs * 0.15;
    final seekOffset = (_totalDragDx / screenWidth) * seekRange;
    final newPos = (_seekStartMs + seekOffset).clamp(0.0, durationMs.toDouble());
    setState(() {
      _seekPreviewMs = newPos;
      _showSeekPreview = true;
    });
    // Reset hide timer while seeking
    _startHideTimer();
  }

  void _commitSeekDrag() {
    if (_showSeekPreview) {
      _playerProvider.seekTo(Duration(milliseconds: _seekPreviewMs.toInt()));
      setState(() => _showSeekPreview = false);
    }
  }

  // ── Build ─────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        children: [
          // Video
          if (_videoController != null)
            SizedBox.expand(child: Video(controller: _videoController!))
          else
            const Center(child: CircularProgressIndicator(color: Colors.white)),

          // Resolving overlay
          if (_isResolving)
            Container(
              color: Colors.black87,
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const CircularProgressIndicator(color: Colors.white),
                    const SizedBox(height: 16),
                    Text(_resolveStatus,
                        style: const TextStyle(color: Colors.white70)),
                  ],
                ),
              ),
            ),

          // Gesture handler (full screen, always present)
          if (!_isResolving)
            PlayerGestures(
              isLocked: _isLocked,
              onTap: _toggleControls,
              onDoubleTapLeft: () =>
                  _playerProvider.seekRelative(const Duration(seconds: -10)),
              onDoubleTapRight: () =>
                  _playerProvider.seekRelative(const Duration(seconds: 10)),
              onVerticalDragLeft: _adjustBrightness,
              onVerticalDragRight: _adjustVolume,
              onHorizontalDragStart: _onSeekDragStart,
              onHorizontalDrag: _handleSeekDrag,
              onHorizontalDragEnd: _commitSeekDrag,
            ),

          // Controls overlay
          if (_showControls && !_isLocked && !_isResolving)
            Positioned.fill(
              child: PlayerControls(
                onToggleControls: _toggleControls,
                onLock: () => setState(() => _isLocked = true),
                onPickSubtitle: _pickSubtitle,
                onPickFile: _pickNextFile,
              ),
            ),

          // Lock overlay — only unlock button visible
          if (_isLocked)
            Positioned(
              right: 16,
              top: MediaQuery.sizeOf(context).height / 2 - 24,
              child: GestureDetector(
                onTap: () => setState(() => _isLocked = false),
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.black54,
                    borderRadius: BorderRadius.circular(30),
                    border: Border.all(color: Colors.white30),
                  ),
                  child: const Icon(Icons.lock_rounded,
                      color: Colors.white, size: 24),
                ),
              ),
            ),

          // Brightness indicator bar (left side)
          if (_showBrightnessBar)
            Positioned(
              left: 20,
              top: 80,
              bottom: 80,
              child: _VerticalBar(
                value: _brightnessValue,
                icon: Icons.brightness_medium_rounded,
                color: Colors.amber,
              ),
            ),

          // Volume indicator bar (right side)
          if (_showVolumeBar)
            Positioned(
              right: 20,
              top: 80,
              bottom: 80,
              child: _VerticalBar(
                value: _volumeValue,
                icon: _volumeValue < 0.01
                    ? Icons.volume_off_rounded
                    : _volumeValue < 0.5
                        ? Icons.volume_down_rounded
                        : Icons.volume_up_rounded,
                color: Colors.lightBlueAccent,
              ),
            ),

          // Seek preview (center)
          if (_showSeekPreview)
            Center(
              child: _SeekPreview(
                previewMs: _seekPreviewMs,
                startMs: _seekStartMs,
                durationMs:
                    _playerProvider.duration.inMilliseconds.toDouble(),
              ),
            ),

          // Buffering indicator
          Consumer<PlayerProvider>(
            builder: (_, p, __) => p.isBuffering && p.error == null
                ? const Center(
                    child: CircularProgressIndicator(
                        color: Colors.white70, strokeWidth: 3))
                : const SizedBox.shrink(),
          ),

          // Error overlay
          Consumer<PlayerProvider>(
            builder: (_, p, __) {
              if (p.error == null) return const SizedBox.shrink();
              return Center(
                child: Container(
                  margin: const EdgeInsets.all(24),
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: Colors.black87,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: Colors.red.withOpacity(0.4)),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.error_outline_rounded,
                          color: Colors.redAccent, size: 48),
                      const SizedBox(height: 12),
                      const Text('Playback Error',
                          style: TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                              fontSize: 16)),
                      const SizedBox(height: 8),
                      Text(
                        p.error!.length > 120
                            ? '${p.error!.substring(0, 120)}...'
                            : p.error!,
                        style: const TextStyle(
                            color: Colors.white60, fontSize: 12),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 16),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          TextButton(
                            onPressed: () => p.clearError(),
                            child: const Text('Dismiss',
                                style: TextStyle(color: Colors.white70)),
                          ),
                          const SizedBox(width: 8),
                          FilledButton.icon(
                            onPressed: () async {
                              p.clearError();
                              p.initPlayer(hardware: false);
                              final item = widget.queue[widget.startIndex];
                              await p.open(item,
                                  queue: widget.queue,
                                  index: widget.startIndex);
                            },
                            icon: const Icon(Icons.refresh_rounded, size: 16),
                            label: const Text('Retry (SW)'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ],
      ),
    );
  }

  Future<void> _pickSubtitle() async {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
          content: Text('Long-press a subtitle file to load it')),
    );
  }

  Future<void> _pickNextFile() async {}
}

// ── Indicator widgets ────────────────────────────────────────────────────

class _VerticalBar extends StatelessWidget {
  final double value; // 0-1
  final IconData icon;
  final Color color;

  const _VerticalBar({
    required this.value,
    required this.icon,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 40,
      decoration: BoxDecoration(
        color: Colors.black.withOpacity(0.6),
        borderRadius: BorderRadius.circular(20),
      ),
      padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: color, size: 18),
          const SizedBox(height: 6),
          Expanded(
            child: LayoutBuilder(builder: (_, constraints) {
              final totalH = constraints.maxHeight;
              final fillH = (totalH * value.clamp(0.0, 1.0));
              return ClipRRect(
                borderRadius: BorderRadius.circular(3),
                child: Stack(
                  alignment: Alignment.bottomCenter,
                  children: [
                    Container(
                      width: 6,
                      height: totalH,
                      color: Colors.white24,
                    ),
                    Container(
                      width: 6,
                      height: fillH,
                      color: color,
                    ),
                  ],
                ),
              );
            }),
          ),
          const SizedBox(height: 4),
          Text(
            '${(value * 100).round()}%',
            style: TextStyle(color: color, fontSize: 9, fontWeight: FontWeight.bold),
          ),
        ],
      ),
    );
  }
}

class _SeekPreview extends StatelessWidget {
  final double previewMs;
  final double startMs;
  final double durationMs;

  const _SeekPreview({
    required this.previewMs,
    required this.startMs,
    required this.durationMs,
  });

  String _fmt(double ms) {
    final d = Duration(milliseconds: ms.toInt());
    final h = d.inHours;
    final m = d.inMinutes.remainder(60);
    final s = d.inSeconds.remainder(60);
    if (h > 0) {
      return '${h.toString().padLeft(2, '0')}:${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
    }
    return '${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final delta = previewMs - startMs;
    final isForward = delta >= 0;
    final absDeltaStr = _fmt(delta.abs());
    final previewStr = _fmt(previewMs);
    final totalStr = _fmt(durationMs);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
      decoration: BoxDecoration(
        color: Colors.black.withOpacity(0.75),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                isForward
                    ? Icons.fast_forward_rounded
                    : Icons.fast_rewind_rounded,
                color: Colors.white,
                size: 20,
              ),
              const SizedBox(width: 8),
              Text(
                '${isForward ? '+' : '-'}$absDeltaStr',
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            '$previewStr / $totalStr',
            style: const TextStyle(color: Colors.white70, fontSize: 13),
          ),
        ],
      ),
    );
  }
}
