import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import 'beastie_drift.dart' show FeelingKind;
import 'beastie_painter.dart' show FeelingSheet;
import 'diver.dart';

class DiverBubble {
  double x, metres, size, age = 0;
  final int seed;
  DiverBubble(this.x, this.metres, this.size, this.seed);
}

/// Treasure Dive: the sea getting darker, the treasure waiting, the diver.
class DiverPainter extends CustomPainter {
  final BreathDive dive;
  final List<DiverBubble> bubbles;
  /// How full the breath is, 0 to 1; 1 just after a treasure is taken up.
  final double fullness, shine;
  final bool paper;
  DiverPainter(this.dive, this.bubbles, {required this.fullness, required this.shine, required this.paper});

  /// Metres of sea from top to bottom of the screen.
  static const inView = 18.0;

  static const _sea = [
    (0.0, Color(0xFF4FC3DD), Color(0xFFBFE0E6)),
    (8.0, Color(0xFF1C86B4), Color(0xFF92C4D3)),
    (20.0, Color(0xFF0C4A80), Color(0xFF5F9AB6)),
    (36.0, Color(0xFF082450), Color(0xFF3C6E92)),
    (56.0, Color(0xFF040B22), Color(0xFF244B70)),
  ];
  Color _water(double m) {
    Color c((double, Color, Color) s) => paper ? s.$3 : s.$2;
    if (m <= 0) return c(_sea.first);
    for (var i = 1; i < _sea.length; i++) {
      if (m <= _sea[i].$1) return Color.lerp(c(_sea[i - 1]), c(_sea[i]), (m - _sea[i - 1].$1) / (_sea[i].$1 - _sea[i - 1].$1))!;
    }
    return c(_sea.last);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final d = dive, w = size.width, h = size.height, per = h / inView, t = d.time;
    final diving = d.part == DiverPart.diving || d.part == DiverPart.rising;
    final under = (d.depth / 6).clamp(0.0, 1.0);
    final diverY = h * (0.3 + 0.1 * under), along = d.swum * w;
    // what lies below comes in from ahead as the diver swims to it
    final off = (d.restAt - d.swum) * w;
    double y(double m) => diverY + (m - d.depth) * per;
    canvas.clipRect(Offset.zero & size);

    // the water, by how deep each part of it is
    final top = d.depth - diverY / per;
    canvas.drawRect(
        Offset.zero & size,
        Paint()
          ..shader = ui.Gradient.linear(Offset.zero, Offset(0, h), [for (var i = 0; i <= 4; i++) _water(top + inView * i / 4)],
              const [0, 0.25, 0.5, 0.75, 1]));

    // light coming down from the surface
    final light = (1 - d.depth / 26).clamp(0.0, 1.0);
    if (light > 0) {
      for (var i = 0; i < 6; i++) {
        final x = (w * ((i + 0.5) / 6 + 0.04 * math.sin(t * 0.25 + i * 1.9)) - along * 0.5 + w * 0.12) % (w * 1.24) - w * 0.12, wide = w * (0.05 + 0.03 * math.sin(i * 2.3 + t * 0.2).abs());
        final from = math.max(0.0, y(0));
        canvas.drawPath(
            Path()
              ..moveTo(x, from)
              ..lineTo(x + wide, from)
              ..lineTo(x + wide * 2.6 - w * 0.12, h)
              ..lineTo(x - wide - w * 0.12, h)
              ..close(),
            Paint()
              ..shader = ui.Gradient.linear(Offset(0, from), Offset(0, h * 0.95),
                  [Colors.white.withValues(alpha: 0.13 * light), Colors.white.withValues(alpha: 0)]));
      }
    }

    // the surface and the sky over it
    final line = y(0);
    if (line > -20) {
      final wave = Path()..moveTo(0, 0);
      for (var x = 0.0; x <= w + 8; x += 8) {
        wave.lineTo(x, line + 4 * math.sin((x + along) / 38 + t * 1.3) + 2 * math.sin((x + along) / 17 - t));
      }
      wave
        ..lineTo(w, 0)
        ..close();
      canvas.drawPath(
          wave,
          Paint()
            ..shader = ui.Gradient.linear(Offset.zero, Offset(0, math.max(1, line)),
                paper ? const [Color(0xFFF6EFE0), Color(0xFFF3DDBE)] : const [Color(0xFF20365F), Color(0xFFF2B48C)]));
    }

    // things drifting in the water, and far fish
    for (var i = 0; i < 50; i++) {
      final m = (i * 7.31) % 78 + 0.8, py = y(m);
      if (py < 0 || py > h) continue;
      final px = (w * ((i * 0.618) % 1) + 9 * math.sin(t * 0.5 + i) - along + 9) % w;
      canvas.drawCircle(Offset(px, py), 1 + (i % 3) * 0.6, Paint()..color = Colors.white.withValues(alpha: 0.22));
    }
    for (var i = 0; i < 12; i++) {
      final m = 5.0 + i * 5.3, py = y(m) + 6 * math.sin(t + i);
      if (py < -40 || py > h + 40) continue;
      final way = i.isEven ? 1.0 : -1.0;
      final px = ((way * t * (12 + 3 * i) + i * 137 - along) % (w + 160)) - 80;
      _fish(canvas, Offset(px, py), 9.0 + 3 * (i % 4), way, _water(m + 14).withValues(alpha: 0.75));
    }

    // how deep: a mark every five metres
    for (var m = 5; m < 75; m += 5) {
      final py = y(m.toDouble());
      if (py < line + 10 || py > h + 10) continue;
      canvas.drawLine(Offset(w - 16, py), Offset(w - 4, py), Paint()..color = Colors.white.withValues(alpha: 0.5)..strokeWidth = 1.5);
      _words(canvas, '$m', Offset(w - 22, py), 12, Colors.white.withValues(alpha: 0.65), right: true);
    }

    if (d is BeastieRescue) _trapped(canvas, d, size, y, per, line, off);
    if (d is Diver && d.part != DiverPart.over) {
      SunkenTreasure? below;
      for (final s in d.sunken) {
        if (s.taken) continue;
        final at = Offset(s.x * w + off, y(s.metres) + per * 0.9);
        if (at.dx < -w * 0.2 || at.dx > w * 1.2) continue;
        if (at.dy > h + per) {
          below ??= s;
          continue;
        }
        _ledge(canvas, at, math.min(w * 0.62, per * 13), per);
        paintTreasure(canvas, at - Offset(0, per * 0.7), per * 0.95, s.kind, t);
        _words(canvas, '${s.metres.round()} m', at + Offset(0, per * 0.62), 13, Colors.white.withValues(alpha: 0.9));
      }
      if (below != null && off < w * 0.3) _below(canvas, size, below.metres, t);
    }

    for (final b in bubbles) {
      final at = Offset(b.x * w + 5 * math.sin(b.age * 4 + b.seed), y(b.metres));
      if (at.dy < line) continue;
      final a = (1 - b.age / 3.5).clamp(0.0, 1.0);
      canvas.drawCircle(at, b.size, Paint()..color = Colors.white.withValues(alpha: 0.13 * a));
      canvas.drawCircle(
          at,
          b.size,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.2
            ..color = Colors.white.withValues(alpha: 0.6 * a));
    }

    // a lamp in the dark
    final dark = ((d.depth - 12) / 20).clamp(0.0, 1.0);
    // on top they bob: up with the breath in, down with the breath out
    final bob = per * (0.34 * math.sin(t * 1.7) + 1.1 * (0.5 - fullness)) * (1 - (d.depth / 1.5).clamp(0.0, 1.0));
    final at = Offset(w * 0.5, diverY + bob);
    if (dark > 0) {
      final r = per * 5;
      canvas.drawCircle(at + Offset(0, per), r,
          Paint()..shader = ui.Gradient.radial(at + Offset(0, per), r, [const Color(0xFFFFE9B8).withValues(alpha: 0.4 * dark), const Color(0x00FFE9B8)]));
    }
    // head down going down, head up coming back, flat at the surface
    final tilt = switch (d.part) { DiverPart.diving => 1.25 * (d.depth / 1.5).clamp(0.0, 1.0), DiverPart.rising => -1.1 * under, _ => 0.13 * math.sin(t * 1.7 + 1.2) };
    canvas.save();
    canvas.translate(at.dx, at.dy);
    canvas.rotate(tilt);
    _diver(canvas, per * 1.15, t, diving ? 7 : 4, 0.9 + 0.2 * fullness);
    canvas.restore();
    if (d is Diver) {
      // each one taken leaps from its ledge, and comes up with the diver
      for (final (i, s) in d.taken.indexed) {
        final k = Curves.easeOut.transform(((t - s.takenAt!) / 0.7).clamp(0.0, 1.0));
        final from = Offset(s.x * w + off, y(s.metres)), with_ = at + Offset(per * (1.25 - 0.85 * i), per * (d.part == DiverPart.rising ? 1.5 : -1.3) + per * 0.12 * math.sin(t * 3 + i));
        paintTreasure(canvas, Offset.lerp(from, with_, k)! - Offset(0, per * 1.2 * math.sin(math.pi * k)), per * (0.95 - 0.25 * k), s.kind, t);
      }
    }
    if (shine > 0) {
      for (var i = 0; i < 14; i++) {
        final p = at + Offset.fromDirection(i * 2.399, per * (0.8 + 2.6 * (1 - shine)));
        canvas.drawCircle(p, 2.6 * shine + 0.4, Paint()..color = const Color(0xFFFFE0A3).withValues(alpha: shine));
      }
    }
  }

