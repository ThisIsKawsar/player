import 'package:flutter/material.dart';
import '../models/media_item.dart';
import '../providers/library_provider.dart';
import '../screens/player_screen.dart';
import 'playora_ui.dart';

class MediaSearchDelegate extends SearchDelegate<MediaItem?> {
  final LibraryProvider _library;
  MediaSearchDelegate(this._library);

  @override
  String get searchFieldLabel => 'Search videos, audio...';

  @override
  List<Widget> buildActions(BuildContext context) => [
    if (query.isNotEmpty)
      IconButton(
        icon: const Icon(Icons.clear_rounded),
        onPressed: () => query = '',
      ),
  ];

  @override
  Widget buildLeading(BuildContext context) => IconButton(
    icon: const Icon(Icons.arrow_back_rounded),
    onPressed: () => close(context, null),
  );

  @override
  Widget buildResults(BuildContext context) => _buildSearchResults(context);

  @override
  Widget buildSuggestions(BuildContext context) =>
      query.isEmpty ? _buildEmpty(context) : _buildSearchResults(context);

  Widget _buildEmpty(BuildContext context) {
    return const EmptyState(
      icon: Icons.search_rounded,
      title: 'Search your library',
      message: 'Find any video or audio file by its name.',
    );
  }

  Widget _buildSearchResults(BuildContext context) {
    final results = _library.searchAll(query);
    final muted = Theme.of(context).colorScheme.onSurface;
    if (results.isEmpty) {
      return EmptyState(
        icon: Icons.search_off_rounded,
        title: 'No results',
        message: 'Nothing matches "$query". Try another name.',
      );
    }
    return ListView.builder(
      itemCount: results.length,
      itemBuilder: (context, i) {
        final item = results[i];
        return ListTile(
          leading: Icon(
            item.type == MediaType.audio
                ? Icons.music_note_rounded
                : Icons.movie_rounded,
            color: Theme.of(context).colorScheme.secondary,
          ),
          title: Text(item.title, maxLines: 1, overflow: TextOverflow.ellipsis),
          subtitle: Text(
            item.duration != null ? item.formattedDuration : item.type.name,
            style: TextStyle(
              color: muted.withValues(alpha: 0.55),
              fontSize: 12,
            ),
          ),
          onTap: () {
            final nav = Navigator.of(context);
            close(context, item);
            nav.push(
              MaterialPageRoute(
                builder: (_) => PlayerScreen(queue: results, startIndex: i),
              ),
            );
          },
        );
      },
    );
  }
}
