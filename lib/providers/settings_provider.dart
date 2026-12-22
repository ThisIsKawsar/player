import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

enum DecoderType { hardware, software, auto }

/// Video zoom mode (Fit / Crop / Stretch / 100%).
enum VideoZoom { fit, crop, stretch, original }

/// Forced aspect ratio (Auto / 16:9 / 4:3 / 21:9 / 1:1).
enum VideoAspect { auto, r16x9, r4x3, r21x9, r1x1 }

enum SubtitleSize { small, medium, large, extraLarge }

extension VideoZoomLabel on VideoZoom {
  String get label => switch (this) {
    VideoZoom.fit => 'Fit',
    VideoZoom.crop => 'Crop',
    VideoZoom.stretch => 'Stretch',
    VideoZoom.original => '100%',
  };
}

extension VideoAspectLabel on VideoAspect {
  String get label => switch (this) {
    VideoAspect.auto => 'Auto',
    VideoAspect.r16x9 => '16:9',
    VideoAspect.r4x3 => '4:3',
    VideoAspect.r21x9 => '21:9',
    VideoAspect.r1x1 => '1:1',
  };

  double? get ratio => switch (this) {
    VideoAspect.auto => null,
    VideoAspect.r16x9 => 16 / 9,
    VideoAspect.r4x3 => 4 / 3,
    VideoAspect.r21x9 => 21 / 9,
    VideoAspect.r1x1 => 1.0,
  };
}

extension SubtitleSizeLabel on SubtitleSize {
  String get label => switch (this) {
    SubtitleSize.small => 'Small',
    SubtitleSize.medium => 'Medium',
    SubtitleSize.large => 'Large',
    SubtitleSize.extraLarge => 'Extra large',
  };

  double get fontSize => switch (this) {
    SubtitleSize.small => 32,
    SubtitleSize.medium => 42,
    SubtitleSize.large => 54,
    SubtitleSize.extraLarge => 66,
  };
}

/// Language name -> ISO codes used by media tracks. 'Auto' = no preference.
const Map<String, List<String>> kLanguages = {
  'Auto': [],
  'English': ['en', 'eng'],
  'Bengali': ['bn', 'ben'],
  'Hindi': ['hi', 'hin'],
  'Spanish': ['es', 'spa'],
  'French': ['fr', 'fre', 'fra'],
  'German': ['de', 'ger', 'deu'],
  'Arabic': ['ar', 'ara'],
  'Japanese': ['ja', 'jpn'],
  'Korean': ['ko', 'kor'],
  'Chinese': ['zh', 'chi', 'zho'],
};

T _enumAt<T>(List<T> values, int? index, T fallback) {
  if (index == null || index < 0 || index >= values.length) return fallback;
  return values[index];
}

class PlayerSettings {
  final DecoderType decoder;
  final VideoZoom videoZoom;
  final VideoAspect videoAspect;
  final double playbackSpeed;
  final bool holdFor2x;
  final bool doubleTapSeek;
  final int seekDuration;
  final bool autoPlayNext;
  final bool backgroundPlay;
  final bool rememberPosition;
  final bool lockOrientation;

  /// Network stream quality cap as a video height (2160, 1440, 1080...).
  /// 0 = Auto (best quality up to 1080p).
  final int streamQuality;

  /// Quality cap on mobile data (0 = same as Wi-Fi).
  final int mobileDataQuality;

  /// Network streams start in audio-only mode (YouTube: sound stream only).
  final bool networkAudioOnly;

  /// Skip sponsor / intro / outro segments of YouTube videos.
  final bool sponsorBlock;

  /// Fullscreen video also uses the screen area beside the notch.
  final bool fillNotch;

  // Audio & subtitles
  final String preferredAudioLanguage;
  final bool swAudioDecoder;
  final bool subtitlesOnline;
  final String subtitleLanguage;
  final int subtitleDelay; // milliseconds
  final SubtitleSize subtitleSize;
  final bool subtitleBold;
  final bool showSidePanel;

  // Gestures
  final bool gestureBrightness;
  final bool gestureVolume;
  final bool gestureSeek;
  final bool gestureZoom;

  const PlayerSettings({
    this.decoder = DecoderType.hardware,
    this.videoZoom = VideoZoom.fit,
    this.videoAspect = VideoAspect.auto,
    this.playbackSpeed = 1.0,
    this.holdFor2x = true,
    this.doubleTapSeek = true,
    this.seekDuration = 10,
    this.autoPlayNext = true,
    this.backgroundPlay = false,
    this.rememberPosition = true,
    this.lockOrientation = false,
    this.streamQuality = 0,
    this.mobileDataQuality = 480,
    this.networkAudioOnly = false,
    this.sponsorBlock = true,
    this.fillNotch = true,
    this.preferredAudioLanguage = 'English',
    this.swAudioDecoder = false,
    this.subtitlesOnline = true,
    this.subtitleLanguage = 'English',
    this.subtitleDelay = 0,
    this.subtitleSize = SubtitleSize.medium,
    this.subtitleBold = false,
    this.showSidePanel = true,
    this.gestureBrightness = true,
    this.gestureVolume = true,
    this.gestureSeek = true,
    this.gestureZoom = true,
  });

