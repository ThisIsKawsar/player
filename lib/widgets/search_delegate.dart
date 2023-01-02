import 'package:flutter/material.dart';
import '../models/media_item.dart';
import '../providers/library_provider.dart';
import '../screens/player_screen.dart';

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
      query.isEmpty ? _buildEmpty() : _buildSearchResults(context);

  Widget _buildEmpty() {
    return const Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.search_rounded, size: 64, color: Colors.white24),
          SizedBox(height: 12),
          Text('Search for videos or audio',
              style: TextStyle(color: Colors.white38)),
        ],
      ),
    );
  }

  Widget _buildSearchResults(BuildContext context) {
    final results = _library.searchAll(query);
    if (results.isEmpty) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.search_off_rounded,
                size: 64, color: Colors.white24),
            const SizedBox(height: 12),
            Text('No results for "$query"',
                style: const TextStyle(color: Colors.white38)),
          ],
        ),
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
            item.type.name,
            style: const TextStyle(color: Colors.white38, fontSize: 12),
          ),
          onTap: () {
            close(context, item);
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => PlayerScreen(queue: [item]),
              ),
            );
          },
        );
      },
    );
  }
}
