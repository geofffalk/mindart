import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';

/// Breath Canvas: pictures made of nothing but breaths. One breath is one
/// mark. What the glasses measure well makes it: how long the breath in was,
/// how long the breath out, and when each turned (never how hard).
///
///  * the breath in grows the mark; its length is the mark's size
///  * the breath out colours it; its length is the colour, from pale gold
///    for a short one through green and blue to deep violet for a long
///  * even breaths one after another add a fine gold line
class BreathMark {
  final double inFor, outFor;
  /// About as long as the last breath, both ways.
  final bool even;
  final double? _long;
  const BreathMark(this.inFor, this.outFor, {this.even = false, double? long}) : _long = long;

  /// How long the breath out really was, for its colour. (With fine control
  /// [inFor] and [outFor] are how much air moved, in seconds of a usual
  /// breath: a strong breath draws faster and further.)
  double get long => _long ?? outFor;

  /// 0..1: most of the way for a usual breath, and all of it only for a long
  /// one.
  double get size => 1 - math.exp(-math.max(0.4, inFor) / 3.1);
}

/// The colour of a breath out [seconds] long: a short one a faint rose. (Never
/// a strong red, which read as blood; and a breath begins in the colour of the
/// one before, so none flares up as it turns: user, 28 Dec 2026.)
/// [glass]: a truer red, for a pane with light behind it.
/// [at]: the seconds each colour comes at, rose, yellow, lime, green, teal,
/// blue, violet.
Color breathColour(double seconds, {required bool paper, bool glass = false, List<double> at = const [1.6, 2.2, 2.7, 3.2, 3.9, 5.0, 7.0]}) {
  const dark = [Color(0xFFE9A79C), Color(0xFFF7DE9A), Color(0xFFD3E48E), Color(0xFF8FE0A0), Color(0xFF5ED6C4), Color(0xFF4FB4FF), Color(0xFF9B7BFF)];
  const light = [Color(0xFFC79085), Color(0xFFA98A2C), Color(0xFF7F9433), Color(0xFF47915A), Color(0xFF26858A), Color(0xFF2B6FAE), Color(0xFF5B45A8)];
  final c = [...(paper ? light : dark)];
  if (glass) c[0] = paper ? const Color(0xFFC4675B) : const Color(0xFFE2776A);
  if (seconds <= at.first) return c.first;
  for (var i = 1; i < at.length; i++) {
    if (seconds <= at[i]) return Color.lerp(c[i - 1], c[i], (seconds - at[i - 1]) / (at[i] - at[i - 1]))!;
  }
  return c.last;
}

enum CanvasStyle {
  bloom('Mandala', 'Petals open round a centre'),
  river('River', 'One line that never stops, winding with each breath'),
  garden('Garden', 'Stems, leaves and flowers grow up the page'),
  rings('Ripples', 'Rings spread and cross, like rain on water'),
  glass('Stained Glass', 'Fill a shape, pane by pane');

  final String label, words;
  const CanvasStyle(this.label, this.words);
}

enum GlassShape {
  moon('Moon'),
  leaf('Leaf'),
  butterfly('Butterfly'),
  heart('Heart'),
  whale('Whale');

  final String label;
  const GlassShape(this.label);

