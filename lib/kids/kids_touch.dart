import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'beastie.dart';
import 'kids_app.dart';
import 'kids_widgets.dart';

/// A finger on a beastie (Who's in my head?: holding one to listen): where
/// the finger goes, the fingerprint there, and the light that spreads from
/// it. (Kept from the old becoming ritual, which is gone: review, 23 Dec
/// 2026, the child no longer becomes the beastie.)

/// Where the finger goes on a beastie: its tummy, just under the mouth
/// (image pixels).
Offset beastieTummy(Beastie b) {
  final k = b.mouthSize.width / 128; // the face's scale
  // clear of the mouth, whatever the face's size
  return b.mouth + Offset(0, 127 - 20 * k);
}

/// Where the print goes on a beastie wearing [feeling]: under its mouth,
/// however wide that's open (image pixels).
Offset printUnder(Beastie b, Feeling feeling, double radius) {
  final eye = b.mouthSize.height / 2; // (the face is measured in these)
  final open = switch (feeling) {
    Feeling.happy => 1.08,
    Feeling.excited => 1.4,
    Feeling.scared => 0.8,
    Feeling.cross || Feeling.sad => 0.56,
    _ => 0.34,
  };
  return b.mouth + Offset(0, eye * open + radius * 1.06);
}

/// The fingerprint with its ring, as big as its box.
class FingerPrint extends StatelessWidget {
  final double progress, beckon;
  const FingerPrint({super.key, required this.progress, this.beckon = 0});

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, c) => Transform.scale(
          scale: 1 + 0.07 * beckon,
          child: CustomPaint(
            painter: _RingPainter(progress),
            child: Center(
              child: Icon(Icons.fingerprint_rounded,
                  size: c.maxWidth * 0.6, color: Colors.white.withValues(alpha: 0.8 + 0.2 * beckon)),
            ),
          ),
        ),
      );
}

/// Listening to a feeling: quieter than becoming (attention, not a
/// transformation). A warm glow behind it and stars drifting in as it's
/// heard; then one soft ripple, and the stars float off.
class ListenPainter extends CustomPainter {
  final Offset centre;
  /// How big the beastie is.
  final double radius;
  /// Held (ms), how far through, how near it has come, and after it's heard
  /// (0..1).
  final double heldMs, progress, near, after;
  /// The glow (behind it), or the stars (before it).
  final bool behind;
  ListenPainter(this.centre, this.radius,
      {required this.heldMs, required this.progress, required this.near, required this.after, required this.behind});

  @override
  void paint(Canvas canvas, Size size) {
    if (near <= 0 && (after <= 0 || after >= 1)) return;
    const gold = Color(0xFFFFC23D);
    if (behind) {
      final r = radius * (1.25 + 0.45 * progress);
      final a = near * (0.25 + 0.4 * progress);
      canvas.drawCircle(
          centre,
          r,
          Paint()
            ..shader = RadialGradient(colors: [gold.withValues(alpha: a), gold.withValues(alpha: a * 0.6), gold.withValues(alpha: 0)], stops: const [0, 0.5, 1])
                .createShader(Rect.fromCircle(center: centre, radius: r)));
      if (after > 0 && after < 1) {
        final e = Curves.easeOutCubic.transform(after);
        canvas.drawCircle(
            centre,
            radius * (0.8 + 1.3 * e),
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = 14 * (1 - after) + 1
              ..color = gold.withValues(alpha: 0.6 * (1 - after)));
      }
      return;
    }
    if (after > 0) {
      // floating off, up and out, slowing
      final e = Curves.easeOutCubic.transform(after);
      for (final (i, (angle, speed, phase, r)) in _MagicPainter._out.take(36).indexed) {
        final a = angle * 2.5;
        final at = centre + Offset(math.cos(a), math.sin(a)) * radius * (0.75 + 1.0 * speed * e) + Offset(0, -radius * 0.45 * after);
        _MagicPainter._star(canvas, at, r * 0.7 * (1 - 0.4 * after), phase * 6 + after,
            (i.isEven ? gold : kidsPens[i % kidsPens.length]).withValues(alpha: math.pow(1 - after, 1.3).toDouble()));
      }
      return;
    }
    // drifting in, more of them the longer it's heard, gone before its face
    final n = (30 * (0.3 + 0.7 * progress)).round();
    for (final (i, (angle, far, phase, r)) in _MagicPainter._in.take(n).indexed) {
      final p = (heldMs / 3200 + phase) % 1.0;
      final a = angle + 0.9 * p;
      final d = radius * (0.85 + (0.7 + far) * (1 - p));
      _MagicPainter._star(canvas, centre + Offset(math.cos(a), math.sin(a)) * d, r * 0.75, p * 3,
          (i.isEven ? gold : kidsPens[i % kidsPens.length]).withValues(alpha: near * math.sin(math.pi * p)));
    }
  }

  @override
  bool shouldRepaint(ListenPainter old) => true;
}

/// The magic: stars in every pen's colour (so none stands for a feeling)
/// spiralling in under the finger, more as it's held; then a ripple of
/// light and a burst of them as the child becomes the beastie.
class _MagicPainter extends CustomPainter {
  final Offset centre;
  final double heldMs, progress, hold, magic;
  _MagicPainter(this.centre, this.heldMs, this.progress, this.hold, this.magic);

