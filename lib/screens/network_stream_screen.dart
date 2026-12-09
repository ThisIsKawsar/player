import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../models/media_item.dart';
import '../providers/settings_provider.dart';
import '../utils/network_resolver.dart';
import '../widgets/playora_ui.dart';
import 'player_screen.dart';

/// Opens [url] in the player and remembers it in Recent links.
void playNetworkUrl(BuildContext context, String url) {
  context.read<SettingsProvider>().addRecentLink(url);
  final uri = Uri.tryParse(url);
  final segments = uri?.pathSegments.where((s) => s.isNotEmpty).toList() ?? [];
  String decode(String v) {
    try {
      return Uri.decodeComponent(v);
    } catch (_) {
      return v;
    }
  }

  final title = segments.isNotEmpty
      ? decode(segments.last)
      : (uri?.host.isNotEmpty ?? false)
      ? uri!.host
      : url;
  final item = MediaItem(
    id: url,
    title: title,
    path: url,
    type: MediaType.network,
  );
  Navigator.push(
    context,
    MaterialPageRoute(builder: (_) => PlayerScreen(queue: [item])),
  );
}

class NetworkStreamScreen extends StatefulWidget {
  const NetworkStreamScreen({super.key});

  @override
  State<NetworkStreamScreen> createState() => _NetworkStreamScreenState();
}

class _NetworkStreamScreenState extends State<NetworkStreamScreen> {
  final TextEditingController _urlController = TextEditingController();

  void _playUrl([String? overrideUrl]) {
    final url = (overrideUrl ?? _urlController.text).trim();
    if (url.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please enter a stream URL')),
      );
      return;
    }
    if (!url.contains('://')) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Enter a full link, e.g. http://… or rtsp://…'),
        ),
      );
      return;
    }
    FocusScope.of(context).unfocus();
    playNetworkUrl(context, url);
  }

  @override
  void dispose() {
    _urlController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final accent = theme.colorScheme.primary;
    final sp = context.watch<SettingsProvider>();
    final recentLinks = sp.recentLinks;

    return SafeArea(
      bottom: false,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 96),
        children: [
          Text(
            'Network',
            style: theme.textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 28),
          Center(
            child: Container(
              width: 68,
              height: 68,
              decoration: BoxDecoration(
                color: accent.withValues(alpha: 0.12),
                shape: BoxShape.circle,
              ),
              child: Icon(Icons.link_rounded, color: accent, size: 32),
            ),
          ),
          const SizedBox(height: 16),
          Center(
            child: Text(
              'Play a network stream',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          const SizedBox(height: 4),
          Center(
            child: Text(
              'Paste a link to start watching',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurface.withValues(alpha: 0.55),
              ),
            ),
          ),
          const SizedBox(height: 22),
          SoftCard(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextField(
                  controller: _urlController,
                  keyboardType: TextInputType.url,
                  textInputAction: TextInputAction.go,
                  onSubmitted: (_) => _playUrl(),
                  decoration: InputDecoration(
                    hintText: 'http:// or rtp://',
                    prefixIcon: const Icon(Icons.link_rounded),
                    suffixIcon: IconButton(
                      tooltip: 'Paste',
                      icon: const Icon(Icons.content_paste_rounded, size: 20),
                      onPressed: () async {
                        final data = await Clipboard.getData('text/plain');
                        final t = data?.text?.trim();
                        if (t != null && t.isNotEmpty) {
                          _urlController.text = t;
                        }
                      },
                    ),
                    filled: true,
                    fillColor: theme.colorScheme.onSurface.withValues(
                      alpha: 0.03,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: BorderSide(
                        color: theme.colorScheme.onSurface.withValues(
                          alpha: 0.12,
                        ),
                      ),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: BorderSide(
                        color: theme.colorScheme.onSurface.withValues(
                          alpha: 0.12,
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                SizedBox(
                  height: 48,
                  child: FilledButton.icon(
                    onPressed: () => _playUrl(),
                    style: FilledButton.styleFrom(
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    icon: const Icon(Icons.play_arrow_rounded),
                    label: const Text('Play'),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final (label, color) in const [
                ('HTTP / HTTPS', PlayoraColors.blue),
                ('HLS · m3u8', PlayoraColors.purple),
                ('RTSP / RTP', PlayoraColors.orange),
                ('RTMP', PlayoraColors.teal),
                ('YouTube', PlayoraColors.rose),
              ])
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.10),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    label,
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: color,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 24),
          SectionLabel(
            'Quality',
            padding: const EdgeInsets.fromLTRB(4, 0, 0, 8),
          ),
          SoftCard(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                PillChoices<int>(
                  values: kStreamQualityChoices,
                  selected: sp.settings.streamQuality,
                  label: qualityName,
                  onSelected: (v) =>
                      sp.update(sp.settings.copyWith(streamQuality: v)),
                ),
                const SizedBox(height: 8),
                Text(
                  sp.settings.streamQuality == 0
                      ? 'Auto plays the best quality up to 1080p. '
                            'Change it any time from the player.'
                      : 'Plays up to ${qualityName(sp.settings.streamQuality)} '
                            'when the stream offers it.',
                  style: TextStyle(fontSize: 12, color: mutedText(context)),
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),
          SectionLabel(
            'Recent links',
            padding: const EdgeInsets.fromLTRB(4, 0, 0, 8),
          ),
          if (recentLinks.isEmpty)
            SoftCard(
              padding: const EdgeInsets.all(18),
              child: Row(
                children: [
                  const TintIcon(
                    Icons.history_rounded,
                    color: PlayoraColors.slate,
                    size: 42,
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Text(
                      'Links you play are saved here so you can open them '
                      'again with one tap.',
                      style: TextStyle(
                        fontSize: 13,
                        height: 1.35,
                        color: mutedText(context),
                      ),
                    ),
                  ),
                ],
              ),
            )
          else
            SoftCard(
              padding: EdgeInsets.zero,
              child: Column(
                children: [
                  for (final (i, link) in recentLinks.take(6).indexed) ...[
                    if (i > 0)
                      Divider(
                        height: 1,
                        indent: 62,
                        color: mutedText(context, 0.08),
                      ),
                    ListTile(
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 14,
                      ),
                      leading: TintIcon(
                        Icons.play_arrow_rounded,
                        color: accent,
                        size: 36,
                      ),
                      title: Text(
                        link,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      subtitle: Text(
                        Uri.tryParse(link)?.scheme.toUpperCase() ?? '',
                        style: TextStyle(
                          fontSize: 11,
                          color: mutedText(context),
                        ),
                      ),
                      onTap: () {
                        _urlController.text = link;
                        _playUrl(link);
                      },
                    ),
                  ],
                ],
              ),
            ),
        ],
      ),
    );
  }
}
