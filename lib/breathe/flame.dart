import 'dart:math' as math;
import 'dart:typed_data';

import 'canvas_art.dart' show BreathMark, breathColour;

/// One breath as a rule of the fractal: how a point is turned, drawn in,
/// moved and bent. All of it from the two lengths the glasses measure well.
class FlameRule {
  final double a, b, c, d, e, f; // the straight part
  final List<double> bends; // how much of each bend: [none, wave, inside out, swirl, horseshoe, bubble]
  final double red, green, blue;
  const FlameRule(this.a, this.b, this.c, this.d, this.e, this.f, this.bends, this.red, this.green, this.blue);

  /// [place]: which of the five places this breath takes (every fifth breath
  /// the same one). Each has its own fixed turn and lean, so five breaths just
  /// alike still make a whole figure: the steadiest breathing would otherwise
  /// make nothing but a point.
  factory FlameRule.of(BreathMark m, {required bool paper, int place = 0}) {
    // 0..1 across the lengths people breathe
    final i = 1 - math.exp(-math.max(0.0, m.inFor - 1) / 3.3), o = ((m.outFor - 1.2) / 6.8).clamp(0.0, 1.0);
    // the breath in turns it; the breath out says how far it is drawn in, and
    // the two together where it goes
    final turn = 2 * math.pi * (0.13 + 1.1 * i) + place * 2.399963, shear = 0.35 * (i - o);
    final keep = 0.6 + 0.24 * o - 0.05 * (place % 3);
    final way = 2 * math.pi * (o * 1.1 + i * 0.4) + place * 1.256637, far = 0.42 + 0.45 * (1 - (i - o).abs());
    final cosT = math.cos(turn) * keep, sinT = math.sin(turn) * keep;
    // which bends: each strongest at its own length of breath, melting into
    // the next, so near breaths make near shapes
    // (each place leaning to its own part of the range, folded at the ends)
    final leaning = o + 0.23 * place, bent = leaning > 1 ? (leaning > 2 ? leaning - 2 : 2 - leaning) : leaning;
    double at(double centre, double wide) => math.exp(-math.pow((bent - centre) / wide, 2).toDouble());
    final raw = [0.35 + 0.3 * i, at(0.08, 0.14), 0.55 * at(0.3, 0.13), at(0.52, 0.14), 0.8 * at(0.72, 0.12), at(0.95, 0.14)];
    final sum = raw.reduce((x, y) => x + y);
    final colour = breathColour(m.long, paper: paper);
    return FlameRule(cosT, -sinT + shear, sinT, cosT * (1 - 0.25 * i), far * math.cos(way), far * math.sin(way),
        [for (final r in raw) r / sum], colour.r, colour.g, colour.b);
  }

  static FlameRule mix(FlameRule p, FlameRule q, double t) {
    double l(double x, double y) => x + (y - x) * t;
    return FlameRule(l(p.a, q.a), l(p.b, q.b), l(p.c, q.c), l(p.d, q.d), l(p.e, q.e), l(p.f, q.f),
        [for (var k = 0; k < p.bends.length; k++) l(p.bends[k], q.bends[k])], l(p.red, q.red), l(p.green, q.green), l(p.blue, q.blue));
  }
}

/// A fractal flame made by breathing (Scott Draves' and Erik Reckase's
/// method: a point sent round and round by a few rules, and everywhere it
/// lands counted; the counts, lit by their logarithm, are the picture).
///
/// Five breaths at a time are its rules, and the breath being taken now is
/// one of them ([live]): the whole figure moves with it from moment to
/// moment, and keeps what it became when the breath turns. While a breath is
/// slow or still the picture sharpens; as it changes it flows. Even breaths
/// add to its symmetry, an uneven one lets some go.
class BreathFlame {
  BreathFlame({this.side = 320, required this.paper, int seed = 1})
      : _rnd = math.Random(seed),
        _light = Float32List(side * side),
        _red = Float32List(side * side),
        _green = Float32List(side * side),
        _blue = Float32List(side * side) {
    // a small quiet figure to begin from, so the very first breath moves it
    _now = [for (var k = 0; k < rules; k++) FlameRule.of(const BreathMark(2, 2.4), paper: paper, place: k)];
    _want = [..._now];
  }

