import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:http/http.dart' as http;
import 'package:youtube_explode_dart/youtube_explode_dart.dart';

/// Height used when the user picks "Auto": best quality up to Full HD.
const int kAutoQualityCap = 1080;

/// Quality caps offered in the UI (0 = Auto).
const List<int> kStreamQualityChoices = [0, 2160, 1440, 1080, 720, 480, 360];

/// "4K", "2K", "1080p"... for a video height. 0 means Auto.
String qualityName(int height) {
  if (height <= 0) return 'Auto';
  if (height >= 4320) return '8K';
  if (height >= 2160) return '4K';
  if (height >= 1440) return '2K';
  return '${height}p';
}

/// Picks the best option whose height is <= [cap] (0 = Auto); if every
/// option is above the cap, the lowest one.
T? pickByCap<T>(List<T> options, int Function(T) heightOf, int cap) {
  if (options.isEmpty) return null;
  final limit = cap <= 0 ? kAutoQualityCap : cap;
  final sorted = [...options]
    ..sort((a, b) => heightOf(b).compareTo(heightOf(a)));
  for (final o in sorted) {
    if (heightOf(o) <= limit) return o;
  }
  return sorted.last;
}

/// One selectable resolution of a resolved stream.
class StreamQuality {
  final int height;
  final String url; // ready to hand to mpv (may be an edl:// merge)
  final String detail; // e.g. "1920×1080 · 60fps · H.264"

  /// The separate picture and sound links behind [url] (for downloads).
  /// [audioUrl] is null when the video link carries its own sound.
  final String videoUrl;
  final String? audioUrl;

  const StreamQuality({
    required this.height,
    required this.url,
    required this.detail,
    required this.videoUrl,
    this.audioUrl,
  });

  String get label => qualityName(height);
}

class NetworkResolver {
  static final _yt = YoutubeExplode();

  static Future<ResolvedStream?> resolve(String url) async {
    if (isYouTube(url)) {
      return _resolveYouTube(url);
    }
    return ResolvedStream(streamUrl: url, title: null, isLive: false);
  }

  static bool isYouTube(String url) {
    final host = Uri.tryParse(url.trim())?.host.toLowerCase() ?? '';
    return host == 'youtu.be' ||
        host == 'youtube.com' ||
        host.endsWith('.youtube.com') ||
        host == 'youtube-nocookie.com' ||
        host.endsWith('.youtube-nocookie.com');
  }

  /// The 11-character video id of a watch / youtu.be / shorts / live /
  /// embed link, or null (e.g. a channel's /live page).
  static String? youTubeVideoId(String url) {
    final m = RegExp(
      r'(?:[?&]v=|youtu\.be/|/shorts/|/live/|/embed/|/v/)([A-Za-z0-9_-]{11})(?![A-Za-z0-9_-])',
    ).firstMatch(url);
    return m?.group(1);
  }

  /// mpv EDL that plays a separate video and audio stream as one file
  /// (same technique mpv's own youtube-dl hook uses).
  static String _merge(String videoUrl, String audioUrl) {
    String esc(String s) => '%${utf8.encode(s).length}%$s';
    const hdr = '!new_stream;!no_clip;!no_chapters;';
    return 'edl://$hdr${esc(videoUrl)};$hdr${esc(audioUrl)}';
  }

  /// Lower is preferred: H.264 decodes in hardware almost everywhere,
  /// VP9 on most phones, AV1 only on recent ones.
  static int _codecRank(String codec) {
    final c = codec.toLowerCase();
    if (c.startsWith('avc')) return 0;
    if (c.startsWith('vp9') || c.startsWith('vp09')) return 1;
    if (c.startsWith('av01')) return 2;
    return 3;
  }

  static String _codecName(String codec) {
    switch (_codecRank(codec)) {
      case 0:
        return 'H.264';
      case 1:
        return 'VP9';
      case 2:
        return 'AV1';
      default:
        return codec.split('.').first.toUpperCase();
    }
  }

