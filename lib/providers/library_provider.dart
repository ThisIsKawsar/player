import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:photo_manager/photo_manager.dart';
import 'package:uuid/uuid.dart';
import '../models/media_item.dart';

const _uuid = Uuid();

class LibraryProvider extends ChangeNotifier {
  List<MediaItem> _videos = [];
  List<MediaItem> _audios = [];
  final List<Playlist> _playlists = [];
  List<MediaItem> _recentlyPlayed = [];

  bool _isScanning = false;
  bool _permissionDenied = false;
  String _scanStatus = '';

  List<MediaItem> get videos => _videos;
  List<MediaItem> get audios => _audios;
  List<Playlist> get playlists => _playlists;
  List<MediaItem> get recentlyPlayed => _recentlyPlayed;
  bool get isScanning => _isScanning;
  bool get permissionDenied => _permissionDenied;
  String get scanStatus => _scanStatus;

  // ── Scan using MediaStore (photo_manager) ──────────────────────────
  Future<void> scanDevice() async {
    _isScanning = true;
    _permissionDenied = false;
    _scanStatus = 'Requesting permission...';
    notifyListeners();

    try {
      final permission = await PhotoManager.requestPermissionExtend();
      if (!permission.hasAccess) {
        _isScanning = false;
        _permissionDenied = true;
        _scanStatus = 'Storage permission denied';
        notifyListeners();
        return;
      }

      _scanStatus = 'Loading videos...';
      notifyListeners();

      final videos = await _loadAssets(RequestType.video);
      _scanStatus = 'Loading audio...';
      notifyListeners();

      final audios = await _loadAssets(RequestType.audio);

      _videos = videos;
      _audios = audios;
      _isScanning = false;
      _scanStatus = 'Found ${videos.length} videos, ${audios.length} audio files';
      notifyListeners();
    } catch (e) {
      _isScanning = false;
      _scanStatus = 'Scan failed: $e';
      notifyListeners();
    }
  }

  Future<List<MediaItem>> _loadAssets(RequestType type) async {
    final isVideo = type == RequestType.video;
    final mediaType = isVideo ? MediaType.video : MediaType.audio;

    FilterOptionGroup? filter;
    if (isVideo) {
      filter = FilterOptionGroup(
        videoOption: const FilterOption(
          durationConstraint: DurationConstraint(min: Duration(seconds: 1)),
        ),
      );
    }

    final albums = await PhotoManager.getAssetPathList(
      type: type,
      filterOption: filter,
    );

    if (albums.isEmpty) return [];

    // Prefer the "isAll" album which contains every asset without duplicates.
    // If none has isAll==true, iterate all albums with deduplication by ID.
    final allAlbum = albums.where((a) => a.isAll).toList();
    final targetAlbums = allAlbum.isNotEmpty ? allAlbum : albums;

    final result = <MediaItem>[];
    final seenIds = <String>{};

    for (final album in targetAlbums) {
      final count = await album.assetCountAsync;
      if (count == 0) continue;
      final assets = await album.getAssetListRange(start: 0, end: count);
      for (final asset in assets) {
        if (!seenIds.add(asset.id)) continue; // skip duplicates
        final file = await asset.file;
        if (file == null) continue;
        final ext = p.extension(file.path).replaceAll('.', '').toLowerCase();
        result.add(MediaItem(
          id: asset.id,
          title: p.basenameWithoutExtension(
              asset.title ?? file.path),
          path: file.path,
          type: mediaType,
          duration: asset.duration > 0
              ? Duration(seconds: asset.duration.toInt())
              : null,
          fileSize: await file.length().catchError((_) => 0),
          lastModified: asset.modifiedDateTime,
          mimeType: '${isVideo ? 'video' : 'audio'}/$ext',
        ));
      }
    }

    return result;
  }

