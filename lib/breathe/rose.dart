import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:breath_activities/rose.dart';
import 'package:flutter/material.dart';

// (its rules and shapes are the shared package's: change them there, never here)
export 'package:breath_activities/rose.dart';

class RosePainter extends CustomPainter {
  final RoseWindow w;
  final double time;
  final bool paper;

  /// Only the window, in full light, to complete with the drawing tools.
  final bool art;
  const RosePainter(this.w, {required this.time, required this.paper, this.art = false});

  // cathedral glass: cobalt, amethyst, emerald, amber, teal, rose
  static const _jewels = [Color(0xFF2F6BFF), Color(0xFF8E4DFF), Color(0xFF12B57A), Color(0xFFFFB42E), Color(0xFF14B8C9), Color(0xFFE8589A)];
  static Color jewel(int pane) {
    final ring = RoseWindow.ringOf(pane);
    var i = pane;
    for (var r = 0; r < ring; r++) {
      i -= RoseWindow.rings[r];
    }
    final k = ring == 0 ? i % 2 * 3 : (ring == 1 ? i % 3 + 1 : const [0, 5, 4, 1][i % 4]);
    return _jewels[k];
  }

  @override
  void paint(Canvas canvas, Size size) {
    final r = size.shortestSide * 0.485;
    canvas.save();
    canvas.translate(size.width / 2, size.height / 2);
    final dawn = art ? 0.0 : Curves.easeInOut.transform(w.dawn);
    if (dawn > 0) _sun(canvas, r, dawn);
    canvas.scale(r);
    final lead = paper ? const Color(0xFF3A4152) : const Color(0xFF0B1020), edge = paper ? const Color(0xFF243B58) : const Color(0xFFB9C8E6);

    // the tracery all the panes are set in
    canvas.drawCircle(Offset.zero, 0.985, Paint()..color = paper ? const Color(0xFFDCD3BE) : const Color(0xFF0A1022).withValues(alpha: 0.94));
    final now = art ? null : w.pane;
    if (!paper) {
      // the light of the good ones spills past their lead, but under the other
      // panes: none of it shows through a missed one
      for (final (i, p) in RoseShapes.panes.indexed) {
        final l = w.lights[i];
        if (l == null || l < RoseWindow.right) continue;
        final k = !art && i == w.last ? (w.since / 0.5).clamp(0.0, 1.0) : 1.0;
        canvas.drawPath(
            p.path,
            Paint()
              ..color = jewel(i).withValues(alpha: 0.7 * k)
              ..maskFilter = MaskFilter.blur(BlurStyle.normal, 0.035 + 0.03 * dawn));
      }
    }
    for (final (i, p) in RoseShapes.panes.indexed) {
      final light = w.lights[i];
      // the one just finished changes from what it was
      final fresh = !art && i == w.last ? (w.since / 0.5).clamp(0.0, 1.0) : 1.0;
      if (fresh < 1) _glass(canvas, p, i, w.lastWas > 0 ? w.lastWas : null);
      _glass(canvas, p, i, light, k: Curves.easeOut.transform(fresh));
      canvas.drawPath(
          p.path,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 0.013
            ..strokeJoin = StrokeJoin.round
            ..color = lead);
      canvas.drawPath(
          p.path,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 0.0045
            ..strokeJoin = StrokeJoin.round
            ..color = edge.withValues(alpha: i == now ? 0.85 : 0.35));
    }
    _tracery(canvas, edge, lead, dawn);
    if (now != null && w.part != null) _breath(canvas, now);
    if (!art) {
      _twinkle(canvas);
      final last = w.last;
      if (last != null && w.since < shine && w.lights[last]! >= RoseWindow.right) _reward(canvas, last);
    }
    canvas.restore();
  }

  /// How a pane is told from the others at a glance: not breathed yet, dark;
  /// missed, flat dull grey; nearly, coloured but flat; right, deep and shining.
  void _glass(Canvas canvas, RosePane p, int i, double? light, {double k = 1}) {
    final c = jewel(i);
    if (light == null) {
      canvas.drawPath(p.path, Paint()..color = c.withValues(alpha: (paper ? 0.07 : 0.06) * k));
      return;
    }
    if (light < RoseWindow.pale) {
      // solid and flat: no light comes through it, even with the sun behind
      canvas.drawPath(p.path, Paint()..color = (paper ? const Color(0xFF9A9C9F) : const Color(0xFF2B2E35)).withValues(alpha: k));
      return;
    }
    if (light < RoseWindow.right) {
      // nearly: its colour, but no light through it
      canvas.drawPath(p.path, Paint()..color = Color.lerp(c, paper ? const Color(0xFFE9E4D8) : const Color(0xFF1A2238), paper ? 0.45 : 0.5)!.withValues(alpha: 0.95 * k));
      return;
    }
    canvas.drawPath(
        p.path,
        Paint()
          ..shader = ui.Gradient.radial(p.middle, p.reach * 1.15, [
            Color.lerp(c, const Color(0xFFFFFFFF), 0.75)!.withValues(alpha: k),
            Color.lerp(c, const Color(0xFFFFFFFF), 0.12)!.withValues(alpha: k),
            Color.lerp(c, const Color(0xFF060A18), paper ? 0.05 : 0.15)!.withValues(alpha: k),
          ], const [0, 0.55, 1]));
  }