  // ── YouTube ─────────────────────────────────────────────────────────────
  //
  // Asks YouTube's player API directly with the Android / iOS / Android VR
  // app profiles. Their stream links need no signature deciphering, which
  // is what breaks youtube_explode_dart whenever YouTube changes its web
  // player. Links are checked with a 1-byte GET: YouTube answers HEAD
  // requests with 403 even for links that play fine.

  static const _vrUserAgent =
      'com.google.android.apps.youtube.vr.oculus/1.56.21 '
      '(Linux; U; Android 12L; eureka-user Build/SQ3A.220605.009.A1) gzip';
  static const _browserUserAgent =
      'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 '
      '(KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36';
  static const _timeout = Duration(seconds: 15);

  static Future<ResolvedStream?> _resolveYouTube(String url) async {
    var videoId = youTubeVideoId(url);
    videoId ??= await _channelLiveVideoId(url);
    if (videoId == null) {
      throw const StreamResolveException(
        'This YouTube link does not point to a video.',
      );
    }

    final client = http.Client();
    final problems = <String>[];
    try {
      for (final api in [
        YoutubeApiClient.ios, // offers HLS for some videos: see below
        YoutubeApiClient.android,
        YoutubeApiClient.androidVr,
      ]) {
        try {
          final r = await _resolveWithClient(client, api, videoId);
          if (r != null) return r;
        } on StreamResolveException catch (e) {
          problems.add(e.message);
        } catch (e) {
          problems.add('$e');
        }
      }
    } finally {
      client.close();
    }

    try {
      final r = await _resolveWithLibrary(
        'https://www.youtube.com/watch?v=$videoId',
      );
      // Same check as above: refused links still serve their first bytes.
      final probe = r?.audioUrl ?? r?.fallbackUrl;
      final check = http.Client();
      try {
        if (r != null &&
            (r.isLive ||
                probe == null ||
                await _reachable(
                  check,
                  probe,
                  _browserUserAgent,
                  offset: 200000,
                ))) {
          return r;
        }
      } finally {
        check.close();
      }
      problems.add(const YouTubeBlockedException().message);
    } catch (_) {}

    // Every client was refused or asked for sign-in: YouTube wants proof
    // that a real YouTube player is asking. Its embedded player can still
    // play the video.
    final blocked = problems.every(
      (p) =>
          p == const YouTubeBlockedException().message ||
          p.toLowerCase().contains('not a bot') ||
          p.toLowerCase().contains('sign in'),
    );
    if (problems.isNotEmpty && blocked) {
      throw YouTubeBlockedException(videoId: videoId);
    }
    // Prefer YouTube's own explanation ("Video unavailable", age limit...).
    throw StreamResolveException(
      problems.isNotEmpty ? problems.first : 'No playable stream was found.',
    );
  }