  /// Something lies below what can be seen, [metres] down.
  void _below(Canvas canvas, Size size, double metres, double t) {
    final p = Offset(size.width * 0.5, size.height - 26 + 3 * math.sin(t * 2));
    canvas.drawPath(
        Path()
          ..moveTo(p.dx - 9, p.dy)
          ..lineTo(p.dx, p.dy + 9)
          ..lineTo(p.dx + 9, p.dy),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.5
          ..strokeCap = StrokeCap.round
          ..color = const Color(0xFFFFE0A3));
    _words(canvas, '${metres.round()} m', p - const Offset(0, 14), 15, const Color(0xFFFFE0A3));
  }

  void _trapped(Canvas canvas, BeastieRescue d, Size size, double Function(double) y, double per, double line, double off) {
    final w = size.width, t = d.time;
    final sheet = FeelingSheet.image;
    void beastie(Offset at, double tall, FeelingKind f, int cast) {
      if (sheet != null) {
        canvas.drawImageRect(sheet, FeelingSheet.at(f, cast), Rect.fromCenter(center: at, width: tall * 200 / 260, height: tall),
            Paint()..filterQuality = FilterQuality.medium);
      } else {
        canvas.drawCircle(at, tall * 0.35, Paint()..color = f.index < 5 ? const Color(0xFF7A6BA8) : const Color(0xFFFFC24D));
      }
    }

    for (final (i, b) in d.beasties.indexed) {
      final r = per * (b.big ? 2.0 : 1.05);
      final sway = Offset(r * 0.12 * math.sin(t * 0.9 + i * 2), r * 0.1 * math.sin(t * 1.3 + i));
      final home = Offset(b.x * w + off, y(b.depth)) + sway;
      if (b.freeAt case final at?) {
        // up to the light, happy, and there it bobs
        final since = t - at, up = (1 - math.pow(1 - (since / 5).clamp(0.0, 1.0), 2)).toDouble();
        final here = Offset(w * (b.x + (0.12 + 0.76 * ((i * 0.618) % 1) - b.x) * up), y(b.depth * (1 - up)) - r * 0.35 * up) + sway * 0.6;
        final happy = FeelingKind.values[5 + (b.cast + i) % 3];
        if (since < 0.7) {
          final k = since / 0.7;
          canvas.drawCircle(home, r * (1 + 0.6 * k), Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 3 * (1 - k) + 0.3
            ..color = Colors.white.withValues(alpha: 0.8 * (1 - k)));
        }
        canvas.drawCircle(here, r * 1.2, Paint()..shader = ui.Gradient.radial(here, r * 1.2, const [Color(0x88FFD98A), Color(0x00FFD98A)]));
        beastie(here, r * (b.big ? 1.5 : 1.7), happy, b.cast);
        continue;
      }
      if (home.dy > size.height + r * 1.5 || home.dy < line - r || home.dx > w + r) continue;
      beastie(home, r * 1.45, FeelingKind.values[b.feeling], b.cast);
      // the bubble, and the cracks in it
      canvas.drawCircle(home, r, Paint()..shader = ui.Gradient.radial(home - Offset(r * 0.35, r * 0.4), r * 1.5, const [Color(0x55FFFFFF), Color(0x14BFE6FF), Color(0x33BFE6FF)], const [0, 0.55, 1]));
      canvas.drawCircle(home, r, Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = b.big ? 2.4 : 1.6
        ..color = Colors.white.withValues(alpha: 0.65));
      canvas.drawArc(Rect.fromCircle(center: home, radius: r * 0.8), -2.6, 0.7, false, Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = r * 0.07
        ..strokeCap = StrokeCap.round
        ..color = Colors.white.withValues(alpha: 0.6));
      for (var c = 0; c < b.cracks; c++) {
        final a = -0.6 + c * 2.1;
        final p = Path()..moveTo(home.dx + r * math.cos(a), home.dy + r * math.sin(a));
        for (var k = 1; k <= 4; k++) {
          final q = Offset.fromDirection(a + (k.isOdd ? 0.16 : -0.1), r * (1 - 0.17 * k));
          p.lineTo(home.dx + q.dx, home.dy + q.dy);
        }
        canvas.drawPath(p, Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..color = Colors.white.withValues(alpha: 0.9));
      }
      if (b.needs > 1) {
        for (var c = 0; c < b.needs; c++) {
          canvas.drawCircle(home + Offset((c - (b.needs - 1) / 2) * 13, r + 11), 4,
              Paint()..color = c < b.cracks ? const Color(0xFFFFE0A3) : Colors.white.withValues(alpha: 0.3));
        }
      }
    }
    final next = d.nearest;
    if (next != null && off < w * 0.3 && y(next.depth) > size.height + 10) _below(canvas, size, next.depth, t);
  }

