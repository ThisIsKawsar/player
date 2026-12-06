import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Remembers playback position and duration per media path, persisted
/// across app launches. Used for resume and for "Continue watching".
class ResumeStore extends ChangeNotifier {
  static const _key = 'resume_positions_v2';
  static const _maxEntries = 300;

  // path -> [positionMs, durationMs]
  final Map<String, List<int>> _entries = {};

  ResumeStore() {
    _load();
  }

  Future<void> _load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_key);
      if (raw == null) return;
      final map = jsonDecode(raw) as Map<String, dynamic>;
      map.forEach((path, value) {
        if (value is List && value.length == 2) {
          _entries[path] = [
            (value[0] as num).toInt(),
            (value[1] as num).toInt(),
          ];
        }
      });
      notifyListeners();
    } catch (e) {
      debugPrint('ResumeStore load failed: $e');
    }
  }

  Duration position(String path) =>
      Duration(milliseconds: _entries[path]?[0] ?? 0);

  Duration? duration(String path) {
    final ms = _entries[path]?[1];
    return ms == null || ms <= 0 ? null : Duration(milliseconds: ms);
  }

  /// 0.0–1.0 watched fraction, or 0 if unknown.
  double progress(String path) {
    final e = _entries[path];
    if (e == null || e[1] <= 0) return 0;
    return (e[0] / e[1]).clamp(0.0, 1.0);
  }

  Future<void> save(String path, Duration position, Duration duration) async {
    if (position <= Duration.zero) return;
    // Finished (or within the last 3 s): start from the beginning next time.
    if (duration > Duration.zero &&
        position >= duration - const Duration(seconds: 3)) {
      await clear(path);
      return;
    }
    _entries.remove(path);
    _entries[path] = [position.inMilliseconds, duration.inMilliseconds];
    while (_entries.length > _maxEntries) {
      _entries.remove(_entries.keys.first);
    }
    notifyListeners();
    await _persist();
  }

  Future<void> clear(String path) async {
    if (_entries.remove(path) == null) return;
    notifyListeners();
    await _persist();
  }

  Future<void> _persist() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_key, jsonEncode(_entries));
    } catch (e) {
      debugPrint('ResumeStore save failed: $e');
    }
  }
}
