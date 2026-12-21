import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'beastie.dart';

/// One arm of a beastie, in the art's frame (400 x 520): drawn by
/// the app, not in the body's picture, so it can move with the feeling.
/// (Wings are the body's: they keep still, user.)
class BeastieArm {
  /// Where it leaves the body, and which side (-1 left, 1 right).
  final Offset at;
  final double side;
  /// Its thickness at the shoulder and the hand; how long (1 = the usual).
  final double r0, r1, length, claw;
  const BeastieArm(this.at, this.side, {this.r0 = 7, this.r1 = 4.5, this.length = 1, this.claw = 1});

  factory BeastieArm.fromJson(Map<String, dynamic> j) {
    double n(String k, double or) => (j[k] as num?)?.toDouble() ?? or;
    return BeastieArm(Offset(n('x', 0), n('y', 0)), n('side', 1),
        r0: n('r0', 7), r1: n('r1', 4.5), length: n('length', 1), claw: n('claw', 1));
  }
}

/// How an arm is held: a curve from the shoulder (x outwards, y down).
class ArmPose {
  final Offset c1, c2, end;
  const ArmPose(this.c1, this.c2, this.end);

  /// (Goes a little past, for a springy arrival.)
  static ArmPose lerp(ArmPose a, ArmPose b, double t) => ArmPose(Offset.lerp(a.c1, b.c1, t)!, Offset.lerp(a.c2, b.c2, t)!, Offset.lerp(a.end, b.end, t)!);
}

/// Both arms, held: left then right.
class ArmsPose {
  final ArmPose left, right;
  const ArmsPose(this.left, this.right);
  const ArmsPose.both(ArmPose p) : this(p, p);

  static ArmsPose lerp(ArmsPose a, ArmsPose b, double t) =>
      ArmsPose(ArmPose.lerp(a.left, b.left, t), ArmPose.lerp(a.right, b.right, t));

  /// Holding something up in front: a hand to each side of it (the frame's
  /// coordinates), elbows out.
  factory ArmsPose.holding(List<BeastieArm> arms, Offset left, Offset right) {
    ArmPose to(BeastieArm a, Offset hand) {
      final d = (hand - a.at) / a.length;
      final end = Offset(d.dx * a.side, d.dy);
      return ArmPose(Offset(math.max(40, end.dx + 34), end.dy * 0.2), Offset(math.max(46, end.dx + 44), end.dy * 0.95), end);
    }

    if (arms.length < 2) return ease;
    return ArmsPose(to(arms.first, left), to(arms.last, right));
  }

  /// Before any feeling: at ease, a little out from the sides.
  static const ease = ArmsPose.both(ArmPose(Offset(24, 16), Offset(46, 34), Offset(64, 26)));

  /// The arms show the feeling too (user), as the face does: only ever the
  /// one the child has picked.
  static ArmsPose of(Feeling? f, {ArmsPose rest = ease}) => switch (f) {
        null => rest,
        // flung up and wide
        Feeling.happy => const ArmsPose.both(ArmPose(Offset(34, 6), Offset(58, -30), Offset(70, -84))),
        // loose and open, low
        Feeling.calm => const ArmsPose.both(ArmPose(Offset(20, 14), Offset(36, 44), Offset(56, 66))),
        // drooping, close in
        Feeling.sad => const ArmsPose.both(ArmPose(Offset(16, 10), Offset(26, 58), Offset(16, 104))),
        // one hand up by the mouth, one hugging the tummy
        Feeling.worried => const ArmsPose(ArmPose(Offset(74, 16), Offset(74, -4), Offset(12, -48)),
            ArmPose(Offset(70, 30), Offset(66, 50), Offset(2, 62))),
        // hands on hips, elbows out
        Feeling.cross => const ArmsPose.both(ArmPose(Offset(92, 26), Offset(92, 34), Offset(0, 62))),
        // straight up beside the head
        Feeling.scared => const ArmsPose.both(ArmPose(Offset(46, 0), Offset(50, -60), Offset(26, -122))),
      };
}

