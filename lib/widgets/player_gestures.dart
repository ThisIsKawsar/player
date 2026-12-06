import 'dart:async';
import 'package:flutter/material.dart';

enum _DragMode { none, seek, brightness, volume, speed, zoom }

/// Full-screen gesture surface for the player.
///
/// * Tap: toggle controls      * Double tap left/right: seek
/// * Swipe left side: brightness   * Swipe right side: volume
/// * Swipe center (vertical): speed  * Swipe horizontal: seek
/// * Pinch: zoom & pan          * Press and hold: 2x speed
///
/// Uses a single scale recognizer for all drags so pinch and one-finger
/// swipes don't fight in the gesture arena.
class PlayerGestures extends StatefulWidget {
  final bool isLocked;
  final int seekSeconds;

  final bool brightnessEnabled;
  final bool volumeEnabled;
  final bool seekEnabled;
  final bool speedEnabled;
  final bool zoomEnabled;
  final bool holdEnabled;
  final bool doubleTapEnabled;

  final VoidCallback onTap;
  final VoidCallback onDoubleTapLeft;
  final VoidCallback onDoubleTapRight;
  final ValueChanged<double> onBrightnessDelta;
  final ValueChanged<double> onVolumeDelta;
  final VoidCallback onSpeedStart;
  final ValueChanged<double> onSpeedDelta;
  final VoidCallback onSpeedEnd;
  final VoidCallback onSeekStart;
  final ValueChanged<double> onSeekDelta; // raw pixel delta
  final VoidCallback onSeekEnd;
  final VoidCallback onZoomStart;
  final void Function(double scale, Offset focalDelta) onZoomUpdate;
  final VoidCallback onHoldStart;
  final VoidCallback onHoldEnd;

  const PlayerGestures({
    super.key,
    required this.isLocked,
    required this.seekSeconds,
    required this.brightnessEnabled,
    required this.volumeEnabled,
    required this.seekEnabled,
    required this.speedEnabled,
    required this.zoomEnabled,
    required this.holdEnabled,
    required this.doubleTapEnabled,
    required this.onTap,
    required this.onDoubleTapLeft,
    required this.onDoubleTapRight,
    required this.onBrightnessDelta,
    required this.onVolumeDelta,
    required this.onSpeedStart,
    required this.onSpeedDelta,
    required this.onSpeedEnd,
    required this.onSeekStart,
    required this.onSeekDelta,
    required this.onSeekEnd,
    required this.onZoomStart,
    required this.onZoomUpdate,
    required this.onHoldStart,
    required this.onHoldEnd,
  });

  @override
  State<PlayerGestures> createState() => _PlayerGesturesState();
}

class _PlayerGesturesState extends State<PlayerGestures> {
  _DragMode? _mode;
  Offset _startPoint = Offset.zero;
  Offset _accum = Offset.zero;
  Size _size = Size.zero;

  bool _showLeftRipple = false;
  bool _showRightRipple = false;
  Timer? _leftTimer;
  Timer? _rightTimer;

  void _ripple(bool right) {
    if (right) {
      _rightTimer?.cancel();
      setState(() => _showRightRipple = true);
      _rightTimer = Timer(const Duration(milliseconds: 800), () {
        if (mounted) setState(() => _showRightRipple = false);
      });
    } else {
      _leftTimer?.cancel();
      setState(() => _showLeftRipple = true);
      _leftTimer = Timer(const Duration(milliseconds: 800), () {
        if (mounted) setState(() => _showLeftRipple = false);
      });
    }
  }

  @override
  void dispose() {
    _leftTimer?.cancel();
    _rightTimer?.cancel();
    super.dispose();
  }

  void _endMode() {
    switch (_mode) {
      case _DragMode.seek:
        widget.onSeekEnd();
      case _DragMode.speed:
        widget.onSpeedEnd();
      default:
        break;
    }
    _mode = null;
  }

  void _onScaleStart(ScaleStartDetails d) {
    if (widget.isLocked) return;
    _startPoint = d.localFocalPoint;
    _accum = Offset.zero;
    _mode = null;
    if (d.pointerCount >= 2) {
      _mode = widget.zoomEnabled ? _DragMode.zoom : _DragMode.none;
      if (_mode == _DragMode.zoom) widget.onZoomStart();
    }
  }

