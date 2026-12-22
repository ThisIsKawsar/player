import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

enum DownloadStatus { queued, running, done, failed, canceled }

/// One saved (or saving) network video.
class DownloadTask {
  final String id;
  final String title;
  final String sourceUrl;
  final String quality; // "1080p", "Audio"
  final String? thumbnailUrl;
  final DateTime createdAt;

  /// The links to fetch: picture (or everything) and, for split streams,
  /// the separate sound.
  final String videoUrl;
  final String? audioUrl;
  final Map<String, String> headers;

  DownloadStatus status;
  double progress; // 0..1
  int bytes;
  String? error;
  List<String> files;

  DownloadTask({
    required this.id,
    required this.title,
    required this.sourceUrl,
    required this.quality,
    required this.videoUrl,
    required this.createdAt,
    this.audioUrl,
    this.thumbnailUrl,
    this.headers = const {},
    this.status = DownloadStatus.queued,
    this.progress = 0,
    this.bytes = 0,
    this.error,
    this.files = const [],
  });

  bool get isActive =>
      status == DownloadStatus.queued || status == DownloadStatus.running;

  /// What the player opens: the file, or an mpv merge of picture + sound.
  String? get playPath {
    if (status != DownloadStatus.done || files.isEmpty) return null;
    if (files.length == 1) return files.first;
    String esc(String s) => '%${utf8.encode(s).length}%$s';
    const hdr = '!new_stream;!no_clip;!no_chapters;';
    return 'edl://${files.map((f) => '$hdr${esc(f)}').join(';')}';
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'source': sourceUrl,
    'quality': quality,
    'thumb': thumbnailUrl,
    'created': createdAt.millisecondsSinceEpoch,
    'video': videoUrl,
    'audio': audioUrl,
    'headers': headers,
    // Unfinished downloads can't resume after a restart: mark them failed.
    'status': (isActive ? DownloadStatus.failed : status).name,
    'progress': progress,
    'bytes': bytes,
    'error': isActive ? 'Interrupted' : error,
    'files': files,
  };

  factory DownloadTask.fromJson(Map<String, dynamic> j) => DownloadTask(
    id: j['id'] as String,
    title: j['title'] as String,
    sourceUrl: j['source'] as String,
    quality: j['quality'] as String? ?? '',
    thumbnailUrl: j['thumb'] as String?,
    createdAt: DateTime.fromMillisecondsSinceEpoch(
      (j['created'] as num?)?.toInt() ?? 0,
    ),
    videoUrl: j['video'] as String,
    audioUrl: j['audio'] as String?,
    headers: (j['headers'] as Map?)?.cast<String, String>() ?? const {},
    status: DownloadStatus.values.firstWhere(
      (s) => s.name == j['status'],
      orElse: () => DownloadStatus.failed,
    ),
    progress: (j['progress'] as num?)?.toDouble() ?? 0,
    bytes: (j['bytes'] as num?)?.toInt() ?? 0,
    error: j['error'] as String?,
    files: (j['files'] as List?)?.cast<String>() ?? const [],
  );
}

class _Canceled implements Exception {}

/// Saves network videos for offline playback, one at a time.
///
/// HLS playlists are saved segment by segment into one file; plain links
/// are fetched in 8 MB ranges (YouTube cuts long single requests off).
/// Split YouTube streams stay two files that the player merges.
class DownloadManager extends ChangeNotifier {
  static const _key = 'downloads_v1';
  static const _chunk = 8 * 1024 * 1024;
  static const _timeout = Duration(seconds: 30);

  final List<DownloadTask> _tasks = [];
  bool _running = false;
  final Set<String> _cancel = {};

  DownloadManager() {
    _load();
  }

  List<DownloadTask> get tasks => List.unmodifiable(_tasks);

