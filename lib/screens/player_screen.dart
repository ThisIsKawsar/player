import 'dart:async';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:media_kit_video/media_kit_video.dart';
import 'package:provider/provider.dart';
import 'package:screen_brightness/screen_brightness.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:cached_network_image/cached_network_image.dart';

import '../models/media_item.dart';
import '../providers/cast_controller.dart';
import '../providers/library_provider.dart';
import '../providers/player_provider.dart';
import '../providers/resume_store.dart';
import '../utils/network_resolver.dart';
import '../providers/settings_provider.dart';
import '../widgets/player_controls.dart';
import '../widgets/network_player_sheets.dart';
import '../widgets/player_gestures.dart';
import '../widgets/playora_player_sheets.dart';
import '../widgets/playora_ui.dart';

class PlayerScreen extends StatefulWidget {
  final List<MediaItem> queue;
  final int startIndex;

  const PlayerScreen({super.key, required this.queue, this.startIndex = 0});

  @override
  State<PlayerScreen> createState() => _PlayerScreenState();
}

enum _OrientationOverride { landscape, portrait }

/// How the device is physically held, from the native sensor listener.
enum _Pose { portrait, landscapeLeft, landscapeRight }

class _PlayerScreenState extends State<PlayerScreen> {
  late final PlayerProvider _player;

  // Controls
  bool _showControls = true;
  Timer? _hideTimer;

  // Lock
  bool _isLocked = false;
  bool _showUnlock = false;
  Timer? _unlockTimer;

  // Orientation
  static const _poseChannel = EventChannel('playora/device_orientation');
  static const _displayChannel = MethodChannel('playora/display');
  bool? _appliedFillNotch;
  _OrientationOverride? _override;
  bool? _appliedAutoRotate;
  _Pose? _pose;
  StreamSubscription<dynamic>? _poseSub;
  List<DeviceOrientation>? _appliedOrientations;

  // Seek drag
  bool _seeking = false;
  double _seekStartMs = 0;
  double _seekPreviewMs = 0;
  double _dragDx = 0;

  // Brightness / volume / speed indicators
  double _brightness = 0.5;
  bool _brightnessChanged = false;
  bool _showBrightness = false;
  bool _showVolume = false;
  Timer? _indicatorTimer;

  // Pinch zoom & pan
  double _pinchScale = 1.0;
  double _pinchBase = 1.0;
  Offset _pan = Offset.zero;
  VideoZoom? _lastZoomMode;

  // Track changes
  String? _lastItemPath;

  /// The YouTube link the "Open in YouTube?" dialog was last shown for.
  String? _youTubePromptedFor;
  Timer? _subSuggestTimer;

  @override
  void initState() {
    super.initState();
    _player = context.read<PlayerProvider>();
    _player.addListener(_onPlayerChanged);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    _initBrightness();
    _startHideTimer();
    if (defaultTargetPlatform == TargetPlatform.android) {
      _poseSub = _poseChannel.receiveBroadcastStream().listen(
        _onPose,
        onError: (_) {},
      );
    }
    WidgetsBinding.instance.addPostFrameCallback((_) => _start());
  }

  Future<void> _start() async {
    if (!mounted || widget.queue.isEmpty) return;
    final sp = context.read<SettingsProvider>();
    final index = widget.startIndex.clamp(0, widget.queue.length - 1);
    final item = widget.queue[index];

    Future<void>? opening;
    if (_player.isCurrent(item)) {
      // Coming back from the mini player: keep playing, don't reload.
      _player.adoptQueue(widget.queue, index, sp.settings);
      if (!_player.isPlaying) _player.play();
    } else {
      opening = _player.startSession(widget.queue, index, sp.settings);
    }
    _applyOrientation();

    if (!sp.gestureGuideSeen) {
      sp.markGestureGuideSeen();
      if (mounted) await showGestureGuide(context);
    }
    await opening;
  }

  Future<void> _initBrightness() async {
    try {
      _brightness = await ScreenBrightness().current;
    } catch (_) {}
  }

