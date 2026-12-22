import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// A network link the user played, with what was learned about it.
class NetworkEntry {
  final String url;
  final String? title;
  final String? author;
  final String? thumbnailUrl;
  final bool isLive;
  final DateTime lastPlayed;
  final bool favourite;

  const NetworkEntry({
    required this.url,
    required this.lastPlayed,
    this.title,
    this.author,
    this.thumbnailUrl,
    this.isLive = false,
    this.favourite = false,
  });

  NetworkEntry copyWith({
    String? title,
    String? author,
    String? thumbnailUrl,
    bool? isLive,
    DateTime? lastPlayed,
    bool? favourite,
  }) => NetworkEntry(
    url: url,
    title: title ?? this.title,
    author: author ?? this.author,
    thumbnailUrl: thumbnailUrl ?? this.thumbnailUrl,
    isLive: isLive ?? this.isLive,
    lastPlayed: lastPlayed ?? this.lastPlayed,
    favourite: favourite ?? this.favourite,
  );

  /// Title, else something readable from the link itself.
  String get displayTitle {
    if (title?.isNotEmpty ?? false) return title!;
    final uri = Uri.tryParse(url);
    final seg = uri?.pathSegments.where((s) => s.isNotEmpty).lastOrNull;
    if (seg != null) {
      try {
        return Uri.decodeComponent(seg);
      } catch (_) {
        return seg;
      }
    }
    return uri?.host.isNotEmpty == true ? uri!.host : url;
  }

  Map<String, dynamic> toJson() => {
    'url': url,
    'title': title,
    'author': author,
    'thumb': thumbnailUrl,
    'live': isLive,
    'at': lastPlayed.millisecondsSinceEpoch,
    'fav': favourite,
  };

  factory NetworkEntry.fromJson(Map<String, dynamic> j) => NetworkEntry(
    url: j['url'] as String,
    title: j['title'] as String?,
    author: j['author'] as String?,
    thumbnailUrl: j['thumb'] as String?,
    isLive: j['live'] == true,
    lastPlayed: DateTime.fromMillisecondsSinceEpoch(
      (j['at'] as num?)?.toInt() ?? 0,
    ),
    favourite: j['fav'] == true,
  );
}

/// HTTP headers sent with network streams (not with YouTube, whose links
/// need their own).
class StreamHeaders {
  final String userAgent;
  final String referer;
  final String cookies;

  /// One "Name: value" per line.
  final String extra;

  const StreamHeaders({
    this.userAgent = '',
    this.referer = '',
    this.cookies = '',
    this.extra = '',
  });

  bool get isEmpty =>
      userAgent.trim().isEmpty &&
      referer.trim().isEmpty &&
      cookies.trim().isEmpty &&
      extra.trim().isEmpty;

  /// Header lines other than User-Agent and Referer (mpv sets those two
  /// through their own options).
  List<String> get fieldLines => [
    if (cookies.trim().isNotEmpty) 'Cookie: ${cookies.trim()}',
    for (final l in const LineSplitter().convert(extra))
      if (l.contains(':') && l.trim().isNotEmpty) l.trim(),
  ];

  /// Every header as a map (for downloads and casting checks).
  Map<String, String> get asMap => {
    if (userAgent.trim().isNotEmpty) 'User-Agent': userAgent.trim(),
    if (referer.trim().isNotEmpty) 'Referer': referer.trim(),
    for (final l in fieldLines)
      l.substring(0, l.indexOf(':')).trim(): l
          .substring(l.indexOf(':') + 1)
          .trim(),
  };

  Map<String, dynamic> toJson() => {
    'ua': userAgent,
    'ref': referer,
    'cookie': cookies,
    'extra': extra,
  };

  factory StreamHeaders.fromJson(Map<String, dynamic> j) => StreamHeaders(
    userAgent: j['ua'] as String? ?? '',
    referer: j['ref'] as String? ?? '',
    cookies: j['cookie'] as String? ?? '',
    extra: j['extra'] as String? ?? '',
  );
}

