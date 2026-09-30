import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../core/theme/app_colors.dart';

/// Floating hearts particle field for Live rooms.
class HeartsOverlay extends StatefulWidget {
  final Stream<int> pulse; // emits on each new heart

  const HeartsOverlay({super.key, required this.pulse});

  @override
  State<HeartsOverlay> createState() => _HeartsOverlayState();
}

class _HeartsOverlayState extends State<HeartsOverlay>
    with SingleTickerProviderStateMixin {
  late final Ticker _ticker;
  final _hearts = <_Heart>[];
  final _rng = Random();
  StreamSubscription<int>? _sub;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_tick)..start();
    _sub = widget.pulse.listen((_) => _spawn(1));
  }

  @override
  void dispose() {
    _sub?.cancel();
    _ticker.dispose();
    super.dispose();
  }

  void _spawn(int n) {
    for (var i = 0; i < n + 1; i++) {
      _hearts.add(_Heart(
        x: 0.82 + _rng.nextDouble() * 0.14,
        y: 1.0,
        scale: 0.5 + _rng.nextDouble() * 0.9,
        speed: 0.45 + _rng.nextDouble() * 0.55,
        sway: 0.02 + _rng.nextDouble() * 0.05,
        phase: _rng.nextDouble() * pi * 2,
        color: [
          RzColors.brandPink,
          RzColors.accent,
          const Color(0xFFFF6B9D),
          RzColors.brandAmber,
        ][_rng.nextInt(4)],
      ));
    }
  }

  void _tick(Duration d) {
    setState(() {
      for (final h in _hearts) {
        h.y -= h.speed * 0.012;
        h.x += sin(h.y * 14 + h.phase) * h.sway * 0.12;
      }
      _hearts.removeWhere((h) => h.y < -0.1);
    });
  }

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: LayoutBuilder(builder: (context, c) {
        return CustomPaint(
          size: Size(c.maxWidth, c.maxHeight),
          painter: _HeartsPainter(_hearts),
        );
      }),
    );
  }
}

class _Heart {
  double x, y, scale, speed, sway, phase;
  final Color color;

  _Heart({
    required this.x,
    required this.y,
    required this.scale,
    required this.speed,
    required this.sway,
    required this.phase,
    required this.color,
  });
}

class _HeartsPainter extends CustomPainter {
  final List<_Heart> hearts;

  _HeartsPainter(this.hearts);

  @override
  void paint(Canvas canvas, Size size) {
    for (final h in hearts) {
      final cx = h.x * size.width;
      final cy = h.y * size.height;
      final r = 9 * h.scale;
      final paint = Paint()
        ..color = h.color.withValues(alpha: (0.9 - (1 - h.y) * 0.2))
        ..style = PaintingStyle.fill;

      final path = Path()
        ..moveTo(cx, cy + r)
        ..cubicTo(cx - r * 1.6, cy - r * 0.2, cx - r * 0.7, cy - r * 1.3, cx,
            cy - r * 0.4)
        ..cubicTo(cx + r * 0.7, cy - r * 1.3, cx + r * 1.6, cy - r * 0.2, cx,
            cy + r);
      canvas.drawPath(path, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _HeartsPainter oldDelegate) => true;
}
