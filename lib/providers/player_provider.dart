import 'dart:async';
import 'dart:math';

import 'dart:convert';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';
import 'package:path/path.dart' as p;

import '../models/media_item.dart';
import '../utils/network_resolver.dart';
import 'network_library.dart';
import 'resume_store.dart';
import 'settings_provider.dart';

/// Owns the single media_kit [Player] + [VideoController] for the app.
///
/// The player and controller are created once and reused for every file, so
/// the video surface never ends up bound to a disposed player (decoder
/// changes are applied live through mpv properties instead of re-creating).
class PlayerProvider extends ChangeNotifier {
  PlayerProvider(this._resume, this._network);

  final ResumeStore _resume;
  final NetworkLibrary _network;
  final _rng = Random();

  Player? _player;
  VideoController? _videoController;
  final List<StreamSubscription> _subs = [];

  List<MediaItem> _queue = [];
  int _currentIndex = -1;
  bool _isPlaying = false;
  bool _isBuffering = false;
  Duration _position = Duration.zero;
  Duration _duration = Duration.zero;
  double _volume = 1.0;
  bool _isMuted = false;
  double _speed = 1.0;
  bool _repeat = false;
  bool _shuffle = false;
  String? _error;
  bool _isResolving = false;
  String _resolveStatus = '';
  int _openToken = 0;
  Duration _lastSaved = Duration.zero;

  // Session options (per video, seeded from settings)
  PlayerSettings _prefs = const PlayerSettings();
  bool _hardware = true;
  bool _swAudio = false;
  VideoZoom _zoom = VideoZoom.fit;
  VideoAspect _aspect = VideoAspect.auto;
  bool _autoRotate = true;
  bool _sidePanel = true;
  int _subtitleDelayMs = 0;

  // Hold-for-2x
  bool _holdingSpeed = false;
  double _speedBeforeHold = 1.0;

  // Network stream quality
  ResolvedStream? _resolved;
  String? _resolvedFor;
  DateTime? _resolvedAt;
  int _qualityCap = 0; // video height cap, 0 = Auto
  bool _useFallback = false;
  List<VideoTrack> _videoTracks = [];
  VideoTrack? _currentVideo;
  bool _audioOnly = false;
  bool _onMobileData = false;

  // YouTube extras
  List<StreamChapter> _chapters = const [];
  List<_SkipSegment> _skipSegments = const [];
  String? _skipNotice;
  int _skipNoticeId = 0;

  // Tracks
  List<AudioTrack> _audioTracks = [];
  List<SubtitleTrack> _subtitleTracks = [];
  AudioTrack? _currentAudio;
  SubtitleTrack? _currentSubtitle;
  bool _externalSubtitle = false;
  String? _externalSubtitleName;
  bool _needsTrackAutoSelect = false;
  bool _noSubtitlesFound = false;

  // ── Getters ──────────────────────────────────────────────────────────
  Player? get player => _player;
  VideoController? get videoController => _videoController;
  List<MediaItem> get queue => _queue;
  int get currentIndex => _currentIndex;
  MediaItem? get currentItem =>
      _currentIndex >= 0 && _currentIndex < _queue.length
      ? _queue[_currentIndex]
      : null;
  bool get isPlaying => _isPlaying;
  bool get isBuffering => _isBuffering;
  Duration get position => _position;
  Duration get duration => _duration;
  double get volume => _volume;
  bool get isMuted => _isMuted;
  double get speed => _speed;
  bool get repeat => _repeat;
  bool get shuffle => _shuffle;
  String? get error => _error;
  bool get isResolving => _isResolving;
  String get resolveStatus => _resolveStatus;
  bool get isHardwareDecoder => _hardware;
  bool get swAudioDecoder => _swAudio;
  VideoZoom get zoom => _zoom;
  VideoAspect get aspect => _aspect;
  bool get autoRotate => _autoRotate;
  bool get sidePanel => _sidePanel;
  int get subtitleDelayMs => _subtitleDelayMs;
  bool get isHoldingSpeed => _holdingSpeed;
  bool get hasNext => _shuffle
      ? _queue.length > 1
      : _currentIndex >= 0 && _currentIndex < _queue.length - 1;
  bool get hasPrevious => _currentIndex > 0;

