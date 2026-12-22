import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'kids_widgets.dart' show kidsPens;

/// Balloon belly's breath toys (in place of a whirlwind round the beastie:
/// "the beastie is meant to be breathing in the air, not caught in a storm",
/// user). The breath itself is made visible, and the beastie is the one
/// doing it: one gentle toy for each breath, a different one each breath
/// (five of six, in a new order every session). On the in-breath a faint
/// glow of air drifts in at its mouth and nothing else moves; on the
/// out-breath it blows, and the toy answers - seeds drift off a dandelion,
/// bubbles stream from a wand, a pinwheel spins and slows, a feather lifts
/// and floats down, a paper boat sails across a puddle, a kite climbs. Each
/// breath's toy then waits small along the top, so there's a row of them
/// by the end. One thing at a time: never busy.
enum BreathToy { dandelion, bubbles, pinwheel, feather, boat, kite }

/// This session's toys, one per breath.
List<BreathToy> shuffledToys(int seed) => ([...BreathToy.values]..shuffle(math.Random(seed))).take(5).toList();

const _ink = Color(0xFF2A2433);

/// Paints the breath and this breath's toy. [mouth] is where the beastie's
/// mouth is on screen, [reach] its height; the toy stands to its right.
class BreathToysPainter extends CustomPainter {
  final Offset mouth;
  final double reach;
  final List<BreathToy> order;
  final int breath;
  final bool inward;
  final double t;
  final double seconds;

  BreathToysPainter({
    required this.mouth,
    required this.reach,
    required this.order,
    required this.breath,
    required this.inward,
    required this.t,
    required this.seconds,
  });

  BreathToy get toy => order[breath.clamp(0, order.length - 1)];

  /// All breaths done: only the row of toys (a little reward), nothing moving.
  bool get _finished => breath >= order.length;

  /// How far the blow has got (0 before the out-breath, 1 at its end).
  double get _blow => inward ? 0 : Curves.easeOut.transform(t);

  /// Where this breath's toy stands, on a stage of [size].
  Offset toyAt(Size size) {
    final s = reach * 0.34;
    return Offset(math.min(size.width - s * 0.85, mouth.dx + reach * 0.5), mouth.dy + s * 0.15);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final s = reach * 0.34; // a toy's size (big enough to read: user-tested)
    final at = toyAt(size);
    _trophies(canvas, size);
    if (_finished) return;
    if (inward) {
      _airIn(canvas);
    } else {
      _airOut(canvas, at);
    }
    canvas.save();
    canvas.translate(at.dx, at.dy);
    _toy(canvas, toy, s, _blow, live: true);
    canvas.restore();
  }

  /// The toys of the breaths already done, small along the top.
  void _trophies(Canvas canvas, Size size) {
    final done = math.min(breath, order.length);
    final s = math.min(size.width / 6.5, reach * 0.16);
    for (var i = 0; i < done; i++) {
      canvas.save();
      canvas.translate(s * 1.0 + i * s * 1.9, s * 1.1);
      _toy(canvas, order[i], s, 1, live: false);
      canvas.restore();
    }
  }

