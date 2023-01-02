import 'dart:async';
import 'package:flutter/material.dart';

class PlayerGestures extends StatefulWidget {
  final bool isLocked;
  final VoidCallback onTap;
  final VoidCallback onDoubleTapLeft;
  final VoidCallback onDoubleTapRight;
  final void Function(double delta) onVerticalDragLeft;
  final void Function(double delta) onVerticalDragRight;
  final VoidCallback? onHorizontalDragStart;
  final void Function(double dx) onHorizontalDrag; // raw pixel delta
  final VoidCallback onHorizontalDragEnd;

  const PlayerGestures({
    super.key,
    required this.isLocked,
    required this.onTap,
    required this.onDoubleTapLeft,
    required this.onDoubleTapRight,
    required this.onVerticalDragLeft,
    required this.onVerticalDragRight,
    this.onHorizontalDragStart,
    required this.onHorizontalDrag,
    required this.onHorizontalDragEnd,
  });

  @override
  State<PlayerGestures> createState() => _PlayerGesturesState();
}

class _PlayerGesturesState extends State<PlayerGestures> {
  Offset? _dragStart;
  bool? _isDraggingHorizontal;

  bool _showLeftRipple = false;
  bool _showRightRipple = false;
  Timer? _leftTimer;
  Timer? _rightTimer;

  void _triggerLeft() {
    _leftTimer?.cancel();
    setState(() => _showLeftRipple = true);
    _leftTimer = Timer(const Duration(milliseconds: 800), () {
      if (mounted) setState(() => _showLeftRipple = false);
    });
  }

  void _triggerRight() {
    _rightTimer?.cancel();
    setState(() => _showRightRipple = true);
    _rightTimer = Timer(const Duration(milliseconds: 800), () {
      if (mounted) setState(() => _showRightRipple = false);
    });
  }

  @override
  void dispose() {
    _leftTimer?.cancel();
    _rightTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.of(context).size;
    return Stack(
      children: [
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          onDoubleTapDown: (d) {
            if (widget.isLocked) return;
            if (d.localPosition.dx < size.width / 2) {
              widget.onDoubleTapLeft();
              _triggerLeft();
            } else {
              widget.onDoubleTapRight();
              _triggerRight();
            }
          },
          onDoubleTap: () {},
          onVerticalDragStart: (d) {
            if (widget.isLocked) return;
            _dragStart = d.localPosition;
            _isDraggingHorizontal = false;
          },
          onVerticalDragUpdate: (d) {
            if (widget.isLocked || _isDraggingHorizontal == true) return;
            final delta = -d.delta.dy / size.height;
            if (_dragStart!.dx < size.width / 2) {
              widget.onVerticalDragLeft(delta);
            } else {
              widget.onVerticalDragRight(delta);
            }
          },
          onVerticalDragEnd: (_) {
            _dragStart = null;
            _isDraggingHorizontal = null;
          },
          onHorizontalDragStart: (d) {
            if (widget.isLocked) return;
            _dragStart = d.localPosition;
            _isDraggingHorizontal = true;
            widget.onHorizontalDragStart?.call();
          },
          onHorizontalDragUpdate: (d) {
            if (widget.isLocked || _isDraggingHorizontal == false) return;
            widget.onHorizontalDrag(d.delta.dx);
          },
          onHorizontalDragEnd: (_) {
            if (widget.isLocked) return;
            widget.onHorizontalDragEnd();
            _isDraggingHorizontal = null;
            _dragStart = null;
          },
          child: const SizedBox.expand(),
        ),
        if (_showLeftRipple)
          Positioned(
            left: 0,
            top: 0,
            bottom: 0,
            width: size.width * 0.45,
            child: const _TapRipple(isForward: false),
          ),
        if (_showRightRipple)
          Positioned(
            right: 0,
            top: 0,
            bottom: 0,
            width: size.width * 0.45,
            child: const _TapRipple(isForward: true),
          ),
      ],
    );
  }
}

class _TapRipple extends StatefulWidget {
  final bool isForward;
  const _TapRipple({required this.isForward});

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
            color: Colors.white.withOpacity(0.12),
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
                      ? Icons.forward_10_rounded
                      : Icons.replay_10_rounded,
                  color: Colors.white,
                  size: 44,
                ),
                const SizedBox(height: 6),
                Text(
                  '10 sec',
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