  List<AudioTrack> get audioTracks => _audioTracks;
  List<SubtitleTrack> get subtitleTracks => _subtitleTracks;
  AudioTrack? get currentAudioTrack => _currentAudio;
  SubtitleTrack? get currentSubtitleTrack => _currentSubtitle;
  bool get audioDisabled => _currentAudio?.id == 'no';

  // ── Network extras ────────────────────────────────────────────────────
  /// What the resolver found for the current network item (null for local
  /// files and before it finishes).
  ResolvedStream? get resolvedStream =>
      _resolvedFor != null && _resolvedFor == currentItem?.path
      ? _resolved
      : null;

  bool get isNetworkItem => _isNetworkItem;

  bool get audioOnly => _audioOnly && _isNetworkItem;
  bool get onMobileData => _onMobileData;

  /// Chapters of the current video (YouTube description), oldest first.
  List<StreamChapter> get chapters => _isNetworkItem ? _chapters : const [];

  /// Chapter playing now, or null.
  StreamChapter? get currentChapter {
    StreamChapter? cur;
    for (final c in chapters) {
      if (c.start <= _position) cur = c;
    }
    return cur;
  }

  /// Message after a SponsorBlock skip; [skipNoticeId] changes each time.
  String? get skipNotice => _skipNotice;
  int get skipNoticeId => _skipNoticeId;

  /// A link a TV can open for the current item, or null (local files and
  /// merged streams the TV couldn't play).
  String? get castUrl {
    final item = currentItem;
    if (item == null || !_isNetworkItem) return null;
    if (NetworkResolver.isYouTube(item.path)) return resolvedStream?.castUrl;
    return item.path.startsWith('http') ? item.path : null;
  }

  // ── Quality (network streams) ─────────────────────────────────────────
  bool get _isNetworkItem {
    final item = currentItem;
    return item != null && (item.type == MediaType.network || item.isNetwork);
  }

  /// Resolutions available for the current network stream, highest first.
  /// Empty when there is nothing to choose (local files, single-quality
  /// links).
  List<QualityChoice> get qualities {
    if (!_isNetworkItem) return const [];
    final r = _resolved;
    if (r != null && r.qualities.isNotEmpty) {
      return [
        for (final q in r.qualities)
          QualityChoice(height: q.height, label: q.label, detail: q.detail),
      ];
    }
    // HLS / DASH playlists: mpv lists each variant as a video track.
    final byHeight = <int, VideoTrack>{};
    for (final v in _videoTracks) {
      final h = _trackHeight(v);
      if (h > 0) byHeight.putIfAbsent(h, () => v);
    }
    if (byHeight.isEmpty) return const [];
    final heights = byHeight.keys.toList()..sort((a, b) => b - a);
    return [
      for (final h in heights)
        QualityChoice(
          height: h,
          label: qualityName(h),
          detail: [
            '${byHeight[h]!.w}×${byHeight[h]!.h}',
            if (byHeight[h]!.codec != null) byHeight[h]!.codec!.toUpperCase(),
          ].join(' · '),
        ),
    ];
  }

  /// 0 = Auto, otherwise the chosen height.
  int get qualityCap => _qualityCap;

  /// Height actually playing (0 if unknown).
  int get playingHeight {
    if (_useFallback) return 360;
    final r = _resolved;
    if (r != null && r.qualities.isNotEmpty) {
      return pickByCap(r.qualities, (q) => q.height, _qualityCap)?.height ?? 0;
    }
    final v = _currentVideo;
    if (v != null && _trackHeight(v) > 0) return _trackHeight(v);
    final pick = pickByCap(_qualityTracks, _trackHeight, _qualityCap);
    return pick == null ? 0 : _trackHeight(pick);
  }

  List<VideoTrack> get _qualityTracks =>
      _videoTracks.where((v) => _trackHeight(v) > 0).toList();

  /// Short label for the player badge, e.g. "AUTO · 1080p" or "4K".
  String get qualityLabel {
    final h = playingHeight;
    if (_qualityCap == 0) return h > 0 ? 'Auto · ${qualityName(h)}' : 'Auto';
    return qualityName(h > 0 ? h : _qualityCap);
  }

  static int _trackHeight(VideoTrack v) {
    final w = v.w ?? 0, h = v.h ?? 0;
    if (w <= 0 || h <= 0) return h > 0 ? h : 0;
    return min(w, h);
  }