  static Future<ResolvedStream?> _resolveWithClient(
    http.Client client,
    YoutubeApiClient api,
    String videoId,
  ) async {
    final info = api.payload['context']['client'] as Map;
    final userAgent = (info['userAgent'] as String?) ?? _vrUserAgent;
    final res = await client
        .post(
          Uri.parse(api.apiUrl),
          headers: {
            'User-Agent': userAgent,
            'Content-Type': 'application/json',
            'Origin': 'https://www.youtube.com',
            ...api.headers.map((k, v) => MapEntry(k, '$v')),
          },
          body: jsonEncode({
            ...api.payload,
            'videoId': videoId,
            'contentCheckOk': true,
            'racyCheckOk': true,
          }),
        )
        .timeout(_timeout);
    if (res.statusCode != 200) {
      throw StreamResolveException('YouTube answered ${res.statusCode}.');
    }
    final json = jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;

    final playability = json['playabilityStatus'] as Map? ?? const {};
    if (playability['status'] != 'OK') {
      final reason = playability['reason'] as String?;
      throw StreamResolveException(
        reason?.isNotEmpty == true ? reason! : 'This video is unavailable.',
      );
    }

    final details = json['videoDetails'] as Map? ?? const {};
    final title = details['title'] as String?;
    final author = details['author'] as String?;
    final thumbs = (details['thumbnail'] as Map?)?['thumbnails'] as List?;
    final thumbnailUrl = thumbs != null && thumbs.isNotEmpty
        ? (thumbs.last as Map)['url'] as String?
        : null;
    final streaming = json['streamingData'] as Map? ?? const {};

    // Live: the HLS master playlist carries every resolution; mpv
    // exposes them as video tracks which the quality menu can switch.
    final hls = streaming['hlsManifestUrl'] as String?;
    if (details['isLive'] == true) {
      if (hls == null) {
        throw const StreamResolveException(
          'This live stream is not available.',
        );
      }
      return ResolvedStream(
        streamUrl: hls,
        title: title,
        isLive: true,
        thumbnailUrl: thumbnailUrl,
        author: author,
        videoId: videoId,
        castUrl: hls,
      );
    }

    final subtitles = _captionTracks(json);
    final chapters = parseChapters(details['shortDescription'] as String?);

    final muxed = <_YtFormat>[];
    final videos = <_YtFormat>[];
    final audios = <_YtFormat>[];
    for (final f in [
      ...(streaming['formats'] as List? ?? const []),
      ...(streaming['adaptiveFormats'] as List? ?? const []),
    ]) {
      final fmt = _YtFormat.tryParse(f as Map);
      if (fmt == null) continue;
      if (fmt.isMuxed) {
        muxed.add(fmt);
      } else if (fmt.isVideo) {
        videos.add(fmt);
      } else if (fmt.isAudio) {
        audios.add(fmt);
      }
    }

    // Muxed streams (video+audio in one file) stop at 360p, so they are
    // only the fallback. HD comes from video-only + audio-only streams.
    muxed.sort((a, b) => b.height - a.height);
    final fallbackUrl = muxed.isNotEmpty ? muxed.first.url : null;

    // Original-language, non "stable volume" audio, best bitrate first.
    audios.sort((a, b) {
      if (a.isDefaultAudio != b.isDefaultAudio) {
        return a.isDefaultAudio ? -1 : 1;
      }
      if (a.isDrc != b.isDrc) return a.isDrc ? 1 : -1;
      return b.bitrate.compareTo(a.bitrate);
    });
    final audio = audios.isNotEmpty ? audios.first : null;

    final qualities = <StreamQuality>[];
    if (audio != null) {
      // Best stream per resolution: most compatible codec, then higher
      // frame rate, then higher bitrate.
      final byHeight = <int, _YtFormat>{};
      for (final v in videos) {
        final h = min(v.width, v.height); // portrait videos (Shorts)
        if (h <= 0) continue;
        final cur = byHeight[h];
        if (cur == null || v.betterThan(cur)) byHeight[h] = v;
      }
      final heights = byHeight.keys.toList()..sort((a, b) => b - a);
      for (final h in heights) {
        final v = byHeight[h]!;
        qualities.add(
          StreamQuality(
            height: h,
            url: _merge(v.url, audio.url),
            videoUrl: v.url,
            audioUrl: audio.url,
            detail: [
              '${v.width}×${v.height}',
              if (v.fps > 0) '${v.fps}fps',
              _codecName(v.codecs),
            ].join(' · '),
          ),
        );
      }
    }

    // One link standing for the rest: this client's links may be refused
    // (e.g. a proof-of-origin token is required); then try the next one.
    // YouTube serves the first bytes of a refused link, so the check reads
    // from the middle of the file. HLS playlists are checked on their own:
    // they work even when the direct links are refused.
    if (hls != null) {
      if (!await _reachable(client, hls, userAgent)) {
        throw const YouTubeBlockedException();
      }
    } else {
      final probe = audio ?? (muxed.isNotEmpty ? muxed.first : null);
      if (probe == null) {
        throw const StreamResolveException('No playable stream was found.');
      }
      if (!await _reachable(
        client,
        probe.url,
        userAgent,
        offset: probe.contentLength > 200000 ? probe.contentLength ~/ 2 : 0,
      )) {
        throw const YouTubeBlockedException();
      }
    }

    // Prefer HLS when offered: YouTube serves its segments in full, while
    // direct links without a proof-of-origin token are cut off after the
    // first megabytes. The master playlist lists ~25 variants (H.264 and
    // VP9 of every size) and mpv's demuxer opens all of them at once,
    // which is slow and fails if any one of them does. So each resolution
    // becomes its own quality: one video playlist + its audio playlist.
    if (hls != null) {
      final hlsQualities = await _hlsQualities(client, hls, userAgent);
      return ResolvedStream(
        streamUrl: hlsQualities.isNotEmpty ? hlsQualities.first.url : hls,
        title: title,
        isLive: false,
        thumbnailUrl: thumbnailUrl,
        author: author,
        qualities: hlsQualities,
        // The whole master playlist, if a split stream fails to open.
        fallbackUrl: hlsQualities.isNotEmpty ? hls : null,
        audioUrl: hlsQualities.isNotEmpty
            ? hlsQualities.first.audioUrl
            : audio?.url,
        castUrl: hls,
        videoId: videoId,
        subtitles: subtitles,
        chapters: chapters,
      );
    }
    if (qualities.isNotEmpty || fallbackUrl != null) {
      return ResolvedStream(
        streamUrl: qualities.isNotEmpty ? qualities.first.url : fallbackUrl!,
        title: title,
        isLive: false,
        thumbnailUrl: thumbnailUrl,
        author: author,
        qualities: qualities,
        fallbackUrl: fallbackUrl,
        audioUrl: audio?.url,
        castUrl: fallbackUrl,
        videoId: videoId,
        subtitles: subtitles,
        chapters: chapters,
      );
    }
    // Audio-only fallback (at least the user hears something)
    return ResolvedStream(
      streamUrl: audio!.url,
      title: title,
      isLive: false,
      thumbnailUrl: thumbnailUrl,
      author: author,
      audioOnly: true,
      audioUrl: audio.url,
      videoId: videoId,
      subtitles: subtitles,
      chapters: chapters,
    );
  }

