import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'kids_widgets.dart' show kidsPens;

/// Balloon belly's whirlwind. On each in-breath a funnel of wind winds up
/// round the beastie and sweeps things up into it, circling and tumbling,
/// in front of the beastie and behind it; on the out-breath the wind lets
/// go and everything flies out and up, slows and drifts away. Each breath
/// brings a new kind of flyer and more of those already there, so the
/// fifth breath is the fullest. Which flyers, in what order, and their
/// colours change every session. Drawn in code, in the pens' colours (no
/// colour stands for a feeling).
enum Flyer { cyclists, houses, cows, cats, birds, sheep, umbrellas, trees, fish }

/// The flyers in this session's order (five of them, one per breath).
List<Flyer> shuffledFlyers(int seed) => ([...Flyer.values]..shuffle(math.Random(seed))).take(5).toList();

const _gold = Color(0xFFFFD86B);
const _ink = Color(0xFF2A2433);

/// Paints the whirlwind round the beastie: [centre] is the middle of its
/// body, [reach] its height on screen. [behind]: the half of the funnel
/// (and the flyers) behind the beastie, else the half in front.
class WhirlwindPainter extends CustomPainter {
  final Offset centre;
  final double reach;
  final List<Flyer> order;
  final int breath;
  final bool inward;
  final double t;
  final double seconds;
  final bool behind;
  final int seed;