  /// Switches the current network stream to [cap] (0 = Auto).
  Future<void> setQuality(int cap) async {
    _qualityCap = cap;
    notifyListeners();
    final r = _resolved;
    if (r != null && r.qualities.isNotEmpty) {
      _useFallback = false;
      await _openCurrent(startAt: _position);
    } else {
      await _applyTrackQuality();
    }
  }

  Future<void> _applyTrackQuality() async {
    final player = _player;
    if (player == null) return;
    // Same rule as YouTube: Auto = best up to 1080p, else the chosen cap.
    final pick = pickByCap(_qualityTracks, _trackHeight, _qualityCap);
    if (pick != null && pick.id != _currentVideo?.id) {
      await player.setVideoTrack(pick);
    }
  }

  bool get noSubtitlesFound => _noSubtitlesFound;
  String? get externalSubtitleName => _externalSubtitleName;

  /// True when a subtitle (embedded or loaded from file) is being shown.
  bool get subtitleActive {
    final id = _currentSubtitle?.id;
    if (id == null || id == 'no') return false;
    return _externalSubtitle || _subtitleTracks.any((s) => s.id == id);
  }

  double get progress {
    if (_duration.inMilliseconds <= 0) return 0;
    return (_position.inMilliseconds / _duration.inMilliseconds).clamp(
      0.0,
      1.0,
    );
  }

  bool isCurrent(MediaItem item) =>
      _player != null && currentItem?.path == item.path;

  // ── Setup ────────────────────────────────────────────────────────────
  void _ensurePlayer() {
    if (_player != null) return;
    final player = Player(
      configuration: PlayerConfiguration(
        title: 'Playora',
        logLevel: MPVLogLevel.warn,
      ),
    );
    _player = player;
    _videoController = VideoController(
      player,
      configuration: VideoControllerConfiguration(
        enableHardwareAcceleration: true,
      ),
    );

    _subs.addAll([
      player.stream.playing.listen((v) {
        _isPlaying = v;
        notifyListeners();
      }),
      player.stream.buffering.listen((v) {
        _isBuffering = v;
        notifyListeners();
      }),
      player.stream.position.listen((v) {
        _position = v;
        _checkSkipSegments(v);
        if ((v - _lastSaved).abs() > const Duration(seconds: 5)) {
          _lastSaved = v;
          saveProgress();
        }
        notifyListeners();
      }),
      player.stream.duration.listen((v) {
        _duration = v;
        notifyListeners();
      }),
      player.stream.volume.listen((v) {
        if (!_isMuted) _volume = (v / 100).clamp(0.0, 1.0);
      }),
      player.stream.rate.listen((v) {
        _speed = v;
        notifyListeners();
      }),
      player.stream.error.listen(_onError),
      player.stream.completed.listen((c) {
        if (c) _onCompleted();
      }),
      player.stream.tracks.listen(_onTracks),
      player.stream.track.listen((t) {
        _currentVideo = t.video;
        _currentAudio = t.audio;
        _currentSubtitle = t.subtitle;
        notifyListeners();
      }),
    ]);
  }

  Future<void> _setProperty(String name, String value) async {
    final platform = _player?.platform;
    if (platform is NativePlayer) {
      try {
        await (platform as dynamic).setProperty(name, value);
      } catch (e) {
        debugPrint('setProperty $name failed: $e');
      }
    }
  }

  Future<void> _applyDecoder() async {
    // Same hardware value media_kit uses by default on each platform.
    final hw = defaultTargetPlatform == TargetPlatform.android
        ? 'auto-safe'
        : 'auto';
    await _setProperty('hwdec', _hardware ? hw : 'no');
    // HLS: start on the highest-bitrate variant (the quality menu can
    // switch to any other variant afterwards).
    await _setProperty('hls-bitrate', 'max');
    // YouTube's HLS audio segments are AAC files named "seg.ts"; FFmpeg
    // 7.1+ refuses them unless the extension check is relaxed. Older
    // FFmpeg builds ignore the unknown option.
    await _setProperty('demuxer-lavf-o', 'extension_picky=0');
    // "SW audio decoder": decode & downmix to stereo in software, which
    // fixes silent/garbled multichannel tracks on phone speakers.
    await _setProperty('audio-channels', _swAudio ? 'stereo' : 'auto-safe');
  }

