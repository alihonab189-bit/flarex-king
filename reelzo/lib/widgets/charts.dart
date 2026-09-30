import 'dart:math';

import 'package:flutter/material.dart';

import '../core/theme/app_colors.dart';

/// Smooth area chart used in Creator analytics (reach, followers).
class AreaChart extends StatelessWidget {
  final List<(String, double)> points;
  final double height;
  final bool showLabels;
  final Gradient? fill;

  const AreaChart({
    super.key,
    required this.points,
    this.height = 140,
    this.showLabels = true,
    this.fill,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: height + (showLabels ? 22 : 0),
      width: double.infinity,
      child: CustomPaint(
        painter: _AreaPainter(points, fill),
        child: showLabels
            ? Padding(
                padding: EdgeInsets.only(top: height - 8),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    for (final p in points.skip(points.length > 7 ? points.length - 7 : 0))
                      Text(p.$1,
                          style: const TextStyle(
                              fontFamily: 'Inter',
                              fontSize: 9.5,
                              fontWeight: FontWeight.w600,
                              color: RzColors.textTertiary)),
                  ],
                ),
              )
            : null,
      ),
    );
  }
}

class _AreaPainter extends CustomPainter {
  final List<(String, double)> points;
  final Gradient? fill;

  _AreaPainter(this.points, this.fill);

  @override
  void paint(Canvas canvas, Size size) {
    if (points.length < 2) return;
    final values = points.map((p) => p.$2).toList();
    final maxV = values.reduce(max) * 1.15;
    final minV = 0.0;
    final w = size.width / (points.length - 1);
    final h = size.height - 6;

    Offset xy(int i) => Offset(
        i * w, h - (values[i] - minV) / (maxV - minV) * (h - 10));

    final path = Path()..moveTo(0, h);
    for (var i = 0; i < points.length; i++) {
      if (i == 0) {
        path.lineTo(xy(0).dx, xy(0).dy);
      } else {
        final p0 = xy(i - 1);
        final p1 = xy(i);
        final cx = (p0.dx + p1.dx) / 2;
        path.cubicTo(cx, p0.dy, cx, p1.dy, p1.dx, p1.dy);
      }
    }
    path.lineTo(size.width, h);
    path.close();

    final fillPaint = Paint()
      ..shader = (fill ??
              const LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Color(0x66EC4899), Color(0x0AEC4899)],
              ))
          .createShader(Offset.zero & size);
    canvas.drawPath(path, fillPaint);

    final line = Path();
    for (var i = 0; i < points.length; i++) {
      if (i == 0) {
        line.moveTo(xy(0).dx, xy(0).dy);
      } else {
        final p0 = xy(i - 1);
        final p1 = xy(i);
        final cx = (p0.dx + p1.dx) / 2;
        line.cubicTo(cx, p0.dy, cx, p1.dy, p1.dx, p1.dy);
      }
    }
    canvas.drawPath(
      line,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.4
        ..strokeCap = StrokeCap.round
        ..shader = RzColors.brandGradient.createShader(
            Rect.fromLTWH(0, 0, size.width, size.height)),
    );

    // End dot
    final last = xy(points.length - 1);
    canvas.drawCircle(last, 4.5, Paint()..color = RzColors.brandPink);
    canvas.drawCircle(last, 2, Paint()..color = Colors.white);
  }

  @override
  bool shouldRepaint(covariant _AreaPainter oldDelegate) =>
      oldDelegate.points != points;
}

/// Horizontal bar rows — age groups, cities, active hours.
class BarRow extends StatelessWidget {
  final String label;
  final double value; // 0..1
  final String valueLabel;

  const BarRow({
    super.key,
    required this.label,
    required this.value,
    required this.valueLabel,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        children: [
          SizedBox(
              width: 64,
              child: Text(label,
                  style: const TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 11.5,
                      color: RzColors.textSecondary))),
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(100),
              child: TweenAnimationBuilder<double>(
                tween: Tween(begin: 0, end: value.clamp(0.02, 1.0)),
                duration: const Duration(milliseconds: 800),
                curve: Curves.easeOutCubic,
                builder: (context, v, _) => Container(
                  height: 8,
                  alignment: Alignment.centerLeft,
                  child: FractionallySizedBox(
                    widthFactor: v,
                    child: Container(
                      decoration: BoxDecoration(
                        gradient: RzColors.brandGradient,
                        borderRadius: BorderRadius.circular(100),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          SizedBox(
              width: 46,
              child: Text(valueLabel,
                  textAlign: TextAlign.right,
                  style: const TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: RzColors.textPrimary))),
        ],
      ),
    );
  }
}