  bool get hardwareDecoder => decoder != DecoderType.software;

  PlayerSettings copyWith({
    DecoderType? decoder,
    VideoZoom? videoZoom,
    VideoAspect? videoAspect,
    double? playbackSpeed,
    bool? holdFor2x,
    bool? doubleTapSeek,
    int? seekDuration,
    bool? autoPlayNext,
    bool? backgroundPlay,
    bool? rememberPosition,
    bool? lockOrientation,
    int? streamQuality,
    int? mobileDataQuality,
    bool? networkAudioOnly,
    bool? sponsorBlock,
    bool? fillNotch,
    String? preferredAudioLanguage,
    bool? swAudioDecoder,
    bool? subtitlesOnline,
    String? subtitleLanguage,
    int? subtitleDelay,
    SubtitleSize? subtitleSize,
    bool? subtitleBold,
    bool? showSidePanel,
    bool? gestureBrightness,
    bool? gestureVolume,
    bool? gestureSeek,
    bool? gestureZoom,
  }) {
    return PlayerSettings(
      decoder: decoder ?? this.decoder,
      videoZoom: videoZoom ?? this.videoZoom,
      videoAspect: videoAspect ?? this.videoAspect,
      playbackSpeed: playbackSpeed ?? this.playbackSpeed,
      holdFor2x: holdFor2x ?? this.holdFor2x,
      doubleTapSeek: doubleTapSeek ?? this.doubleTapSeek,
      seekDuration: seekDuration ?? this.seekDuration,
      autoPlayNext: autoPlayNext ?? this.autoPlayNext,
      backgroundPlay: backgroundPlay ?? this.backgroundPlay,
      rememberPosition: rememberPosition ?? this.rememberPosition,
      lockOrientation: lockOrientation ?? this.lockOrientation,
      streamQuality: streamQuality ?? this.streamQuality,
      mobileDataQuality: mobileDataQuality ?? this.mobileDataQuality,
      networkAudioOnly: networkAudioOnly ?? this.networkAudioOnly,
      sponsorBlock: sponsorBlock ?? this.sponsorBlock,
      fillNotch: fillNotch ?? this.fillNotch,
      preferredAudioLanguage:
          preferredAudioLanguage ?? this.preferredAudioLanguage,
      swAudioDecoder: swAudioDecoder ?? this.swAudioDecoder,
      subtitlesOnline: subtitlesOnline ?? this.subtitlesOnline,
      subtitleLanguage: subtitleLanguage ?? this.subtitleLanguage,
      subtitleDelay: subtitleDelay ?? this.subtitleDelay,
      subtitleSize: subtitleSize ?? this.subtitleSize,
      subtitleBold: subtitleBold ?? this.subtitleBold,
      showSidePanel: showSidePanel ?? this.showSidePanel,
      gestureBrightness: gestureBrightness ?? this.gestureBrightness,
      gestureVolume: gestureVolume ?? this.gestureVolume,
      gestureSeek: gestureSeek ?? this.gestureSeek,
      gestureZoom: gestureZoom ?? this.gestureZoom,
    );
  }
}

class SettingsProvider extends ChangeNotifier {
  PlayerSettings _settings = const PlayerSettings();
  List<String> _recentLinks = [];
  bool _gestureGuideSeen = false;

  PlayerSettings get settings => _settings;
  List<String> get recentLinks => List.unmodifiable(_recentLinks);
  bool get gestureGuideSeen => _gestureGuideSeen;

