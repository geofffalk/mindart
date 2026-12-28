import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../games/breath_way.dart';

/// Rose Window: a round window lit from the middle outwards, one breath a pane.
/// Each ring is a way of breathing, and the light a pane takes is how well its
/// breath followed it: deep and clear, or pale, never broken. After the last
/// ring the pale ones may be breathed once more (user, 28 Dec 2026).
class RoseWindow {
  RoseWindow(this.level) : lights = List.filled(total, null);

  /// Its three ways of breathing, one a ring, each a little longer than the
  /// level before.
  final JourneyLevel level;

  /// Panes in each ring, from the middle out.
  static const rings = [4, 6, 8];
  static int get total => rings.fold(0, (a, b) => a + b);

  /// A pane lit no more than this is pale, and comes round again.
  static const pale = 0.6;

  /// How much light each pane has, 0 to 1; null: not breathed yet.
  final List<double?> lights;

  static int ringOf(int pane) {
    var p = pane;
    for (final (i, n) in rings.indexed) {
      if (p < n) return i;
      p -= n;
    }
    return rings.length - 1;
  }

  /// The breath a pane asks for: seconds in, held, out, held.
  List<double> asks(int pane) => level.stages[ringOf(pane)].$2;
  String nameOf(int pane) => level.stages[ringOf(pane)].$1;

  late List<int> _order = [for (var i = 0; i < total; i++) i];
  int _next = 0;

  /// The pale ones are being breathed again.
  bool again = false;
  bool get finished => _next >= _order.length;

  /// The pane being breathed (or to be), null once all is done.
  int? get pane => finished ? null : _order[_next];

  /// The one after it.
  int? get coming => _next + 1 < _order.length ? _order[_next + 1] : null;

  /// Panes still to breathe in this round.
  int get toGo => _order.length - _next;

  int get score => (100 * lights.fold<double>(0, (a, l) => a + (l ?? 0)) / total).round();
  int get lit => lights.where((l) => l != null).length;

  // ---- the breath under way
  /// Seconds in, held, out and held so far; and which of them it is in now
  /// (null: not begun).
  final List<double> got = [0, 0, 0, 0];
  int? part;
  double _now = 0, _from = 0;
  bool _holdsKnown = true;

  /// As [got], but gliding: a hold is told a little after the breath stopped,
  /// and is put right softly.
  final List<double> shown = [0, 0, 0, 0];

  /// The pane last finished, its light before, and seconds since.
  int? last;
  double lastWas = 0, since = 9;

  /// The whole window done: the sun comes up behind it, 0 to 1.
  double dawn = 0;

  /// How well [got] followed [asks], 0 to 1. Nobody is marked down for a tenth.
  static double lightOf(List<double> got, List<double> asks, {bool holdsKnown = true}) {
    double near(double g, double a, {double over = 1}) {
      final off = (g - a) / a;
      return math.max(0.0, 1 - math.max(0.0, (off > 0 ? off * over : -off) - 0.1) / 0.6);
    }

    if (!holdsKnown) {
      // (only the turns can be told: each breath with its hold)
      return (near(got[0] + got[1], asks[0] + asks[1]) + near(got[2] + got[3], asks[2] + asks[3], over: 0.6)) / 2;
    }
    var sum = 0.0, n = 0, idle = 0.0;
    for (var i = 0; i < 4; i++) {
      if (asks[i] > 0) {
        // (a breath out longer than asked is half as far out)
        sum += near(got[i], asks[i], over: i == 2 ? 0.5 : 1);
        n++;
      } else {
        // (a breath may rest a moment where no hold is asked for)
        idle += math.max(0.0, got[i] - 1.3) / 5;
      }
    }
    return (sum / n - idle).clamp(0.0, 1.0);
  }

  void _clear() {
    part = null;
    got.fillRange(0, 4, 0);
    shown.fillRange(0, 4, 0);
  }

  /// Moves on; returns the pane just finished, if one was. [held], and [since]
  /// how long this breath or hold has gone on: the glasses' own gates; [fine]
  /// false: only the breath's direction is known.
  int? tick(double dt, bool? breathingIn, {bool held = false, double since = 0, bool fine = true}) {
    _now += dt;
    this.since += dt;
    if (finished) dawn = math.min(1, dawn + dt / 5);
    for (var i = 0; i < 4; i++) {
      shown[i] += (got[i] - shown[i]) * (1 - math.exp(-dt / 0.12));
    }
    final p = pane;
    if (breathingIn == null || p == null) return null;
    final is_ = (breathingIn ? 0 : 2) + (held ? 1 : 0), was = part;
    if (was == null) {
      // it begins with a breath in
      if (is_ != 0) return null;
      _holdsKnown = fine;
      _begin(since);
      return null;
    }
    if (is_ == was) {
      got[was] = _now - _from;
      // wandered off: the pane waits for another breath
      if (got[was] > asks(p)[was] * 2.5 + 12) _clear();
      return null;
    }
    // it changed, and really a moment ago
    final at = (_now - since).clamp(_from, _now);
    got[was] = at - _from;
    if (is_ == was - 1) {
      // (it only paused: the same breath goes on)
      got[is_] += got[was];
      got[was] = 0;
      _from = at - got[is_];
      part = is_;
      return null;
    }
    if (is_ == 0) {
      if (got[0] < 0.8 || got[2] < 0.8) {
        // a sniff, not a breath: begin again
        _clear();
        _begin(since);
        return null;
      }
      final light = lightOf(got, asks(p), holdsKnown: _holdsKnown && fine);
      last = p;
      lastWas = lights[p] ?? 0;
      lights[p] = math.max(lastWas, light);
      this.since = 0;
      _next++;
      if (finished && !again) {
        final more = [for (var i = 0; i < total; i++) if (lights[i]! < pale) i];
        if (more.isNotEmpty) {
          again = true;
          _order = more;
          _next = 0;
        }
      }
      _clear();
      if (!finished) {
        _holdsKnown = fine;
        _begin(since);
      }
      return p;
    }
    part = is_;
    _from = at;
    got[is_] = _now - _from;
    return null;
  }

