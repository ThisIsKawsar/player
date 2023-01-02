import 'package:youtube_explode_dart/youtube_explode_dart.dart';

class NetworkResolver {
  static final _yt = YoutubeExplode();

  static Future<ResolvedStream?> resolve(String url) async {
    if (_isYouTube(url)) {
      return _resolveYouTube(url);
    }
    return ResolvedStream(streamUrl: url, title: null, isLive: false);
  }

  static bool _isYouTube(String url) {
    return url.contains('youtube.com/watch') ||
        url.contains('youtu.be/') ||
        url.contains('youtube.com/shorts/') ||
        url.contains('youtube.com/live/');
  }

  static Future<ResolvedStream?> _resolveYouTube(String url) async {
    try {
      final videoId = VideoId(url);
      final manifest = await _yt.videos.streamsClient.getManifest(videoId);
      final video = await _yt.videos.get(videoId);

      // 1. Prefer muxed streams — they have BOTH video AND audio
      final muxed = manifest.muxed.toList();
      if (muxed.isNotEmpty) {
        // Sort by video quality descending, pick best
        muxed.sort((a, b) => b.videoQuality.index - a.videoQuality.index);
        final best = muxed.first;
        return ResolvedStream(
          streamUrl: best.url.toString(),
          title: video.title,
          isLive: video.isLive,
          thumbnailUrl: video.thumbnails.highResUrl,
          author: video.author,
        );
      }

      // 2. HLS for live streams (has audio)
      final hls = manifest.hls;
      if (hls.isNotEmpty) {
        return ResolvedStream(
          streamUrl: hls.first.url.toString(),
          title: video.title,
          isLive: true,
          thumbnailUrl: video.thumbnails.highResUrl,
          author: video.author,
        );
      }

      // 3. Audio-only fallback (at least user hears something)
      final audioOnly = manifest.audioOnly.toList();
      if (audioOnly.isNotEmpty) {
        audioOnly.sort((a, b) => b.bitrate.compareTo(a.bitrate));
        return ResolvedStream(
          streamUrl: audioOnly.first.url.toString(),
          title: video.title,
          isLive: video.isLive,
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

  static void dispose() => _yt.close();
}

class ResolvedStream {
  final String streamUrl;
  final String? title;
  final bool isLive;
  final String? thumbnailUrl;
  final String? author;
  final bool audioOnly;

  ResolvedStream({
    required this.streamUrl,
    required this.title,
    required this.isLive,
    this.thumbnailUrl,
    this.author,
    this.audioOnly = false,
  });
}
