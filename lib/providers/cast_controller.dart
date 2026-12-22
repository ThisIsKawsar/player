import 'dart:async';

import 'package:flutter/foundation.dart';

import '../utils/dlna.dart';

/// The current cast session (one TV at a time).
class CastController extends ChangeNotifier {
  final List<DlnaDevice> _devices = [];
  bool _scanning = false;
  StreamSubscription<DlnaDevice>? _scan;

  DlnaDevice? _device;
  String? _title;
  DlnaStatus _status = const DlnaStatus(
    'STOPPED',
    Duration.zero,
    Duration.zero,
  );
  bool _starting = false;
  String? _error;
  Timer? _poll;

  List<DlnaDevice> get devices => List.unmodifiable(_devices);
  bool get scanning => _scanning;
  DlnaDevice? get device => _device;
  bool get isCasting => _device != null;
  bool get starting => _starting;
  String? get title => _title;
  DlnaStatus get status => _status;
  String? get error => _error;

  void scan() {
    _scan?.cancel();
    _devices.clear();
    _scanning = true;
    _error = null;
    notifyListeners();
    _scan = Dlna.discover().listen(
      (d) {
        if (_devices.any((e) => e.location == d.location)) return;
        _devices.add(d);
        notifyListeners();
      },
      onError: (Object e) {
        _error = 'Could not search the network. Is Wi-Fi on?';
        notifyListeners();
      },
      onDone: () {
        _scanning = false;
        notifyListeners();
      },
    );
  }

  Future<bool> cast(
    DlnaDevice d,
    String url, {
    required String title,
    Duration start = Duration.zero,
    bool audioOnly = false,
  }) async {
    _starting = true;
    _error = null;
    _device = d;
    _title = title;
    notifyListeners();
    try {
      final lower = url.toLowerCase();
      final mime = lower.contains('.m3u8') || lower.contains('/hls')
          ? 'application/vnd.apple.mpegurl'
          : audioOnly
          ? 'audio/mp4'
          : 'video/mp4';
      await Dlna.play(d, url, title: title, mime: mime, start: start);
      _startPolling();
      return true;
    } catch (e) {
      _error = '$e';
      _device = null;
      return false;
    } finally {
      _starting = false;
      notifyListeners();
    }
  }

  void _startPolling() {
    _poll?.cancel();
    _poll = Timer.periodic(const Duration(seconds: 1), (_) async {
      final d = _device;
      if (d == null) return;
      try {
        _status = await Dlna.status(d);
        notifyListeners();
      } catch (_) {}
    });
  }

  Future<void> playPause() async {
    final d = _device;
    if (d == null) return;
    try {
      _status.isPlaying ? await Dlna.pause(d) : await Dlna.resume(d);
    } catch (e) {
      _error = '$e';
      notifyListeners();
    }
  }

  Future<void> seek(Duration to) async {
    final d = _device;
    if (d == null) return;
    try {
      await Dlna.seek(d, to.isNegative ? Duration.zero : to);
    } catch (e) {
      _error = '$e';
      notifyListeners();
    }
  }

  /// Stops the TV and returns where it was (to continue on the phone).
  Future<Duration> stop() async {
    final d = _device;
    final at = _status.position;
    _poll?.cancel();
    _device = null;
    _status = const DlnaStatus('STOPPED', Duration.zero, Duration.zero);
    notifyListeners();
    if (d != null) {
      try {
        await Dlna.stop(d);
      } catch (_) {}
    }
    return at;
  }

  @override
  void dispose() {
    _scan?.cancel();
    _poll?.cancel();
    super.dispose();
  }
}