  void _words(Canvas canvas, String s, Offset at, double size, Color colour, {bool right = false}) {
    final p = TextPainter(
        text: TextSpan(text: s, style: TextStyle(color: colour, fontSize: size, fontWeight: FontWeight.w600)), textDirection: TextDirection.ltr)
      ..layout();
    p.paint(canvas, at - Offset(right ? p.width : p.width / 2, p.height / 2));
    p.dispose();
  }

  void _fish(Canvas canvas, Offset at, double s, double way, Color colour) {
    canvas.save();
    canvas.translate(at.dx, at.dy);
    canvas.scale(way, 1);
    canvas.drawPath(
        Path()
          ..moveTo(s * 1.5, 0)
          ..quadraticBezierTo(0, -s * 0.9, -s, 0)
          ..lineTo(-s * 1.7, -s * 0.55)
          ..lineTo(-s * 1.5, 0)
          ..lineTo(-s * 1.7, s * 0.55)
          ..lineTo(-s, 0)
          ..quadraticBezierTo(0, s * 0.9, s * 1.5, 0),
        Paint()..color = colour);
    canvas.restore();
  }

  void _ledge(Canvas canvas, Offset at, double w, double per) {
    final rock = Path()..moveTo(at.dx - w * 0.24, at.dy + per * 0.25);
    for (var i = 0; i <= 8; i++) {
      final k = i / 8;
      rock.lineTo(at.dx - w * 0.2 + w * 0.4 * k, at.dy + per * (0.05 * math.sin(i * 2.2)));
    }
    rock
      ..lineTo(at.dx + w * 0.24, at.dy + per * 0.25)
      ..quadraticBezierTo(at.dx + w * 0.1, at.dy + per * 1.5, at.dx, at.dy + per * 1.2)
      ..quadraticBezierTo(at.dx - w * 0.16, at.dy + per * 1.5, at.dx - w * 0.24, at.dy + per * 0.25)
      ..close();
    canvas.drawPath(
        rock,
        Paint()
          ..shader = ui.Gradient.linear(at, at + Offset(0, per * 1.4),
              paper ? const [Color(0xFF8E9C93), Color(0x005B7089)] : const [Color(0xFF3E5570), Color(0x00182A44)]));
  }