  void _onScaleUpdate(ScaleUpdateDetails d) {
    if (widget.isLocked) return;
    final h = _size.height <= 0 ? 1.0 : _size.height;

    if (d.pointerCount >= 2) {
      if (_mode != _DragMode.zoom && _mode != _DragMode.none) {
        _endMode();
      }
      if (_mode == null) {
        _mode = widget.zoomEnabled ? _DragMode.zoom : _DragMode.none;
        if (_mode == _DragMode.zoom) widget.onZoomStart();
      }
      if (_mode == _DragMode.zoom) {
        widget.onZoomUpdate(d.scale, d.focalPointDelta);
      }
      return;
    }
    if (_mode == _DragMode.zoom || _mode == _DragMode.none) return;

    if (_mode == null) {
      _accum += d.focalPointDelta;
      if (_accum.distance < 14) return;
      if (_accum.dx.abs() > _accum.dy.abs()) {
        _mode = widget.seekEnabled ? _DragMode.seek : _DragMode.none;
        if (_mode == _DragMode.seek) widget.onSeekStart();
      } else {
        final third = _size.width <= 0 ? 0.5 : _startPoint.dx / _size.width;
        if (third < 1 / 3) {
          _mode = widget.brightnessEnabled
              ? _DragMode.brightness
              : _DragMode.none;
        } else if (third > 2 / 3) {
          _mode = widget.volumeEnabled ? _DragMode.volume : _DragMode.none;
        } else {
          _mode = widget.speedEnabled ? _DragMode.speed : _DragMode.none;
          if (_mode == _DragMode.speed) widget.onSpeedStart();
        }
      }
    }

    final delta = d.focalPointDelta;
    switch (_mode) {
      case _DragMode.seek:
        widget.onSeekDelta(delta.dx);
      case _DragMode.brightness:
        widget.onBrightnessDelta(-delta.dy / h);
      case _DragMode.volume:
        widget.onVolumeDelta(-delta.dy / h);
      case _DragMode.speed:
        widget.onSpeedDelta(-delta.dy / h);
      default:
        break;
    }
  }

  void _onScaleEnd(ScaleEndDetails d) {
    if (widget.isLocked) return;
    _endMode();
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        _size = constraints.biggest;
        return Stack(
          children: [
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: widget.onTap,
              onDoubleTapDown: (d) {
                if (widget.isLocked || !widget.doubleTapEnabled) return;
                final right = d.localPosition.dx >= _size.width / 2;
                right ? widget.onDoubleTapRight() : widget.onDoubleTapLeft();
                _ripple(right);
              },
              onDoubleTap: () {},
              onLongPressStart: (_) {
                if (widget.isLocked || !widget.holdEnabled) return;
                widget.onHoldStart();
              },
              onLongPressEnd: (_) => widget.onHoldEnd(),
              onLongPressCancel: widget.onHoldEnd,
              onScaleStart: _onScaleStart,
              onScaleUpdate: _onScaleUpdate,
              onScaleEnd: _onScaleEnd,
              child: const SizedBox.expand(),
            ),
            if (_showLeftRipple)
              Positioned(
                left: 0,
                top: 0,
                bottom: 0,
                width: _size.width * 0.45,
                child: IgnorePointer(
                  child: _TapRipple(
                    isForward: false,
                    seconds: widget.seekSeconds,
                  ),
                ),
              ),
            if (_showRightRipple)
              Positioned(
                right: 0,
                top: 0,
                bottom: 0,
                width: _size.width * 0.45,
                child: IgnorePointer(
                  child: _TapRipple(
                    isForward: true,
                    seconds: widget.seekSeconds,
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _TapRipple extends StatefulWidget {
  final bool isForward;
  final int seconds;
  const _TapRipple({required this.isForward, required this.seconds});

  @override
  State<_TapRipple> createState() => _TapRippleState();
}

class _TapRippleState extends State<_TapRipple>
    with SingleTickerProviderStateMixin {
  late AnimationController _ctrl;
  late Animation<double> _opacity;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 800),
    );
    _opacity = TweenSequence([
      TweenSequenceItem(tween: Tween(begin: 0.0, end: 0.7), weight: 15),
      TweenSequenceItem(tween: ConstantTween(0.7), weight: 45),
      TweenSequenceItem(tween: Tween(begin: 0.7, end: 0.0), weight: 40),
    ]).animate(CurvedAnimation(parent: _ctrl, curve: Curves.easeInOut));
    _ctrl.forward();
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _opacity,
      builder: (_, __) => Opacity(
        opacity: _opacity.value,
        child: Container(
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.12),
            borderRadius: widget.isForward
                ? const BorderRadius.horizontal(left: Radius.circular(999))
                : const BorderRadius.horizontal(right: Radius.circular(999)),
          ),
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  widget.isForward
                      ? Icons.fast_forward_rounded
                      : Icons.fast_rewind_rounded,
                  color: Colors.white,
                  size: 40,
                ),
                const SizedBox(height: 6),
                Text(
                  '${widget.seconds} sec',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