  void _onPlayerChanged() {
    if (!mounted) return;
    final item = _player.currentItem;
    if (item != null && item.path != _lastItemPath) {
      _lastItemPath = item.path;
      context.read<LibraryProvider>().addToRecent(item);
      _subSuggestTimer?.cancel();
      _subSuggestTimer = null;
      _resetPinch();
    }
    if (_appliedAutoRotate != _player.autoRotate) {
      _override = null;
      _applyOrientation();
    }
    if (_lastZoomMode != _player.zoom) {
      _lastZoomMode = _player.zoom;
      _resetPinch();
    }
    // A YouTube link failed: ask once per video whether to open it in
    // YouTube instead.
    final failed = _player.currentItem;
    if (failed != null &&
        _player.error != null &&
        NetworkResolver.isYouTube(failed.path) &&
        _youTubePromptedFor != failed.path) {
      _youTubePromptedFor = failed.path;
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => _confirmOpenInYouTube(failed.path),
      );
    }
    if (_player.noSubtitlesFound && _subSuggestTimer == null) {
      _subSuggestTimer = Timer(const Duration(seconds: 8), () {
        _player.dismissSubtitleSuggestion();
      });
    }
  }

  void _resetPinch() {
    if (_pinchScale == 1.0 && _pan == Offset.zero) return;
    setState(() {
      _pinchScale = 1.0;
      _pan = Offset.zero;
    });
  }

  // ── Orientation ──────────────────────────────────────────────────────
  void _onPose(dynamic event) {
    final pose = _Pose.values.where((p) => p.name == event).firstOrNull;
    if (pose == null || pose == _pose) return;
    _pose = pose;
    _applyOrientation();
  }

  static DeviceOrientation _toDevice(_Pose p) => switch (p) {
    _Pose.portrait => DeviceOrientation.portraitUp,
    _Pose.landscapeLeft => DeviceOrientation.landscapeLeft,
    _Pose.landscapeRight => DeviceOrientation.landscapeRight,
  };

  void _applyOrientation() {
    if (!mounted) return;
    _appliedAutoRotate = _player.autoRotate;
    const landscape = [
      DeviceOrientation.landscapeLeft,
      DeviceOrientation.landscapeRight,
    ];
    const portrait = [DeviceOrientation.portraitUp];
    final pose = _pose;
    final poseIsLandscape = pose != null && pose != _Pose.portrait;

    final List<DeviceOrientation> target;
    if (_player.autoRotate) {
      // A manual portrait/landscape switch holds only until the device is
      // physically turned to match it; from then on the sensor drives
      // rotation again (portrait <-> landscape and landscape flips).
      if (pose != null &&
          _override != null &&
          poseIsLandscape == (_override == _OrientationOverride.landscape)) {
        _override = null;
      }
      target = switch (_override) {
        _OrientationOverride.landscape =>
          poseIsLandscape ? [_toDevice(pose)] : landscape,
        _OrientationOverride.portrait => portrait,
        null => pose == null ? [...portrait, ...landscape] : [_toDevice(pose)],
      };
    } else {
      // Rotation locked: stay in the chosen / current orientation.
      final isLandscape =
          MediaQuery.orientationOf(context) == Orientation.landscape;
      target = switch (_override) {
        _OrientationOverride.landscape => landscape,
        _OrientationOverride.portrait => portrait,
        null => isLandscape ? landscape : portrait,
      };
    }
    if (listEquals(_appliedOrientations, target)) return;
    _appliedOrientations = target;
    SystemChrome.setPreferredOrientations(target);
  }

  /// Lets the window draw beside the camera cutout (Android 9–14; newer
  /// versions always do, and the padding in [build] keeps the video out
  /// of it when the setting is off).
  void _applyNotch(bool fill) {
    if (_appliedFillNotch == fill) return;
    _appliedFillNotch = fill;
    if (defaultTargetPlatform != TargetPlatform.android) return;
    _displayChannel
        .invokeMethod('setCutoutMode', {'fill': fill})
        .catchError((_) {});
  }

  void _toggleFullscreen() {
    final isLandscape =
        MediaQuery.orientationOf(context) == Orientation.landscape;
    _override = isLandscape
        ? _OrientationOverride.portrait
        : _OrientationOverride.landscape;
    _applyOrientation();
  }

  void _toggleRotate() {
    _override = null;
    _player.setAutoRotate(!_player.autoRotate);
    _showToast(_player.autoRotate ? 'Auto-rotate on' : 'Rotation locked');
  }

  // ── Controls visibility ──────────────────────────────────────────────
  void _startHideTimer() {
    _hideTimer?.cancel();
    _hideTimer = Timer(const Duration(seconds: 4), () {
      if (!mounted) return;
      if (!_player.isPlaying) {
        _startHideTimer(); // keep controls up while paused
        return;
      }
      setState(() => _showControls = false);
    });
  }

  void _onTap() {
    if (_isLocked) {
      _flashUnlock();
      return;
    }
    setState(() => _showControls = !_showControls);
    if (_showControls) _startHideTimer();
  }

  void _lock() {
    setState(() {
      _isLocked = true;
      _showControls = false;
    });
    _flashUnlock();
  }

  void _unlock() {
    _unlockTimer?.cancel();
    setState(() {
      _isLocked = false;
      _showUnlock = false;
      _showControls = true;
    });
    _startHideTimer();
  }

  void _flashUnlock() {
    _unlockTimer?.cancel();
    setState(() => _showUnlock = true);
    _unlockTimer = Timer(const Duration(seconds: 3), () {
      if (mounted) setState(() => _showUnlock = false);
    });
  }

  void _showToast(String text) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(text),
          duration: const Duration(milliseconds: 1200),
        ),
      );
  }

  // ── Gesture handlers ─────────────────────────────────────────────────
  /// Brightness / volume bar height: the landscape size in both
  /// orientations (instead of stretching over the whole portrait screen).
  double _indicatorHeight(BuildContext context) {
    final shortest = MediaQuery.sizeOf(context).shortestSide;
    return (shortest - 180).clamp(120.0, 220.0);
  }

  void _flashIndicator(void Function() show) {
    _indicatorTimer?.cancel();
    setState(show);
    _indicatorTimer = Timer(const Duration(milliseconds: 1200), () {
      if (mounted) {
        setState(() {
          _showBrightness = false;
          _showVolume = false;
        });
      }
    });
  }

  Future<void> _adjustBrightness(double delta) async {
    _brightness = (_brightness + delta).clamp(0.0, 1.0);
    _brightnessChanged = true;
    _flashIndicator(() => _showBrightness = true);
    try {
      await ScreenBrightness().setScreenBrightness(_brightness);
    } catch (_) {}
  }

  void _adjustVolume(double delta) {
    _player.setVolume(_player.volume + delta);
    _flashIndicator(() => _showVolume = true);
  }

  void _onSeekStart() {
    _seekStartMs = _player.position.inMilliseconds.toDouble();
    _dragDx = 0;
  }

  void _onSeekDelta(double dx) {
    final durationMs = _player.duration.inMilliseconds;
    if (durationMs <= 0) return;
    _dragDx += dx;
    final width = MediaQuery.sizeOf(context).width;
    // Full-width swipe covers 25% of the video, between 30 s and 3 min.
    final range = (durationMs * 0.25).clamp(30000.0, 180000.0);
    final target = (_seekStartMs + _dragDx / width * range).clamp(
      0.0,
      durationMs * 1.0,
    );
    setState(() {
      _seekPreviewMs = target;
      _seeking = true;
    });
  }

  void _onSeekEnd() {
    if (!_seeking) return;
    _player.seekTo(Duration(milliseconds: _seekPreviewMs.round()));
    setState(() => _seeking = false);
  }

  void _onZoomStart() => _pinchBase = _pinchScale;

  void _onZoomUpdate(double scale, Offset focalDelta) {
    final size = MediaQuery.sizeOf(context);
    final next = (_pinchBase * scale).clamp(1.0, 4.0);
    var pan = next <= 1.0 ? Offset.zero : _pan + focalDelta;
    final maxX = size.width * (next - 1) / 2;
    final maxY = size.height * (next - 1) / 2;
    pan = Offset(pan.dx.clamp(-maxX, maxX), pan.dy.clamp(-maxY, maxY));
    setState(() {
      _pinchScale = next;
      _pan = pan;
    });
  }

  // ── Actions ──────────────────────────────────────────────────────────
  Future<void> _openFile() async {
    final settings = context.read<SettingsProvider>().settings;
    final lib = context.read<LibraryProvider>();
    try {
      final res = await FilePicker.platform.pickFiles(type: FileType.video);
      final path = res?.files.single.path;
      if (path == null) return;
      final item = lib.addSingleFile(path);
      if (item == null) return;
      await _player.startSession([item], 0, settings);
    } catch (e) {
      if (mounted) _showToast('Could not open file: $e');
    }
  }

  @override
  void dispose() {
    _player.removeListener(_onPlayerChanged);
    _poseSub?.cancel();
    _hideTimer?.cancel();
    _unlockTimer?.cancel();
    _indicatorTimer?.cancel();
    _subSuggestTimer?.cancel();
    _player.endHoldSpeed();
    _player.saveProgress();
    if (_brightnessChanged) {
      ScreenBrightness().resetScreenBrightness().catchError((_) {});
    }
    if (_appliedFillNotch == true &&
        defaultTargetPlatform == TargetPlatform.android) {
      _displayChannel
          .invokeMethod('setCutoutMode', {'fill': false})
          .catchError((_) {});
    }
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);
    super.dispose();
  }

  static BoxFit _fitFor(VideoZoom z) => switch (z) {
    VideoZoom.fit => BoxFit.contain,
    VideoZoom.crop => BoxFit.cover,
    VideoZoom.stretch => BoxFit.fill,
    VideoZoom.original => BoxFit.none,
  };

  // ── Build ────────────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsProvider>().settings;
    final isLandscape =
        MediaQuery.orientationOf(context) == Orientation.landscape;
    _applyNotch(settings.fillNotch);
    final notchPadding = settings.fillNotch
        ? EdgeInsets.zero
        : MediaQuery.viewPaddingOf(context);

    return PopScope(
      canPop: !_isLocked,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _flashUnlock();
      },
      child: Scaffold(
        backgroundColor: Colors.black,
        body: Stack(
          fit: StackFit.expand,
          children: [
            // Video
            Selector<
              PlayerProvider,
              (VideoController?, VideoZoom, VideoAspect)
            >(
              selector: (_, p) => (p.videoController, p.zoom, p.aspect),
              builder: (_, v, __) {
                final controller = v.$1;
                if (controller == null) {
                  return const Center(
                    child: CircularProgressIndicator(color: Colors.white),
                  );
                }
                return Padding(
                  padding: notchPadding,
                  child: ClipRect(
                    child: Transform.translate(
                      offset: _pan,
                      child: Transform.scale(
                        scale: _pinchScale,
                        child: Video(
                          controller: controller,
                          controls: NoVideoControls,
                          fit: _fitFor(v.$2),
                          aspectRatio: v.$3.ratio,
                          fill: Colors.black,
                          pauseUponEnteringBackgroundMode: false,
                          resumeUponEnteringForegroundMode: false,
                          subtitleViewConfiguration: SubtitleViewConfiguration(
                            style: TextStyle(
                              height: 1.4,
                              fontSize: settings.subtitleSize.fontSize,
                              fontWeight: settings.subtitleBold
                                  ? FontWeight.w700
                                  : FontWeight.w500,
                              color: Colors.white,
                              backgroundColor: const Color(0xAA000000),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),

            // Gestures
            PlayerGestures(
              isLocked: _isLocked,
              seekSeconds: settings.seekDuration,
              brightnessEnabled: settings.gestureBrightness,
              volumeEnabled: settings.gestureVolume,
              seekEnabled: settings.gestureSeek,
              zoomEnabled: settings.gestureZoom,
              holdEnabled: settings.holdFor2x,
              doubleTapEnabled: settings.doubleTapSeek,
              onTap: _onTap,
              onDoubleTapLeft: () => _player.seekRelative(
                Duration(seconds: -settings.seekDuration),
              ),
              onDoubleTapRight: () => _player.seekRelative(
                Duration(seconds: settings.seekDuration),
              ),
              onBrightnessDelta: _adjustBrightness,
              onVolumeDelta: _adjustVolume,
              onSeekStart: _onSeekStart,
              onSeekDelta: _onSeekDelta,
              onSeekEnd: _onSeekEnd,
              onZoomStart: _onZoomStart,
              onZoomUpdate: _onZoomUpdate,
              onHoldStart: _player.startHoldSpeed,
              onHoldEnd: _player.endHoldSpeed,
            ),

            // Resolving / buffering / error / hold-2x / subtitle suggestion
            Consumer<PlayerProvider>(
              builder: (_, p, __) => Stack(
                fit: StackFit.expand,
                children: [
                  if (p.isResolving)
                    Container(
                      color: Colors.black87,
                      child: Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const CircularProgressIndicator(
                              color: Colors.white,
                            ),
                            const SizedBox(height: 16),
                            Text(
                              p.resolveStatus,
                              style: const TextStyle(color: Colors.white70),
                            ),
                          ],
                        ),
                      ),
                    )
                  else if (p.isBuffering && p.error == null)
                    const IgnorePointer(
                      child: Center(
                        child: CircularProgressIndicator(
                          color: Colors.white70,
                          strokeWidth: 3,
                        ),
                      ),
                    ),
                  if (p.isHoldingSpeed)
                    const Positioned(
                      top: 56,
                      left: 0,
                      right: 0,
                      child: IgnorePointer(
                        child: Center(child: _Pill(text: '2x  ▶▶')),
                      ),
                    ),
                  if (p.audioOnly && !p.isResolving)
                    IgnorePointer(
                      child: _AudioOnlyArt(
                        thumbnailUrl: p.resolvedStream?.thumbnailUrl,
                        title: p.currentItem?.title ?? '',
                      ),
                    ),
                  if (p.skipNotice != null)
                    Positioned(
                      top: 56,
                      left: 0,
                      right: 0,
                      child: IgnorePointer(
                        child: Center(
                          child: _SkipNotice(
                            key: ValueKey(p.skipNoticeId),
                            text: p.skipNotice!,
                          ),
                        ),
                      ),
                    ),
                  if (p.noSubtitlesFound && !_isLocked)
                    Positioned(
                      left: 16,
                      right: 16,
                      bottom: isLandscape ? 120 : 170,
                      child: Center(child: _subtitleSuggestion(p)),
                    ),
                  if (p.error != null) _errorCard(p),
                ],
              ),
            ),

            // Casting to a TV
            Consumer<CastController>(
              builder: (_, cast, __) => !cast.isCasting
                  ? const SizedBox.shrink()
                  : IgnorePointer(
                      child: Container(
                        color: Colors.black.withValues(alpha: 0.88),
                        child: Center(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                Icons.cast_connected_rounded,
                                color: Colors.white,
                                size: 54,
                              ),
                              const SizedBox(height: 12),
                              Text(
                                cast.starting
                                    ? 'Connecting to ${cast.device?.name}…'
                                    : 'Playing on ${cast.device?.name}',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 16,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const SizedBox(height: 4),
                              const Text(
                                'Tap the cast button for the remote',
                                style: TextStyle(
                                  color: Colors.white60,
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
            ),

            // Indicators
            if (_showBrightness)
              Positioned(
                left: 24,
                top: 0,
                bottom: 0,
                child: IgnorePointer(
                  child: Center(
                    child: SizedBox(
                      height: _indicatorHeight(context),
                      child: _VerticalBar(
                        value: _brightness,
                        icon: Icons.wb_sunny_rounded,
                      ),
                    ),
                  ),
                ),
              ),
            if (_showVolume)
              Positioned(
                right: 24,
                top: 0,
                bottom: 0,
                child: IgnorePointer(
                  child: Center(
                    child: SizedBox(
                      height: _indicatorHeight(context),
                      child: Selector<PlayerProvider, double>(
                        selector: (_, p) => p.volume,
                        builder: (_, vol, __) => _VerticalBar(
                          value: vol,
                          icon: vol < 0.01
                              ? Icons.volume_off_rounded
                              : vol < 0.5
                              ? Icons.volume_down_rounded
                              : Icons.volume_up_rounded,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            if (_seeking)
              IgnorePointer(
                child: Center(
                  child: _SeekPreview(
                    previewMs: _seekPreviewMs,
                    startMs: _seekStartMs,
                    durationMs: _player.duration.inMilliseconds.toDouble(),
                  ),
                ),
              ),

            // Controls
            if (_showControls && !_isLocked)
              PlayerControls(
                isFullscreen: isLandscape,
                onBack: () => Navigator.maybePop(context),
                onLock: _lock,
                onToggleRotate: _toggleRotate,
                onToggleFullscreen: _toggleFullscreen,
                onOpenMenu: () =>
                    showPlayerOptionsSheet(context, onOpenFile: _openFile),
                onOpenDisplay: () => showDisplaySheet(context),
                onOpenDecoder: () => showAudioDecoderSheet(context),
                onOpenSpeed: () => showSpeedSheet(context),
                onOpenSubtitles: () => showSubtitlesSheet(context),
                onOpenAudio: () => showAudioDecoderSheet(context),
                onOpenQuality: () => showQualitySheet(context),
                onOpenCast: () => showCastSheet(context),
                onOpenChapters: () => showChaptersSheet(context),
                onInteraction: _startHideTimer,
              ),

            // Unlock button
            if (_isLocked && _showUnlock)
              Positioned(
                left: 24,
                bottom: 32,
                child: SafeArea(
                  child: Material(
                    color: Colors.black54,
                    shape: const CircleBorder(
                      side: BorderSide(color: Colors.white30),
                    ),
                    child: InkWell(
                      customBorder: const CircleBorder(),
                      onTap: _unlock,
                      child: const Padding(
                        padding: EdgeInsets.all(14),
                        child: Icon(
                          Icons.lock_rounded,
                          color: Colors.white,
                          size: 24,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _subtitleSuggestion(PlayerProvider p) {
    return Material(
      color: Colors.black.withValues(alpha: 0.75),
      borderRadius: BorderRadius.circular(24),
      child: Padding(
        padding: const EdgeInsets.only(left: 14),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.closed_caption_off_outlined,
              color: Colors.white70,
              size: 18,
            ),
            const SizedBox(width: 8),
            const Text(
              'No subtitles',
              style: TextStyle(color: Colors.white, fontSize: 13),
            ),
            TextButton(
              onPressed: () {
                p.dismissSubtitleSuggestion();
                searchSubtitlesOnline(context, p);
              },
              child: const Text('Search online'),
            ),
            IconButton(
              visualDensity: VisualDensity.compact,
              icon: const Icon(
                Icons.close_rounded,
                color: Colors.white54,
                size: 18,
              ),
              onPressed: p.dismissSubtitleSuggestion,
            ),
          ],
        ),
      ),
    );
  }

  /// Asks whether to open the YouTube video at [path] in YouTube, since it
  /// can't be played here. Declining leaves the error card, which keeps its
  /// "Open in YouTube" button.
  Future<void> _confirmOpenInYouTube(String path) async {
    if (!mounted) return;
    final open = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        icon: const Icon(Icons.smart_display_rounded, color: Colors.redAccent),
        title: const Text("Can't play this video"),
        content: const Text(
          'This YouTube video could not be played here. '
          'Do you want to open it in YouTube?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton.icon(
            onPressed: () => Navigator.pop(ctx, true),
            icon: const Icon(Icons.open_in_new_rounded, size: 18),
            label: const Text('Open in YouTube'),
          ),
        ],
      ),
    );
    // Skip if the user moved on to another video while the dialog was open.
    if (open == true && mounted && _player.currentItem?.path == path) {
      await _openInYouTube();
    }
  }

  /// A YouTube video Playora can't play: hand it to the YouTube app (or
  /// the browser when it isn't installed), at the point the user reached,
  /// and close the player.
  Future<void> _openInYouTube() async {
    final item = _player.currentItem;
    if (!mounted || item == null) return;
    final at = context.read<ResumeStore>().position(item.path);
    final id = NetworkResolver.youTubeVideoId(item.path);
    final uri = id == null
        ? Uri.parse(item.path)
        : Uri.https('www.youtube.com', '/watch', {
            'v': id,
            if (at.inSeconds > 5) 't': '${at.inSeconds}s',
          });
    bool opened = false;
    try {
      opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {}
    if (!opened || !mounted) return; // error card keeps its button
    await _player.stop();
    if (mounted) Navigator.maybePop(context);
  }

  Widget _errorCard(PlayerProvider p) {
    final err = p.error!;
    return Center(
      child: Container(
        margin: const EdgeInsets.all(24),
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: Colors.black87,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: Colors.red.withValues(alpha: 0.4)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.error_outline_rounded,
              color: Colors.redAccent,
              size: 48,
            ),
            const SizedBox(height: 12),
            const Text(
              'Playback error',
              style: TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.bold,
                fontSize: 16,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              err.length > 160 ? '${err.substring(0, 160)}…' : err,
              style: const TextStyle(color: Colors.white60, fontSize: 12),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextButton(
                  onPressed: p.clearError,
                  child: const Text(
                    'Dismiss',
                    style: TextStyle(color: Colors.white70),
                  ),
                ),
                const SizedBox(width: 8),
                if (p.currentItem != null &&
                    NetworkResolver.isYouTube(p.currentItem!.path))
                  FilledButton.icon(
                    onPressed: _openInYouTube,
                    icon: const Icon(Icons.open_in_new_rounded, size: 16),
                    label: const Text('Open in YouTube'),
                  )
                else
                  FilledButton.icon(
                    onPressed: p.retryWithSoftware,
                    icon: const Icon(Icons.refresh_rounded, size: 16),
                    label: const Text('Retry (SW)'),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

// ── Indicator widgets ─────────────────────────────────────────────────

class _Pill extends StatelessWidget {
  final String text;
  const _Pill({required this.text});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.65),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        text,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 13,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class _VerticalBar extends StatelessWidget {
  final double value; // 0-1
  final IconData icon;

  const _VerticalBar({required this.value, required this.icon});

  @override
  Widget build(BuildContext context) {
    final accent = Theme.of(context).colorScheme.primary;
    return Container(
      width: 42,
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.6),
        borderRadius: BorderRadius.circular(21),
      ),
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
      child: Column(
        children: [
          Icon(icon, color: Colors.white, size: 18),
          const SizedBox(height: 8),
          Expanded(
            child: LayoutBuilder(
              builder: (_, c) {
                return ClipRRect(
                  borderRadius: BorderRadius.circular(3),
                  child: Stack(
                    alignment: Alignment.bottomCenter,
                    children: [
                      Container(
                        width: 6,
                        height: c.maxHeight,
                        color: Colors.white24,
                      ),
                      Container(
                        width: 6,
                        height: c.maxHeight * value.clamp(0.0, 1.0),
                        color: accent,
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 6),
          Text(
            '${(value * 100).round()}',
            style: const TextStyle(
              color: Colors.white,
              fontSize: 10,
              fontWeight: FontWeight.bold,
            ),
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

  @override
  Widget build(BuildContext context) {
    final delta = previewMs - startMs;
    final forward = delta >= 0;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.75),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                forward
                    ? Icons.fast_forward_rounded
                    : Icons.fast_rewind_rounded,
                color: Colors.white,
                size: 20,
              ),
              const SizedBox(width: 8),
              Text(
                '${forward ? '+' : '-'}${fmtDuration(Duration(milliseconds: delta.abs().round()))}',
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
            '${fmtDuration(Duration(milliseconds: previewMs.round()))} / '
            '${fmtDuration(Duration(milliseconds: durationMs.round()))}',
            style: const TextStyle(color: Colors.white70, fontSize: 13),
          ),
        ],
      ),
    );
  }
}

/// Shown instead of the (absent) picture in audio-only mode.
class _AudioOnlyArt extends StatelessWidget {
  final String? thumbnailUrl;
  final String title;
  const _AudioOnlyArt({required this.thumbnailUrl, required this.title});

  @override
  Widget build(BuildContext context) {
    return Container(
      color: Colors.black,
      alignment: Alignment.center,
      padding: const EdgeInsets.all(32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(18),
            child: SizedBox(
              width: 220,
              height: 124,
              child: thumbnailUrl == null
                  ? const ColoredBox(
                      color: Colors.white10,
                      child: Icon(
                        Icons.headphones_rounded,
                        color: Colors.white54,
                        size: 54,
                      ),
                    )
                  : CachedNetworkImage(
                      imageUrl: thumbnailUrl!,
                      fit: BoxFit.cover,
                      errorWidget: (_, __, ___) =>
                          const ColoredBox(color: Colors.white10),
                    ),
            ),
          ),
          const SizedBox(height: 16),
          const Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.headphones_rounded, color: Colors.white70, size: 16),
              SizedBox(width: 6),
              Text(
                'Audio only',
                style: TextStyle(color: Colors.white70, fontSize: 13),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            title,
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 15,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

/// "Skipped sponsor" pill that fades out after a few seconds.
class _SkipNotice extends StatefulWidget {
  final String text;
  const _SkipNotice({super.key, required this.text});

  @override
  State<_SkipNotice> createState() => _SkipNoticeState();
}

class _SkipNoticeState extends State<_SkipNotice> {
  bool _visible = true;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer(const Duration(seconds: 3), () {
      if (mounted) setState(() => _visible = false);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedOpacity(
      opacity: _visible ? 1 : 0,
      duration: const Duration(milliseconds: 300),
      child: _Pill(text: '⏭  ${widget.text}'),
    );
  }
}