  // Swimming to the right: a small figure with long fins.
  void _diver(Canvas canvas, double s, double t, double kick, double chest) {
    final suit = Paint()..color = const Color(0xFF17263F);
    final trim = Paint()..color = const Color(0xFFFF9E5E);
    for (final side in const [1.0, -1.0]) {
      final swing = 0.28 * math.sin(t * kick + (side > 0 ? 0 : math.pi));
      canvas.save();
      canvas.translate(-s * 0.5, s * 0.05 * side);
      canvas.rotate(swing);
      canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(-s * 0.85, -s * 0.09, s * 0.9, s * 0.18), Radius.circular(s * 0.09)), suit);
      canvas.translate(-s * 0.8, 0);
      canvas.rotate(swing * 0.9);
      canvas.drawPath(
          Path()
            ..moveTo(0, -s * 0.07)
            ..lineTo(-s * 0.62, -s * 0.17)
            ..quadraticBezierTo(-s * 0.7, 0, -s * 0.62, s * 0.17)
            ..lineTo(0, s * 0.07)
            ..close(),
          trim);
      canvas.restore();
    }
    // the arms reach ahead
    canvas.drawLine(
        Offset(s * 0.25, s * 0.08),
        Offset(s * 1.35, s * 0.2),
        Paint()
          ..color = suit.color
          ..strokeWidth = s * 0.14
          ..strokeCap = StrokeCap.round);
    canvas.drawOval(Rect.fromCenter(center: Offset(-s * 0.1, 0), width: s * 1.15, height: s * 0.44 * chest), suit);
    canvas.drawCircle(Offset(s * 0.66, -s * 0.03), s * 0.24, Paint()..color = const Color(0xFFE8B58E));
    canvas.drawArc(Rect.fromCircle(center: Offset(s * 0.64, -s * 0.03), radius: s * 0.26), math.pi * 0.75, math.pi * 1.0, true, suit);
    canvas.drawRRect(
        RRect.fromRectAndRadius(Rect.fromCenter(center: Offset(s * 0.8, -s * 0.05), width: s * 0.17, height: s * 0.27), Radius.circular(s * 0.06)),
        Paint()..color = const Color(0xFF9BE4F2));
  }

  @override
  bool shouldRepaint(DiverPainter old) => true;
}