/// History, favourites and header settings of the Network tab.
class NetworkLibrary extends ChangeNotifier {
  static const _historyKey = 'network_history_v1';
  static const _headersKey = 'network_headers_v1';
  static const _maxHistory = 100;

  final List<NetworkEntry> _entries = [];
  StreamHeaders _headers = const StreamHeaders();

  NetworkLibrary() {
    _load();
  }

  /// Most recent first (favourites included).
  List<NetworkEntry> get history => List.unmodifiable(_entries);
  List<NetworkEntry> get favourites =>
      _entries.where((e) => e.favourite).toList();
  StreamHeaders get headers => _headers;

  NetworkEntry? entryFor(String url) {
    for (final e in _entries) {
      if (e.url == url) return e;
    }
    return null;
  }

  bool isFavourite(String url) => entryFor(url)?.favourite ?? false;

  Future<void> _load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_historyKey);
      if (raw != null) {
        for (final e in jsonDecode(raw) as List) {
          _entries.add(NetworkEntry.fromJson(e as Map<String, dynamic>));
        }
      } else {
        // First run with history: carry over the old "Recent links".
        final old = prefs.getStringList('recent_network_links') ?? const [];
        final now = DateTime.now();
        for (final (i, url) in old.indexed) {
          _entries.add(
            NetworkEntry(
              url: url,
              lastPlayed: now.subtract(Duration(minutes: i)),
            ),
          );
        }
      }
      final h = prefs.getString(_headersKey);
      if (h != null) {
        _headers = StreamHeaders.fromJson(
          jsonDecode(h) as Map<String, dynamic>,
        );
      }
      notifyListeners();
    } catch (e) {
      debugPrint('NetworkLibrary load failed: $e');
    }
  }

  /// Moves [url] to the top of the history (adding it if new).
  Future<void> recordPlay(String url, {String? title}) async {
    final old = entryFor(url);
    _entries.removeWhere((e) => e.url == url);
    _entries.insert(
      0,
      (old ?? NetworkEntry(url: url, lastPlayed: DateTime.now())).copyWith(
        lastPlayed: DateTime.now(),
        title: title,
      ),
    );
    _trim();
    await _persist();
  }

  /// Fills in what the resolver found out (title, thumbnail...).
  Future<void> updateDetails(
    String url, {
    String? title,
    String? author,
    String? thumbnailUrl,
    bool? isLive,
  }) async {
    final i = _entries.indexWhere((e) => e.url == url);
    if (i < 0) return;
    _entries[i] = _entries[i].copyWith(
      title: title,
      author: author,
      thumbnailUrl: thumbnailUrl,
      isLive: isLive,
    );
    await _persist();
  }

  Future<void> toggleFavourite(String url, {String? title}) async {
    final i = _entries.indexWhere((e) => e.url == url);
    if (i < 0) {
      _entries.insert(
        0,
        NetworkEntry(
          url: url,
          title: title,
          lastPlayed: DateTime.now(),
          favourite: true,
        ),
      );
    } else {
      _entries[i] = _entries[i].copyWith(favourite: !_entries[i].favourite);
    }
    await _persist();
  }

  Future<void> remove(String url) async {
    _entries.removeWhere((e) => e.url == url);
    await _persist();
  }

  /// Clears the history but keeps favourites.
  Future<void> clearHistory() async {
    _entries.removeWhere((e) => !e.favourite);
    await _persist();
  }

  Future<void> setHeaders(StreamHeaders h) async {
    _headers = h;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_headersKey, jsonEncode(h.toJson()));
  }

  void _trim() {
    var extra = _entries.length - _maxHistory;
    for (var i = _entries.length - 1; i >= 0 && extra > 0; i--) {
      if (!_entries[i].favourite) {
        _entries.removeAt(i);
        extra--;
      }
    }
  }

  Future<void> _persist() async {
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _historyKey,
        jsonEncode(_entries.map((e) => e.toJson()).toList()),
      );
    } catch (e) {
      debugPrint('NetworkLibrary save failed: $e');
    }
  }
}
