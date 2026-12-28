import 'package:flutter/material.dart';

import '../theme.dart';

/// The app's mark and name in the monitor's style (user, 15 Nov 2026: the flame logo and two-colour title didn't fit):
/// one trace on a dark tile, a heartbeat's spike running into a slow breath wave, shading from the heart trace's red to
/// the breath graph's cyan; the name in spaced capitals like the graphs' labels, SENSE in the accent.
class BrandMark extends StatelessWidget {
  final double size;
  const BrandMark({super.key, this.size = 34});

  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: AppColors.card,
          borderRadius: BorderRadius.circular(size * 0.26),
          border: Border.all(color: AppColors.border),
        ),
        child: CustomPaint(painter: BrandTracePainter()),
      );
}

/// The mark's trace alone (also used to render the launcher icon: tool/make_icon_test.dart)
class BrandTracePainter extends CustomPainter {
  static const heart = Color(0xFFFF6B6B);

  @override
  void paint(Canvas canvas, Size s) {
    final w = s.width, h = s.height, mid = h * 0.56;
    double x(double f) => w * f;
    // Flat, a small P, the QRS spike, then a smooth breath wave that settles
    final p = Path()
      ..moveTo(x(0.10), mid)
      ..lineTo(x(0.20), mid)
      ..quadraticBezierTo(x(0.235), mid - h * 0.07, x(0.27), mid)
      ..lineTo(x(0.31), mid)
      ..lineTo(x(0.34), mid + h * 0.08)
      ..lineTo(x(0.40), mid - h * 0.36)
      ..lineTo(x(0.46), mid + h * 0.14)
      ..lineTo(x(0.50), mid)
      ..cubicTo(x(0.58), mid, x(0.60), mid - h * 0.20, x(0.68), mid - h * 0.20)
      ..cubicTo(x(0.76), mid - h * 0.20, x(0.78), mid + h * 0.12, x(0.86), mid + h * 0.12)
      ..quadraticBezierTo(x(0.89), mid + h * 0.12, x(0.90), mid + h * 0.06);
    final paint = Paint()
      ..shader = const LinearGradient(colors: [heart, heart, AppColors.accent], stops: [0.0, 0.42, 0.62])
          .createShader(Offset.zero & s)
      ..style = PaintingStyle.stroke
      ..strokeWidth = w * 0.065 < 1.6 ? 1.6 : w * 0.065
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas.drawPath(p, paint);
    canvas.drawCircle(Offset(x(0.90), mid + h * 0.06), w * 0.045, Paint()..color = AppColors.accent);   // Writing head
  }

  @override
  bool shouldRepaint(covariant CustomPainter old) => false;
}

class BrandTitle extends StatelessWidget {
  final double fontSize;
  const BrandTitle({super.key, this.fontSize = 19});

  @override
  Widget build(BuildContext context) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          BrandMark(size: fontSize * 1.85),
          SizedBox(width: fontSize * 0.55),
          // Shrinks to fit (23 Nov 2026: overflowed the header next to the profile badge and battery)
          Flexible(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text.rich(
                TextSpan(children: [
                  const TextSpan(text: 'BREATH', style: TextStyle(color: AppColors.text)),
                  TextSpan(text: 'SENSE', style: TextStyle(color: AppColors.accent.withValues(alpha: 0.95))),
                ]),
                maxLines: 1,
                style: TextStyle(fontSize: fontSize, fontWeight: FontWeight.w800, letterSpacing: fontSize * 0.16),
              ),
            ),
          ),
        ],
      );
}