  /// In a square of side 1.
  Path get path {
    final p = Path();
    switch (this) {
      case GlassShape.moon:
        return Path.combine(PathOperation.difference, p..addOval(const Rect.fromLTRB(0.08, 0.06, 0.96, 0.94)),
            Path()..addOval(const Rect.fromLTRB(0.4, -0.02, 1.16, 0.74)));
      case GlassShape.leaf:
        return p
          ..moveTo(0.1, 0.92)
          ..cubicTo(-0.05, 0.4, 0.35, 0.05, 0.94, 0.06)
          ..cubicTo(0.97, 0.62, 0.62, 1.02, 0.1, 0.92)
          ..close();
      case GlassShape.butterfly:
        for (final s in const [1.0, -1.0]) {
          double x(double v) => 0.5 + s * v;
          p.addPath(
              Path()
                ..moveTo(x(0.015), 0.42)
                ..cubicTo(x(0.1), 0.06, x(0.46), -0.02, x(0.49), 0.22)
                ..cubicTo(x(0.5), 0.42, x(0.32), 0.52, x(0.13), 0.54)
                ..cubicTo(x(0.36), 0.56, x(0.44), 0.76, x(0.33), 0.9)
                ..cubicTo(x(0.2), 1.0, x(0.06), 0.82, x(0.015), 0.62)
                ..close(),
              Offset.zero);
        }
        return p;
      case GlassShape.heart:
        return p
          ..moveTo(0.5, 0.95)
          ..cubicTo(-0.18, 0.5, 0.02, 0.04, 0.29, 0.07)
          ..cubicTo(0.4, 0.08, 0.47, 0.16, 0.5, 0.25)
          ..cubicTo(0.53, 0.16, 0.6, 0.08, 0.71, 0.07)
          ..cubicTo(0.98, 0.04, 1.18, 0.5, 0.5, 0.95)
          ..close();
      case GlassShape.whale:
        return p
          ..moveTo(0.02, 0.58)
          ..cubicTo(0.03, 0.3, 0.32, 0.22, 0.52, 0.34)
          ..cubicTo(0.68, 0.44, 0.76, 0.5, 0.84, 0.42)
          ..cubicTo(0.78, 0.34, 0.74, 0.24, 0.8, 0.18)
          ..cubicTo(0.86, 0.22, 0.89, 0.26, 0.9, 0.31)
          ..cubicTo(0.92, 0.25, 0.95, 0.21, 0.99, 0.2)
          ..cubicTo(1.0, 0.32, 0.95, 0.4, 0.9, 0.45)
          ..cubicTo(0.88, 0.68, 0.66, 0.84, 0.4, 0.82)
          ..cubicTo(0.18, 0.82, 0.02, 0.76, 0.02, 0.58)
          ..close();
    }
  }
}

/// A picture in the making: the finished marks and the breath under way.
class BreathCanvas {
  BreathCanvas({this.style = CanvasStyle.bloom, this.shape = GlassShape.butterfly});
  CanvasStyle style;
  GlassShape shape;
  final List<BreathMark> marks = [];

  bool? _was;
  double _t = 0;
  double? _in; // the breath in just finished (null: none yet)
  double _long = 0;

  /// The breath under way, for its colour. The breath in takes the colour of
  /// the one before; the breath out glides from there onto its own, and goes
  /// on through the colours for as long as it lasts, short breath or long. What
  /// it shows as it ends is what the mark keeps: nothing jumps after (user, 28
  /// Dec 2026: "the colors don't always cycle on exhale", "the final color just
  /// suddenly appears after start of next inhale").
  double get long {
    final before = marks.isEmpty ? 3.0 : marks.last.long;
    if (_was != false) return before;
    final k = (_long / 1.1).clamp(0.0, 1.0), ease = k * k * (3 - 2 * k);
    return before + (_long - before) * ease;
  }

  /// The red end is only ever a blush: every breath out passes through it as it
  /// begins, and a strong one there looked like blood.
  static double blush(double long) => 0.3 + 0.7 * ((long - 1.5) / 1.3).clamp(0.0, 1.0);

  /// How far the breath under way has coloured its mark, 0 to 1.
  double get filled => _was == false && _in != null ? 1 - math.exp(-_long / 1.4) : 0;

  /// The last mark's, which goes on from there to the full, gently.
  double get lastFilled => _lastFilled + (1 - _lastFilled) * (_since / 1.5).clamp(0.0, 1.0);
  double _lastFilled = 1, _since = 9;

  bool get breathing => _was != null;

  /// The breath under way: seconds in so far (or in all) and seconds out so
  /// far; null before the first breath in.
  (double, double)? get now => _was == null ? null : (_was! ? (_t, 0) : (_in == null ? null : (_in!, _t)));