  /// One [StreamQuality] per resolution of an HLS master playlist, highest
  /// first: the most compatible codec at that size, merged with the audio
  /// playlist it references. Empty if the playlist can't be read.
  static Future<List<StreamQuality>> _hlsQualities(
    http.Client client,
    String masterUrl,
    String userAgent,
  ) async {
    try {
      final res = await client
          .get(Uri.parse(masterUrl), headers: {'User-Agent': userAgent})
          .timeout(_timeout);
      if (res.statusCode != 200) return const [];
      final base = Uri.parse(masterUrl);
      final lines = const LineSplitter().convert(utf8.decode(res.bodyBytes));

      Map<String, String> attrs(String line) => {
        for (final m in RegExp(
          r'([A-Z0-9-]+)=("[^"]*"|[^,]*)',
        ).allMatches(line.substring(line.indexOf(':') + 1)))
          m.group(1)!: m.group(2)!.replaceAll('"', ''),
      };

      final audioByGroup = <String, String>{};
      final variants = <_HlsVariant>[];
      for (var i = 0; i < lines.length; i++) {
        final line = lines[i].trim();
        if (line.startsWith('#EXT-X-MEDIA:')) {
          final a = attrs(line);
          final group = a['GROUP-ID'], uri = a['URI'];
          if (a['TYPE'] != 'AUDIO' || group == null || uri == null) continue;
          if (a['DEFAULT'] == 'YES' || !audioByGroup.containsKey(group)) {
            audioByGroup[group] = base.resolve(uri).toString();
          }
        } else if (line.startsWith('#EXT-X-STREAM-INF:')) {
          var j = i + 1;
          while (j < lines.length &&
              (lines[j].trim().isEmpty || lines[j].trim().startsWith('#'))) {
            j++;
          }
          if (j >= lines.length) break;
          final a = attrs(line);
          final res = (a['RESOLUTION'] ?? '').split('x');
          variants.add(
            _HlsVariant(
              url: base.resolve(lines[j].trim()).toString(),
              codecs: a['CODECS'] ?? '',
              width: res.length == 2 ? int.tryParse(res[0]) ?? 0 : 0,
              height: res.length == 2 ? int.tryParse(res[1]) ?? 0 : 0,
              fps: double.tryParse(a['FRAME-RATE'] ?? '')?.round() ?? 0,
              bandwidth: int.tryParse(a['BANDWIDTH'] ?? '') ?? 0,
              audioGroup: a['AUDIO'],
            ),
          );
          i = j;
        }
      }

      final byHeight = <int, _HlsVariant>{};
      for (final v in variants) {
        final h = min(v.width, v.height); // portrait videos (Shorts)
        if (h <= 0) continue;
        if (v.audioGroup != null && !audioByGroup.containsKey(v.audioGroup)) {
          continue;
        }
        final cur = byHeight[h];
        if (cur == null || v.betterThan(cur)) byHeight[h] = v;
      }
      final heights = byHeight.keys.toList()..sort((a, b) => b - a);
      return [
        for (final h in heights)
          () {
            final v = byHeight[h]!;
            final audio = v.audioGroup == null
                ? null
                : audioByGroup[v.audioGroup];
            return StreamQuality(
              height: h,
              url: audio == null ? v.url : _merge(v.url, audio),
              videoUrl: v.url,
              audioUrl: audio,
              detail: [
                '${v.width}×${v.height}',
                if (v.fps > 0) '${v.fps}fps',
                _codecName(v.codecs),
              ].join(' · '),
            );
          }(),
      ];
    } catch (_) {
      return const [];
    }
  }

