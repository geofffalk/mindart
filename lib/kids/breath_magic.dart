import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'kids_widgets.dart' show kidsPens;

/// Balloon belly's magic: each breath brings one more kind, and every kind
/// already there grows richer, so the fifth breath is the fullest. The
/// kinds come in a different order each session. On the in-breath they
/// gather into the beastie's tummy; on the out-breath they stream back out
/// and fade. In every pen's colour (and gold), so none stands for a feeling.
enum BreathMagicKind { stars, swirls, waves, wheels, bubbles }

/// The kinds in this session's order.
List<BreathMagicKind> shuffledMagic(int seed) => [...BreathMagicKind.values]..shuffle(math.Random(seed));

const _gold = Color(0xFFFFD86B);

/// Paints the magic round [centre] (the tummy), for breath [breath] (0..),
/// breathing in or out, [t] of the way through it (0..1), at [seconds] into
/// the exercise. [behind]: the kinds drawn behind the beastie (waves,
/// swirls), else those in front (stars, wheels, bubbles).
class BreathMagicPainter extends CustomPainter {
  final Offset centre;
  /// Size of the beastie on screen (its height), for the reach of the magic.
  final double reach;
  final List<BreathMagicKind> order;
  final int breath;
  final bool inward;
  final double t;
  final double seconds;
  final bool behind;
  final int seed;

  BreathMagicPainter({
    required this.centre,
    required this.reach,
    required this.order,
    required this.breath,
    required this.inward,
    required this.t,
    required this.seconds,
    required this.behind,
    required this.seed,
  });

  static bool isBehind(BreathMagicKind k) => k == BreathMagicKind.waves || k == BreathMagicKind.swirls;

  /// How far in the magic is: 0 far out, 1 gathered in the tummy (the
  /// in-breath gathers, the out-breath lets it go again).
  double get _gather => inward ? Curves.easeInOut.transform(t) : 1 - Curves.easeOut.transform(t);

  /// How visible: fading in at the start of the in-breath, out at the end
  /// of the out-breath.
  double get _alpha => inward ? math.min(1, t * 3) : math.min(1, (1 - t) * 1.6);

  Color _colour(int i) => i % 3 == 0 ? _gold : kidsPens[i % kidsPens.length];

  /// Things melt into the tummy as they reach it (nothing piles up over the
  /// beastie's face).
  double _melt(Offset p) {
    final d = (p - centre).distance / reach;
    return ((d - 0.05) / 0.13).clamp(0.0, 1.0);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final shown = math.min(breath + 1, order.length);
    for (var layer = 0; layer < shown; layer++) {
      final kind = order[layer];
      if (isBehind(kind) != behind) continue;
      // a kind grows richer with each breath after the one that brought it
      final rich = 1 + (breath - layer);
      final rnd = math.Random(seed * 31 + kind.index * 7 + layer);
      switch (kind) {
        case BreathMagicKind.stars:
          _stars(canvas, rich, rnd);
        case BreathMagicKind.swirls:
          _swirls(canvas, rich, rnd);
        case BreathMagicKind.waves:
          _waves(canvas, rich, rnd);
        case BreathMagicKind.wheels:
          _wheels(canvas, rich, rnd);
        case BreathMagicKind.bubbles:
          _bubbles(canvas, rich, rnd);
      }
    }
  }

  // Stars spiralling in to the tummy (as when becoming), and out again.
  void _stars(Canvas canvas, int rich, math.Random rnd) {
    final n = 10 + rich * 5;
    final g = _gather;
    for (var i = 0; i < n; i++) {
      final angle = rnd.nextDouble() * 2 * math.pi;
      final far = reach * (0.45 + rnd.nextDouble() * 0.5);
      final r = reach * (0.012 + rnd.nextDouble() * 0.014) * (1 + 0.15 * rich);
      final twist = (1 - g) * (1.6 + rnd.nextDouble());
      final a = angle + twist + seconds * 0.15;
      final d = far * (1 - g) + reach * 0.05 * g;
      final twinkle = 0.75 + 0.25 * math.sin(seconds * 5 + i);
      final at = centre + Offset(math.cos(a), math.sin(a)) * d;
      _star(canvas, at, r * twinkle, seconds + i, _colour(i).withValues(alpha: _alpha * _melt(at)));
    }
  }

