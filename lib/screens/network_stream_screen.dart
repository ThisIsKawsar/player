import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/settings_provider.dart';
import '../providers/library_provider.dart';
import 'player_screen.dart';

class NetworkStreamScreen extends StatefulWidget {
  const NetworkStreamScreen({super.key});

  @override
  State<NetworkStreamScreen> createState() => _NetworkStreamScreenState();
}

class _NetworkStreamScreenState extends State<NetworkStreamScreen> {
  final _urlController = TextEditingController();
  final _nameController = TextEditingController();
  final _formKey = GlobalKey<FormState>();

  @override
  void initState() {
    super.initState();
    context.read<SettingsProvider>().loadSavedStreams();
  }

  @override
  void dispose() {
    _urlController.dispose();
    _nameController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildOpenStreamCard(context),
            const SizedBox(height: 20),
            _buildSupportedFormats(context),
            const SizedBox(height: 20),
            _buildSavedStreams(context),
          ],
        ),
      ),
    );
  }

  Widget _buildOpenStreamCard(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(Icons.cast_rounded, color: Color(0xFF42A5F5)),
                  const SizedBox(width: 8),
                  Text('Open Network Stream',
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w600,
                          )),
                ],
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _urlController,
                decoration: const InputDecoration(
                  labelText: 'Stream URL',
                  hintText: 'YouTube, http://, https://, rtmp://, rtsp://',
                  prefixIcon: Icon(Icons.link_rounded),
                ),
                keyboardType: TextInputType.url,
                autocorrect: false,
                validator: (v) {
                  if (v == null || v.trim().isEmpty) return 'Enter a URL';
                  if (!_isValidStreamUrl(v.trim())) {
                    return 'Enter a valid URL';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _nameController,
                decoration: const InputDecoration(
                  labelText: 'Name (optional)',
                  prefixIcon: Icon(Icons.label_rounded),
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: _openStream,
                      icon: const Icon(Icons.play_arrow_rounded),
                      label: const Text('Play'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  OutlinedButton.icon(
                    onPressed: _saveStream,
                    icon: const Icon(Icons.bookmark_add_rounded),
                    label: const Text('Save'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSupportedFormats(BuildContext context) {
    const formats = [
      ('YouTube', 'Auto', Icons.play_circle_rounded),
      ('HLS', 'M3U8', Icons.stream_rounded),
      ('RTMP', 'Live', Icons.live_tv_rounded),
      ('RTSP', 'Camera', Icons.videocam_rounded),
      ('HTTP/S', 'Direct', Icons.http_rounded),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Supported Protocols',
            style: Theme.of(context).textTheme.titleSmall?.copyWith(
                  color: Theme.of(context).colorScheme.onSurface.withOpacity(0.55),
                  letterSpacing: 0.5,
                )),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: formats.map((f) {
            return Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: const Color(0xFF1565C0).withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: const Color(0xFF1565C0).withValues(alpha: 0.3),
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(f.$3, size: 16, color: const Color(0xFF42A5F5)),
                  const SizedBox(width: 6),
                  Text(f.$1,
                      style: const TextStyle(
                          fontWeight: FontWeight.w600, fontSize: 12)),
                  const SizedBox(width: 4),
                  Text(f.$2,
                      style: TextStyle(
                          color: Theme.of(context).colorScheme.onSurface.withOpacity(0.4), fontSize: 11)),
                ],
              ),
            );
          }).toList(),
        ),
      ],
    );
  }

  Widget _buildSavedStreams(BuildContext context) {
    return Consumer<SettingsProvider>(
      builder: (context, settings, _) {
        if (settings.savedStreams.isEmpty) return const SizedBox.shrink();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Saved Streams',
                style: Theme.of(context).textTheme.titleSmall?.copyWith(
                      color: Theme.of(context).colorScheme.onSurface.withOpacity(0.55),
                      letterSpacing: 0.5,
                    )),
            const SizedBox(height: 10),
            ...settings.savedStreams.asMap().entries.map((entry) {
              final stream = entry.value;
              return Card(
                margin: const EdgeInsets.only(bottom: 8),
                child: ListTile(
                  leading: const CircleAvatar(
                    backgroundColor: Color(0xFF1565C0),
                    child:
                        Icon(Icons.cast_rounded, color: Colors.white, size: 18),
                  ),
                  title: Text(stream['name'] ?? 'Stream',
                      maxLines: 1, overflow: TextOverflow.ellipsis),
                  subtitle: Text(stream['url'] ?? '',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          color: Theme.of(context).colorScheme.onSurface.withOpacity(0.4), fontSize: 12)),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        icon: const Icon(Icons.play_arrow_rounded,
                            color: Color(0xFF42A5F5)),
                        onPressed: () =>
                            _playStream(stream['name']!, stream['url']!),
                      ),
                      IconButton(
                        icon: const Icon(Icons.delete_rounded,
                            color: Colors.red),
                        onPressed: () =>
                            settings.removeStream(entry.key),
                      ),
                    ],
                  ),
                  onTap: () =>
                      _playStream(stream['name']!, stream['url']!),
                ),
              );
            }),
          ],
        );
      },
    );
  }

  bool _isValidStreamUrl(String url) {
    return url.startsWith('http://') ||
        url.startsWith('https://') ||
        url.startsWith('rtmp://') ||
        url.startsWith('rtsp://') ||
        url.startsWith('ftp://') ||
        url.contains('youtube.com') ||
        url.contains('youtu.be');
  }

  void _openStream() {
    if (!_formKey.currentState!.validate()) return;
    final url = _urlController.text.trim();
    final name = _nameController.text.trim().isEmpty
        ? _extractTitle(url)
        : _nameController.text.trim();
    _playStream(name, url);
  }

  void _saveStream() {
    if (!_formKey.currentState!.validate()) return;
    final url = _urlController.text.trim();
    final name = _nameController.text.trim().isEmpty
        ? _extractTitle(url)
        : _nameController.text.trim();
    context.read<SettingsProvider>().addStream(name, url);
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Stream saved')),
    );
  }

  void _playStream(String name, String url) {
    final item =
        context.read<LibraryProvider>().addNetworkStream(name, url);
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => PlayerScreen(queue: [item])),
    );
  }

  String _extractTitle(String url) {
    try {
      final uri = Uri.parse(url);
      final segs = uri.pathSegments;
      if (segs.isNotEmpty && segs.last.isNotEmpty) return segs.last;
      return uri.host;
    } catch (_) {
      return 'Network Stream';
    }
  }
}
