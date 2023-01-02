import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

enum DecoderType { hardware, software, auto }

enum AspectRatio { fitScreen, fillScreen, ratio16x9, ratio4x3, ratio21x9 }

enum SubtitleSize { small, medium, large, extraLarge }

class PlayerSettings {
  final DecoderType decoder;
  final AspectRatio aspectRatio;
  final double playbackSpeed;
  final bool hardwareAcceleration;
  final bool gesturesEnabled;
  final bool doubleTapSeek;
  final int seekDuration;
  final bool autoPlayNext;
  final bool loopPlayback;
  final bool shufflePlayback;
  final SubtitleSize subtitleSize;
  final String subtitleEncoding;
  final bool subtitleBold;
  final int subtitleDelay;
  final double subtitleTextScale;
  final bool backgroundPlay;
  final bool screenOffAudio;
  final bool rememberPosition;
  final double audioBoost;
  final int audioDelay;
  final bool equalizer;
  final bool showThumbnailOnSeek;
  final bool lockOrientation;

  const PlayerSettings({
    this.decoder = DecoderType.auto,
    this.aspectRatio = AspectRatio.fitScreen,
    this.playbackSpeed = 1.0,
    this.hardwareAcceleration = true,
    this.gesturesEnabled = true,
    this.doubleTapSeek = true,
    this.seekDuration = 10,
    this.autoPlayNext = true,
    this.loopPlayback = false,
    this.shufflePlayback = false,
    this.subtitleSize = SubtitleSize.medium,
    this.subtitleEncoding = 'UTF-8',
    this.subtitleBold = false,
    this.subtitleDelay = 0,
    this.subtitleTextScale = 1.0,
    this.backgroundPlay = false,
    this.screenOffAudio = false,
    this.rememberPosition = true,
    this.audioBoost = 1.0,
    this.audioDelay = 0,
    this.equalizer = false,
    this.showThumbnailOnSeek = true,
    this.lockOrientation = false,
  });

  PlayerSettings copyWith({
    DecoderType? decoder,
    AspectRatio? aspectRatio,
    double? playbackSpeed,
    bool? hardwareAcceleration,
    bool? gesturesEnabled,
    bool? doubleTapSeek,
    int? seekDuration,
    bool? autoPlayNext,
    bool? loopPlayback,
    bool? shufflePlayback,
    SubtitleSize? subtitleSize,
    String? subtitleEncoding,
    bool? subtitleBold,
    int? subtitleDelay,
    double? subtitleTextScale,
    bool? backgroundPlay,
    bool? screenOffAudio,
    bool? rememberPosition,
    double? audioBoost,
    int? audioDelay,
    bool? equalizer,
    bool? showThumbnailOnSeek,
    bool? lockOrientation,
  }) {
    return PlayerSettings(
      decoder: decoder ?? this.decoder,
      aspectRatio: aspectRatio ?? this.aspectRatio,
      playbackSpeed: playbackSpeed ?? this.playbackSpeed,
      hardwareAcceleration: hardwareAcceleration ?? this.hardwareAcceleration,
      gesturesEnabled: gesturesEnabled ?? this.gesturesEnabled,
      doubleTapSeek: doubleTapSeek ?? this.doubleTapSeek,
      seekDuration: seekDuration ?? this.seekDuration,
      autoPlayNext: autoPlayNext ?? this.autoPlayNext,
      loopPlayback: loopPlayback ?? this.loopPlayback,
      shufflePlayback: shufflePlayback ?? this.shufflePlayback,
      subtitleSize: subtitleSize ?? this.subtitleSize,
      subtitleEncoding: subtitleEncoding ?? this.subtitleEncoding,
      subtitleBold: subtitleBold ?? this.subtitleBold,
      subtitleDelay: subtitleDelay ?? this.subtitleDelay,
      subtitleTextScale: subtitleTextScale ?? this.subtitleTextScale,
      backgroundPlay: backgroundPlay ?? this.backgroundPlay,
      screenOffAudio: screenOffAudio ?? this.screenOffAudio,
      rememberPosition: rememberPosition ?? this.rememberPosition,
      audioBoost: audioBoost ?? this.audioBoost,
      audioDelay: audioDelay ?? this.audioDelay,
      equalizer: equalizer ?? this.equalizer,
      showThumbnailOnSeek: showThumbnailOnSeek ?? this.showThumbnailOnSeek,
      lockOrientation: lockOrientation ?? this.lockOrientation,
    );
  }
}

class SettingsProvider extends ChangeNotifier {
  PlayerSettings _settings = const PlayerSettings();

  PlayerSettings get settings => _settings;

  SettingsProvider() {
    _loadSettings();
  }