  /// The video's caption tracks as WebVTT links, made-by-hand first.
  static List<StreamSubtitle> _captionTracks(Map<String, dynamic> json) {
    final list =
        ((json['captions'] as Map?)?['playerCaptionsTracklistRenderer']
                as Map?)?['captionTracks']
            as List?;
    if (list == null) return const [];
    final out = <StreamSubtitle>[];
    for (final t in list) {
      if (t is! Map) continue;
      final base = t['baseUrl'] as String?;
      final lang = t['languageCode'] as String?;
      if (base == null || lang == null) continue;
      final name = t['name'] as Map?;
      final label =
          (name?['simpleText'] as String?) ??
          ((name?['runs'] as List?)?.firstOrNull as Map?)?['text'] as String? ??
          lang;
      final auto = t['kind'] == 'asr';
      out.add(
        StreamSubtitle(
          url: base.contains('fmt=') ? base : '$base&fmt=vtt',
          language: lang,
          name: auto && !label.toLowerCase().contains('auto')
              ? '$label (auto)'
              : label,
          isAuto: auto,
        ),
      );
    }
    out.sort((a, b) => (a.isAuto ? 1 : 0) - (b.isAuto ? 1 : 0));
    return out;
  }

  static Future<bool> _reachable(
    http.Client client,
    String url,
    String userAgent, {
    int offset = 0,
  }) async {
    try {
      final req = http.Request('GET', Uri.parse(url))
        ..headers['Range'] = 'bytes=$offset-${offset + 1023}'
        ..headers['User-Agent'] = userAgent;
      final res = await client.send(req).timeout(_timeout);
      unawaited(res.stream.drain<void>().catchError((_) {}));
      return res.statusCode >= 200 && res.statusCode < 300;
    } catch (_) {
      return false;
    }
  }

