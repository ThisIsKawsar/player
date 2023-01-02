enum MediaType { video, audio, network }

class MediaItem {
  final String id;
  final String title;
  final String path;
  final MediaType type;
  final Duration? duration;
  final int? fileSize;
  final String? thumbnailPath;
  final DateTime? lastModified;
  final String? artist;
  final String? album;
  final String? mimeType;

  const MediaItem({
    required this.id,
    required this.title,
    required this.path,
    required this.type,
    this.duration,
    this.fileSize,
    this.thumbnailPath,
    this.lastModified,
    this.artist,
    this.album,
    this.mimeType,
  });

  bool get isNetwork =>
      path.startsWith('http://') ||
      path.startsWith('https://') ||
      path.startsWith('rtmp://') ||
      path.startsWith('rtsp://');

  String get formattedDuration {
    if (duration == null) return '--:--';
    final h = duration!.inHours;
    final m = duration!.inMinutes.remainder(60);
    final s = duration!.inSeconds.remainder(60);
    if (h > 0) {
      return '${h.toString().padLeft(2, '0')}:${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
    }
    return '${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
  }

  String get formattedFileSize {
    if (fileSize == null) return '';
    final kb = fileSize! / 1024;
    if (kb < 1024) return '${kb.toStringAsFixed(1)} KB';
    final mb = kb / 1024;
    if (mb < 1024) return '${mb.toStringAsFixed(1)} MB';
    final gb = mb / 1024;
    return '${gb.toStringAsFixed(2)} GB';
  }

  MediaItem copyWith({
    String? title,
    Duration? duration,
    String? thumbnailPath,
  }) {
    return MediaItem(
      id: id,
      title: title ?? this.title,
      path: path,
      type: type,
      duration: duration ?? this.duration,
      fileSize: fileSize,
      thumbnailPath: thumbnailPath ?? this.thumbnailPath,
      lastModified: lastModified,
      artist: artist,
      album: album,
      mimeType: mimeType,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'path': path,
        'type': type.name,
        'duration': duration?.inMilliseconds,
        'fileSize': fileSize,
        'thumbnailPath': thumbnailPath,
        'lastModified': lastModified?.toIso8601String(),
        'artist': artist,
        'album': album,
        'mimeType': mimeType,
      };

  factory MediaItem.fromJson(Map<String, dynamic> json) => MediaItem(
        id: json['id'],
        title: json['title'],
        path: json['path'],
        type: MediaType.values.firstWhere((e) => e.name == json['type']),
        duration: json['duration'] != null
            ? Duration(milliseconds: json['duration'])
            : null,
        fileSize: json['fileSize'],
        thumbnailPath: json['thumbnailPath'],
        lastModified: json['lastModified'] != null
            ? DateTime.parse(json['lastModified'])
            : null,
        artist: json['artist'],
        album: json['album'],
        mimeType: json['mimeType'],
      );
}

class Playlist {
  final String id;
  final String name;
  final List<MediaItem> items;
  final DateTime createdAt;

  const Playlist({
    required this.id,
    required this.name,
    required this.items,
    required this.createdAt,
  });

  Playlist copyWith({String? name, List<MediaItem>? items}) {
    return Playlist(
      id: id,
      name: name ?? this.name,
      items: items ?? this.items,
      createdAt: createdAt,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'items': items.map((i) => i.toJson()).toList(),
        'createdAt': createdAt.toIso8601String(),
      };

  factory Playlist.fromJson(Map<String, dynamic> json) => Playlist(
        id: json['id'],
        name: json['name'],
        items: (json['items'] as List)
            .map((i) => MediaItem.fromJson(i))
            .toList(),
        createdAt: DateTime.parse(json['createdAt']),
      );
}

class SubtitleTrack {
  final int index;
  final String language;
  final String title;

  const SubtitleTrack({
    required this.index,
    required this.language,
    required this.title,
  });
}

class AudioTrack {
  final int index;
  final String language;
  final String title;

  const AudioTrack({
    required this.index,
    required this.language,
    required this.title,
  });
}