/// Draws the arms, and says how far they reach.
class BeastieArms {
  static Offset _cubic(Offset a, Offset b, Offset c, Offset d, double t) {
    final u = 1 - t;
    return a * (u * u * u) + b * (3 * u * u * t) + c * (3 * u * t * t) + d * (t * t * t);
  }

  static List<Offset> _curve(BeastieArm a, ArmPose p, int n) {
    Offset at(Offset o) => a.at + Offset(o.dx * a.side, o.dy) * a.length;
    return [for (var i = 0; i <= n; i++) _cubic(a.at, at(p.c1), at(p.c2), at(p.end), i / n)];
  }

  /// The body's colour on its lit side.
  static Color lit(Color c) => Color.from(
      alpha: c.a, red: math.min(1, c.r * 1.28), green: math.min(1, c.g * 1.28), blue: math.min(1, c.b * 1.28));

  static Color _times(Color c, double k) => Color.from(
      alpha: c.a, red: math.min(1, c.r * k), green: math.min(1, c.g * k), blue: math.min(1, c.b * k));

  /// [shaded]: rounded, lit from the top left as the body is.
  /// [paint]: its colour (and blend); [warp] moves each point (the tummy
  /// swelling pushes the arms out with it). In the frame's coordinates.
  static void paint(Canvas canvas, List<BeastieArm> arms, ArmsPose pose, Paint paint, {bool shaded = false, Offset Function(Offset)? warp}) {
    if (shaded) {
      _pass(canvas, arms, pose, _times(paint.color, 0.74), 1, Offset.zero, warp);
      for (final (light, k, shift) in const [
        (0.82, 0.86, Offset(-0.07, -0.09)),
        (0.9, 0.72, Offset(-0.13, -0.16)),
        (0.98, 0.56, Offset(-0.19, -0.23)),
        (1.06, 0.38, Offset(-0.24, -0.29)),
      ]) {
        _pass(canvas, arms, pose, _times(paint.color, light), k, shift, warp);
      }
    } else {
      _pass(canvas, arms, pose, paint.color, 1, Offset.zero, warp);
    }
  }

  /// One coat: [k] of the thickness, moved by [shift] (shares of it).
  static void _pass(Canvas canvas, List<BeastieArm> arms, ArmsPose pose, Color colour, double k, Offset shift,
      Offset Function(Offset)? warp) {
    Offset w(Offset p) => warp == null ? p : warp(p);
    final line = Paint()
      ..color = colour
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    for (final a in arms) {
      final p = a.side < 0 ? pose.left : pose.right;
      const n = 26;
      final pts = _curve(a, p, n);
      for (var i = 0; i < n; i++) {
        final r = a.r0 + (a.r1 - a.r0) * i / n;
        canvas.drawLine(w(pts[i]) + shift * r, w(pts[i + 1]) + shift * r, line..strokeWidth = 2 * r * k);
      }
      // three claws, spread
      final dir = (pts[n] - pts[n - 2]).direction, hand = pts[n];
      for (final spread in const [-0.75, 0.0, 0.75]) {
        final aa = dir + spread;
        Offset f(double len, double curl) => hand + Offset(math.cos(aa + curl * spread.sign), math.sin(aa + curl * spread.sign)) * len * a.claw;
        canvas.drawLine(w(hand), w(f(9, 0)), line..strokeWidth = 6 * a.claw * k);
        canvas.drawLine(w(f(9, 0)), w(f(17, -0.12)), line..strokeWidth = 4.2 * a.claw * k);
      }
    }
  }

  /// All they cover, in the frame's coordinates (null: no arms).
  static Rect? bounds(List<BeastieArm> arms, ArmsPose pose) {
    Rect? r;
    for (final a in arms) {
      final p = a.side < 0 ? pose.left : pose.right;
      final pts = _curve(a, p, 12);
      for (final (i, q) in pts.indexed) {
        final reach = i == pts.length - 1 ? 18 * a.claw : a.r0;
        final b = Rect.fromCircle(center: q, radius: reach);
        r = r?.expandToInclude(b) ?? b;
      }
    }
    return r;
  }
}