  /// youtube.com/@channel/live or /channel/UC.../live: the video id of the
  /// channel's current live stream.
  static Future<String?> _channelLiveVideoId(String url) async {
    final uri = Uri.tryParse(url.trim());
    if (uri == null || uri.pathSegments.isEmpty) return null;
    if (uri.pathSegments.last != 'live') return null;
    try {
      final res = await http
          .get(
            uri.replace(scheme: 'https', host: 'www.youtube.com'),
            headers: {
              'User-Agent': _browserUserAgent,
              'Accept-Language': 'en-US,en;q=0.9',
              'Cookie': 'SOCS=CAI', // skip the EU cookie consent page
            },
          )
          .timeout(_timeout);
      final m = RegExp(
        r'<link rel="canonical" href="https://www\.youtube\.com/watch\?v=([A-Za-z0-9_-]{11})"',
      ).firstMatch(res.body);
      return m?.group(1);
    } catch (_) {
      return null;
    }
  }

  /// youtube_explode_dart's own extraction: kept as a last resort.
  static Future<ResolvedStream?> _resolveWithLibrary(String url) async {
    try {
      final videoId = VideoId(url);
      final video = await _yt.videos.get(videoId);

      // Live: the HLS master playlist carries every resolution; mpv
      // exposes them as video tracks which the quality menu can switch.
      if (video.isLive) {
        final hls = await _yt.videos.streamsClient.getHttpLiveStreamUrl(
          videoId,
        );
        return ResolvedStream(
          streamUrl: hls,
          title: video.title,
          isLive: true,
          thumbnailUrl: video.thumbnails.highResUrl,
          author: video.author,
        );
      }

      final manifest = await _yt.videos.streamsClient.getManifest(videoId);

      // Muxed streams (video+audio in one file) stop at 360p, so they are
      // only the fallback. HD comes from video-only + audio-only streams.
      final muxed = manifest.muxed.toList()
        ..sort((a, b) => b.videoQuality.index - a.videoQuality.index);
      final fallbackUrl = muxed.isNotEmpty ? muxed.first.url.toString() : null;

      final audios = manifest.audioOnly
          .where((a) => a.audioTrack == null || a.audioTrack!.audioIsDefault)
          .toList();
      final audioPool = audios.isNotEmpty
          ? audios
          : manifest.audioOnly.toList();
      audioPool.sort((a, b) => b.bitrate.compareTo(a.bitrate));
      final audio = audioPool.isNotEmpty ? audioPool.first : null;

      final qualities = <StreamQuality>[];
      if (audio != null) {
        // Best stream per resolution: most compatible codec, then higher
        // frame rate, then higher bitrate.
        final byHeight = <int, VideoOnlyStreamInfo>{};
        for (final v in manifest.videoOnly) {
          final r = v.videoResolution;
          final h = min(r.width, r.height); // portrait videos (Shorts)
          if (h <= 0) continue;
          final cur = byHeight[h];
          if (cur == null || _better(v, cur)) byHeight[h] = v;
        }
        final heights = byHeight.keys.toList()..sort((a, b) => b - a);
        for (final h in heights) {
          final v = byHeight[h]!;
          final fps = v.framerate.framesPerSecond.round();
          qualities.add(
            StreamQuality(
              height: h,
              url: _merge(v.url.toString(), audio.url.toString()),
              videoUrl: v.url.toString(),
              audioUrl: audio.url.toString(),
              detail: [
                '${v.videoResolution.width}×${v.videoResolution.height}',
                if (fps > 0) '${fps}fps',
                _codecName(v.videoCodec),
              ].join(' · '),
            ),
          );
        }
      }

      if (qualities.isNotEmpty || fallbackUrl != null) {
        return ResolvedStream(
          streamUrl: qualities.isNotEmpty ? qualities.first.url : fallbackUrl!,
          title: video.title,
          isLive: false,
          thumbnailUrl: video.thumbnails.highResUrl,
          author: video.author,
          qualities: qualities,
          fallbackUrl: fallbackUrl,
          audioUrl: audio?.url.toString(),
          castUrl: fallbackUrl,
          videoId: videoId.value,
          chapters: parseChapters(video.description),
        );
      }

      // Audio-only fallback (at least the user hears something)
      if (audio != null) {
        return ResolvedStream(
          streamUrl: audio.url.toString(),
          title: video.title,
          isLive: false,
          thumbnailUrl: video.thumbnails.highResUrl,
          author: video.author,
          audioOnly: true,
        );
      }
      return null;
    } catch (e, stackTrace) {
      Error.throwWithStackTrace(
        StateError('Failed to resolve YouTube stream: $e'),
        stackTrace,
      );
    }
  }

