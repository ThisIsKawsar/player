import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:video_thumbnail/video_thumbnail.dart';

import '../models/media_item.dart';

/// Shared building blocks for the Playora design.

String fmtDuration(Duration d) {
  final h = d.inHours;
  final m = d.inMinutes.remainder(60).toString().padLeft(2, '0');
  final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
  return h > 0 ? '$h:$m:$s' : '$m:$s';
}

String fmtSpeed(double v) {
  var s = v.toStringAsFixed(2);
  s = s.replaceAll(RegExp(r'0+$'), '');
  if (s.endsWith('.')) s = '${s}0';
  return '${s}x';
}

Color mutedText(BuildContext context, [double alpha = 0.6]) =>
    Theme.of(context).colorScheme.onSurface.withValues(alpha: alpha);

/// Small grey section caption ("Default speed", "Audio", ...).
class SectionLabel extends StatelessWidget {
  final String text;
  final EdgeInsetsGeometry padding;
  const SectionLabel(
    this.text, {
    super.key,
    this.padding = const EdgeInsets.only(top: 18, bottom: 8),
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: padding,
      child: Text(
        text,
        style: TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w600,
          color: mutedText(context, 0.62),
        ),
      ),
    );
  }
}

/// Bordered pills; the selected one is filled with the accent color.
/// Used for speed presets and aspect ratio.
class PillChoices<T> extends StatelessWidget {
  final List<T> values;
  final T? selected;
  final String Function(T) label;
  final ValueChanged<T> onSelected;

  const PillChoices({
    super.key,
    required this.values,
    required this.selected,
    required this.label,
    required this.onSelected,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final accent = theme.colorScheme.primary;
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: values.map((v) {
        final sel = v == selected;
        return Material(
          color: sel ? accent : Colors.transparent,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
            side: BorderSide(
              color: sel
                  ? accent
                  : theme.colorScheme.onSurface.withValues(alpha: 0.12),
            ),
          ),
          child: InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: () => onSelected(v),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              child: Text(
                label(v),
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: sel ? FontWeight.w700 : FontWeight.w500,
                  color: sel
                      ? theme.colorScheme.onPrimary
                      : theme.colorScheme.onSurface.withValues(alpha: 0.8),
                ),
              ),
            ),
          ),
        );
      }).toList(),
    );
  }
}

/// Grey track with a white selected segment and accent text.
/// Used for Theme (Light/Dark/System), decoder (HW/SW) and zoom.
class SegmentedPills<T> extends StatelessWidget {
  final List<T> values;
  final T selected;
  final String Function(T) label;
  final ValueChanged<T> onSelected;

  const SegmentedPills({
    super.key,
    required this.values,
    required this.selected,
    required this.label,
    required this.onSelected,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final accent = theme.colorScheme.primary;
    final isDark = theme.brightness == Brightness.dark;
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: isDark ? Colors.white10 : const Color(0xFFF1F3F5),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: values.map((v) {
          final sel = v == selected;
          return Expanded(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => onSelected(v),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 160),
                padding: const EdgeInsets.symmetric(vertical: 9),
                decoration: BoxDecoration(
                  color: sel
                      ? (isDark ? const Color(0xFF2A2F37) : Colors.white)
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(9),
                  boxShadow: sel
                      ? [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.06),
                            blurRadius: 4,
                            offset: const Offset(0, 1),
                          ),
                        ]
                      : null,
                ),
                alignment: Alignment.center,
                child: Text(
                  label(v),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: sel ? FontWeight.w700 : FontWeight.w500,
                    color: sel
                        ? accent
                        : theme.colorScheme.onSurface.withValues(alpha: 0.7),
                  ),
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }
}

/// Title + optional subtitle + switch.
class SwitchRow extends StatelessWidget {
  final String title;
  final String? subtitle;
  final bool value;
  final ValueChanged<bool>? onChanged;

  const SwitchRow({
    super.key,
    required this.title,
    this.subtitle,
    required this.value,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onChanged == null ? null : () => onChanged!(!value),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(
          children: [
            Expanded(
              child: _TitleBlock(title: title, subtitle: subtitle),
            ),
            Switch(value: value, onChanged: onChanged),
          ],
        ),
      ),
    );
  }
}