  static final _rnd = math.Random(7);
  // for each star: angle, how far out, phase, size
  static final _in = [
    for (var i = 0; i < 70; i++)
      (_rnd.nextDouble() * 2 * math.pi, 0.45 + 0.4 * _rnd.nextDouble(), _rnd.nextDouble(), 8 + 10 * _rnd.nextDouble())
  ];
  static final _out = [
    for (var i = 0; i < 90; i++)
      (i / 90 * 2 * math.pi + 0.3 * _rnd.nextDouble(), 0.3 + 0.7 * _rnd.nextDouble(), _rnd.nextDouble(), 10 + 16 * _rnd.nextDouble())
  ];

  static void _star(Canvas canvas, Offset at, double r, double turn, Color colour) {
    canvas.save();
    canvas.translate(at.dx, at.dy);
    canvas.rotate(turn);
    final path = Path()..moveTo(0, -r);
    for (var i = 1; i <= 4; i++) {
      final a = -math.pi / 2 + i * math.pi / 2;
      path.quadraticBezierTo(0, 0, r * math.cos(a), r * math.sin(a));
    }
    canvas.drawPath(path, Paint()..color = colour);
    canvas.restore();
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (magic <= 0) {
      if (hold <= 0) return;
      // spiralling in: a few at first, all of them by the end
      final n = (_in.length * (0.35 + 0.65 * progress)).round();
      for (final (i, (angle, far, phase, r)) in _in.take(n).indexed) {
        final p = (heldMs / 1900 + phase) % 1.0;
        final a = angle + 2.4 * p * p;
        final d = far * size.height * math.pow(1 - p, 1.4);
        _star(canvas, centre + Offset(math.cos(a), math.sin(a)) * d.toDouble(), r * (1 - 0.6 * p), p * 5,
            kidsPens[i % kidsPens.length].withValues(alpha: hold * math.pow(math.sin(math.pi * p), 0.5)));
      }
      return;
    }
    // golden rays fanning out behind the burst, turning a little (clear of
    // the face, soft: no hard flash)
    final glow = magic < 0.1 ? magic / 0.1 : (1 - (magic - 0.1) / 0.6).clamp(0.0, 1.0);
    if (glow > 0) {
      final far = size.height * 0.95;
      final rays = Path();
      for (var i = 0; i < 12; i++) {
        final a = i * math.pi / 6 + magic * 0.7;
        rays
          ..moveTo(centre.dx, centre.dy)
          ..lineTo(centre.dx + far * math.cos(a - 0.11), centre.dy + far * math.sin(a - 0.11))
          ..lineTo(centre.dx + far * math.cos(a + 0.11), centre.dy + far * math.sin(a + 0.11))
          ..close();
      }
      canvas.drawPath(
          rays,
          Paint()
            ..shader = RadialGradient(colors: [
              const Color(0x00FFC23D),
              const Color(0xFFFFC23D).withValues(alpha: 0.55 * glow),
              const Color(0x00FFC23D),
            ], stops: const [0.18, 0.42, 1]).createShader(Rect.fromCircle(center: centre, radius: far)));
    }
    // ripples in every pen's colour
    for (final late in [0.0, 0.12]) {
      final t = ((magic - late) / 0.45).clamp(0.0, 1.0);
      if (t <= 0 || t >= 1) continue;
      final e = Curves.easeOutCubic.transform(t);
      canvas.drawCircle(
          centre,
          size.height * 0.75 * e,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 26 * (1 - t) + 2
            ..shader = SweepGradient(
              colors: [for (final c in [...kidsPens, kidsPens.first]) c.withValues(alpha: 0.9 * (1 - t))],
              transform: GradientRotation(magic * 3 + late * 20),
            ).createShader(Rect.fromCircle(center: centre, radius: size.height)));
    }
    // the burst, slowing and drifting down as it fades
    final t = (magic / 0.85).clamp(0.0, 1.0);
    final e = Curves.easeOutQuart.transform(t);
    for (final (i, (angle, speed, spin, r)) in _out.indexed) {
      final at = centre +
          Offset(math.cos(angle), math.sin(angle)) * (size.height * 0.72 * speed * e) +
          Offset(0, 70 * t * t);
      final twinkle = 0.75 + 0.25 * math.sin(t * 22 + spin * 6);
      _star(canvas, at, r * (1 - 0.35 * t) * twinkle, spin * 6 + 3 * e,
          (i % 4 == 0 ? const Color(0xFFFFC23D) : kidsPens[i % kidsPens.length])
              .withValues(alpha: (1 - Curves.easeIn.transform(t)).clamp(0.0, 1.0)));
    }
  }

  @override
  bool shouldRepaint(_MagicPainter old) => old.heldMs != heldMs || old.hold != hold || old.magic != magic;
}

class _RingPainter extends CustomPainter {
  final double progress;
  _RingPainter(this.progress);

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero), r = size.width / 2 - 6;
    canvas.drawCircle(c, r, Paint()..color = KidsColours.ink.withValues(alpha: 0.4));
    final ring = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 5
      ..strokeCap = StrokeCap.round;
    canvas.drawCircle(c, r, ring..color = Colors.white.withValues(alpha: 0.4));
    if (progress > 0) {
      canvas.drawArc(Rect.fromCircle(center: c, radius: r), -math.pi / 2, 2 * math.pi * progress, false,
          ring..color = Colors.white);
    }
  }

  @override
  bool shouldRepaint(_RingPainter old) => old.progress != progress;
}