  static bool _better(VideoOnlyStreamInfo a, VideoOnlyStreamInfo b) {
    final ca = _codecRank(a.videoCodec), cb = _codecRank(b.videoCodec);
    if (ca != cb) return ca < cb;
    final fa = a.framerate.framesPerSecond, fb = b.framerate.framesPerSecond;
    if (fa != fb) return fa > fb;
    return a.bitrate.compareTo(b.bitrate) > 0;
  }

  static void dispose() => _yt.close();
}

class ResolvedStream {
  final String streamUrl;
  final String? title;
  final bool isLive;
  final String? thumbnailUrl;
  final String? author;
  final bool audioOnly;

  /// Selectable resolutions, highest first (empty when the source decides,
  /// e.g. plain links or HLS playlists).
  final List<StreamQuality> qualities;

  /// Low quality single-file stream used if the HD streams fail to open.
  final String? fallbackUrl;

  /// Sound only (audio-only mode), when the source offers it separately.
  final String? audioUrl;

  /// One link a TV can open by itself (no edl:// merge), for casting.
  final String? castUrl;

  /// YouTube video id (SponsorBlock), null for other links.
  final String? videoId;

  final List<StreamSubtitle> subtitles;
  final List<StreamChapter> chapters;

  ResolvedStream({
    required this.streamUrl,
    required this.title,
    required this.isLive,
    this.thumbnailUrl,
    this.author,
    this.audioOnly = false,
    this.qualities = const [],
    this.fallbackUrl,
    this.audioUrl,
    this.castUrl,
    this.videoId,
    this.subtitles = const [],
    this.chapters = const [],
  });
}

/// A subtitle file offered by the source (YouTube captions).
class StreamSubtitle {
  final String url;
  final String language; // "en", "pt-BR"
  final String name;
  final bool isAuto; // speech recognition

  const StreamSubtitle({
    required this.url,
    required this.language,
    required this.name,
    this.isAuto = false,
  });
}

/// A named section of a video.
class StreamChapter {
  final Duration start;
  final String title;
  const StreamChapter(this.start, this.title);
}

/// Chapters from a YouTube description: lines that start (or end) with a
/// timestamp. YouTube's own rule: at least three, the first at 0:00.
List<StreamChapter> parseChapters(String? description) {
  if (description == null || description.isEmpty) return const [];
  final re = RegExp(
    r'^\s*[\[(]?((?:\d{1,2}:)?\d{1,2}:\d{2})[\])]?\s*[-–—:|.]?\s*(.+?)\s*$',
  );
  final out = <StreamChapter>[];
  for (final line in description.split('\n')) {
    final m = re.firstMatch(line);
    if (m == null) continue;
    final parts = m.group(1)!.split(':').map(int.parse).toList();
    var secs = 0;
    for (final p in parts) {
      secs = secs * 60 + p;
    }
    final start = Duration(seconds: secs);
    if (out.isNotEmpty && start <= out.last.start) continue;
    out.add(StreamChapter(start, m.group(2)!));
  }
  if (out.length < 3 || out.first.start != Duration.zero) return const [];
  return out;
}