/// Title + optional subtitle + trailing grey value and chevron.
class ValueRow extends StatelessWidget {
  final String title;
  final String? subtitle;
  final String? value;
  final IconData? icon;
  final VoidCallback? onTap;
  final bool enabled;

  const ValueRow({
    super.key,
    required this.title,
    this.subtitle,
    this.value,
    this.icon,
    this.onTap,
    this.enabled = true,
  });

  @override
  Widget build(BuildContext context) {
    final alpha = enabled ? 1.0 : 0.35;
    return Opacity(
      opacity: alpha,
      child: InkWell(
        onTap: enabled ? onTap : null,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Row(
            children: [
              if (icon != null) ...[
                Icon(icon, size: 21, color: mutedText(context, 0.8)),
                const SizedBox(width: 14),
              ],
              Expanded(
                child: _TitleBlock(title: title, subtitle: subtitle),
              ),
              if (value != null)
                Text(
                  value!,
                  style: TextStyle(fontSize: 13, color: mutedText(context)),
                ),
              if (onTap != null)
                Icon(
                  Icons.chevron_right_rounded,
                  size: 20,
                  color: mutedText(context, 0.4),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TitleBlock extends StatelessWidget {
  final String title;
  final String? subtitle;
  const _TitleBlock({required this.title, this.subtitle});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          title,
          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w500),
        ),
        if (subtitle != null)
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Text(
              subtitle!,
              style: TextStyle(fontSize: 12, color: mutedText(context)),
            ),
          ),
      ],
    );
  }
}

class ThinDivider extends StatelessWidget {
  const ThinDivider({super.key});
  @override
  Widget build(BuildContext context) => Divider(
    height: 1,
    thickness: 1,
    color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.06),
  );
}

class SheetHandle extends StatelessWidget {
  const SheetHandle({super.key});
  @override
  Widget build(BuildContext context) => Center(
    child: Container(
      width: 36,
      height: 4,
      margin: const EdgeInsets.only(bottom: 14),
      decoration: BoxDecoration(
        color: mutedText(context, 0.18),
        borderRadius: BorderRadius.circular(2),
      ),
    ),
  );
}

/// Rounded bottom sheet in the Playora style (handle + padding + scroll).
Future<T?> showPlayoraSheet<T>(
  BuildContext context, {
  required WidgetBuilder builder,
}) {
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    clipBehavior: Clip.antiAlias,
    builder: (ctx) => WaveBackground(
      expand: false,
      bandHeight: 90,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(ctx).height * 0.85,
        ),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 10, 20, 28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [const SheetHandle(), builder(ctx)],
          ),
        ),
      ),
    ),
  );
}

/// Video thumbnail with an optional duration badge. Falls back to a tinted
/// placeholder for audio, network streams, or when extraction fails.
class VideoThumb extends StatelessWidget {
  final MediaItem item;
  final double width;
  final double height;
  final double radius;
  final bool showDuration;

  const VideoThumb({
    super.key,
    required this.item,
    this.width = 72,
    this.height = 48,
    this.radius = 10,
    this.showDuration = true,
  });

  static final Map<String, Future<Uint8List?>> _cache = {};

  static Future<Uint8List?> _load(String path) {
    if (_cache.length > 300) _cache.clear();
    return _cache.putIfAbsent(
      path,
      () => VideoThumbnail.thumbnailData(
        video: path,
        imageFormat: ImageFormat.JPEG,
        maxWidth: 360,
        quality: 70,
      ).catchError((_) => null),
    );
  }