  static const glassPanes = 24;
  bool get full => switch (style) {
        CanvasStyle.glass => marks.length >= glassPanes,
        CanvasStyle.bloom => marks.length >= 72,
        CanvasStyle.river => marks.length >= 90,
        CanvasStyle.garden => marks.length >= 48,
        CanvasStyle.rings => marks.length >= 60,
      };

  /// Moves on; true when a breath has just been finished.
  /// [pace]: how fast the air moves beside a usual breath (fine control):
  /// the mark grows as fast, and waits when it's still. Null: by the clock.
  bool tick(double dt, bool? breathingIn, {double? pace}) {
    _since += dt;
    if (breathingIn == null || full) return false;
    final was = _was;
    if (was == breathingIn) {
      _t += dt * (pace ?? 1);
      if ((pace ?? 1) > 0.08) _long += dt;
      return false;
    }
    var finished = false;
    if (was != null) {
      if (was) {
        _in = _t;
      } else if (_in != null && _t > 0.5 && _in! > 0.5) {
        final last = marks.isEmpty ? null : marks.last, shown = long;
        _lastFilled = filled;
        _since = 0;
        marks.add(BreathMark(_in!, _t,
            // (within what the glasses can tell apart, and a little)
            even: last != null && (last.inFor - _in!).abs() < 0.6 && (last.outFor - _t).abs() < 0.6,
            long: shown));
        finished = true;
      }
    }
    _was = breathingIn;
    _t = _long = 0;
    return finished;
  }

  void undo() {
    if (marks.isNotEmpty) marks.removeLast();
  }

  void clear() => marks.clear();
}

/// Draws a [BreathCanvas]; the breath under way last, growing as it goes.
class CanvasPainter extends CustomPainter {
  final BreathCanvas c;
  final bool paper;
  final double time;
  /// Only the finished picture (to complete with the drawing tools).
  final bool art;
  const CanvasPainter(this.c, {required this.paper, this.time = 0, this.art = false});