  // ── Session ──────────────────────────────────────────────────────────
  /// Starts playing [queue] at [index] with options seeded from [prefs].
  Future<void> startSession(
    List<MediaItem> queue,
    int index,
    PlayerSettings prefs,
  ) async {
    if (queue.isEmpty) return;
    _prefs = prefs;
    _hardware = prefs.hardwareDecoder;
    _swAudio = prefs.swAudioDecoder;
    _zoom = prefs.videoZoom;
    _aspect = prefs.videoAspect;
    _autoRotate = !prefs.lockOrientation;
    _sidePanel = prefs.showSidePanel;
    _subtitleDelayMs = prefs.subtitleDelay;
    _holdingSpeed = false;
    _qualityCap = prefs.streamQuality;
    _audioOnly = prefs.networkAudioOnly;
    await _applyDataSaver(prefs);

    saveProgress();
    _ensurePlayer();
    await _applyDecoder();
    await _setProperty(
      'sub-delay',
      (_subtitleDelayMs / 1000).toStringAsFixed(2),
    );

    _queue = List.of(queue);
    _currentIndex = index.clamp(0, queue.length - 1);
    await _openCurrent();
    await _player?.setRate(prefs.playbackSpeed);
  }

  /// Re-attaches to an already playing item (e.g. from the mini player)
  /// without reloading it; optionally replaces the queue around it.
  void adoptQueue(List<MediaItem> queue, int index, PlayerSettings prefs) {
    _prefs = prefs;
    if (index >= 0 &&
        index < queue.length &&
        queue[index].path == currentItem?.path) {
      _queue = List.of(queue);
      _currentIndex = index;
    }
    notifyListeners();
  }

  Future<void> _openCurrent({Duration? startAt}) async {
    final item = currentItem;
    final player = _player;
    if (item == null || player == null) return;
    final token = ++_openToken;

    _error = null;
    _externalSubtitle = false;
    _externalSubtitleName = null;
    _noSubtitlesFound = false;
    _audioTracks = [];
    _subtitleTracks = [];
    _videoTracks = [];
    _currentVideo = null;
    _chapters = const [];
    _skipSegments = const [];
    _skipNotice = null;
    _needsTrackAutoSelect = true;
    _position = Duration.zero;
    _duration = item.duration ?? Duration.zero;
    _lastSaved = Duration.zero;

    var url = item.path;
    if (item.type == MediaType.network || item.isNetwork) {
      // Stream links (YouTube) expire after a few hours: reuse them only
      // for quality switches / retries within the same session.
      final fresh =
          _resolved != null &&
          _resolvedFor == item.path &&
          _resolvedAt != null &&
          DateTime.now().difference(_resolvedAt!) < const Duration(hours: 1);
      if (!fresh) {
        _resolved = null;
        _resolvedFor = null;
        _resolvedAt = null;
        _useFallback = false;
        _isResolving = true;
        _resolveStatus = 'Resolving stream...';
        notifyListeners();
        ResolvedStream? resolved;
        try {
          resolved = await NetworkResolver.resolve(item.path);
        } catch (error) {
          if (token != _openToken) return;
          _isResolving = false;
          if (error is YouTubeBlockedException) {
            _error =
                'YouTube only lets its own app stream this video. '
                'Opening it in YouTube…';
            notifyListeners();
            return;
          }
          _error = NetworkResolver.isYouTube(item.path)
              ? 'Could not resolve this YouTube video. Check your connection and try again. $error'
              : 'Could not prepare this network stream. $error';
          notifyListeners();
          return;
        }
        if (token != _openToken) return;
        _isResolving = false;
        _resolved = resolved;
        if (resolved != null) {
          _resolvedFor = item.path;
          _resolvedAt = DateTime.now();
          unawaited(
            _network.updateDetails(
              item.path,
              title: resolved.title,
              author: resolved.author,
              thumbnailUrl: resolved.thumbnailUrl,
              isLive: resolved.isLive,
            ),
          );
          if (resolved.title?.isNotEmpty ?? false) {
            _queue[_currentIndex] = item.copyWith(title: resolved.title);
          }
        }
      }
      final r = _resolved;
      if (r == null && NetworkResolver.isYouTube(item.path)) {
        _error = 'No playable stream was found for this YouTube video.';
        notifyListeners();
        return;
      }
      if (r != null) {
        url = r.streamUrl;
        if (_audioOnly && r.audioUrl != null) {
          url = r.audioUrl!;
        } else if (_useFallback && r.fallbackUrl != null) {
          url = r.fallbackUrl!;
        } else if (r.qualities.isNotEmpty) {
          url = pickByCap(r.qualities, (q) => q.height, _qualityCap)!.url;
        }
        _chapters = r.chapters;
        if (_prefs.sponsorBlock && r.videoId != null && !r.isLive) {
          unawaited(_loadSkipSegments(r.videoId!, token));
        }
      }
    } else {
      _resolved = null;
      _resolvedFor = null;
    }
    notifyListeners();

    final resumeAt =
        startAt ??
        (_prefs.rememberPosition ? _resume.position(item.path) : Duration.zero);

    // Subscribe before opening so the first duration event isn't missed.
    final ready = player.stream.duration
        .firstWhere((d) => d > Duration.zero)
        .timeout(const Duration(seconds: 20));
    // Custom headers apply to plain network links; YouTube links are
    // signed for mpv's defaults.
    final isNet = item.type == MediaType.network || item.isNetwork;
    final headers = isNet && !NetworkResolver.isYouTube(item.path)
        ? _network.headers
        : const StreamHeaders();
    final ua = headers.userAgent.trim();
    await _setProperty('user-agent', ua.isEmpty ? 'libmpv' : ua);
    await _setProperty('referrer', headers.referer.trim());
    // Audio-only for streams that can't be split: skip video decoding.
    await _setProperty('vid', isNet && _audioOnly ? 'no' : 'auto');
    final fields = {
      for (final l in headers.fieldLines)
        l.substring(0, l.indexOf(':')).trim(): l
            .substring(l.indexOf(':') + 1)
            .trim(),
    };
    try {
      await player.open(
        Media(url, httpHeaders: fields.isEmpty ? null : fields),
      );
    } catch (e) {
      _error = e.toString();
      notifyListeners();
    }
    unawaited(_seekWhenReady(ready, resumeAt, token));
  }