  @override
  Widget build(BuildContext context) {
    final accent = Theme.of(context).colorScheme.primary;
    final canThumb = item.type == MediaType.video && !item.isNetwork;
    final placeholder = Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            accent.withValues(alpha: 0.30),
            accent.withValues(alpha: 0.10),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      child: Icon(
        item.type == MediaType.audio
            ? Icons.music_note_rounded
            : item.isNetwork
            ? Icons.wifi_rounded
            : Icons.movie_rounded,
        color: accent,
        size: (height * 0.45).clamp(16.0, 48.0),
      ),
    );

    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: SizedBox(
        width: width,
        height: height,
        child: Stack(
          fit: StackFit.expand,
          children: [
            placeholder,
            if (canThumb)
              FutureBuilder<Uint8List?>(
                future: _load(item.path),
                builder: (_, snap) => snap.data == null
                    ? const SizedBox.shrink()
                    : Image.memory(
                        snap.data!,
                        fit: BoxFit.cover,
                        gaplessPlayback: true,
                      ),
              ),
            if (showDuration && item.duration != null)
              Positioned(
                right: 4,
                bottom: 4,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 4,
                    vertical: 1,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.65),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Text(
                    item.formattedDuration,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 9,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Soft layered accent waves along the bottom edge, as on every Playora
/// screen and sheet. The waves sit behind [child] and never take touches.
class WaveBackground extends StatelessWidget {
  final Widget child;

  /// Height of the wave band; defaults to ~30% of the available height.
  final double? bandHeight;

  /// Fill the whole area with a faint accent tint (splash screen).
  final bool tint;

  /// Expand [child] to the full area (screens) or size to it (sheets).
  final bool expand;

  const WaveBackground({
    super.key,
    required this.child,
    this.bandHeight,
    this.tint = false,
    this.expand = true,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final accent = theme.colorScheme.primary;
    final isDark = theme.brightness == Brightness.dark;

    Widget waves(double h) => Positioned(
      left: 0,
      right: 0,
      bottom: 0,
      height: h,
      child: IgnorePointer(
        child: RepaintBoundary(
          child: CustomPaint(
            painter: _PlayoraWavePainter(
              color: accent.withValues(alpha: isDark ? 0.07 : 0.09),
            ),
          ),
        ),
      ),
    );

    if (!expand) {
      return Stack(children: [waves(bandHeight ?? 110), child]);
    }
    return LayoutBuilder(
      builder: (context, c) {
        final h =
            bandHeight ??
            (c.maxHeight.isFinite
                ? (c.maxHeight * 0.30).clamp(120.0, 300.0)
                : 220.0);
        return Stack(
          fit: StackFit.expand,
          children: [
            if (tint)
              Positioned.fill(
                child: IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          accent.withValues(alpha: isDark ? 0.04 : 0.04),
                          accent.withValues(alpha: isDark ? 0.07 : 0.08),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            waves(h),
            child,
          ],
        );
      },
    );
  }
}

class _PlayoraWavePainter extends CustomPainter {
  final Color color;
  const _PlayoraWavePainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final paint = Paint()..color = color;

    // Each layer is drawn with the same translucent accent, so the overlaps
    // build up three progressively deeper bands toward the bottom.
    Path layer(
      double y0,
      double c1x,
      double c1y,
      double c2x,
      double c2y,
      double y1,
    ) {
      return Path()
        ..moveTo(0, h * y0)
        ..cubicTo(w * c1x, h * c1y, w * c2x, h * c2y, w, h * y1)
        ..lineTo(w, h)
        ..lineTo(0, h)
        ..close();
    }

    canvas.drawPath(layer(0.20, 0.22, 0.00, 0.55, 0.30, 0.00), paint);
    canvas.drawPath(layer(0.56, 0.30, 0.38, 0.62, 0.62, 0.42), paint);
    canvas.drawPath(layer(0.82, 0.35, 0.70, 0.66, 0.88, 0.74), paint);
  }

  @override
  bool shouldRepaint(covariant _PlayoraWavePainter old) => old.color != color;
}

// ── Colour, cards, empty states ────────────────────────────────────────

/// Soft secondary colours so icon tiles are not all the accent green.
class PlayoraColors {
  static const green = Color(0xFF16A34A);
  static const blue = Color(0xFF3B82F6);
  static const purple = Color(0xFF8B5CF6);
  static const orange = Color(0xFFF59E0B);
  static const rose = Color(0xFFF43F5E);
  static const teal = Color(0xFF14B8A6);
  static const indigo = Color(0xFF6366F1);
  static const slate = Color(0xFF64748B);

  static const cycle = [green, blue, purple, orange, teal, rose, indigo];

  /// Stable colour for a name (e.g. a folder), so it never changes.
  static Color forName(String name) {
    var h = 0;
    for (final c in name.codeUnits) {
      h = (h * 31 + c) & 0x7fffffff;
    }
    return cycle[h % cycle.length];
  }
}

String fmtBytes(int bytes) {
  if (bytes <= 0) return '';
  const units = ['B', 'KB', 'MB', 'GB', 'TB'];
  var v = bytes.toDouble();
  var i = 0;
  while (v >= 1024 && i < units.length - 1) {
    v /= 1024;
    i++;
  }
  return '${v.toStringAsFixed(v >= 100 || i == 0 ? 0 : 1)} ${units[i]}';
}

String fmtAgo(DateTime? t) {
  if (t == null) return '';
  final d = DateTime.now().difference(t);
  if (d.inDays <= 0) return 'Today';
  if (d.inDays == 1) return 'Yesterday';
  if (d.inDays < 7) return '${d.inDays} days ago';
  if (d.inDays < 30) return '${d.inDays ~/ 7} wk ago';
  if (d.inDays < 365) return '${d.inDays ~/ 30} mo ago';
  return '${d.inDays ~/ 365} yr ago';
}

/// Rounded square with a tinted background and a coloured icon.
class TintIcon extends StatelessWidget {
  final IconData icon;
  final Color color;
  final double size;
  final double? iconSize;
  final double radius;

  const TintIcon(
    this.icon, {
    super.key,
    required this.color,
    this.size = 38,
    this.iconSize,
    this.radius = 11,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: color.withValues(alpha: isDark ? 0.20 : 0.13),
        borderRadius: BorderRadius.circular(radius),
      ),
      child: Icon(icon, color: color, size: iconSize ?? size * 0.54),
    );
  }
}

/// White (or dark) rounded card with a soft shadow and hairline border.
class SoftCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;
  final double radius;

  const SoftCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(14),
    this.onTap,
    this.radius = 18,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final br = BorderRadius.circular(radius);
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: br,
        boxShadow: isDark
            ? null
            : [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.06),
                  blurRadius: 20,
                  offset: const Offset(0, 6),
                ),
              ],
      ),
      child: Material(
        color: isDark ? const Color(0xFF1C1C1E) : Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: br,
          side: BorderSide(
            color: theme.colorScheme.onSurface.withValues(
              alpha: isDark ? 0.08 : 0.05,
            ),
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(padding: padding, child: child),
        ),
      ),
    );
  }
}