  static const rules = 5, mostTurns = 8;
  final int side;
  final bool paper;
  final math.Random _rnd;
  final Float32List _light, _red, _green, _blue;

  final List<BreathMark> marks = [];
  late List<FlameRule> _now;
  late List<FlameRule> _want;
  int turns = 3;

  /// Where everything is, smoothed: kept in the middle and filling the page.
  double _cx = 0, _cy = 0, _reach = 1.6;
  double _x = 0.1, _y = 0.2, _r = 1, _g = 1, _b = 1;

  /// How much has landed: it grows clearer with it.
  double settled = 0;

  /// How fast it is changing (rule units a second).
  double change = 0;

  /// The breath under way: [inFor] seconds in, [outFor] seconds out so far.
  void live(double inFor, double outFor, {double? long}) => _want[marks.length % rules] =
      FlameRule.of(BreathMark(math.max(1, inFor), math.max(1.2, outFor), long: long), paper: paper, place: marks.length % rules);

  /// A breath finished: it stays as it is, until five more have come.
  void add(BreathMark m) {
    _want[marks.length % rules] = FlameRule.of(m, paper: paper, place: marks.length % rules);
    marks.add(m);
    turns = m.even ? math.min(mostTurns, turns + 1) : math.max(2, turns - 1);
    if (!m.even || turns < mostTurns) _fade(0.35);
  }

  /// Every rule in place at once (a picture made again from its breaths).
  void settle() => _now = [..._want];

  /// Moves on [dt] seconds, sending the point round [points] times.
  void run(double dt, int points) {
    if (dt > 0) {
      final k = 1 - math.exp(-dt / 0.22);
      var moved = 0.0;
      for (var i = 0; i < rules; i++) {
        final was = _now[i];
        final next = FlameRule.mix(was, _want[i], k);
        moved += (next.a - was.a).abs() + (next.b - was.b).abs() + (next.e - was.e).abs() + (next.f - was.f).abs();
        for (var b = 0; b < next.bends.length; b++) {
          moved += (next.bends[b] - was.bends[b]).abs();
        }
        _now[i] = next;
      }
      change += (moved / dt - change) * 0.2;
      // the quicker it changes the sooner the old melts away
      _fade(math.exp(-dt / (0.28 / math.max(change, 0.006)).clamp(0.4, 40.0)));
    }
    _iterate(points);
  }

  void _fade(double k) {
    for (var i = 0; i < _light.length; i++) {
      _light[i] *= k;
      _red[i] *= k;
      _green[i] *= k;
      _blue[i] *= k;
    }
    settled *= k;
  }

  void _iterate(int points) {
    var x = _x, y = _y, r = _r, g = _g, b = _b;
    var mx = 0.0, my = 0.0, far = 0.0;
    var counted = 0;
    final n = _now.length, half = side / 2;
    final spin = [for (var i = 0; i < turns; i++) (math.cos(2 * math.pi * i / turns), math.sin(2 * math.pi * i / turns))];
    final zoom = half * 0.94 / _reach;
    for (var i = 0; i < points; i++) {
      final f = _now[_rnd.nextInt(n)];
      final u = f.a * x + f.b * y + f.e, v = f.c * x + f.d * y + f.f;
      final q = u * u + v * v + 1e-9, s = math.sqrt(q);
      final w = f.bends;
      final sq = math.sin(q), cq = math.cos(q);
      final bubble = 4 / (q + 4);
      x = w[0] * u + w[1] * math.sin(u) + w[2] * u / q + w[3] * (u * sq - v * cq) + w[4] * (u - v) * (u + v) / s + w[5] * bubble * u;
      y = w[0] * v + w[1] * math.sin(v) + w[2] * v / q + w[3] * (u * cq + v * sq) + w[4] * 2 * u * v / s + w[5] * bubble * v;
      if (!(x.abs() < 40 && y.abs() < 40)) {
        x = _rnd.nextDouble() - 0.5;
        y = _rnd.nextDouble() - 0.5;
        continue;
      }
      r = (r + f.red) / 2;
      g = (g + f.green) / 2;
      b = (b + f.blue) / 2;
      if (i < 20) continue; // (finding its way in)
      final px = x - _cx, py = y - _cy;
      mx += x;
      my += y;
      far += math.sqrt(px * px + py * py);
      counted++;
      final (c, sn) = spin[i % turns];
      final sx = (half + (px * c - py * sn) * zoom).toInt(), sy = (half + (px * sn + py * c) * zoom).toInt();
      if (sx < 0 || sy < 0 || sx >= side || sy >= side) continue;
      final k = sy * side + sx;
      _light[k] += 1;
      _red[k] += r;
      _green[k] += g;
      _blue[k] += b;
    }
    _x = x;
    _y = y;
    _r = r;
    _g = g;
    _b = b;
    settled += points;
    if (counted > 100) {
      const ease = 0.06;
      // (only while it's changing: moving a settled picture would blur it)
      if (change > 0.05 || settled < points * 60) {
        _reach += ((far / counted * 2.3).clamp(0.4, 6.0) - _reach) * ease;
        _cx += (mx / counted - _cx) * ease * 0.5;
        _cy += (my / counted - _cy) * ease * 0.5;
      }
    }
  }