  Future<void> _seekWhenReady(
    Future<Duration> ready,
    Duration at,
    int token,
  ) async {
    try {
      await ready;
      if (token != _openToken) return;
      // The video output may finish initialising after the first decoder
      // call and reset hwdec, so re-apply non-default choices once loaded.
      if (!_hardware || _swAudio) await _applyDecoder();
      if (at > Duration.zero) await _player?.seek(at);
      await _addStreamSubtitles(token);
    } catch (_) {
      // Live streams / unknown duration: nothing to resume.
    }
  }

  void _onTracks(Tracks t) {
    final hadVideoTracks = _videoTracks.isNotEmpty;
    _videoTracks = t.video
        .where((v) => v.id != 'auto' && v.id != 'no')
        .toList();
    // Playlist variants (HLS / DASH): apply the quality choice once loaded.
    if (!hadVideoTracks &&
        _qualityTracks.length > 1 &&
        _isNetworkItem &&
        (_resolved?.qualities.isEmpty ?? true)) {
      unawaited(_applyTrackQuality());
    }
    _audioTracks = t.audio
        .where((a) => a.id != 'auto' && a.id != 'no')
        .toList();
    _subtitleTracks = t.subtitle
        .where((s) => s.id != 'auto' && s.id != 'no')
        .toList();

    final loaded =
        _audioTracks.isNotEmpty ||
        t.video.any((v) => v.id != 'auto' && v.id != 'no');
    if (_needsTrackAutoSelect && loaded) {
      _needsTrackAutoSelect = false;
      _autoSelectTracks();
    }
    notifyListeners();
  }

  void _autoSelectTracks() {
    final player = _player;
    if (player == null) return;

    final aCodes = kLanguages[_prefs.preferredAudioLanguage] ?? const [];
    if (aCodes.isNotEmpty && _audioTracks.length > 1) {
      for (final a in _audioTracks) {
        if (aCodes.contains(a.language?.toLowerCase())) {
          player.setAudioTrack(a);
          break;
        }
      }
    }

    final sCodes = kLanguages[_prefs.subtitleLanguage] ?? const [];
    if (sCodes.isNotEmpty) {
      for (final s in _subtitleTracks) {
        if (sCodes.contains(s.language?.toLowerCase())) {
          player.setSubtitleTrack(s);
          break;
        }
      }
    }

    _noSubtitlesFound =
        _subtitleTracks.isEmpty &&
        !_externalSubtitle &&
        _prefs.subtitlesOnline &&
        currentItem?.type != MediaType.audio;
  }

