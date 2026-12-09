import 'dart:convert';
import 'dart:math';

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

  const StreamQuality({
    required this.height,
    required this.url,
    required this.detail,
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
    return url.contains('youtube.com/watch') ||
        url.contains('youtu.be/') ||
        url.contains('youtube.com/shorts/') ||
        url.contains('youtube.com/live/') ||
        url.contains('m.youtube.com/');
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

  static Future<ResolvedStream?> _resolveYouTube(String url) async {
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
    } catch (e) {
      return null;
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

  ResolvedStream({
    required this.streamUrl,
    required this.title,
    required this.isLive,
    this.thumbnailUrl,
    this.author,
    this.audioOnly = false,
    this.qualities = const [],
    this.fallbackUrl,
  });
}
