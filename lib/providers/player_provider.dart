import 'package:flutter/foundation.dart';
import 'package:media_kit/media_kit.dart';
import '../models/media_item.dart';

class PlayerProvider extends ChangeNotifier {
  Player? _player;
  List<MediaItem> _queue = [];
  int _currentIndex = -1;
  bool _isPlaying = false;
  bool _isBuffering = false;
  Duration _position = Duration.zero;
  Duration _duration = Duration.zero;
  double _volume = 1.0;
  double _speed = 1.0;
  bool _isMuted = false;
  double _brightness = 0.5;
  int _audioTrack = 0;
  int _subtitleTrack = -1;
  String? _externalSubtitlePath;
  bool _isFullscreen = false;
  bool _repeat = false;
  bool _shuffle = false;
  String? _error;
  bool _isHardwareDecoder = true;

  Player? get player => _player;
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
  double get speed => _speed;
  bool get isMuted => _isMuted;
  double get brightness => _brightness;
  int get audioTrack => _audioTrack;
  int get subtitleTrack => _subtitleTrack;
  bool get isFullscreen => _isFullscreen;
  bool get repeat => _repeat;
  bool get shuffle => _shuffle;
  String? get error => _error;
  bool get isHardwareDecoder => _isHardwareDecoder;
  String? get externalSubtitlePath => _externalSubtitlePath;

  double get progress {
    if (duration.inMilliseconds == 0) return 0;
    return (position.inMilliseconds / duration.inMilliseconds).clamp(0.0, 1.0);
  }

  void initPlayer({bool hardware = true}) {
    _player?.dispose();
    _isHardwareDecoder = hardware;
    _error = null;

    _player = Player(
      configuration: PlayerConfiguration(
        // Use logLevel to suppress verbose native logs
        logLevel: MPVLogLevel.warn,
        // title shown in system media controls
        title: 'Encore',
      ),
    );
    _setupListeners();
    notifyListeners();
  }

  void _setupListeners() {
    if (_player == null) return;

    _player!.stream.playing.listen((v) {
      _isPlaying = v;
      notifyListeners();
    });

    _player!.stream.buffering.listen((v) {
      _isBuffering = v;
      notifyListeners();
    });

    _player!.stream.position.listen((v) {
      _position = v;
      notifyListeners();
    });

    _player!.stream.duration.listen((v) {
      _duration = v;
      notifyListeners();
    });

    _player!.stream.volume.listen((v) {
      _volume = v / 100;
    });

    _player!.stream.error.listen((err) {
      if (err.isNotEmpty) {
        _error = err;
        // Auto-retry with software decoder if hardware failed
        if (_isHardwareDecoder && _error!.toLowerCase().contains('decoder')) {
          _retryWithSoftware();
        }
        notifyListeners();
      }
    });

    _player!.stream.completed.listen((completed) {
      if (completed) _onCompleted();
    });
  }

  Future<void> _retryWithSoftware() async {
    final current = currentItem;
    if (current == null) return;
    _error = null;
    initPlayer(hardware: false);
    await Future.delayed(const Duration(milliseconds: 300));
    await _player!.open(Media(current.path));
    notifyListeners();
  }

  void clearError() {
    _error = null;
    notifyListeners();
  }

  void _onCompleted() {
    if (_repeat) {
      _player?.seek(Duration.zero);
      _player?.play();
    } else {
      playNext();
    }
  }

  Future<void> open(MediaItem item, {List<MediaItem>? queue, int? index}) async {
    if (_player == null) initPlayer();
    _error = null;

    if (queue != null) {
      _queue = queue;
      _currentIndex = index ?? 0;
    } else {
      _queue = [item];
      _currentIndex = 0;
    }

    await _player!.open(Media(item.path));
    notifyListeners();
  }

  Future<void> playPause() async => _player?.playOrPause();

  Future<void> seekTo(Duration position) async => _player?.seek(position);

  Future<void> seekRelative(Duration offset) async {
    final target = _position + offset;
    await _player?.seek(target.isNegative ? Duration.zero : target);
  }

  Future<void> setVolume(double volume) async {
    _volume = volume.clamp(0.0, 1.0);
    await _player?.setVolume(_volume * 100);
    notifyListeners();
  }

  Future<void> toggleMute() async {
    _isMuted = !_isMuted;
    await _player?.setVolume(_isMuted ? 0 : _volume * 100);
    notifyListeners();
  }

  Future<void> setSpeed(double speed) async {
    _speed = speed;
    await _player?.setRate(speed);
    notifyListeners();
  }

  Future<void> playNext() async {
    if (_queue.isEmpty) return;
    if (_shuffle) {
      _currentIndex =
          (DateTime.now().millisecondsSinceEpoch % _queue.length).toInt();
    } else if (_currentIndex < _queue.length - 1) {
      _currentIndex++;
    } else {
      return;
    }
    _error = null;
    await _player!.open(Media(_queue[_currentIndex].path));
    notifyListeners();
  }

  Future<void> playPrevious() async {
    if (_queue.isEmpty) return;
    if (_position.inSeconds > 3) {
      await _player?.seek(Duration.zero);
      return;
    }
    if (_currentIndex > 0) {
      _currentIndex--;
      _error = null;
      await _player!.open(Media(_queue[_currentIndex].path));
      notifyListeners();
    }
  }

  Future<void> playAtIndex(int index) async {
    if (index < 0 || index >= _queue.length) return;
    _currentIndex = index;
    _error = null;
    await _player!.open(Media(_queue[index].path));
    notifyListeners();
  }

  void toggleRepeat() {
    _repeat = !_repeat;
    notifyListeners();
  }

  void toggleShuffle() {
    _shuffle = !_shuffle;
    notifyListeners();
  }

  void setFullscreen(bool v) {
    _isFullscreen = v;
    notifyListeners();
  }

  void setBrightness(double v) {
    _brightness = v.clamp(0.0, 1.0);
    notifyListeners();
  }

  void setAudioTrack(int index) {
    _audioTrack = index;
    notifyListeners();
  }

  void setSubtitleTrack(int index) {
    _subtitleTrack = index;
    notifyListeners();
  }

  void setExternalSubtitle(String path) {
    _externalSubtitlePath = path;
    notifyListeners();
  }

  @override
  void dispose() {
    _player?.dispose();
    super.dispose();
  }
}