  void dismissSubtitleSuggestion() {
    if (!_noSubtitlesFound) return;
    _noSubtitlesFound = false;
    notifyListeners();
  }

  void _onError(String err) {
    if (err.isEmpty) return;
    final lower = err.toLowerCase();
    // HD YouTube streams failed to open: fall back to the 360p file.
    final r = _resolved;
    if (r != null &&
        r.qualities.isNotEmpty &&
        r.fallbackUrl != null &&
        !_useFallback &&
        _position == Duration.zero &&
        !lower.contains('decod') &&
        !lower.contains('hwdec')) {
      _useFallback = true;
      unawaited(_openCurrent());
      return;
    }
    // Hardware decoder failed: fall back to software and continue.
    if (_hardware && (lower.contains('decod') || lower.contains('hwdec'))) {
      unawaited(retryWithSoftware());
      return;
    }
    // mpv also reports non-fatal errors while playing; only surface errors
    // that actually stopped playback.
    if (_isPlaying && _position > Duration.zero) return;
    _error = err;
    notifyListeners();
  }

  void clearError() {
    _error = null;
    notifyListeners();
  }

  Future<void> retryWithSoftware() async {
    _error = null;
    _hardware = false;
    await _applyDecoder();
    await _openCurrent(startAt: _position);
  }

  void _onCompleted() {
    final item = currentItem;
    if (item != null) _resume.clear(item.path);
    if (_repeat) {
      _player?.seek(Duration.zero);
      _player?.play();
      return;
    }
    if (_prefs.autoPlayNext && hasNext) playNext();
  }

  // ── Network extras ───────────────────────────────────────────────────
  /// On mobile data, caps the quality at the data-saver setting.
  Future<void> _applyDataSaver(PlayerSettings prefs) async {
    _onMobileData = false;
    try {
      final types = await Connectivity().checkConnectivity();
      _onMobileData =
          types.contains(ConnectivityResult.mobile) &&
          !types.contains(ConnectivityResult.wifi) &&
          !types.contains(ConnectivityResult.ethernet);
    } catch (_) {}
    final cap = prefs.mobileDataQuality;
    if (_onMobileData && cap > 0) {
      final current = _qualityCap <= 0 ? kAutoQualityCap : _qualityCap;
      if (current > cap) _qualityCap = cap;
    }
  }

  /// Switches the current network stream between sound only and video.
  Future<void> setAudioOnly(bool v) async {
    if (_audioOnly == v) return;
    _audioOnly = v;
    notifyListeners();
    if (_isNetworkItem) await _openCurrent(startAt: _position);
  }

  /// Adds the source's captions (YouTube) as subtitle tracks and picks the
  /// preferred language among them.
  Future<void> _addStreamSubtitles(int token) async {
    final r = resolvedStream;
    final platform = _player?.platform;
    if (r == null || r.subtitles.isEmpty || _audioOnly) return;
    if (platform is! NativePlayer) return;
    final codes = kLanguages[_prefs.subtitleLanguage] ?? const [];
    StreamSubtitle? pick;
    for (final sub in r.subtitles.take(30)) {
      if (token != _openToken) return;
      try {
        await (platform as dynamic).command([
          'sub-add',
          sub.url,
          'auto',
          sub.name,
          sub.language,
        ]);
      } catch (e) {
        debugPrint('sub-add failed: $e');
      }
      final lang = sub.language.toLowerCase().split('-').first;
      if (pick == null && codes.contains(lang)) pick = sub;
    }
    if (pick == null || token != _openToken) return;
    // Tracks list updates asynchronously: wait for the added ones.
    for (var i = 0; i < 20 && token == _openToken; i++) {
      final match = _subtitleTracks.where((t) => t.title == pick!.name);
      if (match.isNotEmpty) {
        await _player?.setSubtitleTrack(match.first);
        _noSubtitlesFound = false;
        notifyListeners();
        return;
      }
      await Future<void>.delayed(const Duration(milliseconds: 250));
    }
  }