  /// How long the reward for a pane breathed right goes on, in seconds.
  static const shine = 2.4;

  static void _star(Canvas canvas, Offset at, double size, Color c, [double turn = 0]) {
    final path = Path();
    for (var i = 0; i < 8; i++) {
      final v = at + Offset.fromDirection(turn + i * math.pi / 4, i.isEven ? size : size * 0.16);
      i == 0 ? path.moveTo(v.dx, v.dy) : path.lineTo(v.dx, v.dy);
    }
    canvas.drawCircle(at, size * 0.8, Paint()..shader = ui.Gradient.radial(at, size * 0.8, [c.withValues(alpha: c.a * 0.5), c.withValues(alpha: 0)]));
    canvas.drawPath(path..close(), Paint()..color = c);
  }

  // a pane breathed right: it flares, a ring of light goes out from it, a gleam
  // crosses the glass, and sparkles fly; a perfect one throws more
  void _reward(Canvas canvas, int i) {
    final p = RoseShapes.panes[i], t = w.since, c = jewel(i), perfect = w.lights[i]! >= 0.95, r = math.Random(i * 97 + 3);
    double fade(double from, double to) => 1 - ((t - from) / (to - from)).clamp(0.0, 1.0);
    final flare = fade(0.1, 0.9);
    if (flare > 0) {
      canvas.drawPath(p.path, Paint()..color = Color.fromRGBO(255, 255, 255, 0.85 * flare));
      canvas.drawCircle(p.middle, p.reach * 2.4, Paint()
        ..shader = ui.Gradient.radial(p.middle, p.reach * 2.4, [
          Color.lerp(c, const Color(0xFFFFFFFF), 0.4)!.withValues(alpha: 0.6 * flare),
          c.withValues(alpha: 0),
        ]));
    }
    final ring = (t / 1.1).clamp(0.0, 1.0);
    if (ring < 1) {
      canvas.drawCircle(p.middle, p.reach * (0.5 + 2.6 * Curves.easeOut.transform(ring)),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 0.022 * (1 - ring)
            ..color = Color.lerp(c, const Color(0xFFFFFFFF), paper ? 0 : 0.6)!.withValues(alpha: 0.8 * (1 - ring)));
    }
    final gleam = (t - 0.5) / 0.9;
    if (gleam > 0 && gleam < 1) {
      canvas.save();
      canvas.clipPath(p.path);
      final box = p.path.getBounds().inflate(0.08), at = Offset.lerp(box.topLeft, box.bottomRight, gleam)!, half = p.reach * 0.3;
      final way = Offset.fromDirection(math.atan2(box.height, box.width), half);
      canvas.drawRect(box, Paint()..shader = ui.Gradient.linear(at - way, at + way, const [Color(0x00FFFFFF), Color(0xD9FFFFFF), Color(0x00FFFFFF)], const [0, 0.5, 1]));
      canvas.restore();
    }
    for (var n = 0; n < (perfect ? 22 : 13); n++) {
      final way = r.nextDouble() * 2 * math.pi, far = 0.12 + 0.3 * r.nextDouble(), size = 0.02 + 0.035 * r.nextDouble(), born = 0.25 * r.nextDouble(), life = 1.2 + 0.9 * r.nextDouble();
      final k = (t - born) / life;
      if (k <= 0 || k >= 1) continue;
      final at = p.middle + Offset.fromDirection(way, far * Curves.easeOutCubic.transform(k)) + Offset(0, 0.05 * k * k);
      _star(canvas, at, size * math.sin(math.pi * math.sqrt(k)), (paper ? c : Color.lerp(c, const Color(0xFFFFFFFF), n % 3 == 0 ? 0.5 : 0.92)!).withValues(alpha: 1 - k * k), k * 1.2);
    }
  }

  // the panes breathed right go on glinting, one here and one there
  void _twinkle(Canvas canvas) {
    for (final (i, p) in RoseShapes.panes.indexed) {
      final l = w.lights[i];
      if (l == null || l < RoseWindow.right || (i == w.last && w.since < shine)) continue;
      final turn = time / 5.2 + i * 0.618, k = (turn % 1) / 0.22;
      if (k >= 1) continue;
      final at = p.middle + Offset.fromDirection(turn.floor() * 2.4 + i, p.reach * 0.45);
      _star(canvas, at, 0.045 * math.sin(math.pi * k), Colors.white.withValues(alpha: 0.95), 0.2);
    }
  }

