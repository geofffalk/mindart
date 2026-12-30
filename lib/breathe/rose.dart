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

  /// Lit at least this much it was breathed right, and shines.
  static const right = 0.85;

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

  /// Nobody changes over on the instant: told to, a wearer's breath stops, or
  /// sets out, a second or two later (0.8 to 1.9 s in the recordings to 29 Dec
  /// 2026). So much of an overrun is the next part's: each counts from its cue.
  /// (It was held against the breath, and a 4-7-8 done right went dull.)
  static const changeover = 2.0;

  /// How much of each part in [got] is that.
  final List<double> _handed = [0, 0, 0, 0];

  /// How long the part asked for has overrun by now: it, and any rest after it
  /// that wasn't asked for.
  double get _over {
    final p = pane, i = part;
    if (p == null || i == null) return 0;
    final a = asks(p), q = a[i] > 0 ? i : i - 1;
    return got[q] + (q == i ? 0 : got[i]) - a[q];
  }

  /// Takes the changeover off the part now ending, to hand to the next.
  double _hand() {
    var left = _over.clamp(0.0, changeover);
    final all = left;
    for (var i = part!; left > 0 && i >= part! - 1 && i >= 0; i--) {
      final k = math.min(left, got[i]);
      got[i] -= k;
      left -= k;
    }
    return all;
  }
  double _now = 0, _from = 0;
  bool _holdsKnown = true;

  /// As [got], but gliding: a hold is told a little after the breath stopped,
  /// and is put right softly.
  final List<double> shown = [0, 0, 0, 0];

  /// The pane last finished, its light before, and seconds since.
  int? last;
  double lastWas = 0, since = 9;

  /// That was its second time round.
  bool lastAgain = false;

  /// The whole window done: the sun comes up behind it, 0 to 1.
  double dawn = 0;

  /// How well [got] followed [asks], 0 to 1. Nobody is marked down for a tenth,
  /// nor for what was [handed] on to a part: it only ever makes up what's short.
  static double lightOf(List<double> got, List<double> asks, {bool holdsKnown = true, List<double> handed = const [0, 0, 0, 0]}) {
    got = [for (var i = 0; i < 4; i++) math.max(got[i] - handed[i], math.min(got[i], asks[i]))];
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
    _handed.fillRange(0, 4, 0);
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
      // (it waits at the corner while the change is on its way, then goes past)
      final a = pane == null ? 0.0 : asks(pane!)[i];
      final to = i == part && a > 0 && got[i] > a ? a + math.max(0.0, got[i] - a - changeover - 1) : got[i];
      shown[i] += (to - shown[i]) * (1 - math.exp(-dt / 0.12));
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
      _handed[was] = 0;
      _from = at - got[is_];
      part = is_;
      return null;
    }
    if (is_ == 0) {
      if (got[0] - _handed[0] < 0.8 || got[2] - _handed[2] < 0.8) {
        // a sniff, not a breath: begin again
        _clear();
        _begin(since);
        return null;
      }
      final handed = _hand();
      final light = lightOf(got, asks(p), holdsKnown: _holdsKnown && fine, handed: _handed);
      last = p;
      lastAgain = again;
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
        _begin(since, handed);
      }
      return p;
    }
    // (a rest nobody asked for is handed nothing: it goes on to what comes after)
    final handed = asks(p)[is_] > 0 ? _hand() : 0.0;
    part = is_;
    _from = at - handed;
    _handed[is_] = handed;
    got[is_] = _now - _from;
    return null;
  }

  void _begin(double since, [double handed = 0]) {
    part = 0;
    _handed[0] = handed;
    _from = _now - since - handed;
    got[0] = since + handed;
  }

  static const words = ['Inhale', 'Hold', 'Exhale', 'Hold'];

  /// What to do now, in one word, and the seconds left of it. When a part has
  /// gone on long enough it is the next one, counting down at once: a hold is
  /// only told a second or two in. [change] is true as it comes up, and again
  /// if nobody has taken it up long after.
  ({String word, int seconds, bool change, String? next})? get cue {
    final p = pane;
    if (p == null) return null;
    final a = asks(p), i = part;
    if (i == null) return (word: words[0], seconds: a[0].ceil(), change: false, next: _after(0));
    final left = a[i] - got[i];
    if (a[i] > 0 && left > 0) return (word: words[i], seconds: left.ceil(), change: false, next: _after(i));
    var n = (i + 1) % 4;
    // (after the last hold it's the next pane's breath; and one with no hold passes over it)
    final b = n == 0 && coming != null ? asks(coming!) : a;
    if (b[n] <= 0) n = (n + 1) % 4;
    final c = n == 0 && coming != null ? asks(coming!) : a;
    final over = math.max(0.0, _over);
    return (word: words[n], seconds: math.max(1, (c[n] - over).ceil()), change: over < 1 || over > changeover + 2.5, next: _after(n, coming: n == 0));
  }

  /// What follows part [i] ([coming]: of the pane after this); null after the last breath of all.
  String? _after(int i, {bool coming = false}) {
    final a = asks(coming ? this.coming ?? pane! : pane!);
    for (var n = i + 1; n < 4; n++) {
      if (a[n] > 0) return words[n];
    }
    return !coming && this.coming == null ? null : words[0];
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
    final mid = from + wide / 2;
    middle = at((r0 + r1) / 2, mid);
    reach = (r1 - r0) * 0.75;
  }

  late final List<Offset> up, arch, down, foot;
  late final Path path;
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