/// Resolution failed for a reason worth showing to the user.
class StreamResolveException implements Exception {
  final String message;
  const StreamResolveException(this.message);

  @override
  String toString() => message;
}

/// YouTube refuses to give this app working links for the video (bot check
/// / proof-of-origin token). YouTube's embedded player can still play it.
class YouTubeBlockedException extends StreamResolveException {
  final String? videoId;
  const YouTubeBlockedException({this.videoId})
    : super('YouTube refused the stream links.');
}

/// One entry of the player API's formats / adaptiveFormats lists.
class _YtFormat {
  final String url;
  final String mime; // "video/mp4"
  final String codecs; // "avc1.640028" or "avc1.42001E, mp4a.40.2"
  final int width;
  final int height;
  final int fps;
  final int bitrate;
  final int contentLength;
  final bool isDefaultAudio;
  final bool isDrc;

  _YtFormat({
    required this.url,
    required this.mime,
    required this.codecs,
    required this.width,
    required this.height,
    required this.fps,
    required this.bitrate,
    required this.contentLength,
    required this.isDefaultAudio,
    required this.isDrc,
  });

  bool get isVideo => mime.startsWith('video/');
  bool get isAudio => mime.startsWith('audio/');
  bool get isMuxed => isVideo && codecs.contains(',');

  /// Null for entries mpv can't open directly: ciphered links (no url) and
  /// links whose throttling parameter would need deciphering.
  static _YtFormat? tryParse(Map f) {
    final url = f['url'] as String?;
    if (url == null) return null;
    final uri = Uri.tryParse(url);
    if (uri == null || uri.queryParameters.containsKey('n')) return null;
    final mimeType = (f['mimeType'] as String?) ?? '';
    final parts = mimeType.split(';');
    final codecs = RegExp(r'codecs="([^"]*)"').firstMatch(mimeType)?.group(1);
    final track = f['audioTrack'] as Map?;
    int asInt(Object? v) => v is int ? v : int.tryParse('$v') ?? 0;
    return _YtFormat(
      url: url,
      mime: parts.first.trim(),
      codecs: codecs ?? '',
      width: asInt(f['width']),
      height: asInt(f['height']),
      fps: asInt(f['fps']),
      bitrate: asInt(f['bitrate']),
      contentLength: asInt(f['contentLength']),
      isDefaultAudio: track == null || track['audioIsDefault'] == true,
      isDrc: f['isDrc'] == true,
    );
  }

  /// Most compatible codec, then higher frame rate, then higher bitrate.
  bool betterThan(_YtFormat other) {
    final ca = NetworkResolver._codecRank(codecs);
    final cb = NetworkResolver._codecRank(other.codecs);
    if (ca != cb) return ca < cb;
    if (fps != other.fps) return fps > other.fps;
    return bitrate > other.bitrate;
  }
}

/// One #EXT-X-STREAM-INF entry of an HLS master playlist.
class _HlsVariant {
  final String url;
  final String codecs; // "avc1.640028,mp4a.40.2"
  final int width;
  final int height;
  final int fps;
  final int bandwidth;
  final String? audioGroup;

  _HlsVariant({
    required this.url,
    required this.codecs,
    required this.width,
    required this.height,
    required this.fps,
    required this.bandwidth,
    required this.audioGroup,
  });

  /// Most compatible codec, then higher frame rate, then higher bitrate
  /// (a better audio track for the same picture).
  bool betterThan(_HlsVariant other) {
    final ca = NetworkResolver._codecRank(codecs);
    final cb = NetworkResolver._codecRank(other.codecs);
    if (ca != cb) return ca < cb;
    if (fps != other.fps) return fps > other.fps;
    return bandwidth > other.bandwidth;
  }
}