  /// The in-breath: a few soft motes of air drifting in at the mouth.
  void _airIn(Canvas canvas) {
    final alpha = math.sin(math.pi * t);
    for (var i = 0; i < 7; i++) {
      final p = (t * 1.3 + i / 7) % 1.0; // each on its way in
      final from = mouth + Offset(reach * (0.35 + 0.1 * math.sin(i * 2.1)), -reach * (0.1 - 0.06 * i / 7));
      final pos = Offset.lerp(from, mouth, Curves.easeIn.transform(p))!;
      canvas.drawCircle(
          pos,
          reach * 0.016 * (1 - 0.5 * p),
          Paint()
            ..color = const Color(0xFF8DB8E6).withValues(alpha: 0.9 * alpha * (1 - p))
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2));
    }
  }

  /// The out-breath: soft streaks of breath from the mouth to the toy.
  void _airOut(Canvas canvas, Offset toyAt) {
    final strength = math.sin(math.pi * math.min(1, t * 1.15));
    for (var i = 0; i < 3; i++) {
      final p = (seconds * 0.9 + i / 3) % 1.0;
      final a = Offset.lerp(mouth, toyAt, p * 0.85)! + Offset(0, (i - 1) * reach * 0.025);
      final b = Offset.lerp(mouth, toyAt, math.min(1, p * 0.85 + 0.18))! + Offset(0, (i - 1) * reach * 0.025);
      canvas.drawLine(
          a,
          b,
          Paint()
            ..strokeWidth = reach * 0.012
            ..strokeCap = StrokeCap.round
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2.5)
            ..color = const Color(0xFF8DB8E6).withValues(alpha: 0.75 * strength * (1 - p)));
    }
  }

  Paint _fill(Color c) => Paint()..color = c;
  Paint _line(Color c, double w) => Paint()
    ..color = c
    ..style = PaintingStyle.stroke
    ..strokeWidth = w
    ..strokeCap = StrokeCap.round;

  /// A toy, drawn round the origin, [b] of the way through its blow (1:
  /// done). [live]: this breath's (moving parts move).
  void _toy(Canvas c, BreathToy toy, double s, double b, {required bool live}) {
    switch (toy) {
      case BreathToy.dandelion:
        // a stem, and a clock of seeds that drift off as it's blown
        c.drawLine(Offset(0, s * 0.9), Offset(0, -s * 0.35), _line(const Color(0xFF5FA86A), s * 0.06));
        {
          const n = 14;
          for (var i = 0; i < n; i++) {
            final a = i / n * 2 * math.pi;
            final gone = ((b * n * 1.1) - i).clamp(0.0, 1.0); // one after another
            final home = Offset(0, -s * 0.35) + Offset(math.cos(a), math.sin(a)) * s * 0.28;
            final drift = Offset(gone * s * (0.5 + 0.35 * math.sin(i.toDouble())) + math.sin(seconds * 3 + i) * s * 0.12 * gone,
                -gone * s * (1.6 + 0.6 * math.cos(i * 1.7)));
            // (the one done, waiting along the top, keeps a few seeds)
            if (!live && i % 3 != 0) continue;
            final p = home + (live ? drift : Offset.zero);
            final alpha = live ? 1 - 0.8 * gone : 1.0;
            // a fluffy tuft on a short stalk: pointing to the head while it's
            // on, hanging below it as it floats away
            final head = Offset(0, -s * 0.35);
            final toHead = (head - p).distance == 0 ? Offset.zero : (head - p) / (head - p).distance;
            final stalk = Offset.lerp(toHead, const Offset(0, 1), live ? gone : 0)! * s * 0.14;
            c.drawLine(p, p + stalk, _line(const Color(0xFF9C9178).withValues(alpha: alpha), s * 0.02));
            for (var f = 0; f < 5; f++) {
              final a = -math.pi / 2 + (f - 2) * 0.45 - (stalk.dx / (s * 0.14)) * 0.3;
              c.drawLine(p, p + Offset(math.cos(a), math.sin(a)) * s * 0.1,
                  _line(const Color(0xFF9C9178).withValues(alpha: alpha * 0.9), s * 0.012));
            }
            c.drawCircle(p, s * 0.02, _fill(const Color(0xFF8C7A4F).withValues(alpha: alpha)));
          }
        }
        c.drawCircle(Offset(0, -s * 0.35), s * 0.06, _fill(const Color(0xFF8C7A4F)));
      case BreathToy.bubbles:
        // a wand; bubbles stream out as it's blown
        c.drawLine(Offset(-s * 0.1, s * 0.9), Offset.zero, _line(const Color(0xFFE88BB8), s * 0.06));
        c.drawCircle(Offset(0, -s * 0.12), s * 0.14, _line(const Color(0xFFE88BB8), s * 0.05));
        if (!live) return;
        for (var i = 0; i < 9; i++) {
          final p = ((b * 1.25) - i * 0.09).clamp(0.0, 1.0);
          if (p <= 0) continue;
          final pos = Offset(0, -s * 0.12) +
              Offset(p * s * (0.35 + 0.25 * math.sin(i * 1.3)) + math.sin(seconds * 2 + i) * s * 0.12 * p, -p * s * 1.9);
          final r = s * (0.07 + 0.09 * p) * (0.8 + 0.3 * math.sin(i * 2.3));
          c.drawCircle(pos, r, _line(kidsPens[i % kidsPens.length].withValues(alpha: 0.7), s * 0.025));
          c.drawCircle(pos + Offset(-r * 0.35, -r * 0.35), r * 0.22, _fill(Colors.white.withValues(alpha: 0.85)));
        }
      case BreathToy.pinwheel:
        // spins with the breath, slowing as it runs out
        c.drawLine(Offset(0, s * 0.9), Offset.zero, _line(const Color(0xFF9C7B5B), s * 0.06));
        final spin = live ? seconds * (inward ? 0.3 : (1 - b) * 9 + 0.3) : 0.4;
        for (var i = 0; i < 4; i++) {
          final a = spin + i * math.pi / 2;
          final tip = Offset(math.cos(a), math.sin(a)) * s * 0.45;
          final side = Offset(math.cos(a + 0.9), math.sin(a + 0.9)) * s * 0.3;
          c.drawPath(
              Path()
                ..moveTo(0, 0)
                ..lineTo(tip.dx, tip.dy)
                ..lineTo(side.dx, side.dy)
                ..close(),
              _fill(kidsPens[(i * 2 + 1) % kidsPens.length]));
        }
        c.drawCircle(Offset.zero, s * 0.06, _fill(Colors.white));
      case BreathToy.feather:
        // lifts on the blow and floats gently back down, swaying
        final up = live ? math.sin(math.pi * b) : 0.0;
        c.save();
        c.translate(math.sin(seconds * 2) * s * 0.15 * up, -up * s * 1.6 + s * 0.4);
        c.rotate(-0.6 + 0.35 * math.sin(seconds * 2.2) * up);
        final feather = Path()
          ..moveTo(0, -s * 0.5)
          ..quadraticBezierTo(s * 0.22, -s * 0.1, 0, s * 0.45)
          ..quadraticBezierTo(-s * 0.22, -s * 0.1, 0, -s * 0.5);
        c.drawPath(feather, _fill(const Color(0xFFBFD9F5)));
        c.drawLine(Offset(0, -s * 0.45), Offset(0, s * 0.6), _line(const Color(0xFF6F8FB5), s * 0.03));
        c.restore();
      case BreathToy.boat:
        // a paper boat on a little puddle, sailing across as it's blown
        c.drawOval(Rect.fromCenter(center: Offset(0, s * 0.7), width: s * 1.6, height: s * 0.4),
            _fill(const Color(0xFFBFE3F2)));
        final x = -s * 0.35 + (live ? b : 1) * s * 0.7;
        final bob = live ? math.sin(seconds * 3) * s * 0.03 : 0.0;
        final hull = Path()
          ..moveTo(-s * 0.4, 0)
          ..lineTo(s * 0.4, 0)
          ..lineTo(s * 0.28, s * 0.16)
          ..lineTo(-s * 0.28, s * 0.16)
          ..close();
        c.save();
        c.translate(x, s * 0.55 + bob);
        c.drawPath(hull, _fill(Colors.white));
        c.drawPath(
            Path()
              ..moveTo(-s * 0.05, 0)
              ..lineTo(s * 0.05, -s * 0.45)
              ..lineTo(s * 0.32, 0)
              ..close(),
            _fill(const Color(0xFFFFD86B)));
        c.drawPath(hull, _line(_ink.withValues(alpha: 0.4), s * 0.02));
        c.restore();
      case BreathToy.kite:
        // climbs on the blow, its tail waving
        final up = live ? b : 1.0;
        final kite = Offset(s * 0.3, -s * (0.1 + 1.2 * up));
        c.drawLine(Offset(-s * 0.2, s * 0.9), kite, _line(_ink.withValues(alpha: 0.4), s * 0.015));
        final tail = Path()..moveTo(kite.dx, kite.dy + s * 0.3);
        for (var i = 1; i <= 5; i++) {
          tail.lineTo(kite.dx + math.sin(seconds * 4 + i) * s * 0.1 * (live ? 1 : 0.3), kite.dy + s * 0.3 + i * s * 0.12);
        }
        c.drawPath(tail, _line(const Color(0xFFFF6EC7), s * 0.03));
        c.drawPath(
            Path()
              ..moveTo(kite.dx, kite.dy - s * 0.3)
              ..lineTo(kite.dx + s * 0.22, kite.dy)
              ..lineTo(kite.dx, kite.dy + s * 0.3)
              ..lineTo(kite.dx - s * 0.22, kite.dy)
              ..close(),
            _fill(const Color(0xFF4D6BFF)));
    }
  }

  @override
  bool shouldRepaint(BreathToysPainter old) => true;
}