  WhirlwindPainter({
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

  /// How hard the wind blows: winding up through the in-breath, still
  /// strong as the out-breath begins, then dying away.
  double get _wind => inward ? 0.35 + 0.65 * Curves.easeIn.transform(t) : 1 - Curves.easeIn.transform(t);

  /// How far the flyers have been flung out (the out-breath).
  double get _fling => inward ? 0 : Curves.easeOut.transform(t);

  /// How visible: swept in during the in-breath, gone by its end.
  double get _alpha => inward ? math.min(1, t * 2.5) : 1 - Curves.easeIn.transform(t);

  // The funnel: narrow by the feet, wide above the head.
  double get _base => centre.dy + reach * 0.42;
  double get _height => reach * 1.05;
  double _radius(double h) => reach * (0.2 + 0.45 * h);

  Color _colour(int i) => i % 4 == 0 ? _gold : kidsPens[(i * 3) % kidsPens.length];

  @override
  void paint(Canvas canvas, Size size) {
    _funnel(canvas);
    final shown = math.min(breath + 1, order.length);
    // everything this breath, nearest last
    final flyers = <(double depth, VoidCallback draw)>[];
    for (var layer = 0; layer < shown; layer++) {
      final kind = order[layer];
      final count = math.min(2 + (breath - layer), 5) * (kind == Flyer.birds ? 2 : 1);
      for (var j = 0; j < count; j++) {
        final rnd = math.Random(seed * 131 + layer * 17 + j * 7 + kind.index);
        final turn0 = rnd.nextDouble() * 2 * math.pi;
        final h = 0.12 + rnd.nextDouble() * 0.78;
        final speed = 0.5 + rnd.nextDouble() * 0.5;
        final s = reach * (0.11 + rnd.nextDouble() * 0.04) * (kind == Flyer.houses ? 1.3 : 1);
        final colour = _colour(layer * 5 + j);
        final spin = (rnd.nextDouble() - 0.5) * 2;
        // round the funnel, faster as the wind rises
        final a = turn0 + seconds * speed * (0.6 + 1.8 * _wind);
        final depth = math.sin(a); // > 0: in front of the beastie
        if ((depth < 0) != behind) continue;
        final out = 1 + _fling * (0.6 + 0.5 * rnd.nextDouble());
        final at = Offset(
          centre.dx + math.cos(a) * _radius(h) * out,
          _base - h * _height + depth * reach * 0.06 - _fling * reach * (0.15 + 0.2 * rnd.nextDouble()),
        );
        final scale = 0.8 + 0.25 * depth;
        // tumbling (houses and cows roll slowly; cyclists stay upright-ish)
        final tumble = kind == Flyer.cyclists ? math.sin(seconds * 2 + j) * 0.25 : seconds * spin * (0.5 + _wind);
        final facing = math.cos(a + math.pi / 2) >= 0 ? 1.0 : -1.0; // the way it's going
        // crossing in front of the beastie's face: see-through, so the face
        // always shows
        final overFace = depth > 0 && (at.dx - centre.dx).abs() < reach * 0.3 && at.dy < centre.dy + reach * 0.02;
        final seen = _alpha * (overFace ? 0.4 : 1);
        flyers.add((
          depth,
          () {
            canvas.save();
            canvas.translate(at.dx, at.dy);
            canvas.rotate(tumble);
            canvas.scale(scale * facing, scale);
            canvas.saveLayer(null, Paint()..color = Colors.white.withValues(alpha: seen));
            _draw(canvas, kind, s, colour, j);
            canvas.restore();
            canvas.restore();
          }
        ));
      }
    }
    flyers.sort((x, y) => x.$1.compareTo(y.$1));
    for (final f in flyers) {
      f.$2();
    }
  }

  /// The wind: streaks round the funnel, more as the breaths go on.
  void _funnel(Canvas canvas) {
    if (behind) {
      // the body of the whirlwind: a soft cone, narrow at the feet
      final spread = 1 + _fling * 0.5;
      final bottom = _radius(0) * spread, top = _radius(1) * spread;
      final cone = Path()
        ..moveTo(centre.dx - bottom, _base)
        ..quadraticBezierTo(centre.dx - bottom * 1.2, _base - _height * 0.5, centre.dx - top, _base - _height)
        ..lineTo(centre.dx + top, _base - _height)
        ..quadraticBezierTo(centre.dx + bottom * 1.2, _base - _height * 0.5, centre.dx + bottom, _base)
        ..close();
      canvas.drawPath(
          cone,
          Paint()
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 18)
            ..shader = LinearGradient(
              begin: Alignment.bottomCenter,
              end: Alignment.topCenter,
              colors: [
                const Color(0xFF9DB2D6).withValues(alpha: 0.35 * _alpha * _wind),
                const Color(0xFFB9C8E6).withValues(alpha: 0.12 * _alpha * _wind),
              ],
            ).createShader(Rect.fromLTRB(centre.dx - top, _base - _height, centre.dx + top, _base)));
    }
    final rings = 7 + breath * 2;
    for (var i = 0; i < rings; i++) {
      final h = (i + 0.5) / rings;
      final r = _radius(h) * (1 + _fling * 0.8);
      final y = _base - h * _height;
      final rect = Rect.fromCenter(center: Offset(centre.dx, y), width: r * 2, height: r * 0.32);
      final start = seconds * (1.2 + 2.5 * _wind) * (i.isEven ? 1 : 1.15) + i;
      // each streak a part of its ring; the front half drawn in front
      final sweep = 1.2 + 0.6 * math.sin(i * 1.7);
      for (var k = 0; k < 2; k++) {
        final a = start + k * math.pi;
        final mid = math.sin(a + sweep / 2);
        if ((mid < 0) != behind) continue;
        canvas.drawArc(
            rect,
            a,
            sweep,
            false,
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeCap = StrokeCap.round
              ..strokeWidth = reach * (0.009 + 0.008 * _wind)
              ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3)
              ..color = const Color(0xFF7C93BC).withValues(alpha: 0.6 * _alpha * (0.4 + 0.6 * _wind)));
      }
    }
  }

  void _draw(Canvas c, Flyer kind, double s, Color colour, int j) {
    switch (kind) {
      case Flyer.cyclists:
        _cyclist(c, s, colour);
      case Flyer.houses:
        _house(c, s, colour);
      case Flyer.cows:
        _cow(c, s);
      case Flyer.cats:
        _cat(c, s, colour);
      case Flyer.birds:
        _bird(c, s, colour, j);
      case Flyer.sheep:
        _sheep(c, s);
      case Flyer.umbrellas:
        _umbrella(c, s, colour);
      case Flyer.trees:
        _tree(c, s);
      case Flyer.fish:
        _fish(c, s, colour);
    }
  }

  Paint _fill(Color c) => Paint()..color = c;
  Paint _line(Color c, double w) => Paint()
    ..color = c
    ..style = PaintingStyle.stroke
    ..strokeWidth = w
    ..strokeCap = StrokeCap.round;