  void _begin(double since) {
    part = 0;
    _from = _now - since;
    got[0] = since;
  }

  /// What to do now, and for how long.
  String get cue {
    final p = pane, i = part;
    if (p == null) return 'The sun is up';
    if (i == null) return 'Breathe in to begin';
    final a = asks(p), left = a[i] - got[i];
    if (a[i] > 0 && left > 0) return '${const ['Breathe in', 'Hold', 'Breathe out', 'Hold'][i]}  ${left.ceil()}';
    return switch (i) { 0 => a[1] > 0 ? 'Now hold' : 'And out', 1 => 'And out', 2 => a[3] > 0 ? 'Now hold' : 'And in', _ => 'And in' };
  }
}

/// The window's shapes, on a circle of radius 1 about the middle.
class RoseShapes {
  static const _inner = [0.15, 0.415, 0.69], _outer = [0.40, 0.675, 0.955];
  static final List<RosePane> panes = [
    for (final (r, n) in RoseWindow.rings.indexed)
      for (var i = 0; i < n; i++) RosePane(_inner[r], _outer[r], 2 * math.pi * (i - 0.5 + (r == 1 ? 0.5 : 0)) / n - math.pi / 2, 2 * math.pi / n),
  ];
}

/// One pane: up its left side, over its arch, down its right side, and back
/// along its foot.
class RosePane {
  RosePane(double r0, double r1, double from, double wide) {
    const lead = 0.012;
    Offset at(double r, double a) => Offset(r * math.cos(a), r * math.sin(a));
    double left(double r) => from + lead / r;
    double right(double r) => from + wide - lead / r;
    final spring = r1 - (r1 - r0) * 0.2; // where the arch begins
    up = [for (var i = 0; i <= 12; i++) at(r0 + (spring - r0) * i / 12, left(r0 + (spring - r0) * i / 12))];
    arch = [
      for (var i = 0; i <= 24; i++)
        () {
          final k = i / 24, r = spring + (r1 - spring) * math.pow(math.sin(math.pi * k), 0.75);
          return at(r.toDouble(), left(spring) + (right(spring) - left(spring)) * k);
        }(),
    ];
    down = [for (var i = 0; i <= 12; i++) at(spring + (r0 - spring) * i / 12, right(spring + (r0 - spring) * i / 12))];
    foot = [for (var i = 0; i <= 12; i++) at(r0, right(r0) + (left(r0) - right(r0)) * i / 12)];
    path = Path()..addPolygon([...up, ...arch, ...down, ...foot], true);
    // a petal leaded into it, pointed at both ends
    final mid = from + wide / 2, deep = r1 - r0, foot0 = at(r0 + deep * 0.12, mid), tip = at(r1 - deep * 0.13, mid);
    Offset side(double r, double k) => at(r0 + deep * r, mid + wide * k);
    petal = Path()
      ..moveTo(foot0.dx, foot0.dy)
      ..cubicTo(side(0.3, -0.16).dx, side(0.3, -0.16).dy, side(0.62, -0.4).dx, side(0.62, -0.4).dy, tip.dx, tip.dy)
      ..cubicTo(side(0.62, 0.4).dx, side(0.62, 0.4).dy, side(0.3, 0.16).dx, side(0.3, 0.16).dy, foot0.dx, foot0.dy)
      ..close();
    middle = at((r0 + r1) / 2, from + wide / 2);
    reach = (r1 - r0) * 0.75;
  }

  late final List<Offset> up, arch, down, foot;
  late final Path path, petal;
  late final Offset middle;
  late final double reach;

  /// The line each part of a breath draws, for a breath that [asks] this.
  List<List<Offset>> sides(List<double> asks) {
    if (asks[1] > 0 && asks[3] > 0) return [up, arch, down, foot];
    if (asks[1] > 0) return [up, arch, [...down, ...foot], const []];
    final half = arch.length ~/ 2;
    return [[...up, ...arch.take(half + 1)], const [], [...arch.skip(half), ...down, ...foot], const []];
  }