/// Friendly empty state: large tinted icon, title, message and an action.
class EmptyState extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? message;
  final String? actionLabel;
  final IconData? actionIcon;
  final VoidCallback? onAction;
  final Color? color;
  final bool compact;

  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    this.message,
    this.actionLabel,
    this.actionIcon,
    this.onAction,
    this.color,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final c = color ?? theme.colorScheme.primary;
    final isDark = theme.brightness == Brightness.dark;
    final big = compact ? 72.0 : 96.0;
    final body = Padding(
      padding: EdgeInsets.symmetric(
        horizontal: 32,
        vertical: compact ? 16 : 24,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: big,
            height: big,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: c.withValues(alpha: isDark ? 0.14 : 0.08),
            ),
            alignment: Alignment.center,
            child: Container(
              width: big * 0.66,
              height: big * 0.66,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: c.withValues(alpha: isDark ? 0.22 : 0.15),
              ),
              child: Icon(icon, color: c, size: big * 0.32),
            ),
          ),
          SizedBox(height: compact ? 12 : 18),
          Text(
            title,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
          ),
          if (message != null) ...[
            const SizedBox(height: 6),
            Text(
              message!,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13.5,
                height: 1.4,
                color: mutedText(context),
              ),
            ),
          ],
          if (actionLabel != null && onAction != null) ...[
            const SizedBox(height: 18),
            FilledButton.icon(
              onPressed: onAction,
              style: FilledButton.styleFrom(
                padding: const EdgeInsets.symmetric(
                  horizontal: 22,
                  vertical: 12,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              icon: Icon(actionIcon ?? Icons.arrow_forward_rounded, size: 20),
              label: Text(actionLabel!),
            ),
          ],
        ],
      ),
    );
    return compact ? body : Center(child: SingleChildScrollView(child: body));
  }
}