  // ── Add files from picker / intent ────────────────────────────────
  void addFromPaths(List<String> paths) {
    const videoExts = {
      'mp4', 'mkv', 'avi', 'mov', 'wmv', 'flv', 'webm',
      'm4v', '3gp', 'ts', 'mpeg', 'mpg', 'ogv',
    };
    const audioExts = {
      'mp3', 'aac', 'flac', 'wav', 'ogg', 'm4a',
      'opus', 'wma', 'aiff', 'ape',
    };

    for (final path in paths) {
      final ext = p.extension(path).toLowerCase().replaceAll('.', '');
      final title = p.basenameWithoutExtension(path);

      if (videoExts.contains(ext)) {
        if (_videos.any((v) => v.path == path)) continue;
        _videos.insert(0, MediaItem(
          id: _uuid.v4(),
          title: title,
          path: path,
          type: MediaType.video,
          mimeType: 'video/$ext',
        ));
      } else if (audioExts.contains(ext)) {
        if (_audios.any((a) => a.path == path)) continue;
        _audios.insert(0, MediaItem(
          id: _uuid.v4(),
          title: title,
          path: path,
          type: MediaType.audio,
          mimeType: 'audio/$ext',
        ));
      }
    }
    notifyListeners();
  }

  // Single file from "Open with" intent
  MediaItem? addSingleFile(String path) {
    const videoExts = {
      'mp4', 'mkv', 'avi', 'mov', 'wmv', 'flv', 'webm',
      'm4v', '3gp', 'ts', 'mpeg', 'mpg',
    };
    const audioExts = {
      'mp3', 'aac', 'flac', 'wav', 'ogg', 'm4a', 'opus', 'wma',
    };

    final ext = p.extension(path).toLowerCase().replaceAll('.', '');
    final title = p.basenameWithoutExtension(path);

    MediaType? type;
    if (videoExts.contains(ext)) {
      type = MediaType.video;
    } else if (audioExts.contains(ext)) {
      type = MediaType.audio;
    } else {
      // Try to play anyway if it's a media file
      type = MediaType.video;
    }

    return MediaItem(
      id: _uuid.v4(),
      title: title,
      path: path,
      type: type,
      mimeType: type == MediaType.video ? 'video/$ext' : 'audio/$ext',
    );
  }

  MediaItem addNetworkStream(String name, String url) {
    final item = MediaItem(
      id: _uuid.v4(),
      title: name,
      path: url,
      type: MediaType.network,
    );
    notifyListeners();
    return item;
  }

  void addToRecent(MediaItem item) {
    _recentlyPlayed.removeWhere((e) => e.path == item.path);
    _recentlyPlayed.insert(0, item);
    if (_recentlyPlayed.length > 50) {
      _recentlyPlayed = _recentlyPlayed.sublist(0, 50);
    }
    notifyListeners();
  }

  // ── Playlist management ───────────────────────────────────────────
  void createPlaylist(String name) {
    _playlists.add(Playlist(
      id: _uuid.v4(),
      name: name,
      items: [],
      createdAt: DateTime.now(),
    ));
    notifyListeners();
  }

  void addToPlaylist(String playlistId, MediaItem item) {
    final idx = _playlists.indexWhere((p) => p.id == playlistId);
    if (idx == -1) return;
    _playlists[idx] = _playlists[idx].copyWith(
      items: [..._playlists[idx].items, item],
    );
    notifyListeners();
  }

  void removeFromPlaylist(String playlistId, String itemId) {
    final idx = _playlists.indexWhere((p) => p.id == playlistId);
    if (idx == -1) return;
    _playlists[idx] = _playlists[idx].copyWith(
      items: _playlists[idx].items.where((i) => i.id != itemId).toList(),
    );
    notifyListeners();
  }

  void deletePlaylist(String id) {
    _playlists.removeWhere((p) => p.id == id);
    notifyListeners();
  }

  List<MediaItem> searchAll(String query) {
    final q = query.toLowerCase();
    return [
      ..._videos.where((v) => v.title.toLowerCase().contains(q)),
      ..._audios.where((a) => a.title.toLowerCase().contains(q)),
    ];
  }
}