  Color _colour(double out) => breathColour(out, paper: paper);
  Color get _gold => paper ? const Color(0xFFB07A1C) : const Color(0xFFFFE3A0);
  Color get _line => paper ? const Color(0xFF243B58) : const Color(0xFFEAF4FF);
  BlendMode get _mix => paper ? BlendMode.multiply : BlendMode.screen;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.shortestSide;
    canvas.save();
    canvas.translate((size.width - s) / 2, (size.height - s) / 2);
    canvas.scale(s);
    // (every style draws in a square of side 1)
    final live = art || c.full ? null : c.now;
    final all = [
      for (final (i, m) in c.marks.indexed) (m, i == c.marks.length - 1 && !art ? c.lastFilled : 1.0),
      // the breath under way: grown by the breath in, coloured by the out
      if (live != null) (BreathMark(live.$1, math.max(live.$2, 0.01), long: c.long), c.filled),
    ];
    switch (c.style) {
      case CanvasStyle.bloom:
        _bloom(canvas, all);
      case CanvasStyle.river:
        _river(canvas, all);
      case CanvasStyle.garden:
        _garden(canvas, all);
      case CanvasStyle.rings:
        _rings(canvas, all);
      case CanvasStyle.glass:
        _glass(canvas, all);
    }
    canvas.restore();
  }

  Paint _stroke(Color colour, double width) => Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = width
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round
    ..color = colour;

  // Petals: each breath lays one petal, repeated six times round; twelve
  // breaths go round once, then the next ring sits further out and between.
  void _bloom(Canvas canvas, List<(BreathMark, double)> all) {
    const around = 6, turn = 12;
    canvas.save();
    canvas.translate(0.5, 0.5);
    // the outer rings first, so the heart of the flower stays on top
    for (var i = all.length - 1; i >= 0; i--) {
      final (m, k) = all[i];
      final ring = i ~/ turn, step = i % turn;
      // (a long breath in reaches the edge of the page)
      final from = 0.02 + ring * 0.05, long = 0.03 + (0.5 - from) * m.size;
      final wide = (0.035 + 0.08 * (m.outFor / 8).clamp(0.1, 1.0)) * (0.5 + 0.8 * m.size);
      final colour = _colour(m.long);
      for (var a = 0; a < around; a++) {
        canvas.save();
        canvas.rotate(2 * math.pi * (a / around + step / (around * turn) + ring * 0.5 / (around * turn)) + ring * 0.2);
        final petal = Path()
          ..moveTo(0, -from)
          ..cubicTo(wide, -from - long * 0.35, wide * 0.8, -from - long * 0.85, 0, -from - long)
          ..cubicTo(-wide * 0.8, -from - long * 0.85, -wide, -from - long * 0.35, 0, -from)
          ..close();
        if (k > 0) {
          canvas.drawPath(
              petal,
              Paint()
                ..blendMode = _mix
                ..shader = ui.Gradient.linear(Offset(0, -from), Offset(0, -from - long),
                    [colour.withValues(alpha: 0.05 * k), colour.withValues(alpha: 0.3 * k)]));
        }
        canvas.drawPath(petal, _stroke(colour.withValues(alpha: 0.8), 0.0022));
        if (m.even) canvas.drawLine(Offset(0, -from - long * 0.2), Offset(0, -from - long * 0.8), _stroke(_gold.withValues(alpha: 0.9), 0.0018));
        canvas.restore();
      }
    }
    canvas.restore();
  }

  // One line: bending one way on the breath in and the other on the breath
  // out, further round the longer each is, and turned back softly at the
  // edges of the page. Its colour is each breath out's; its width swells.
  void _river(Canvas canvas, List<(BreathMark, double)> all) {
    var at = const Offset(0.5, 0.5), way = -0.6;
    const step = 0.0095;
    for (final (i, (m, k)) in all.indexed) {
      final colour = _colour(m.long);
      void run(double seconds, double bend, double width, Color colour) {
        final n = (seconds * 7).round();
        final pts = <Offset>[at];
        for (var j = 0; j < n; j++) {
          way += bend * (1 + 0.5 * math.sin(i * 1.3));
          final to = const Offset(0.5, 0.5) - at;
          if (to.distance > 0.34) {
            // near the edge: steered home, more the further out
            final home = math.atan2(to.dy, to.dx);
            var off = (home - way) % (2 * math.pi);
            if (off > math.pi) off -= 2 * math.pi;
            way += off * 0.14 * ((to.distance - 0.34) / 0.12).clamp(0.0, 1.0);
          }
          at += Offset(math.cos(way), math.sin(way)) * step;
          pts.add(at);
        }
        if (pts.length < 2) return;
        final path = Path()..addPolygon(pts, false);
        canvas.drawPath(path, _stroke(colour.withValues(alpha: 0.22), width * 2.8)..blendMode = _mix);
        canvas.drawPath(path, _stroke(colour.withValues(alpha: 0.9), width));
        if (m.even) canvas.drawPath(path, _stroke(_gold.withValues(alpha: 0.9), 0.0016));
      }

      run(m.inFor, 0.05, 0.004 + 0.009 * m.size, Color.lerp(_line, colour, 0.55)!);
      if (k > 0) run(m.outFor, -0.065, 0.015, colour);
    }
    if (!art && all.isNotEmpty) canvas.drawCircle(at, 0.009, Paint()..color = _line);
  }

  // A garden from the foot of the page: a breath in grows a stem as tall as
  // it is long; the breath out opens its flower, or its leaves.
  void _garden(Canvas canvas, List<(BreathMark, double)> all) {
    final rnd = math.Random(7);
    final green = paper ? const Color(0xFF3F7A5A) : const Color(0xFF6FD6A4);
    for (final (i, (m, k)) in all.indexed) {
      // spread across by the golden ratio: never bunched, never in a row
      final x = 0.06 + 0.88 * ((i * 0.6180339) % 1.0);
      final row = (i ~/ 12) * 0.045;
      final lean = (rnd.nextDouble() - 0.5) * 0.14, sway = art ? 0.0 : 0.004 * math.sin(time * 0.8 + i);
      final foot = Offset(x, 0.98 - row);
      final high = 0.08 + 0.95 * m.size * (1 - row);
      final top = foot + Offset(lean + sway, -high);
      final mid = foot + Offset(-lean * 0.4, -high * 0.55);
      canvas.drawPath(
          Path()
            ..moveTo(foot.dx, foot.dy)
            ..quadraticBezierTo(mid.dx, mid.dy, top.dx, top.dy),
          _stroke(green.withValues(alpha: 0.85), 0.0042));
      for (final (h, side) in const [(0.35, 1.0), (0.55, -1.0)]) {
        final at = Offset.lerp(Offset.lerp(foot, mid, h)!, Offset.lerp(mid, top, h)!, h)!;
        final leaf = 0.03 + 0.09 * m.size;
        final p = Path()
          ..moveTo(at.dx, at.dy)
          ..quadraticBezierTo(at.dx + side * leaf * 0.5, at.dy - leaf * 0.9, at.dx + side * leaf * 1.3, at.dy - leaf * 0.7)
          ..quadraticBezierTo(at.dx + side * leaf * 0.8, at.dy + leaf * 0.1, at.dx, at.dy);
        canvas.drawPath(p, Paint()..color = green.withValues(alpha: 0.5));
      }
      if (k <= 0) {
        canvas.drawCircle(top, 0.008, Paint()..color = green);
        continue;
      }
      final colour = _colour(m.long);
      final open = (0.04 + 0.12 * (m.outFor / 8).clamp(0.1, 1.0)) * k;
      final petals = 5 + i % 4;
      for (var a = 0; a < petals; a++) {
        final w = 2 * math.pi * a / petals + i;
        final tip = top + Offset(math.cos(w), math.sin(w)) * open * 0.62;
        canvas.drawCircle(tip, open * 0.5, Paint()
          ..color = colour.withValues(alpha: 0.55));
        canvas.drawCircle(tip, open * 0.5, _stroke(colour.withValues(alpha: 0.7), 0.0014));
      }
      canvas.drawCircle(top, open * 0.28, Paint()..color = m.even ? _gold : _line.withValues(alpha: 0.85));
    }
  }

  // Rain on water: each breath one drop, its rings as wide as the breath in
  // and as many as the breath out was long.
  void _rings(Canvas canvas, List<(BreathMark, double)> all) {
    for (final (i, (m, k)) in all.indexed) {
      // a sunflower's spacing fills the page evenly from the middle out
      final a = i * 2.399963, d = 0.045 * math.sqrt(i + 0.4);
      final at = Offset(0.5 + d * math.cos(a), 0.5 + d * math.sin(a));
      final wide = 0.04 + 0.48 * m.size;
      final colour = _colour(m.long);
      if (k > 0) {
        canvas.drawCircle(
            at,
            wide,
            Paint()
              ..blendMode = _mix
              ..shader = ui.Gradient.radial(at, wide, [colour.withValues(alpha: 0.32 * k), colour.withValues(alpha: 0.02)]));
      }
      final n = 1 + (m.outFor * 0.9).round().clamp(0, 8);
      for (var r = 0; r < n; r++) {
        canvas.drawCircle(at, wide * (1 - r / (n + 0.5)),
            _stroke(colour.withValues(alpha: 0.75 - 0.05 * r), r == 0 ? 0.0032 : 0.0018));
      }
      if (m.even) canvas.drawCircle(at, wide * 1.04, _stroke(_gold.withValues(alpha: 0.85), 0.0015));
    }
  }

  // Panes: the shape cut up round scattered points, filled from the middle
  // out, one breath each.
  static final _panes = <GlassShape, List<Path>>{};
  static List<Path> panes(GlassShape shape) => _panes.putIfAbsent(shape, () {
        final outline = shape.path;
        final rnd = math.Random(shape.index + 3);
        // points spread inside it: each the best of a few tries, furthest
        // from the others
        final pts = <Offset>[];
        while (pts.length < BreathCanvas.glassPanes) {
          Offset? best;
          var far = -1.0;
          for (var i = 0; i < 40; i++) {
            final p = Offset(rnd.nextDouble(), rnd.nextDouble());
            if (!outline.contains(p)) continue;
            var near = 9.0;
            for (final q in pts) {
              near = math.min(near, (p - q).distance);
            }
            if (near > far) {
              far = near;
              best = p;
            }
          }
          if (best != null) pts.add(best);
        }
        pts.sort((a, b) => (a - const Offset(0.5, 0.5)).distance.compareTo((b - const Offset(0.5, 0.5)).distance));
        return [
          for (final p in pts)
            () {
              // the part of the page nearer this point than any other
              var cell = const [Offset(-0.1, -0.1), Offset(1.1, -0.1), Offset(1.1, 1.1), Offset(-0.1, 1.1)];
              for (final q in pts) {
                if (q == p) continue;
                final mid = (p + q) / 2, n = q - p;
                double side(Offset v) => (v.dx - mid.dx) * n.dx + (v.dy - mid.dy) * n.dy;
                final cut = <Offset>[];
                for (var i = 0; i < cell.length; i++) {
                  final a = cell[i], b = cell[(i + 1) % cell.length];
                  final sa = side(a), sb = side(b);
                  if (sa <= 0) cut.add(a);
                  if (sa * sb < 0) cut.add(Offset.lerp(a, b, sa / (sa - sb))!);
                }
                cell = cut;
              }
              return Path.combine(PathOperation.intersect, Path()..addPolygon(cell, true), outline);
            }(),
        ];
      });

  void _glass(Canvas canvas, List<(BreathMark, double)> all) {
    // (a little room round the shape)
    canvas.translate(0.05, 0.05);
    canvas.scale(0.9);
    final list = panes(c.shape);
    for (final (i, pane) in list.indexed) {
      final (BreathMark, double)? here = i < all.length ? all[i] : null;
      if (here != null) {
        final (m, k) = here;
        final colour = breathColour(m.long, paper: paper, glass: true);
        final b = pane.getBounds();
        // lit from within: brighter the longer the breath in
        final r = math.max(b.width, b.height) * (0.55 + 0.35 * m.size);
        canvas.save();
        canvas.clipPath(pane);
        // (it fills out from the middle for as long as the breath comes in)
        if (k < 1) {
          final grown = b.longestSide * 0.75 * (0.08 + 1.1 * m.size);
          canvas.clipPath(Path()..addOval(Rect.fromCircle(center: b.center, radius: grown + b.longestSide * k)));
        }
        // (the pane fills in its own colour, faint on the way in, deeper out)
        final faint = 0.12 + 0.2 * m.size, fill = colour.withValues(alpha: (faint + (1 - faint) * k) * BreathCanvas.blush(m.long));
        canvas.drawRect(
            b,
            Paint()
              ..shader = ui.Gradient.radial(b.center, r, [
                Color.lerp(fill, paper ? const Color(0xFFFFFDF8) : const Color(0xFFFFFFFF), 0.4 * m.size)!,
                fill,
                Color.lerp(fill, const Color(0xFF10182C), paper ? 0.18 : 0.4)!,
              ], const [0, 0.5, 1]));
        canvas.restore();
      }
      final next = !art && i == all.length - 1;
      canvas.drawPath(pane, _stroke(_line.withValues(alpha: here == null ? 0.22 : 0.85), next ? 0.006 : 0.004));
      if (here != null && here.$1.even) canvas.drawPath(pane, _stroke(_gold.withValues(alpha: 0.95), 0.0022));
    }
  }

  @override
  bool shouldRepaint(CanvasPainter old) => true;
}
