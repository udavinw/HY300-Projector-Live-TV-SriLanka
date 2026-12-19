import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../app/theme.dart';

/// The on-air mark: a saffron dot with two broadcast arcs either side.
/// Each part has its own progress value so the splash can build it up.
class BrandMark extends StatelessWidget {
  const BrandMark({
    super.key,
    this.size = 32,
    this.dot = 1,
    this.innerArc = 1,
    this.outerArc = 1,
  });

  final double size;
  final double dot;
  final double innerArc;
  final double outerArc;

  @override
  Widget build(BuildContext context) {
    return SizedBox.square(
      dimension: size,
      child: CustomPaint(
        painter: _BrandMarkPainter(dot: dot, innerArc: innerArc, outerArc: outerArc),
      ),
    );
  }
}

class _BrandMarkPainter extends CustomPainter {
  _BrandMarkPainter({required this.dot, required this.innerArc, required this.outerArc});

  final double dot;
  final double innerArc;
  final double outerArc;

  @override
  void paint(Canvas canvas, Size size) {
    final unit = size.width / 56;
    final center = size.center(Offset.zero);

    void arcs(double radius, double progress, Color color) {
      if (progress <= 0) return;
      final paint = Paint()
        ..color = color.withValues(alpha: color.a * progress.clamp(0, 1))
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4.5 * unit
        ..strokeCap = StrokeCap.round;
      final rect = Rect.fromCircle(center: center, radius: radius * unit);
      final sweep = math.pi / 2 * progress;
      canvas.drawArc(rect, -sweep / 2, sweep, false, paint);
      canvas.drawArc(rect, math.pi - sweep / 2, sweep, false, paint);
    }

    arcs(24, outerArc, AppColors.ivory.withValues(alpha: 0.45));
    arcs(14, innerArc, AppColors.ivory);

    if (dot > 0) {
      canvas.drawCircle(center, 6 * unit * dot, Paint()..color = AppColors.saffron);
    }
  }

  @override
  bool shouldRepaint(_BrandMarkPainter old) =>
      old.dot != dot || old.innerArc != innerArc || old.outerArc != outerArc;
}

class Wordmark extends StatelessWidget {
  const Wordmark({super.key, this.fontSize = 26, this.letterSpacing = 1.6});

  final double fontSize;
  final double letterSpacing;

  @override
  Widget build(BuildContext context) {
    final style = TextStyle(
      fontFamily: AppFonts.display,
      fontWeight: FontWeight.w700,
      fontSize: fontSize,
      letterSpacing: letterSpacing,
      height: 1,
    );
    return Text.rich(
      TextSpan(children: [
        TextSpan(text: 'LANKA', style: style.copyWith(color: AppColors.ivory)),
        TextSpan(text: ' LIVE', style: style.copyWith(color: AppColors.saffron)),
      ]),
    );
  }
}
