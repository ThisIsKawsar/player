import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import 'network_resolver.dart';

/// One entry of a network playlist (a YouTube playlist or an M3U list).
class PlaylistEntry {
  final String url;
  final String title;
  final String? thumbnailUrl;
  final String? group; // M3U group-title, e.g. "News"
  final Duration? duration;

  const PlaylistEntry({
    required this.url,
    required this.title,
    this.thumbnailUrl,
    this.group,
    this.duration,
  });
}

class NetworkPlaylist {
  final String title;
  final List<PlaylistEntry> entries;

  /// Entry to start with: the video the link pointed at, if any.
  final int startIndex;

  const NetworkPlaylist({
    required this.title,
    required this.entries,
    this.startIndex = 0,
  });
}

/// Turns playlist links into a list of playable entries.
class NetworkPlaylistLoader {
  static const _timeout = Duration(seconds: 20);
  static const _maxYouTubeEntries = 500;
  static const _maxM3uBytes = 20 * 1024 * 1024;

  /// True when [url] may be a playlist (worth a network round-trip).
  static bool mayBePlaylist(String url) =>
      youTubePlaylistId(url) != null || _looksLikeM3u(url);

  /// The playlist id of a YouTube link (`list=`), except auto-generated
  /// mixes and "Watch later", which the browse API doesn't serve.
  static String? youTubePlaylistId(String url) {
    if (!NetworkResolver.isYouTube(url)) return null;
    final id = Uri.tryParse(url.trim())?.queryParameters['list'];
    if (id == null || id.isEmpty) return null;
    if (id.startsWith('RD') || id == 'WL' || id == 'LL') return null;
    return id;
  }

  static bool _looksLikeM3u(String url) {
    final path = Uri.tryParse(url.trim())?.path.toLowerCase() ?? '';
    return path.endsWith('.m3u') || path.endsWith('.m3u8');
  }

  /// The playlist behind [url], or null if [url] is a single stream.
  static Future<NetworkPlaylist?> load(String url) async {
    final listId = youTubePlaylistId(url);
    if (listId != null) return _youTube(listId, url);
    if (_looksLikeM3u(url)) return _m3u(url);
    return null;
  }

  // ── YouTube ─────────────────────────────────────────────────────────
  // youtube_explode_dart's playlist reader no longer finds the videos
  // (YouTube moved them to "lockupViewModel"), so this asks the web
  // client's browse API directly and follows its continuations.

  static const _webClient = {
    'clientName': 'WEB',
    'clientVersion': '2.20251201.01.00',
    'hl': 'en',
  };

  static Future<NetworkPlaylist?> _youTube(String listId, String url) async {
    final client = http.Client();
    try {
      final entries = <PlaylistEntry>[];
      String? title;
      Map<String, dynamic> body = {'browseId': 'VL$listId'};
      for (var page = 0; page < 10; page++) {
        final res = await client
            .post(
              Uri.parse(
                'https://www.youtube.com/youtubei/v1/browse?prettyPrint=false',
              ),
              headers: {
                'Content-Type': 'application/json',
                'User-Agent':
                    'Mozilla/5.0 (Windows NT 10.0; Win64; x64) '
                    'AppleWebKit/537.36 (KHTML, like Gecko) '
                    'Chrome/131.0.0.0 Safari/537.36',
              },
              body: jsonEncode({
                'context': {'client': _webClient},
                ...body,
              }),
            )
            .timeout(_timeout);
        if (res.statusCode != 200) break;
        final json = jsonDecode(utf8.decode(res.bodyBytes));
        title ??= _pageTitle(json);
        final before = entries.length;
        _collectVideos(json, entries);
        if (entries.length >= _maxYouTubeEntries) break;
        final token = _continuation(json);
        if (token == null || entries.length == before) break;
        body = {'continuation': token};
      }
      if (entries.isEmpty) return null;
      final videoId = NetworkResolver.youTubeVideoId(url);
      final start = videoId == null
          ? 0
          : entries
                .indexWhere((e) => e.url.endsWith('v=$videoId'))
                .clamp(0, entries.length - 1);
      return NetworkPlaylist(
        title: title ?? 'YouTube playlist',
        entries: entries.take(_maxYouTubeEntries).toList(),
        startIndex: start,
      );
    } catch (_) {
      return null;
    } finally {
      client.close();
    }
  }

  static String? _pageTitle(Object? json) {
    final headers = <Object?>[];
    _find(json, 'pageHeaderRenderer', headers);
    for (final h in headers) {
      final t = (h as Map?)?['pageTitle'];
      if (t is String && t.isNotEmpty) return t;
    }
    return null;
  }