  // Ribbons of colour winding into the tummy, unwinding out again.
  void _swirls(Canvas canvas, int rich, math.Random rnd) {
    final arms = 2 + (rich + 1) ~/ 2;
    final g = _gather;
    final turnOffset = rnd.nextDouble() * 2 * math.pi;
    for (var arm = 0; arm < arms; arm++) {
      final path = Path();
      final start = turnOffset + arm * 2 * math.pi / arms + seconds * 0.35;
      const steps = 60;
      for (var s = 0; s <= steps; s++) {
        final f = s / steps; // along the arm, from the tummy outward
        final radius = reach * (0.14 + f * (0.5 - 0.22 * g));
        final a = start + f * (2.2 + 1.8 * g);
        final p = centre + Offset(math.cos(a), math.sin(a)) * radius;
        s == 0 ? path.moveTo(p.dx, p.dy) : path.lineTo(p.dx, p.dy);
      }
      final c = _colour(arm + 1);
      canvas.drawPath(
          path,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeCap = StrokeCap.round
            ..strokeWidth = reach * (0.008 + 0.002 * rich)
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4)
            ..color = c.withValues(alpha: 0.4 * _alpha));
    }
  }

  // Wavy rings: closing in on the tummy as it fills, rippling out as it empties.
  void _waves(Canvas canvas, int rich, math.Random rnd) {
    final rings = 1 + (rich + 1) ~/ 2;
    final wobble = 3 + rnd.nextInt(3);
    for (var i = 0; i < rings; i++) {
      final f = ((i / rings) + (inward ? -t : t) * 0.5) % 1.0; // travelling
      final radius = reach * (0.16 + 0.5 * (inward ? 1 - f : f));
      final path = Path();
      const steps = 72;
      for (var s = 0; s <= steps; s++) {
        final a = s / steps * 2 * math.pi;
        final rr = radius * (1 + 0.025 * math.sin(a * wobble + seconds * 1.2 + i));
        final p = centre + Offset(math.cos(a), math.sin(a)) * rr;
        s == 0 ? path.moveTo(p.dx, p.dy) : path.lineTo(p.dx, p.dy);
      }
      path.close();
      final fade = math.sin(math.pi * f);
      canvas.drawPath(
          path,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = reach * 0.006
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3)
            ..color = _colour(i + 2).withValues(alpha: 0.45 * fade * _alpha));
    }
  }

  // Catherine wheels round the beastie: spinning faster as the breath
  // fills, throwing sparks as it's let out.
  void _wheels(Canvas canvas, int rich, math.Random rnd) {
    final wheels = math.min(2 + rich ~/ 2, 5);
    final g = _gather;
    // round the sides and below (never over the face)
    const places = [Offset(-0.42, 0.05), Offset(0.42, 0.05), Offset(-0.3, 0.32), Offset(0.3, 0.32), Offset(0, 0.42)];
    for (var w = 0; w < wheels; w++) {
      final at = centre + places[w] * reach + Offset(rnd.nextDouble() - 0.5, rnd.nextDouble() - 0.5) * reach * 0.04;
      final size = reach * (0.075 + 0.008 * rich);
      final spin = seconds * (2 + 4 * g) * (w.isEven ? 1 : -1);
      const spokes = 6;
      for (var s = 0; s < spokes; s++) {
        final c = _colour(w + s);
        for (var k = 0; k < 6; k++) {
          // each spoke a curl of sparks
          final a = spin + s * 2 * math.pi / spokes + k * 0.22;
          final d = size * (0.25 + k * 0.15);
          canvas.drawCircle(at + Offset(math.cos(a), math.sin(a)) * d, size * (0.09 - k * 0.01),
              Paint()..color = c.withValues(alpha: _alpha * (1 - k / 7)));
        }
      }
      // sparks flying off on the out-breath
      if (!inward) {
        for (var k = 0; k < 4 + rich * 2; k++) {
          final a = spin * 0.3 + k * 1.3;
          final d = size * (1 + 2.5 * t);
          canvas.drawCircle(at + Offset(math.cos(a), math.sin(a)) * d, size * 0.05,
              Paint()..color = _colour(k).withValues(alpha: (1 - t) * 0.9));
        }
      }
    }
  }

  // Bubbles rising to the tummy, then floating up and away.
  void _bubbles(Canvas canvas, int rich, math.Random rnd) {
    final n = 6 + rich * 3;
    final g = _gather;
    for (var i = 0; i < n; i++) {
      // each comes in from its own way (mostly from below) and leaves
      // upwards, drifting
      final from = math.pi * (0.15 + 0.7 * rnd.nextDouble()); // below
      final to = -math.pi * (0.1 + 0.8 * rnd.nextDouble()); // above
      final far = reach * (0.35 + rnd.nextDouble() * 0.25);
      final r = reach * (0.015 + rnd.nextDouble() * 0.025);
      final sway = Offset(math.sin(seconds * 1.3 + i) * reach * 0.02, 0);
      final a = inward ? from : to;
      final p = centre + Offset(math.cos(a), math.sin(a)) * far * (1 - g) + sway;
      final melt = _melt(p);
      final c = _colour(i);
      canvas.drawCircle(
          p,
          r,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = math.max(1.2, r * 0.18)
            ..color = c.withValues(alpha: 0.8 * _alpha * melt));
      canvas.drawCircle(p + Offset(-r * 0.35, -r * 0.35), r * 0.22,
          Paint()..color = Colors.white.withValues(alpha: 0.8 * _alpha * melt));
    }
  }

  static void _star(Canvas canvas, Offset at, double r, double turn, Color colour) {
    final path = Path();
    for (var k = 0; k < 10; k++) {
      final a = turn + k * math.pi / 5 - math.pi / 2;
      final d = k.isEven ? r : r * 0.45;
      final p = at + Offset(math.cos(a), math.sin(a)) * d;
      k == 0 ? path.moveTo(p.dx, p.dy) : path.lineTo(p.dx, p.dy);
    }
    path.close();
    canvas.drawPath(path, Paint()..color = colour);
  }

  @override
  bool shouldRepaint(BreathMagicPainter old) => true;
}