  // the middle, the ring round it all, and a small round light between each
  // pair of the outer panes that are both well lit
  void _tracery(Canvas canvas, Color edge, Color lead, double dawn) {
    Paint line(double wide, Color c) => Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = wide
      ..color = c;
    final all = w.score / 100;
    canvas.drawCircle(Offset.zero, 0.125,
        Paint()..shader = ui.Gradient.radial(Offset.zero, 0.125, [
              Color.lerp(const Color(0xFFFFE9B0), const Color(0xFFFFFFFF), dawn)!.withValues(alpha: 0.12 + 0.85 * all),
              const Color(0xFFFFB42E).withValues(alpha: 0.06 + 0.7 * all),
            ]));
    for (final r in const [0.125, 0.985]) {
      canvas.drawCircle(Offset.zero, r, line(0.016, lead));
      canvas.drawCircle(Offset.zero, r, line(0.005, edge.withValues(alpha: 0.6)));
    }
    final n = RoseWindow.rings.last, first = RoseWindow.total - n;
    for (var i = 0; i < n; i++) {
      final a = 2 * math.pi * (i - 0.5) / n - math.pi / 2, at = Offset(math.cos(a), math.sin(a)) * 0.93;
      final both = math.min(w.lights[first + i] ?? 0, w.lights[first + (i + n - 1) % n] ?? 0);
      final on = ((both - RoseWindow.pale) / 0.3).clamp(0.0, 1.0);
      canvas.drawCircle(at, 0.032, Paint()..color = const Color(0xFFFFD873).withValues(alpha: 0.06 + 0.9 * on));
      canvas.drawCircle(at, 0.032, line(0.005, edge.withValues(alpha: 0.5)));
    }
  }

  // the breath under way, drawn round its pane: each side as long as it was
  // breathed, short of the corner or past it
  void _breath(Canvas canvas, int i) {
    final p = RoseShapes.panes[i], asks = w.asks(i), sides = p.sides(asks);
    const gold = Color(0xFFFFE9B8);
    final light = paper ? const Color(0xFF2B6FAE) : gold;
    var asked = 0.0, done = 0.0;
    for (var s = 0; s < 4; s++) {
      asked += asks[s];
      done += math.min(asks[s], w.shown[s]);
    }
    canvas.drawPath(p.path, Paint()..color = jewel(i).withValues(alpha: 0.05 + 0.35 * done / asked));
    Offset? tip;
    for (var s = 0; s < 4; s++) {
      if (asks[s] <= 0 || w.shown[s] <= 0.02) continue;
      final pts = RosePane.along(sides[s], w.shown[s] / asks[s]);
      if (pts.length < 2) continue;
      final path = Path()..addPolygon(pts, false);
      for (final (wide, a) in const [(0.04, 0.22), (0.016, 1.0)]) {
        canvas.drawPath(
            path,
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = wide
              ..strokeCap = StrokeCap.round
              ..strokeJoin = StrokeJoin.round
              ..color = light.withValues(alpha: a));
      }
      tip = pts.last;
    }
    if (tip != null) {
      canvas.drawCircle(tip, 0.075, Paint()..shader = ui.Gradient.radial(tip, 0.075, [light.withValues(alpha: 0.85), light.withValues(alpha: 0)]));
      canvas.drawCircle(tip, 0.017, Paint()..color = paper ? light : const Color(0xFFFFFFFF));
    }
  }

  // the sun up behind it: a glow, and long soft shafts turning slowly, each the
  // colour of the glass it comes through
  void _sun(Canvas canvas, double r, double dawn) {
    final far = r * 2.1, glory = dawn * (0.3 + 0.7 * w.score / 100);
    canvas.drawCircle(Offset.zero, far,
        Paint()
          ..blendMode = paper ? BlendMode.srcOver : BlendMode.plus
          ..shader = ui.Gradient.radial(
              Offset.zero, far, [const Color(0xFFFFD27A).withValues(alpha: (paper ? 0.4 : 0.6) * glory), const Color(0x00FFD27A)]));
    final n = RoseWindow.rings.last, first = RoseWindow.total - n;
    for (var i = 0; i < n * 2; i++) {
      // (each through its own pane: a missed one lets none out)
      final l = w.lights[first + i ~/ 2] ?? 0, through = l >= RoseWindow.right ? 1.0 : l >= RoseWindow.pale ? 0.35 : 0.0;
      if (through == 0) continue;
      final a = 2 * math.pi * (i ~/ 2 + (i.isEven ? -0.22 : 0.22)) / n - math.pi / 2 + 0.05 * math.sin(time * 0.3 + i), wide = 0.1 + 0.05 * math.sin(time * 0.7 + i * 1.9), c = jewel(first + i ~/ 2);
      canvas.drawPath(
          Path()..addPolygon([Offset.zero, Offset.fromDirection(a - wide, far), Offset.fromDirection(a + wide, far)], true),
          Paint()
            ..maskFilter = MaskFilter.blur(BlurStyle.normal, r * 0.05)
            ..blendMode = paper ? BlendMode.srcOver : BlendMode.plus
            ..shader = ui.Gradient.radial(Offset.zero, far, [
              Color.lerp(c, const Color(0xFFFFF3D0), 0.45)!.withValues(alpha: (paper ? 0.3 : 0.45) * through * glory * (0.55 + 0.45 * math.sin(time * 0.5 + i * 2.4))),
              c.withValues(alpha: 0),
            ], const [0.35, 1]));
    }
  }

  @override
  bool shouldRepaint(RosePainter old) => true;
}