  Future<void> _load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_key);
      if (raw == null) return;
      for (final e in jsonDecode(raw) as List) {
        final t = DownloadTask.fromJson(e as Map<String, dynamic>);
        // Skip tasks added while this was loading.
        if (_tasks.any((x) => x.id == t.id)) continue;
        _tasks.add(t);
      }
      notifyListeners();
    } catch (e) {
      debugPrint('Downloads load failed: $e');
    }
  }

  Future<void> _persist() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _key,
        jsonEncode(_tasks.map((t) => t.toJson()).toList()),
      );
    } catch (e) {
      debugPrint('Downloads save failed: $e');
    }
  }

  /// Queues a download and returns at once.
  void add({
    required String title,
    required String sourceUrl,
    required String quality,
    required String videoUrl,
    String? audioUrl,
    String? thumbnailUrl,
    Map<String, String> headers = const {},
  }) {
    _tasks.insert(
      0,
      DownloadTask(
        id: DateTime.now().microsecondsSinceEpoch.toString(),
        title: title,
        sourceUrl: sourceUrl,
        quality: quality,
        videoUrl: videoUrl,
        audioUrl: audioUrl,
        thumbnailUrl: thumbnailUrl,
        headers: headers,
        createdAt: DateTime.now(),
      ),
    );
    notifyListeners();
    _persist();
    _pump();
  }

  void cancel(DownloadTask t) {
    if (t.status == DownloadStatus.queued) {
      t.status = DownloadStatus.canceled;
      notifyListeners();
      _persist();
    } else if (t.status == DownloadStatus.running) {
      _cancel.add(t.id);
    }
  }

  /// Starts a failed / canceled download again from the beginning.
  void retry(DownloadTask t) {
    if (t.isActive) return;
    t
      ..status = DownloadStatus.queued
      ..progress = 0
      ..bytes = 0
      ..error = null;
    notifyListeners();
    _pump();
  }

  Future<void> remove(DownloadTask t) async {
    cancel(t);
    _tasks.remove(t);
    for (final f in t.files) {
      try {
        await File(f).delete();
      } catch (_) {}
    }
    notifyListeners();
    await _persist();
  }

  Future<void> _pump() async {
    if (_running) return;
    _running = true;
    try {
      while (true) {
        final next = _tasks.reversed
            .where((t) => t.status == DownloadStatus.queued)
            .firstOrNull;
        if (next == null) break;
        await _run(next);
      }
    } finally {
      _running = false;
    }
  }

  Future<Directory> _dir() async {
    Directory? base;
    if (Platform.isAndroid) base = await getExternalStorageDirectory();
    base ??= await getApplicationDocumentsDirectory();
    final dir = Directory(p.join(base.path, 'Downloads'));
    await dir.create(recursive: true);
    return dir;
  }

  static String _safeName(String s) {
    final clean = s.replaceAll(RegExp(r'[\\/:*?"<>|\n\r\t]'), ' ').trim();
    return (clean.isEmpty ? 'video' : clean).characters(80);
  }

  Future<void> _run(DownloadTask t) async {
    t.status = DownloadStatus.running;
    t.progress = 0;
    t.bytes = 0;
    notifyListeners();
    final client = http.Client();
    final written = <String>[];
    try {
      final dir = await _dir();
      final base = p.join(dir.path, '${_safeName(t.title)} [${t.id}]');
      final parts = [t.videoUrl, if (t.audioUrl != null) t.audioUrl!];
      for (final (i, url) in parts.indexed) {
        final isAudio = i == 1;
        final file = await _fetch(
          client,
          t,
          url,
          '$base${isAudio ? '.audio' : ''}',
          (frac) {
            t.progress = (i + frac) / parts.length;
            notifyListeners();
          },
        );
        written.add(file);
      }
      t.files = written;
      t.status = DownloadStatus.done;
      t.progress = 1;
    } on _Canceled {
      t.status = DownloadStatus.canceled;
      await _deleteAll(written);
      await _deletePartial(t);
    } catch (e) {
      t.status = DownloadStatus.failed;
      t.error = e is HttpException ? e.message : '$e';
      await _deleteAll(written);
      await _deletePartial(t);
    } finally {
      _cancel.remove(t.id);
      client.close();
      notifyListeners();
      await _persist();
    }
  }

  Future<void> _deleteAll(List<String> files) async {
    for (final f in files) {
      try {
        await File(f).delete();
      } catch (_) {}
    }
  }

  Future<void> _deletePartial(DownloadTask t) async {
    try {
      final dir = await _dir();
      await for (final f in dir.list()) {
        if (f.path.contains('[${t.id}]')) await f.delete();
      }
    } catch (_) {}
  }

  void _checkCancel(DownloadTask t) {
    if (_cancel.contains(t.id)) throw _Canceled();
  }

  /// Saves [url] to [basePath] + a fitting extension; returns the path.
  Future<String> _fetch(
    http.Client client,
    DownloadTask t,
    String url,
    String basePath,
    void Function(double) onProgress,
  ) async {
    final head = await _get(client, url, t.headers, range: 'bytes=0-2047');
    final firstBytes = head.bodyBytes;
    final text = utf8.decode(
      firstBytes.take(16).toList(),
      allowMalformed: true,
    );
    if (text.startsWith('#EXTM3U')) {
      return _fetchHls(client, t, url, basePath, onProgress);
    }
    final type = head.headers['content-type'] ?? '';
    return _fetchRanges(client, t, url, '$basePath${_extFor(type, url)}', (
      done,
      total,
    ) {
      if (total > 0) onProgress(done / total);
    });
  }

  static String _extFor(String contentType, String url) {
    final c = contentType.toLowerCase();
    if (c.contains('webm')) return '.webm';
    if (c.contains('audio/mp4')) return '.m4a';
    if (c.contains('mp4')) return '.mp4';
    if (c.contains('mpeg') && c.contains('audio')) return '.mp3';
    if (c.contains('matroska')) return '.mkv';
    if (c.contains('mp2t')) return '.ts';
    final ext = p.extension(Uri.tryParse(url)?.path ?? '').toLowerCase();
    if (ext.length > 1 && ext.length <= 5) return ext;
    return '.mp4';
  }

  Future<http.Response> _get(
    http.Client client,
    String url,
    Map<String, String> headers, {
    String? range,
  }) async {
    Object? last;
    for (var attempt = 0; attempt < 4; attempt++) {
      try {
        final res = await client
            .get(
              Uri.parse(url),
              headers: {...headers, if (range != null) 'Range': range},
            )
            .timeout(_timeout);
        if (res.statusCode == 200 || res.statusCode == 206) return res;
        last = HttpException('Server answered ${res.statusCode}');
        if (res.statusCode == 403 || res.statusCode == 404) break;
      } catch (e) {
        last = e;
      }
      await Future<void>.delayed(Duration(seconds: 1 << attempt));
    }
    throw last ?? const HttpException('Download failed');
  }

  Future<String> _fetchRanges(
    http.Client client,
    DownloadTask t,
    String url,
    String path,
    void Function(int done, int total) onProgress,
  ) async {
    final file = File(path);
    final sink = file.openWrite();
    try {
      var offset = 0, total = -1;
      while (total < 0 || offset < total) {
        _checkCancel(t);
        final end = total > 0
            ? (offset + _chunk - 1).clamp(0, total - 1)
            : offset + _chunk - 1;
        final res = await _get(
          client,
          url,
          t.headers,
          range: 'bytes=$offset-$end',
        );
        if (res.statusCode == 200) {
          // Server ignores ranges: this is the whole file.
          sink.add(res.bodyBytes);
          offset = total = res.bodyBytes.length;
          t.bytes += res.bodyBytes.length;
          onProgress(offset, total);
          break;
        }
        final cr = res.headers['content-range'] ?? '';
        final m = RegExp(r'/(\d+)').firstMatch(cr);
        if (m != null) total = int.parse(m.group(1)!);
        if (res.bodyBytes.isEmpty) break;
        sink.add(res.bodyBytes);
        offset += res.bodyBytes.length;
        t.bytes += res.bodyBytes.length;
        onProgress(offset, total);
        if (total < 0) break; // no size given: single response
      }
    } finally {
      await sink.close();
    }
    return path;
  }

  Future<String> _fetchHls(
    http.Client client,
    DownloadTask t,
    String url,
    String basePath,
    void Function(double) onProgress,
  ) async {
    var playlistUrl = url;
    var lines = const LineSplitter().convert(
      utf8.decode((await _get(client, url, t.headers)).bodyBytes),
    );
    // Master playlist: take the highest-bandwidth variant.
    if (lines.any((l) => l.startsWith('#EXT-X-STREAM-INF'))) {
      var best = -1;
      String? bestUrl;
      for (var i = 0; i < lines.length; i++) {
        if (!lines[i].startsWith('#EXT-X-STREAM-INF')) continue;
        final bw =
            int.tryParse(
              RegExp(r'BANDWIDTH=(\d+)').firstMatch(lines[i])?.group(1) ?? '',
            ) ??
            0;
        final next = lines
            .skip(i + 1)
            .firstWhere(
              (l) => l.trim().isNotEmpty && !l.startsWith('#'),
              orElse: () => '',
            );
        if (next.isNotEmpty && bw > best) {
          best = bw;
          bestUrl = Uri.parse(url).resolve(next.trim()).toString();
        }
      }
      if (bestUrl == null) throw const HttpException('Empty playlist');
      playlistUrl = bestUrl;
      lines = const LineSplitter().convert(
        utf8.decode((await _get(client, playlistUrl, t.headers)).bodyBytes),
      );
    }
    if (!lines.any((l) => l.startsWith('#EXT-X-ENDLIST'))) {
      throw const HttpException('Live streams can\'t be downloaded');
    }
    final base = Uri.parse(playlistUrl);
    String? init;
    final segments = <String>[];
    for (final raw in lines) {
      final l = raw.trim();
      if (l.startsWith('#EXT-X-KEY') && !l.contains('METHOD=NONE')) {
        throw const HttpException('This stream is encrypted');
      }
      if (l.startsWith('#EXT-X-MAP')) {
        final u = RegExp(r'URI="([^"]+)"').firstMatch(l)?.group(1);
        if (u != null) init = base.resolve(u).toString();
      } else if (l.isNotEmpty && !l.startsWith('#')) {
        segments.add(base.resolve(l).toString());
      }
    }
    if (segments.isEmpty) throw const HttpException('Empty playlist');
    // The player probes the content, so the extension is only a hint.
    final isAudioOnly = basePath.endsWith('.audio');
    final ext = init != null
        ? (isAudioOnly ? '.m4a' : '.mp4')
        : (isAudioOnly ? '.aac' : '.ts');
    final path = '$basePath$ext';
    final sink = File(path).openWrite();
    try {
      if (init != null) {
        final r = await _get(client, init, t.headers);
        sink.add(r.bodyBytes);
      }
      for (final (i, seg) in segments.indexed) {
        _checkCancel(t);
        final r = await _get(client, seg, t.headers);
        sink.add(r.bodyBytes);
        t.bytes += r.bodyBytes.length;
        onProgress((i + 1) / segments.length);
      }
    } finally {
      await sink.close();
    }
    return path;
  }
}

extension on String {
  String characters(int max) => length <= max ? this : substring(0, max);
}