  void _eyes(Canvas c, Offset at, double r, {bool two = true}) {
    for (final dx in two ? [-r * 1.1, r * 1.1] : [0.0]) {
      c.drawCircle(at + Offset(dx, 0), r, _fill(Colors.white));
      c.drawCircle(at + Offset(dx + r * 0.3, r * 0.1), r * 0.5, _fill(_ink));
    }
  }

  // A little beastie pedalling a bicycle, wheels turning.
  void _cyclist(Canvas c, double s, Color colour) {
    final w = s * 0.32;
    final back = Offset(-s * 0.55, s * 0.45), front = Offset(s * 0.55, s * 0.45);
    final spokeTurn = seconds * 8;
    for (final wheel in [back, front]) {
      c.drawCircle(wheel, w, _line(_ink, s * 0.07));
      for (var k = 0; k < 3; k++) {
        final a = spokeTurn + k * math.pi / 3;
        c.drawLine(wheel - Offset(math.cos(a), math.sin(a)) * w, wheel + Offset(math.cos(a), math.sin(a)) * w,
            _line(_ink.withValues(alpha: 0.6), s * 0.025));
      }
    }
    final seat = Offset(-s * 0.15, s * 0.05);
    final bars = Offset(s * 0.4, -s * 0.05);
    c.drawPath(
        Path()
          ..moveTo(back.dx, back.dy)
          ..lineTo(seat.dx, seat.dy)
          ..lineTo(bars.dx, bars.dy)
          ..lineTo(front.dx, front.dy)
          ..moveTo(seat.dx, seat.dy)
          ..lineTo(0, s * 0.45)
          ..lineTo(back.dx, back.dy),
        _line(colour.withValues(alpha: 1), s * 0.07));
    // the rider: a round furry beastie with horns, legs going round
    final body = Offset(-s * 0.08, -s * 0.38);
    final pedal = Offset(0, s * 0.45) + Offset(math.cos(seconds * 8), math.sin(seconds * 8)) * s * 0.14;
    c.drawLine(body + Offset(0, s * 0.2), pedal, _line(_ink, s * 0.07));
    c.drawLine(body + Offset(s * 0.1, 0), bars, _line(_ink, s * 0.06));
    for (final dx in [-0.18, 0.12]) {
      c.drawPath(
          Path()
            ..moveTo(body.dx + dx * s, body.dy - s * 0.25)
            ..lineTo(body.dx + (dx + 0.05) * s, body.dy - s * 0.45)
            ..lineTo(body.dx + (dx + 0.1) * s, body.dy - s * 0.22),
          _fill(colour));
    }
    c.drawCircle(body, s * 0.32, _fill(colour));
    _eyes(c, body + Offset(s * 0.06, -s * 0.06), s * 0.08);
    c.drawArc(Rect.fromCircle(center: body + Offset(s * 0.06, s * 0.08), radius: s * 0.1), 0.3, 2.5, false,
        _line(_ink, s * 0.04));
  }

  // A house, chimney smoking, window lit.
  void _house(Canvas c, double s, Color colour) {
    final wall = Rect.fromCenter(center: Offset(0, s * 0.15), width: s * 1.0, height: s * 0.8);
    c.drawRect(Rect.fromLTWH(s * 0.18, -s * 0.55, s * 0.16, s * 0.35), _fill(const Color(0xFF8A5A44)));
    for (var k = 0; k < 3; k++) {
      final p = (seconds * 0.8 + k / 3) % 1;
      c.drawCircle(Offset(s * 0.26 + p * s * 0.3, -s * 0.6 - p * s * 0.5), s * (0.07 + 0.08 * p),
          _fill(Colors.white.withValues(alpha: 0.7 * (1 - p))));
    }
    c.drawRect(wall, _fill(colour));
    c.drawPath(
        Path()
          ..moveTo(-s * 0.62, -s * 0.25)
          ..lineTo(0, -s * 0.72)
          ..lineTo(s * 0.62, -s * 0.25)
          ..close(),
        _fill(const Color(0xFFB4483C)));
    c.drawRect(Rect.fromLTWH(-s * 0.36, -s * 0.05, s * 0.26, s * 0.24), _fill(_gold));
    c.drawRect(Rect.fromLTWH(s * 0.08, s * 0.12, s * 0.24, s * 0.43), _fill(const Color(0xFF6B4A3A)));
    c.drawRect(wall, _line(_ink.withValues(alpha: 0.5), s * 0.03));
  }