  Future<void> _loadSkipSegments(String videoId, int token) async {
    try {
      final cats = jsonEncode([
        'sponsor',
        'selfpromo',
        'interaction',
        'intro',
        'outro',
        'music_offtopic',
      ]);
      final res = await http
          .get(
            Uri.parse(
              'https://sponsor.ajay.app/api/skipSegments'
              '?videoID=$videoId&categories=${Uri.encodeComponent(cats)}',
            ),
          )
          .timeout(const Duration(seconds: 10));
      if (res.statusCode != 200 || token != _openToken) return;
      final list = jsonDecode(res.body) as List;
      _skipSegments = [
        for (final e in list)
          if (e is Map &&
              e['actionType'] == 'skip' &&
              e['segment'] is List &&
              (e['segment'] as List).length == 2)
            _SkipSegment(
              Duration(milliseconds: ((e['segment'][0] as num) * 1000).round()),
              Duration(milliseconds: ((e['segment'][1] as num) * 1000).round()),
              '${e['category']}',
            ),
      ];
    } catch (_) {
      // No segments (404) or no connection: nothing to skip.
    }
  }

  void _checkSkipSegments(Duration pos) {
    if (_skipSegments.isEmpty || !_isPlaying) return;
    for (final seg in _skipSegments) {
      if (seg.skipped) continue;
      // Only when playback runs into it, not after a seek far inside.
      if (pos >= seg.start &&
          pos < seg.start + const Duration(seconds: 2) &&
          seg.end - pos > const Duration(seconds: 1)) {
        seg.skipped = true;
        _skipNotice = 'Skipped ${seg.label}';
        _skipNoticeId++;
        unawaited(_player?.seek(seg.end));
        return;
      }
    }
  }

  void saveProgress() {
    final item = currentItem;
    if (item == null || _position <= Duration.zero) return;
    _resume.save(item.path, _position, _duration);
  }

  // ── Transport ────────────────────────────────────────────────────────
  Future<void> playPause() async => _player?.playOrPause();
  Future<void> play() async => _player?.play();
  Future<void> pause() async => _player?.pause();

  /// Stops playback entirely and clears the queue (hides the mini player).
  Future<void> stop() async {
    saveProgress();
    _openToken++;
    _isResolving = false;
    await _player?.stop();
    _queue = [];
    _currentIndex = -1;
    _resolved = null;
    _resolvedFor = null;
    _isPlaying = false;
    _position = Duration.zero;
    _duration = Duration.zero;
    notifyListeners();
  }

  Future<void> seekTo(Duration position) async {
    var target = position.isNegative ? Duration.zero : position;
    if (_duration > Duration.zero && target > _duration) target = _duration;
    await _player?.seek(target);
  }

  Future<void> seekRelative(Duration offset) => seekTo(_position + offset);

  Future<void> setVolume(double volume) async {
    _volume = volume.clamp(0.0, 1.0);
    _isMuted = false;
    await _player?.setVolume(_volume * 100);
    notifyListeners();
  }

  Future<void> toggleMute() async {
    _isMuted = !_isMuted;
    await _player?.setVolume(_isMuted ? 0 : _volume * 100);
    notifyListeners();
  }

  Future<void> setSpeed(double speed) async {
    _speed = speed.clamp(0.25, 4.0);
    await _player?.setRate(_speed);
    notifyListeners();
  }

  Future<void> startHoldSpeed() async {
    if (_holdingSpeed) return;
    _holdingSpeed = true;
    _speedBeforeHold = _speed;
    await _player?.setRate(2.0);
    notifyListeners();
  }

  Future<void> endHoldSpeed() async {
    if (!_holdingSpeed) return;
    _holdingSpeed = false;
    await _player?.setRate(_speedBeforeHold);
    notifyListeners();
  }

  Future<void> playNext() async {
    if (_queue.isEmpty || _player == null) return;
    int next;
    if (_shuffle && _queue.length > 1) {
      do {
        next = _rng.nextInt(_queue.length);
      } while (next == _currentIndex);
    } else if (_currentIndex < _queue.length - 1) {
      next = _currentIndex + 1;
    } else {
      return;
    }
    saveProgress();
    _currentIndex = next;
    await _openCurrent();
  }

