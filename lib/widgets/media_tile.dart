import 'dart:io';
import 'package:flutter/material.dart';
import '../models/media_item.dart';

class MediaTile extends StatelessWidget {
  final MediaItem item;
  final VoidCallback onTap;
  final bool isGrid;
  final bool showDuration;
  final bool showArtist;
  final Widget? leading;
  final Widget? trailing;

  const MediaTile({
    super.key,
    required this.item,
    required this.onTap,
    this.isGrid = false,
    this.showDuration = false,
    this.showArtist = false,
    this.leading,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    return isGrid ? _buildGrid(context) : _buildList(context);
  }

  Widget _buildList(BuildContext context) {
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      leading: leading ?? _buildThumbnail(context, 56, 56),
      title: Text(
        item.title,
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500),
      ),
      subtitle: _buildSubtitle(context),
      trailing: trailing ?? _buildContextMenu(context),
      onTap: onTap,
    );
  }

  Widget _buildGrid(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: _buildThumbnail(context, double.infinity, double.infinity),
            ),
          ),
          const SizedBox(height: 6),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Text(
              item.title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500),
            ),
          ),
          if (showDuration && item.duration != null)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Text(
                item.formattedDuration,
                style: TextStyle(
                  fontSize: 11,
                  color: Theme.of(
                    context,
                  ).colorScheme.onSurface.withOpacity(0.4),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildThumbnail(BuildContext context, double width, double height) {
    if (item.thumbnailPath != null && File(item.thumbnailPath!).existsSync()) {
      return Image.file(
        File(item.thumbnailPath!),
        width: width == double.infinity ? null : width,
        height: height == double.infinity ? null : height,
        fit: BoxFit.cover,
      );
    }

    return Container(
      width: width == double.infinity ? null : width,
      height: height == double.infinity ? null : height,
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Icon(
        item.type == MediaType.audio
            ? Icons.music_note_rounded
            : item.type == MediaType.network
            ? Icons.cast_rounded
            : Icons.movie_rounded,
        color: Theme.of(context).colorScheme.onSurface.withOpacity(0.2),
        size: 28,
      ),
    );
  }

  Widget? _buildSubtitle(BuildContext context) {
    final parts = <String>[];
    if (showArtist && item.artist != null) parts.add(item.artist!);
    if (showDuration && item.duration != null) {
      parts.add(item.formattedDuration);
    }
    if (item.formattedFileSize.isNotEmpty) parts.add(item.formattedFileSize);
    if (parts.isEmpty) return null;
    return Text(
      parts.join(' • '),
      style: TextStyle(
        fontSize: 12,
        color: Theme.of(context).colorScheme.onSurface.withOpacity(0.4),
      ),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    );
  }

  Widget _buildContextMenu(BuildContext context) {
    return PopupMenuButton<String>(
      icon: const Icon(Icons.more_vert_rounded, size: 20),
      iconColor: Theme.of(context).colorScheme.onSurface.withOpacity(0.4),
      itemBuilder: (_) => [
        const PopupMenuItem(
          value: 'play',
          child: ListTile(
            leading: Icon(Icons.play_arrow_rounded),
            title: Text('Play'),
            dense: true,
          ),
        ),
        const PopupMenuItem(
          value: 'playlist',
          child: ListTile(
            leading: Icon(Icons.queue_music_rounded),
            title: Text('Add to Playlist'),
            dense: true,
          ),
        ),
        const PopupMenuItem(
          value: 'info',
          child: ListTile(
            leading: Icon(Icons.info_outline_rounded),
            title: Text('File Info'),
            dense: true,
          ),
        ),
      ],
      onSelected: (v) {
        if (v == 'play') onTap();
        if (v == 'info') _showInfo(context);
      },
    );
  }

  void _showInfo(BuildContext context) {
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('File Info'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _InfoRow('Title', item.title),
            _InfoRow('Path', item.path),
            if (item.formattedFileSize.isNotEmpty)
              _InfoRow('Size', item.formattedFileSize),
            if (item.formattedDuration != '--:--')
              _InfoRow('Duration', item.formattedDuration),
            if (item.mimeType != null) _InfoRow('Type', item.mimeType!),
          ],
        ),
        actions: [
          TextButton(
            onPressed: Navigator.of(context).pop,
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  final String label;
  final String value;
  const _InfoRow(this.label, this.value);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(
              color: Theme.of(context).colorScheme.onSurface.withOpacity(0.4),
              fontSize: 11,
              fontWeight: FontWeight.w600,
            ),
          ),
          Text(
            value,
            style: const TextStyle(fontSize: 13),
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }
}