  // A cow, a bit surprised.
  void _cow(Canvas c, double s) {
    final legs = _line(_ink, s * 0.08);
    for (final x in [-0.35, -0.15, 0.2, 0.38]) {
      c.drawLine(Offset(x * s, s * 0.15), Offset(x * s + math.sin(seconds * 4 + x * 9) * s * 0.08, s * 0.5), legs);
    }
    final body = Rect.fromCenter(center: Offset.zero, width: s * 1.15, height: s * 0.62);
    c.drawOval(body, _fill(Colors.white));
    c.drawOval(Rect.fromCenter(center: Offset(-s * 0.2, -s * 0.05), width: s * 0.3, height: s * 0.22), _fill(_ink));
    c.drawOval(Rect.fromCenter(center: Offset(s * 0.18, s * 0.1), width: s * 0.22, height: s * 0.16), _fill(_ink));
    c.drawOval(body, _line(_ink.withValues(alpha: 0.4), s * 0.03));
    final head = Offset(s * 0.62, -s * 0.22);
    c.drawLine(head + Offset(-s * 0.08, -s * 0.18), head + Offset(-s * 0.16, -s * 0.32), _line(_gold, s * 0.06));
    c.drawLine(head + Offset(s * 0.1, -s * 0.18), head + Offset(s * 0.18, -s * 0.32), _line(_gold, s * 0.06));
    c.drawOval(Rect.fromCenter(center: head, width: s * 0.42, height: s * 0.4), _fill(Colors.white));
    c.drawOval(Rect.fromCenter(center: head + Offset(s * 0.05, s * 0.13), width: s * 0.3, height: s * 0.18),
        _fill(const Color(0xFFFFB3C1)));
    _eyes(c, head + Offset(0, -s * 0.05), s * 0.06);
  }

  // A cat, tail streaming.
  void _cat(Canvas c, double s, Color colour) {
    final tail = Path()
      ..moveTo(-s * 0.45, 0)
      ..quadraticBezierTo(-s * 0.85, -s * 0.2 + math.sin(seconds * 5) * s * 0.15, -s * 0.7, -s * 0.55);
    c.drawPath(tail, _line(colour, s * 0.12));
    c.drawOval(Rect.fromCenter(center: Offset.zero, width: s * 0.95, height: s * 0.5), _fill(colour));
    for (final x in [-0.3, -0.1, 0.15, 0.32]) {
      c.drawLine(Offset(x * s, s * 0.15), Offset((x + 0.1) * s, s * 0.42), _line(colour, s * 0.1));
    }
    final head = Offset(s * 0.48, -s * 0.22);
    for (final dx in [-0.15, 0.12]) {
      c.drawPath(
          Path()
            ..moveTo(head.dx + dx * s, head.dy - s * 0.1)
            ..lineTo(head.dx + (dx + 0.05) * s, head.dy - s * 0.38)
            ..lineTo(head.dx + (dx + 0.15) * s, head.dy - s * 0.12),
          _fill(colour));
    }
    c.drawCircle(head, s * 0.24, _fill(colour));
    _eyes(c, head + Offset(s * 0.02, -s * 0.02), s * 0.06);
    for (final dy in [-0.02, 0.05]) {
      c.drawLine(head + Offset(s * 0.12, s * (0.08 + dy)), head + Offset(s * 0.38, s * (0.05 + dy * 2)),
          _line(_ink.withValues(alpha: 0.6), s * 0.02));
    }
  }

  // Birds, wings flapping.
  void _bird(Canvas c, double s, Color colour, int j) {
    final flap = math.sin(seconds * 9 + j) * 0.5;
    final wing = Path()
      ..moveTo(-s * 0.45, -s * 0.1 - flap * s * 0.4)
      ..quadraticBezierTo(-s * 0.2, -s * 0.25, 0, 0)
      ..quadraticBezierTo(s * 0.2, -s * 0.25, s * 0.45, -s * 0.1 - flap * s * 0.4);
    c.drawOval(Rect.fromCenter(center: const Offset(0, 0), width: s * 0.38, height: s * 0.22), _fill(colour));
    c.drawPath(wing, _line(colour, s * 0.1));
    c.drawPath(
        Path()
          ..moveTo(s * 0.2, -s * 0.03)
          ..lineTo(s * 0.33, s * 0.02)
          ..lineTo(s * 0.2, s * 0.06)
          ..close(),
        _fill(const Color(0xFFFF9F1C)));
    c.drawCircle(Offset(s * 0.1, -s * 0.04), s * 0.035, _fill(_ink));
  }