  Future<void> _loadSettings() async {
    final prefs = await SharedPreferences.getInstance();
    _settings = PlayerSettings(
      decoder: DecoderType.values[prefs.getInt('decoder') ?? 2],
      aspectRatio: AspectRatio.values[prefs.getInt('aspect_ratio') ?? 0],
      playbackSpeed: prefs.getDouble('playback_speed') ?? 1.0,
      hardwareAcceleration: prefs.getBool('hw_accel') ?? true,
      gesturesEnabled: prefs.getBool('gestures') ?? true,
      doubleTapSeek: prefs.getBool('double_tap_seek') ?? true,
      seekDuration: prefs.getInt('seek_duration') ?? 10,
      autoPlayNext: prefs.getBool('auto_play_next') ?? true,
      loopPlayback: prefs.getBool('loop') ?? false,
      shufflePlayback: prefs.getBool('shuffle') ?? false,
      subtitleSize:
          SubtitleSize.values[prefs.getInt('subtitle_size') ?? 1],
      subtitleEncoding: prefs.getString('subtitle_encoding') ?? 'UTF-8',
      subtitleBold: prefs.getBool('subtitle_bold') ?? false,
      subtitleDelay: prefs.getInt('subtitle_delay') ?? 0,
      subtitleTextScale: prefs.getDouble('subtitle_scale') ?? 1.0,
      backgroundPlay: prefs.getBool('background_play') ?? false,
      screenOffAudio: prefs.getBool('screen_off_audio') ?? false,
      rememberPosition: prefs.getBool('remember_pos') ?? true,
      audioBoost: prefs.getDouble('audio_boost') ?? 1.0,
      audioDelay: prefs.getInt('audio_delay') ?? 0,
      equalizer: prefs.getBool('equalizer') ?? false,
      showThumbnailOnSeek: prefs.getBool('seek_thumbnail') ?? true,
      lockOrientation: prefs.getBool('lock_orientation') ?? false,
    );
    notifyListeners();
  }

  Future<void> update(PlayerSettings updated) async {
    _settings = updated;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('decoder', updated.decoder.index);
    await prefs.setInt('aspect_ratio', updated.aspectRatio.index);
    await prefs.setDouble('playback_speed', updated.playbackSpeed);
    await prefs.setBool('hw_accel', updated.hardwareAcceleration);
    await prefs.setBool('gestures', updated.gesturesEnabled);
    await prefs.setBool('double_tap_seek', updated.doubleTapSeek);
    await prefs.setInt('seek_duration', updated.seekDuration);
    await prefs.setBool('auto_play_next', updated.autoPlayNext);
    await prefs.setBool('loop', updated.loopPlayback);
    await prefs.setBool('shuffle', updated.shufflePlayback);
    await prefs.setInt('subtitle_size', updated.subtitleSize.index);
    await prefs.setString('subtitle_encoding', updated.subtitleEncoding);
    await prefs.setBool('subtitle_bold', updated.subtitleBold);
    await prefs.setInt('subtitle_delay', updated.subtitleDelay);
    await prefs.setDouble('subtitle_scale', updated.subtitleTextScale);
    await prefs.setBool('background_play', updated.backgroundPlay);
    await prefs.setBool('screen_off_audio', updated.screenOffAudio);
    await prefs.setBool('remember_pos', updated.rememberPosition);
    await prefs.setDouble('audio_boost', updated.audioBoost);
    await prefs.setInt('audio_delay', updated.audioDelay);
    await prefs.setBool('equalizer', updated.equalizer);
    await prefs.setBool('seek_thumbnail', updated.showThumbnailOnSeek);
    await prefs.setBool('lock_orientation', updated.lockOrientation);
    notifyListeners();
  }

  // Saved network streams
  List<Map<String, String>> _savedStreams = [];
  List<Map<String, String>> get savedStreams => _savedStreams;

  Future<void> loadSavedStreams() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getStringList('saved_streams') ?? [];
    _savedStreams = raw.map((s) {
      final parts = s.split('|||');
      return {'name': parts[0], 'url': parts[1]};
    }).toList();
    notifyListeners();
  }

  Future<void> addStream(String name, String url) async {
    _savedStreams.add({'name': name, 'url': url});
    await _persistStreams();
  }

  Future<void> removeStream(int index) async {
    _savedStreams.removeAt(index);
    await _persistStreams();
  }

  Future<void> _persistStreams() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(
      'saved_streams',
      _savedStreams.map((s) => '${s['name']}|||${s['url']}').toList(),
    );
    notifyListeners();
  }

  // Resume positions
  Map<String, int> _resumePositions = {};

  Future<void> savePosition(String path, int milliseconds) async {
    _resumePositions[path] = milliseconds;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('pos_${path.hashCode}', milliseconds);
  }

  Future<int> getPosition(String path) async {
    if (_resumePositions.containsKey(path)) {
      return _resumePositions[path]!;
    }
    final prefs = await SharedPreferences.getInstance();
    return prefs.getInt('pos_${path.hashCode}') ?? 0;
  }
}