  /// The picture: rgba, premultiplied, clear where nothing landed.
  Uint8List pixels() {
    final out = Uint8List(side * side * 4);
    var top = 0.0;
    // (the brightest few would hide the rest: a high share, not the most)
    final some = <double>[];
    for (var i = 0; i < _light.length; i += 37) {
      if (_light[i] > 0) some.add(_light[i]);
    }
    if (some.isEmpty) return out;
    some.sort();
    top = math.log(1 + some[(some.length * 0.995).floor()] * 2.2);
    for (var i = 0; i < _light.length; i++) {
      final l = _light[i];
      if (l <= 0) continue;
      final lit = math.pow((math.log(1 + l) / top).clamp(0.0, 1.0), paper ? 1.0 : 1.1).toDouble();
      final alpha = paper ? math.min(0.96, lit * 1.05) : math.min(1.0, lit * 1.25);
      // towards white where it's thickest (in the dark), towards ink (paper)
      final hot = math.max(0.0, lit - 0.74) / 0.26;
      double ch(double sum) {
        final c = (sum / l).clamp(0.0, 1.0);
        return paper ? c * (1 - 0.55 * hot) : c + (1 - c) * 0.6 * hot * hot;
      }

      final o = i * 4;
      out[o] = (ch(_red[i]) * alpha * 255).round();
      out[o + 1] = (ch(_green[i]) * alpha * 255).round();
      out[o + 2] = (ch(_blue[i]) * alpha * 255).round();
      out[o + 3] = (alpha * 255).round();
    }
    return out;
  }

  /// Everything the picture on screen is made of just now (the breath under
  /// way too), to make it again elsewhere.
  List<List<double>> get recipe => [
        for (final r in _now) [r.a, r.b, r.c, r.d, r.e, r.f, r.red, r.green, r.blue, ...r.bends],
        [_cx, _cy, _reach],
      ];

  /// The recipe of some breaths, all finished.
  static List<List<double>> recipeOf(List<BreathMark> breaths, {required bool paper}) {
    final f = BreathFlame(side: 8, paper: paper);
    breaths.forEach(f.add);
    f.settle();
    return f.recipe;
  }

  /// The same picture, large and fine, for completing. Run it off the
  /// screen's thread (compute).
  static Uint8List large((List<List<double>>, int, bool, int) made) {
    final (recipe, turns, paper, side) = made;
    final f = BreathFlame(side: side, paper: paper);
    f._now = [
      for (final r in recipe.take(rules)) FlameRule(r[0], r[1], r[2], r[3], r[4], r[5], r.sublist(9), r[6], r[7], r[8]),
    ];
    f._want = [...f._now];
    final frame = recipe.last;
    f._cx = frame[0];
    f._cy = frame[1];
    f._reach = frame[2];
    f.turns = turns;
    // find the frame first, then draw
    f.settled = 0;
    for (var k = 0; k < 90; k++) {
      f.settled = 0;
      f.run(0, 4000);
    }
    f._fade(0);
    f.settled = 1e12;
    f.run(0, side * side * 7);
    return f.pixels();
  }
}