  // A fluffy sheep.
  void _sheep(Canvas c, double s) {
    for (final x in [-0.3, -0.1, 0.15, 0.3]) {
      c.drawLine(Offset(x * s, s * 0.2), Offset(x * s, s * 0.45), _line(_ink, s * 0.07));
    }
    for (var k = 0; k < 7; k++) {
      final a = k / 7 * 2 * math.pi;
      c.drawCircle(Offset(math.cos(a) * s * 0.32, math.sin(a) * s * 0.18), s * 0.2, _fill(Colors.white));
    }
    c.drawCircle(Offset.zero, s * 0.28, _fill(Colors.white));
    final head = Offset(s * 0.48, -s * 0.08);
    c.drawOval(Rect.fromCenter(center: head, width: s * 0.3, height: s * 0.36), _fill(_ink));
    c.drawCircle(head + Offset(s * 0.04, -s * 0.04), s * 0.04, _fill(Colors.white));
  }

  // An umbrella, blown inside out now and then.
  void _umbrella(Canvas c, double s, Color colour) {
    final flip = math.max(0.0, math.sin(seconds * 1.7)) * 0.6;
    final top = Path()..moveTo(-s * 0.55, 0);
    for (var k = 0; k < 4; k++) {
      final x0 = -s * 0.55 + k * s * 0.275;
      top.quadraticBezierTo(x0 + s * 0.14, -s * 0.12 + flip * s * 0.5, x0 + s * 0.275, 0);
    }
    final canopy = Path()
      ..moveTo(-s * 0.55, 0)
      ..quadraticBezierTo(0, -s * (0.7 - flip * 1.3), s * 0.55, 0)
      ..close();
    c.drawPath(canopy, _fill(colour));
    c.drawPath(top, _line(colour, s * 0.05));
    c.drawPath(
        Path()
          ..moveTo(0, -s * 0.1)
          ..lineTo(0, s * 0.45)
          ..arcToPoint(Offset(s * 0.16, s * 0.45), radius: Radius.circular(s * 0.08), clockwise: false),
        _line(_ink, s * 0.05));
  }

  // A little tree, roots and all.
  void _tree(Canvas c, double s) {
    c.drawRect(Rect.fromCenter(center: Offset(0, s * 0.25), width: s * 0.16, height: s * 0.5), _fill(const Color(0xFF8A5A44)));
    for (var k = 0; k < 3; k++) {
      final dx = -0.15 + k * 0.15;
      c.drawLine(Offset(0, s * 0.48), Offset(dx * s * 1.5, s * 0.6), _line(const Color(0xFF8A5A44), s * 0.04));
    }
    const greens = [Color(0xFF3DDC84), Color(0xFF2FB36A), Color(0xFF5FE39A)];
    for (final (k, o) in const [Offset(-0.2, -0.15), Offset(0.2, -0.15), Offset(0, -0.38), Offset(0, -0.05)].indexed) {
      c.drawCircle(o * s, s * 0.26, _fill(greens[k % 3]));
    }
  }

  // A fish, swimming through the air.
  void _fish(Canvas c, double s, Color colour) {
    final wag = math.sin(seconds * 8) * s * 0.12;
    c.drawPath(
        Path()
          ..moveTo(-s * 0.3, 0)
          ..lineTo(-s * 0.6, -s * 0.22 + wag)
          ..lineTo(-s * 0.6, s * 0.22 + wag)
          ..close(),
        _fill(colour));
    c.drawOval(Rect.fromCenter(center: Offset.zero, width: s * 0.8, height: s * 0.45), _fill(colour));
    c.drawArc(Rect.fromCenter(center: Offset(-s * 0.05, 0), width: s * 0.3, height: s * 0.35), -1.2, 2.4, false,
        _line(Colors.white.withValues(alpha: 0.6), s * 0.03));
    _eyes(c, Offset(s * 0.2, -s * 0.05), s * 0.06, two: false);
  }

  @override
  bool shouldRepaint(WhirlwindPainter old) => true;
}
