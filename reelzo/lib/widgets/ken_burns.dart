import 'package:flutter/material.dart';

/// Slow Ken Burns zoom for photo reels / static covers — a photo reel
/// should feel alive like a video, not dead like a poster.
class KenBurnsCover extends StatefulWidget {
  final Widget child;
  final bool active;

  const KenBurnsCover({super.key, required this.child, this.active = true});

  @override
  State<KenBurnsCover> createState() => _KenBurnsCoverState();
}

class _KenBurnsCoverState extends State<KenBurnsCover>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 14),
    value: 0,
  );

  @override
  void initState() {
    super.initState();
    if (widget.active) _c.repeat(reverse: true);
  }

  @override
  void didUpdateWidget(covariant KenBurnsCover old) {
    super.didUpdateWidget(old);
    if (widget.active && !_c.isAnimating) {
      _c.repeat(reverse: true);
    } else if (!widget.active && _c.isAnimating) {
      _c.stop();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ClipRect(
      child: AnimatedBuilder(
        animation: _c,
        builder: (_, __) {
          final t = Curves.easeInOut.transform(_c.value);
          final s = 1.0 + 0.10 * t;
          return Transform.scale(scale: s, child: widget.child);
        },
      ),
    );
  }
}