  /// [k] of the way along [line]; past its end it goes straight on.
  static List<Offset> along(List<Offset> line, double k) {
    if (line.length < 2 || k <= 0) return const [];
    var all = 0.0;
    for (var i = 1; i < line.length; i++) {
      all += (line[i] - line[i - 1]).distance;
    }
    var left = all * k;
    final out = [line.first];
    for (var i = 1; i < line.length; i++) {
      final d = (line[i] - line[i - 1]).distance;
      if (left <= d) {
        if (d > 0) out.add(Offset.lerp(line[i - 1], line[i], left / d)!);
        return out;
      }
      left -= d;
      out.add(line[i]);
    }
    final way = line.last - line[line.length - 2];
    out.add(line.last + way / way.distance * math.min(left, 0.09));
    return out;
  }
}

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
    for (final (i, p) in RoseShapes.panes.indexed) {
      var light = w.lights[i];
      // the one just finished comes up from where it was
      final fresh = !art && i == w.last ? (w.since / 1.4).clamp(0.0, 1.0) : 1.0;
      if (light != null && fresh < 1) light = w.lastWas + (light - w.lastWas) * Curves.easeOut.transform(fresh);
      _glass(canvas, p, i, light, dawn: dawn, fresh: fresh);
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
      canvas.drawPath(
          p.petal,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 0.007
            ..strokeJoin = StrokeJoin.round
            ..color = lead.withValues(alpha: light == null ? 0.5 : 0.85));
    }
    _tracery(canvas, edge, lead, dawn);
    if (now != null && w.part != null) _breath(canvas, now);
    canvas.restore();
  }

  void _glass(Canvas canvas, RosePane p, int i, double? light, {required double dawn, required double fresh}) {
    final c = jewel(i), box = p.path.getBounds();
    if (light == null) {
      canvas.drawPath(p.path, Paint()..color = c.withValues(alpha: paper ? 0.07 : 0.06));
      return;
    }
    // pale: washed out and thin. lit: deep, clear, bright at its heart
    final good = math.pow(light, 1.6).toDouble(), dull = paper ? const Color(0xFFCDD3DA) : const Color(0xFF6D7A94);
    final base = Color.lerp(dull, c, 0.15 + 0.85 * good)!, heart = Color.lerp(base, const Color(0xFFFFFFFF), 0.15 + 0.4 * good)!;
    final a = 0.22 + 0.72 * good;
    if (!paper && good > 0.45) {
      // its light spills a little past the lead
      canvas.drawPath(
          p.path,
          Paint()
            ..color = c.withValues(alpha: 0.55 * (good - 0.45) / 0.55 * (1 + 0.5 * dawn))
            ..maskFilter = MaskFilter.blur(BlurStyle.normal, 0.035 + 0.03 * dawn));
    }
    canvas.drawPath(
        p.path,
        Paint()
          ..shader = ui.Gradient.radial(p.middle, p.reach * 1.15, [
            heart.withValues(alpha: math.min(1, a + 0.15 * dawn)),
            base.withValues(alpha: a),
            Color.lerp(base, const Color(0xFF060A18), paper ? 0.1 : 0.3)!.withValues(alpha: a),
          ], const [0, 0.55, 1]));
    // the petal: the same glass, thinner, so the light comes through it more
    canvas.drawPath(p.petal, Paint()..color = Color.lerp(c, const Color(0xFFFFFFFF), 0.45)!.withValues(alpha: 0.05 + 0.4 * good));
    if (good > 0.75 && fresh < 1) {
      // a well-breathed one takes the light with a flash
      canvas.save();
      canvas.clipPath(p.path);
      final at = Offset.lerp(box.topLeft, box.bottomRight, fresh * 1.3)!;
      canvas.drawCircle(at, p.reach,
          Paint()..shader = ui.Gradient.radial(at, p.reach, [Color.fromRGBO(255, 255, 255, 0.75 * (1 - fresh)), const Color(0x00FFFFFF)]));
      canvas.restore();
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
      final a = math.pi * i / n + time * 0.05, wide = 0.1 + 0.05 * math.sin(time * 0.7 + i * 1.9), c = jewel(first + i ~/ 2);
      canvas.drawPath(
          Path()..addPolygon([Offset.zero, Offset.fromDirection(a - wide, far), Offset.fromDirection(a + wide, far)], true),
          Paint()
            ..maskFilter = MaskFilter.blur(BlurStyle.normal, r * 0.05)
            ..blendMode = paper ? BlendMode.srcOver : BlendMode.plus
            ..shader = ui.Gradient.radial(Offset.zero, far, [
              Color.lerp(c, const Color(0xFFFFF3D0), 0.45)!.withValues(alpha: (paper ? 0.3 : 0.45) * glory * (0.55 + 0.45 * math.sin(time * 0.5 + i * 2.4))),
              c.withValues(alpha: 0),
            ], const [0.35, 1]));
    }
  }

  @override
  bool shouldRepaint(RosePainter old) => true;
}
