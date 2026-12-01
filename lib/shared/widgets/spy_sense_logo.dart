import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:spy_sense/app/theme/spy_sense_theme.dart';

/// Custom-drawn SpySense radar-shield emblem with optional pulse animation.
class SpySenseLogo extends StatelessWidget {
  const SpySenseLogo({
    super.key,
    this.size = 96,
    this.pulseValue = 0.0,
    this.showGlow = true,
  });

  final double size;
  final double pulseValue;
  final bool showGlow;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _SpySenseLogoPainter(
          pulseValue: pulseValue,
          showGlow: showGlow,
        ),
      ),
    );
  }
}

class _SpySenseLogoPainter extends CustomPainter {
  _SpySenseLogoPainter({
    required this.pulseValue,
    required this.showGlow,
  });

  final double pulseValue;
  final bool showGlow;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width * 0.44;

    if (showGlow) {
      final glowPaint = Paint()
        ..shader = RadialGradient(
          colors: [
            SpySenseColors.cyanHighlight.withValues(alpha: 0.24),
            SpySenseColors.violetAccent.withValues(alpha: 0.10),
            Colors.transparent,
          ],
        ).createShader(Rect.fromCircle(center: center, radius: size.width * 0.55));
      canvas.drawCircle(center, size.width * 0.55, glowPaint);
    }

    // Outer animated telemetry ring
    final pulseRadius = radius * (0.86 + 0.14 * pulseValue);
    final outerRing = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = size.width * 0.025
      ..shader = const SweepGradient(
        colors: [
          SpySenseColors.electricBlue,
          SpySenseColors.cyanHighlight,
          SpySenseColors.violetAccent,
          SpySenseColors.electricBlue,
        ],
      ).createShader(Rect.fromCircle(center: center, radius: pulseRadius));
    canvas.drawCircle(center, pulseRadius, outerRing);

    // Shield polygon inside the radar ring
    final shieldPath = Path();
    final topY = center.dy - radius * 0.62;
    final midY = center.dy + radius * 0.06;
    final bottomY = center.dy + radius * 0.68;
    final halfW = radius * 0.56;

    shieldPath.moveTo(center.dx, topY);
    shieldPath.lineTo(center.dx + halfW, topY + radius * 0.20);
    shieldPath.quadraticBezierTo(
      center.dx + halfW * 0.96,
      midY + radius * 0.34,
      center.dx,
      bottomY,
    );
    shieldPath.quadraticBezierTo(
      center.dx - halfW * 0.96,
      midY + radius * 0.34,
      center.dx - halfW,
      topY + radius * 0.20,
    );
    shieldPath.close();

    final shieldFill = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          SpySenseColors.cardElevated,
          SpySenseColors.navySurface,
        ],
      ).createShader(Rect.fromCircle(center: center, radius: radius));
    canvas.drawPath(shieldPath, shieldFill);

    final shieldBorder = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = size.width * 0.022
      ..color = SpySenseColors.cyanHighlight.withValues(alpha: 0.85);
    canvas.drawPath(shieldPath, shieldBorder);

    // Inner optical/sensor iris arcs
    final irisRadius = radius * 0.26;
    final irisPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = size.width * 0.024
      ..strokeCap = StrokeCap.round
      ..color = SpySenseColors.cyanHighlight;

    canvas.drawArc(
      Rect.fromCircle(center: center, radius: irisRadius),
      -math.pi * 0.82,
      math.pi * 0.64,
      false,
      irisPaint,
    );
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: irisRadius),
      math.pi * 0.18,
      math.pi * 0.64,
      false,
      irisPaint..color = SpySenseColors.violetSoft,
    );

    final corePaint = Paint()..color = SpySenseColors.cyanHighlight;
    canvas.drawCircle(center, radius * 0.09, corePaint);
  }

  @override
  bool shouldRepaint(covariant _SpySenseLogoPainter oldDelegate) {
    return oldDelegate.pulseValue != pulseValue ||
        oldDelegate.showGlow != showGlow;
  }
}