  static void _collectVideos(Object? json, List<PlaylistEntry> out) {
    final seen = out.map((e) => e.url).toSet();
    final lockups = <Object?>[];
    _find(json, 'lockupViewModel', lockups);
    for (final l in lockups) {
      if (l is! Map || l['contentType'] != 'LOCKUP_CONTENT_TYPE_VIDEO') {
        continue;
      }
      final id = l['contentId'] as String?;
      if (id == null) continue;
      final url = 'https://www.youtube.com/watch?v=$id';
      if (!seen.add(url)) continue;
      final meta = (l['metadata'] as Map?)?['lockupMetadataViewModel'] as Map?;
      final title = (meta?['title'] as Map?)?['content'] as String?;
      String? badge;
      final badges = <Object?>[];
      _find(l, 'thumbnailBadgeViewModel', badges);
      for (final b in badges) {
        final t = (b as Map?)?['text'];
        if (t is String && t.contains(':')) badge = t;
      }
      out.add(
        PlaylistEntry(
          url: url,
          title: title ?? id,
          thumbnailUrl: 'https://i.ytimg.com/vi/$id/mqdefault.jpg',
          duration: _parseClock(badge),
        ),
      );
    }
    // Older layout, still served to some regions.
    final renderers = <Object?>[];
    _find(json, 'playlistVideoRenderer', renderers);
    for (final r in renderers) {
      if (r is! Map) continue;
      final id = r['videoId'] as String?;
      if (id == null) continue;
      final url = 'https://www.youtube.com/watch?v=$id';
      if (!seen.add(url)) continue;
      final t = r['title'] as Map?;
      final title =
          (t?['simpleText'] as String?) ??
          ((t?['runs'] as List?)?.firstOrNull as Map?)?['text'] as String?;
      out.add(
        PlaylistEntry(
          url: url,
          title: title ?? id,
          thumbnailUrl: 'https://i.ytimg.com/vi/$id/mqdefault.jpg',
          duration: int.tryParse('${r['lengthSeconds']}') == null
              ? null
              : Duration(seconds: int.parse('${r['lengthSeconds']}')),
        ),
      );
    }
  }

  static String? _continuation(Object? json) {
    final cmds = <Object?>[];
    _find(json, 'continuationCommand', cmds);
    for (final c in cmds) {
      final t = (c as Map?)?['token'];
      if (t is String) return t;
    }
    return null;
  }

  static void _find(Object? o, String key, List<Object?> out) {
    if (o is Map) {
      o.forEach((k, v) {
        if (k == key) out.add(v);
        _find(v, key, out);
      });
    } else if (o is List) {
      for (final v in o) {
        _find(v, key, out);
      }
    }
  }

  static Duration? _parseClock(String? s) {
    if (s == null) return null;
    final parts = s.trim().split(':').map(int.tryParse).toList();
    if (parts.any((p) => p == null)) return null;
    var secs = 0;
    for (final p in parts) {
      secs = secs * 60 + p!;
    }
    return Duration(seconds: secs);
  }

  // ── M3U / IPTV ──────────────────────────────────────────────────────

  static Future<NetworkPlaylist?> _m3u(String url) async {
    final client = http.Client();
    try {
      final req = http.Request('GET', Uri.parse(url));
      final res = await client.send(req).timeout(_timeout);
      if (res.statusCode != 200) return null;
      final bytes = <int>[];
      await for (final chunk in res.stream.timeout(_timeout)) {
        bytes.addAll(chunk);
        if (bytes.length > _maxM3uBytes) break;
      }
      final text = utf8.decode(bytes, allowMalformed: true);
      return parseM3u(text, Uri.parse(url));
    } catch (_) {
      return null;
    } finally {
      client.close();
    }
  }

  /// A channel / media list. HLS playlists (which also start with #EXTM3U)
  /// give null: those are a single stream for the player.
  static NetworkPlaylist? parseM3u(String text, Uri base) {
    if (text.contains('#EXT-X-')) return null;
    final lines = const LineSplitter().convert(text);
    final entries = <PlaylistEntry>[];
    String? title, logo, group;
    Duration? duration;
    String? listTitle;
    final attrRe = RegExp(r'([\w-]+)="([^"]*)"');
    for (final raw in lines) {
      final line = raw.trim();
      if (line.isEmpty) continue;
      if (line.startsWith('#PLAYLIST:')) {
        listTitle = line.substring(10).trim();
      } else if (line.startsWith('#EXTINF:')) {
        final info = line.substring(8);
        final attrs = {
          for (final m in attrRe.allMatches(info)) m.group(1)!: m.group(2)!,
        };
        // The title follows the first comma outside quoted attributes.
        var inQuote = false, comma = -1;
        for (var i = 0; i < info.length; i++) {
          if (info[i] == '"') inQuote = !inQuote;
          if (info[i] == ',' && !inQuote) {
            comma = i;
            break;
          }
        }
        title = comma >= 0 ? info.substring(comma + 1).trim() : null;
        if (title?.isEmpty ?? true) title = attrs['tvg-name'];
        logo = attrs['tvg-logo'];
        group = attrs['group-title'];
        final secs = int.tryParse(info.split(RegExp(r'[ ,]')).first.trim());
        duration = secs != null && secs > 0 ? Duration(seconds: secs) : null;
      } else if (line.startsWith('#EXTGRP:')) {
        group = line.substring(8).trim();
      } else if (!line.startsWith('#')) {
        final resolved = base.resolve(line).toString();
        entries.add(
          PlaylistEntry(
            url: resolved,
            title: title ?? _nameFromUrl(resolved),
            thumbnailUrl: logo?.isNotEmpty == true ? logo : null,
            group: group?.isNotEmpty == true ? group : null,
            duration: duration,
          ),
        );
        title = logo = null;
        duration = null;
      }
    }
    if (entries.isEmpty) return null;
    return NetworkPlaylist(
      title: listTitle ?? _nameFromUrl(base.toString()),
      entries: entries,
    );
  }

  static String _nameFromUrl(String url) {
    final uri = Uri.tryParse(url);
    final seg = uri?.pathSegments.where((s) => s.isNotEmpty).lastOrNull;
    if (seg == null) return uri?.host ?? url;
    try {
      return Uri.decodeComponent(seg);
    } catch (_) {
      return seg;
    }
  }
}
