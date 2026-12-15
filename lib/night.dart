import 'dart:math' as math;
import 'package:flutter/material.dart';

/// Moon, constellation and cloud drawn in logical pixels at any density.
class NightSky extends CustomPainter {
  const NightSky();

  @override
  void paint(Canvas canvas, Size size) {
    final brush = Paint();
    final w = size.width;
    final h = size.height;
    final scale = math.min(w / 340, h / 174);
    canvas.translate(w - 168 * scale, 10);
    canvas.scale(scale);
    void circle(double x, double y, double radius, Color color) {
      canvas.drawCircle(Offset(x, y), radius, Paint()..color = color);
    }

    void star(double x, double y, double r, Color color) {
      final p = Path()
        ..moveTo(x, y - r)
        ..quadraticBezierTo(x + r * .12, y - r * .1, x + r * .84, y)
        ..quadraticBezierTo(x + r * .12, y + r * .1, x, y + r)
        ..quadraticBezierTo(x - r * .12, y + r * .1, x - r * .84, y)
        ..quadraticBezierTo(x - r * .12, y - r * .1, x, y - r);
      canvas.drawPath(p, Paint()..color = color);
    }

    const gold = Color(0xFFFFE3A1);
    const white = Color(0xFFFAF5FF);
    for (final s in const [
      (8, 58, 3),
      (37, 27, 5),
      (72, 14, 2),
      (105, 32, 6),
      (144, 49, 3),
      (133, 21, 2),
      (37, 116, 3),
      (123, 106, 4),
      (151, 93, 2),
    ]) {
      star(
        s.$1.toDouble(),
        s.$2.toDouble(),
        s.$3.toDouble(),
        s.$3 > 3 ? gold : white,
      );
    }
    for (final p in const [
      Offset(26, 78),
      Offset(61, 40),
      Offset(117, 13),
      Offset(62, 120),
      Offset(131, 71),
      Offset(72, 96),
      Offset(19, 23),
    ]) {
      circle(p.dx, p.dy, 1.25, const Color(0xAACDC7FF));
    }
    final glow = Paint()
      ..shader = const RadialGradient(
        colors: [Color(0x52FFD692), Color(0x00FFD692)],
      ).createShader(const Rect.fromLTWH(-2, -8, 160, 160));
    canvas.drawCircle(const Offset(78, 72), 80, glow);
    final moon = Path()
      ..moveTo(76, 29)
      ..cubicTo(21, 37, 29, 118, 87, 110)
      ..quadraticBezierTo(114, 106, 121, 76)
      ..cubicTo(87, 96, 55, 61, 76, 29);
    brush.shader = const LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: [Color(0xFFFFF3C3), Color(0xFFFFCC79)],
    ).createShader(const Rect.fromLTWH(42, 30, 80, 80));
    canvas.drawPath(moon, brush);
    star(91, 55, 10, gold);
    final cloud = Path()
      ..moveTo(54, 110)
      ..cubicTo(44, 110, 41, 95, 54, 92)
      ..cubicTo(55, 83, 66, 79, 74, 84)
      ..cubicTo(80, 62, 111, 66, 114, 86)
      ..cubicTo(123, 83, 133, 90, 131, 96)
      ..cubicTo(143, 96, 143, 110, 132, 110)
      ..close();
    final shadow = Paint()
      ..color = const Color(0x441F1842)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 7);
    canvas.drawPath(cloud.shift(const Offset(0, 4)), shadow);
    brush.shader = const LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: [Color(0xFFFFFFFF), Color(0xFFDBD6FF)],
    ).createShader(const Rect.fromLTWH(50, 74, 75, 36));
    canvas.drawPath(cloud, brush);
    final ink = Paint()
      ..color = const Color(0xFF3C3668)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0
      ..strokeCap = StrokeCap.round;
    for (final x in [81.0, 100.0]) {
      canvas.drawPath(
        Path()
          ..moveTo(x, 91)
          ..quadraticBezierTo(x + 3, 95, x + 7, 91),
        ink,
      );
    }
    circle(94.5, 97, 1.6, const Color(0xFF514972));
    for (final x in [77.0, 112.0]) {
      canvas.drawOval(
        Rect.fromCenter(center: Offset(x, 96), width: 9, height: 4),
        Paint()..color = const Color(0x99FF9BAF),
      );
    }
  }

  @override
  bool shouldRepaint(NightSky oldDelegate) => false;
}