  SettingsProvider() {
    _load();
  }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    const d = PlayerSettings();
    _settings = PlayerSettings(
      decoder: _enumAt(DecoderType.values, prefs.getInt('decoder'), d.decoder),
      videoZoom: _enumAt(
        VideoZoom.values,
        prefs.getInt('video_zoom'),
        d.videoZoom,
      ),
      videoAspect: _enumAt(
        VideoAspect.values,
        prefs.getInt('video_aspect'),
        d.videoAspect,
      ),
      playbackSpeed: prefs.getDouble('playback_speed') ?? d.playbackSpeed,
      holdFor2x: prefs.getBool('hold_for_2x') ?? d.holdFor2x,
      doubleTapSeek: prefs.getBool('double_tap_seek') ?? d.doubleTapSeek,
      seekDuration: prefs.getInt('seek_duration') ?? d.seekDuration,
      autoPlayNext: prefs.getBool('auto_play_next') ?? d.autoPlayNext,
      backgroundPlay: prefs.getBool('background_play') ?? d.backgroundPlay,
      rememberPosition: prefs.getBool('remember_pos') ?? d.rememberPosition,
      lockOrientation: prefs.getBool('lock_orientation') ?? d.lockOrientation,
      streamQuality: prefs.getInt('stream_quality') ?? d.streamQuality,
      mobileDataQuality:
          prefs.getInt('mobile_data_quality') ?? d.mobileDataQuality,
      networkAudioOnly:
          prefs.getBool('network_audio_only') ?? d.networkAudioOnly,
      sponsorBlock: prefs.getBool('sponsor_block') ?? d.sponsorBlock,
      fillNotch: prefs.getBool('fill_notch') ?? d.fillNotch,
      preferredAudioLanguage:
          prefs.getString('audio_language') ?? d.preferredAudioLanguage,
      swAudioDecoder: prefs.getBool('sw_audio_decoder') ?? d.swAudioDecoder,
      subtitlesOnline: prefs.getBool('subtitles_online') ?? d.subtitlesOnline,
      subtitleLanguage:
          prefs.getString('subtitle_language') ?? d.subtitleLanguage,
      subtitleDelay: prefs.getInt('subtitle_delay') ?? d.subtitleDelay,
      subtitleSize: _enumAt(
        SubtitleSize.values,
        prefs.getInt('subtitle_size'),
        d.subtitleSize,
      ),
      subtitleBold: prefs.getBool('subtitle_bold') ?? d.subtitleBold,
      showSidePanel: prefs.getBool('show_side_panel') ?? d.showSidePanel,
      gestureBrightness:
          prefs.getBool('gesture_brightness') ?? d.gestureBrightness,
      gestureVolume: prefs.getBool('gesture_volume') ?? d.gestureVolume,
      gestureSeek: prefs.getBool('gesture_seek') ?? d.gestureSeek,
      gestureZoom: prefs.getBool('gesture_zoom') ?? d.gestureZoom,
    );
    _recentLinks = prefs.getStringList('recent_network_links') ?? [];
    _gestureGuideSeen = prefs.getBool('gesture_guide_seen') ?? false;
    notifyListeners();
  }

  Future<void> update(PlayerSettings s) async {
    _settings = s;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('decoder', s.decoder.index);
    await prefs.setInt('video_zoom', s.videoZoom.index);
    await prefs.setInt('video_aspect', s.videoAspect.index);
    await prefs.setDouble('playback_speed', s.playbackSpeed);
    await prefs.setBool('hold_for_2x', s.holdFor2x);
    await prefs.setBool('double_tap_seek', s.doubleTapSeek);
    await prefs.setInt('seek_duration', s.seekDuration);
    await prefs.setBool('auto_play_next', s.autoPlayNext);
    await prefs.setBool('background_play', s.backgroundPlay);
    await prefs.setBool('remember_pos', s.rememberPosition);
    await prefs.setBool('lock_orientation', s.lockOrientation);
    await prefs.setInt('stream_quality', s.streamQuality);
    await prefs.setInt('mobile_data_quality', s.mobileDataQuality);
    await prefs.setBool('network_audio_only', s.networkAudioOnly);
    await prefs.setBool('sponsor_block', s.sponsorBlock);
    await prefs.setBool('fill_notch', s.fillNotch);
    await prefs.setString('audio_language', s.preferredAudioLanguage);
    await prefs.setBool('sw_audio_decoder', s.swAudioDecoder);
    await prefs.setBool('subtitles_online', s.subtitlesOnline);
    await prefs.setString('subtitle_language', s.subtitleLanguage);
    await prefs.setInt('subtitle_delay', s.subtitleDelay);
    await prefs.setInt('subtitle_size', s.subtitleSize.index);
    await prefs.setBool('subtitle_bold', s.subtitleBold);
    await prefs.setBool('show_side_panel', s.showSidePanel);
    await prefs.setBool('gesture_brightness', s.gestureBrightness);
    await prefs.setBool('gesture_volume', s.gestureVolume);
    await prefs.setBool('gesture_seek', s.gestureSeek);
    await prefs.setBool('gesture_zoom', s.gestureZoom);
  }

  // ── Network links (shared by Network tab and Settings › Network streams)
  Future<void> addRecentLink(String url) async {
    _recentLinks = [
      url,
      ..._recentLinks.where((e) => e != url),
    ].take(20).toList();
    await _persistLinks();
  }

  Future<void> removeRecentLink(String url) async {
    _recentLinks = _recentLinks.where((e) => e != url).toList();
    await _persistLinks();
  }

  Future<void> clearRecentLinks() async {
    _recentLinks = [];
    await _persistLinks();
  }

  Future<void> _persistLinks() async {
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList('recent_network_links', _recentLinks);
  }

  Future<void> markGestureGuideSeen() async {
    if (_gestureGuideSeen) return;
    _gestureGuideSeen = true;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('gesture_guide_seen', true);
  }
}