/// A treasure in its own faint light, [s] across.
void paintTreasure(Canvas canvas, Offset at, double s, TreasureKind kind, double t) {
  const gold = Color(0xFFF6C453), deep = Color(0xFFB57A1E), lit = Color(0xFFFFEFC2);
  final glow = s * (1.7 + 0.1 * math.sin(t * 2.2));
  canvas.drawCircle(at, glow, Paint()..shader = ui.Gradient.radial(at, glow, [gold.withValues(alpha: 0.5), gold.withValues(alpha: 0)]));
  canvas.save();
  canvas.translate(at.dx, at.dy);
  canvas.scale(s);
  final fill = Paint()..color = gold;
  final edge = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 0.05
    ..strokeJoin = StrokeJoin.round
    ..color = deep;
  void shape(Path p, Paint paint) {
    canvas.drawPath(p, paint);
    canvas.drawPath(p, edge);
  }

  switch (kind) {
    case TreasureKind.shell:
      final fan = Path()..moveTo(0, 0.42);
      for (var i = 0; i <= 6; i++) {
        final a = math.pi * (1.08 + 0.84 * i / 6), b = math.pi * (1.08 + 0.84 * (i + 0.5) / 6);
        fan.lineTo(0.56 * math.cos(a), 0.3 + 0.68 * math.sin(a));
        if (i < 6) fan.lineTo(0.62 * math.cos(b), 0.3 + 0.76 * math.sin(b));
      }
      shape(fan..close(), Paint()..color = const Color(0xFFFFC7B0));
      for (var i = 1; i < 6; i++) {
        final a = math.pi * (1.08 + 0.84 * i / 6);
        canvas.drawLine(const Offset(0, 0.4), Offset(0.52 * math.cos(a), 0.3 + 0.62 * math.sin(a)), edge);
      }
    case TreasureKind.coins:
      for (final (x, y) in const [(-0.3, 0.32), (0.3, 0.32), (0.0, 0.3), (-0.15, 0.08), (0.17, 0.08), (0.02, -0.16)]) {
        shape(Path()..addOval(Rect.fromCenter(center: Offset(x, y), width: 0.44, height: 0.3)), fill);
      }
    case TreasureKind.pearl:
      shape(Path()..addArc(const Rect.fromLTRB(-0.6, -0.15, 0.6, 0.6), 0, math.pi)..close(), Paint()..color = const Color(0xFFC79BC9));
      canvas.drawCircle(
          const Offset(0, 0.06), 0.3, Paint()..shader = ui.Gradient.radial(const Offset(-0.1, -0.04), 0.4, const [Colors.white, Color(0xFFCFE0EE)]));
    case TreasureKind.amphora:
      shape(
          Path()
            ..moveTo(-0.14, -0.55)
            ..lineTo(0.14, -0.55)
            ..lineTo(0.1, -0.32)
            ..cubicTo(0.55, -0.1, 0.35, 0.4, 0.08, 0.55)
            ..lineTo(-0.08, 0.55)
            ..cubicTo(-0.35, 0.4, -0.55, -0.1, -0.1, -0.32)
            ..close(),
          Paint()..color = const Color(0xFFD98B5F));
      canvas.drawArc(const Rect.fromLTRB(-0.42, -0.52, -0.02, -0.02), math.pi * 0.7, math.pi * 0.85, false, edge);
      canvas.drawArc(const Rect.fromLTRB(0.02, -0.52, 0.42, -0.02), -math.pi * 0.55, math.pi * 0.85, false, edge);
    case TreasureKind.chest:
      shape(Path()..addRRect(RRect.fromRectAndRadius(const Rect.fromLTRB(-0.6, -0.02, 0.6, 0.5), const Radius.circular(0.05))),
          Paint()..color = const Color(0xFF8A5330));
      shape(Path()..addArc(const Rect.fromLTRB(-0.6, -0.5, 0.6, 0.42), math.pi, math.pi)..close(), Paint()..color = const Color(0xFFA5663C));
      for (final x in const [-0.38, 0.3]) {
        canvas.drawRect(Rect.fromLTWH(x, -0.4, 0.09, 0.88), fill);
      }
      canvas.drawRect(const Rect.fromLTRB(-0.09, -0.12, 0.09, 0.14), Paint()..color = lit);
    case TreasureKind.gem:
      shape(
          Path()
            ..moveTo(-0.55, -0.12)
            ..lineTo(-0.3, -0.45)
            ..lineTo(0.3, -0.45)
            ..lineTo(0.55, -0.12)
            ..lineTo(0, 0.55)
            ..close(),
          Paint()..shader = ui.Gradient.linear(const Offset(-0.4, -0.4), const Offset(0.4, 0.5), const [Color(0xFFB8F5EA), Color(0xFF2BA79B)]));
      canvas.drawPath(
          Path()
            ..moveTo(-0.55, -0.12)
            ..lineTo(0.55, -0.12)
            ..moveTo(-0.2, -0.12)
            ..lineTo(0, 0.55)
            ..lineTo(0.2, -0.12),
          edge);
    case TreasureKind.crown:
      shape(
          Path()
            ..moveTo(-0.55, 0.42)
            ..lineTo(-0.62, -0.3)
            ..lineTo(-0.28, 0.02)
            ..lineTo(0, -0.5)
            ..lineTo(0.28, 0.02)
            ..lineTo(0.62, -0.3)
            ..lineTo(0.55, 0.42)
            ..close(),
          fill);
      for (final (x, c) in const [(-0.32, Color(0xFFD94F5C)), (0.0, Color(0xFF4FB4FF)), (0.32, Color(0xFFD94F5C))]) {
        canvas.drawCircle(Offset(x, 0.25), 0.08, Paint()..color = c);
      }
  }
  canvas.restore();
}