  Future<void> playPrevious() async {
    if (_queue.isEmpty || _player == null) return;
    if (_position.inSeconds > 3 || _currentIndex <= 0) {
      await _player?.seek(Duration.zero);
      return;
    }
    saveProgress();
    _currentIndex--;
    await _openCurrent();
  }

  Future<void> playAtIndex(int index) async {
    if (index < 0 || index >= _queue.length || _player == null) return;
    saveProgress();
    _currentIndex = index;
    await _openCurrent();
  }

  void toggleRepeat() {
    _repeat = !_repeat;
    notifyListeners();
  }

  void setShuffle(bool v) {
    _shuffle = v;
    notifyListeners();
  }

  void toggleShuffle() => setShuffle(!_shuffle);

  // ── Decoder ──────────────────────────────────────────────────────────
  Future<void> setHardwareDecoder(bool hw) async {
    if (_hardware == hw) return;
    _hardware = hw;
    notifyListeners();
    await _applyDecoder();
  }

  Future<void> setSwAudioDecoder(bool v) async {
    _swAudio = v;
    notifyListeners();
    await _applyDecoder();
  }

  // ── Tracks & subtitles ───────────────────────────────────────────────
  Future<void> selectAudioTrack(AudioTrack track) async =>
      _player?.setAudioTrack(track);

  Future<void> disableAudio() async => _player?.setAudioTrack(AudioTrack.no());

  Future<void> selectSubtitle(SubtitleTrack track) async {
    _externalSubtitle = false;
    _externalSubtitleName = null;
    await _player?.setSubtitleTrack(track);
  }

  Future<void> disableSubtitles() async {
    _externalSubtitle = false;
    _externalSubtitleName = null;
    await _player?.setSubtitleTrack(SubtitleTrack.no());
  }

  Future<void> loadExternalSubtitle(String path) async {
    final name = p.basename(path);
    _externalSubtitle = true;
    _externalSubtitleName = name;
    _noSubtitlesFound = false;
    await _player?.setSubtitleTrack(SubtitleTrack.uri(path, title: name));
    notifyListeners();
  }

  Future<void> setSubtitleDelay(int ms) async {
    _subtitleDelayMs = ms;
    notifyListeners();
    await _setProperty('sub-delay', (ms / 1000).toStringAsFixed(2));
  }

  // ── Display (this video only) ────────────────────────────────────────
  void setZoom(VideoZoom z) {
    _zoom = z;
    notifyListeners();
  }

  void setAspect(VideoAspect a) {
    _aspect = a;
    notifyListeners();
  }

  void setAutoRotate(bool v) {
    _autoRotate = v;
    notifyListeners();
  }

  void setSidePanel(bool v) {
    _sidePanel = v;
    notifyListeners();
  }

  /// Current per-video options as a settings object (for "Save as default").
  PlayerSettings asDefaults(PlayerSettings base) => base.copyWith(
    playbackSpeed: _holdingSpeed ? _speedBeforeHold : _speed,
    decoder: _hardware ? DecoderType.hardware : DecoderType.software,
    swAudioDecoder: _swAudio,
    videoZoom: _zoom,
    videoAspect: _aspect,
    lockOrientation: !_autoRotate,
    showSidePanel: _sidePanel,
    subtitleDelay: _subtitleDelayMs,
    streamQuality: _isNetworkItem ? _qualityCap : null,
  );

  @override
  void dispose() {
    for (final s in _subs) {
      s.cancel();
    }
    _player?.dispose();
    super.dispose();
  }
}

/// A resolution the user can pick for a network stream.
class QualityChoice {
  final int height;
  final String label;
  final String detail;
  const QualityChoice({
    required this.height,
    required this.label,
    required this.detail,
  });
}

/// A SponsorBlock segment of the current video.
class _SkipSegment {
  final Duration start;
  final Duration end;
  final String category;
  bool skipped = false;

  _SkipSegment(this.start, this.end, this.category);

  String get label => switch (category) {
    'sponsor' => 'sponsor',
    'selfpromo' => 'self-promotion',
    'interaction' => 'subscribe reminder',
    'intro' => 'intro',
    'outro' => 'outro',
    'music_offtopic' => 'non-music part',
    _ => 'segment',
  };
}
