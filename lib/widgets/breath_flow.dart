import 'dart:math' as math;
import 'dart:ui';

import '../models/body_model.dart';
import '../models/look.dart';

/// Colour Breathing (Inner Lands). On each breath in, a soothing mist comes
/// in at the nostrils, through the back of the nose and down the windpipe,
/// which divides into the bronchi and their branches through both lungs;
/// the lungs fill and swell, then the colour diffuses out from the chest
/// through the whole body (torso, arms and legs, up to the head). A little
/// stays after each breath, building up. On each breath out the lungs
/// shrink, and a wisp of the chosen place's old colour rises from it and
/// leaves through the nose into the stars.
///
/// Everything is laid out in the glass body's 3D space (metres, z up, the
/// face towards -y, heights as fractions of [BodyModel.top] so both figures
/// fit) and projected onto each frame, so it turns with the body. No organ
/// outlines: the airways and lungs only show as the mist in them.
class BreathFlow {
  /// Where in the breath (0..1; 0..0.5 breathing in, 0.5..1 out).
  final double Function() phaseOf;
  /// The colour coming in.
  final Color soothe;
  /// The chosen place's old colour (it changes from this to [soothe]).
  final Color old;
  /// The colour leaving on the breath out; null = nothing leaves.
  final Color? outColour;
  /// How far the place has changed from [old] to [soothe] (0..1), asked
  /// each frame; less old colour leaves, and more soothing colour stays in
  /// the body, as it does.
  final double Function() changeOf;
  /// Where it enters, whether the lungs fill, and where it goes after.
  final BreathLook look;

  const BreathFlow({
    required this.phaseOf,
    required this.soothe,
    required this.old,
    required this.changeOf,
    this.outColour,
    this.look = const BreathLook(),
  });

  /// The chosen place's colour now.
  Color get placeColour => Color.lerp(old, soothe, changeOf().clamp(0.0, 1.0))!;

  /// Where the chest is on the glass figures' route maps (the top of the
  /// heart area's window: see areas.json), and how far the diffusion
  /// reaches each way: down to the feet, and out along the arms and up to
  /// the crown (the top of the head's window), arriving together.
  static double get _chest => BodyAreas.of('heart')?.route.$1 ?? 0.47;
  static double get _down => _chest - (BodyAreas.of('feet')?.route.$1 ?? 0);
  static double get _up => (BodyAreas.of('head')?.route.$2 ?? 1.16) - _chest;

  /// The breath's shapes on the frame at [angle], with the chosen place at
  /// [place] (body space).
  BreathFrame frame(BodyModel body, double angle, Vec3 place) =>
      frameOn(top: body.top, project: (v) => body.project(v, angle), place: place);

  /// The breath's shapes laid out for a body [top] metres tall, placed on
  /// the picture by [project] (the glass figure's camera, or the Paper
  /// look's flat figure seen from the front).
  BreathFrame frameOn({required double top, required Projected Function(Vec3) project, required Vec3 place}) {
    Vec3 at(double x, double y, double h) => Vec3(x, y, h * top);
    Projected p(Vec3 v) => project(v);
    List<Projected> line(List<Vec3> pts) => [for (final v in _sample(pts, 0.01)) p(v)];

    // the airway: each nostril (or the mouth), back through the nose, down
    // the throat to where the windpipe divides
    final mouth = look.enter == 'mouth';
    List<Vec3> entry(double s) => mouth
        ? [at(0, -0.075, 0.888), at(0, -0.045, 0.882)]
        : [at(0.011 * s, -0.104, 0.902), at(0.008 * s, -0.075, 0.905), at(0, -0.04, 0.896)];
    final windpipe = [at(0, -0.032, 0.87), at(0, -0.024, 0.84), at(0, -0.016, 0.80), at(0, -0.012, 0.77)];
    final out = mouth
        ? [at(0, -0.075, 0.888), at(0, -0.14, 0.89), at(0, -0.21, 0.92), at(0, -0.27, 0.96)]
        : [at(0, -0.104, 0.902), at(0, -0.15, 0.888), at(0, -0.2, 0.872), at(0, -0.25, 0.87)];
    final side = place.x >= 0 ? 1.0 : -1.0;
    final toBody = look.then == 'body';
    // the lung nearer the place sends the mist on ('place')
    final fromLung = at(0.072 * side, 0.0, 0.70);
    final toPlace = <Vec3>[fromLung, ..._via(top, place, side).reversed, place];

    final change = changeOf().clamp(0.0, 1.0);
    final ph = phaseOf() % 1.0;
    final f = BreathFrame(soothe, toBody ? 0.05 + 0.17 * change : 0);
    final tree = _tree(top);
    if (ph < 0.5) {
      final u = ph * 2;
      // 1. in at the nostrils (or mouth) and down the windpipe
      final h1 = _ease((u / 0.3).clamp(0.0, 1.0));
      final a1 = 1 - _smooth(0.5, 0.75, u);
      if (a1 > 0.01) {
        for (final s in mouth ? [0.0] : [-1.0, 1.0]) {
          final path = line([...entry(s), ...windpipe]);
          f.inside.add(BreathThread(_part(path, h1 - 0.6, h1), 0.014, soothe, a1));
        }
      }
      if (look.lungs) {
        // 2. on through the bronchi, branching into each lung, generation
        // by generation
        final grow = ((u - 0.24) / 0.3).clamp(0.0, 1.0);
        if (grow > 0) _branches(f, tree, p, grow * _generations, 1 - _smooth(0.75, 1.0, u) * 0.4);
        // 3. the lungs fill and swell, most at their bases
        final fill = _smooth(0.36, 0.72, u);
        _lungs(f, p, at, fill, fill);
      }
      if (toBody) {
        // 4. it diffuses out from the chest through the whole body
        final d = _ease(((u - 0.55) / 0.45).clamp(0.0, 1.0));
        if (u > 0.55) f.diffuse = (_chest - _down * d, _chest + _up * d, 0.4 * _smooth(0.55, 0.65, u));
      } else if (u > 0.45) {
        // 4. or it flows on from the lungs to the place
        final h2 = _ease(((u - 0.45) / 0.5).clamp(0.0, 1.0));
        final path = line(toPlace);
        f.inside.add(BreathThread(_part(path, h2 - 0.45, h2), 0.018, soothe, 0.85));
        f.inside.add(BreathOrb(_at(path, h2), 0.026, soothe, 0.9));
      }
      // and soaks into (gathers at) the chosen place
      final soak = _smooth(0.85, 1.0, u);
      if (soak > 0) f.inside.add(BreathOrb(p(place), 0.07, soothe, 0.45 * soak));
    } else {
      final v = (ph - 0.5) * 2;
      if (look.lungs) {
        // the airways empty and the lungs shrink, slowly
        final fade = 1 - _smooth(0.0, 0.45, v);
        if (fade > 0.01) _branches(f, tree, p, _generations.toDouble(), 0.6 * fade);
        _lungs(f, p, at, 1 - 0.7 * _smooth(0.0, 0.8, v), 1 - _smooth(0.0, 0.7, v));
      }
      // the whole-body glow settles to what stays
      final settle = 1 - _smooth(0.0, 0.6, v);
      if (toBody && settle > 0.01) f.diffuse = (0.0, 1.2, 0.4 * settle);
      final soak = 1 - _smooth(0.0, 0.35, v);
      if (soak > 0.01) f.inside.add(BreathOrb(p(place), 0.07, soothe, 0.45 * soak));
      // a wisp of the old colour rises from the place and leaves by the
      // nose (or mouth)
      final leaving = outColour;
      final oldStrength = 1 - 0.85 * change;
      if (leaving != null && oldStrength > 0.02) {
        final inPath = line([place, ..._via(top, place, side), ...windpipe.reversed, ...entry(0).reversed]);
        final h3 = _ease((v / 0.8).clamp(0.0, 1.0));
        final strength = oldStrength * (1 - _smooth(0.85, 1.0, v));
        f.inside.add(BreathThread(_part(inPath, h3 - 0.35, h3), 0.016, leaving, 0.8 * strength));
        if (h3 < 1) f.inside.add(BreathOrb(_at(inPath, h3), 0.024, leaving, 0.85 * strength));
        // out into the stars, fading as it goes
        final o = _smooth(0.7, 1.0, v);
        if (o > 0) {
          final outPath = line(out);
          f.outside.add(BreathThread(_part(outPath, o - 0.5, o), 0.025, leaving, 0.45 * strength * (1 - o * 0.7)));
          f.outside.add(BreathOrb(_at(outPath, o), 0.025 + 0.03 * o, leaving, 0.7 * strength * (1 - o)));
        }
      }
    }
    return f;
  }

  /// The lungs: soft mist, three orbs a side from apex to base, the lower
  /// ones fuller (the bases fill most as the diaphragm draws down).
  void _lungs(BreathFrame f, Projected Function(Vec3) p, Vec3 Function(double, double, double) at, double size,
      double light) {
    if (light <= 0.01) return;
    for (final s in [-1.0, 1.0]) {
      for (final (h, x, r) in [(0.758, 0.064, 0.046), (0.727, 0.072, 0.058), (0.695, 0.078, 0.064)]) {
        // the base drawing down a little as it fills
        final drop = h < 0.7 ? 0.008 * size : 0.0;
        f.inside.add(BreathOrb(p(at(x * s, 0.004, h - drop)), r * (0.5 + 0.6 * size), soothe, 0.5 * light));
      }
    }
  }

  static const _generations = 4;

  /// The branches revealed up to [reach] generations (fractional: the last
  /// one part grown), as one tree shape per generation.
  void _branches(BreathFrame f, List<List<_Branch>> tree, Projected Function(Vec3) p, double reach, double alpha) {
    for (var g = 0; g < tree.length; g++) {
      final t = (reach - g).clamp(0.0, 1.0);
      if (t <= 0) break;
      final lines = <List<Projected>>[];
      for (final b in tree[g]) {
        final pts = _sample([b.from, b.to], 0.008);
        final n = math.max(1, (t * (pts.length - 1)).round());
        lines.add([for (final v in pts.take(n + 1)) p(v)]);
      }
      // thinner and fainter towards the tips
      f.inside.add(BreathTree(lines, 0.013 * math.pow(0.75, g), soothe, (1.0 - 0.1 * g) * alpha));
    }
  }

  static final _trees = <double, List<List<_Branch>>>{};

  /// The bronchial tree for a body [top] metres tall: the two main bronchi
  /// from the division of the windpipe, then three (to the upper, middle and
  /// lower lung) and two each after, spreading through each lung's space.
  /// Fixed, so every breath is alike.
  static List<List<_Branch>> _tree(double top) => _trees.putIfAbsent(top, () {
        Vec3 at(double x, double y, double h) => Vec3(x, y, h * top);
        final fork = at(0, -0.012, 0.77);
        final rnd = math.Random(11);
        final gens = <List<_Branch>>[[], [], [], []];
        Vec3 norm(Vec3 v) => v * (1 / math.sqrt(v.dot(v)));
        // kept inside each lung's space, an ellipsoid
        Vec3 inLung(Vec3 v, double s) {
          final c = at(0.072 * s, 0.004, 0.72);
          final d = v - c;
          final q = math.sqrt(math.pow(d.x / 0.052, 2) + math.pow(d.y / 0.055, 2) + math.pow(d.z / 0.078, 2));
          return q > 1 ? c + d * (1 / q) : v;
        }

        void grow(Vec3 from, Vec3 dir, double length, int g, double s) {
          final to = inLung(from + dir * length, s);
          gens[g].add(_Branch(from, to));
          if (g == gens.length - 1) return;
          final children = g == 0 ? 3 : 2;
          for (var i = 0; i < children; i++) {
            final r = Vec3(rnd.nextDouble() - 0.5, rnd.nextDouble() - 0.5, rnd.nextDouble() - 0.5);
            final lobe = g == 0
                ? [Vec3(0.3 * s, 0, 0.9), Vec3(0.9 * s, -0.2, -0.1), Vec3(0.4 * s, 0.1, -0.9)][i]
                : const Vec3(0, 0, 0);
            grow(to, norm(dir * 0.5 + r * 0.9 + lobe), length * 0.72, g + 1, s);
          }
        }

        for (final s in [-1.0, 1.0]) {
          grow(fork, norm(Vec3(0.75 * s, 0.05, -0.55)), 0.045, 0, s);
        }
        return gens;
      });

  /// From the place back to the chest: by the shoulder for an arm, by the
  /// hip for a leg (a straight line would leave the body).
  static List<Vec3> _via(double top, Vec3 place, double side) {
    final h = place.z / top;
    if (place.x.abs() > 0.19 && h > 0.5 && h < 0.83) return [Vec3(0.17 * side, 0, 0.80 * top)];
    if (h < 0.5) return [Vec3(0.09 * side, 0, 0.49 * top), Vec3(0.02 * side, 0, 0.56 * top)];
    return const [];
  }

  /// Rounded corners: Chaikin's corner cutting, ends kept.
  static List<Vec3> _round(List<Vec3> pts, [int times = 3]) {
    var p = pts;
    for (var t = 0; t < times && p.length > 2; t++) {
      final q = <Vec3>[p.first];
      for (var i = 0; i < p.length - 1; i++) {
        final a = p[i], b = p[i + 1];
        if (i > 0) q.add(a * 0.75 + b * 0.25);
        if (i < p.length - 2) q.add(a * 0.25 + b * 0.75);
      }
      q.add(p.last);
      p = q;
    }
    return p;
  }

  /// Points along [raw] (corners rounded) about [step] metres apart.
  static List<Vec3> _sample(List<Vec3> raw, double step) {
    final pts = _round(raw);
    final out = <Vec3>[pts.first];
    for (var i = 1; i < pts.length; i++) {
      final a = pts[i - 1], b = pts[i];
      final d = b - a;
      final n = math.max(1, (math.sqrt(d.dot(d)) / step).ceil());
      for (var j = 1; j <= n; j++) {
        out.add(a + d * (j / n));
      }
    }
    return out;
  }

  /// The stretch of [path] between fractions [from] and [to] of its points.
  static List<Projected> _part(List<Projected> path, double from, double to) {
    final n = path.length - 1;
    final a = (from.clamp(0.0, 1.0) * n).round();
    final b = (to.clamp(0.0, 1.0) * n).round();
    return b <= a ? const [] : path.sublist(a, b + 1);
  }

  static Projected _at(List<Projected> path, double t) => path[(t.clamp(0.0, 1.0) * (path.length - 1)).round()];

  static double _ease(double t) => 1 - math.pow(1 - t, 2).toDouble();
  static double _smooth(double a, double b, double x) {
    final t = ((x - a) / (b - a)).clamp(0.0, 1.0);
    return t * t * (3 - 2 * t);
  }
}

class _Branch {
  final Vec3 from, to;
  const _Branch(this.from, this.to);
}

/// One frame of the breath: shapes kept inside the body, those outside it
/// (leaving the nose), and the mist through the whole body.
class BreathFrame {
  /// The soothing colour (the whole-body mist's).
  final Color colour;
  /// What earlier breaths have left in the whole body (mist strength).
  final double residual;
  /// This breath's mist spreading through the body: a window on the route
  /// maps (from, to) and its strength.
  (double, double, double)? diffuse;
  /// More such windows at the same time (a band across the torso and arms).
  final alsoDiffuse = <(double, double, double)>[];
  final inside = <BreathShape>[];
  final outside = <BreathShape>[];
  BreathFrame(this.colour, this.residual);
}

sealed class BreathShape {
  const BreathShape();
}

/// A thread of mist along projected points, [width] metres across.
class BreathThread extends BreathShape {
  final List<Projected> points;
  final double width;
  final Color colour;
  final double alpha;
  const BreathThread(this.points, this.width, this.colour, this.alpha);
}

/// Many fine threads drawn as one (a generation of the bronchial tree).
class BreathTree extends BreathShape {
  final List<List<Projected>> lines;
  final double width;
  final Color colour;
  final double alpha;
  const BreathTree(this.lines, this.width, this.colour, this.alpha);
}

/// A soft orb of mist, [radius] metres.
class BreathOrb extends BreathShape {
  final Projected at;
  final double radius;
  final Color colour;
  final double alpha;
  const BreathOrb(this.at, this.radius, this.colour, this.alpha);
}

/// Roots (Inner Lands' Roots and Tree of Life): from the sole of each foot,
/// roots spread out through the ground all round, mostly sideways and only
/// a little down, branching generation by generation over [progress]
/// (0..1). With [tendrilColours], tendrils of light grow in from the
/// horizon at the same time and meet the roots' tips, shading into them
/// where they fuse. Laid out in body space like the breath, so they turn
/// with the body; drawn behind it.
class RootsFlow {
  final double progress;
  final List<Color> colours;
  final List<Color>? tendrilColours;
  const RootsFlow({required this.progress, required this.colours, this.tendrilColours});

  static const _generations = 4;
  static final _trees = <double, (List<List<_Branch>>, List<List<Vec3>>)>{};

  BreathFrame frame(BodyModel body, double angle) {
    final f = BreathFrame(colours.first, 0);
    if (progress <= 0) return f;
    final (tree, tendrils) = _tree(body);
    Projected p(Vec3 v) => body.project(v, angle);
    final reach = progress * _generations;
    for (var g = 0; g < tree.length; g++) {
      final t = (reach - g).clamp(0.0, 1.0);
      if (t <= 0) break;
      final lines = <List<Projected>>[];
      for (final b in tree[g]) {
        final pts = BreathFlow._sample([b.from, b.to], 0.01);
        final n = math.max(1, (t * (pts.length - 1)).round());
        lines.add([for (final v in pts.take(n + 1)) p(v)]);
      }
      final c = Color.lerp(colours.first, colours.length > 1 ? colours[1] : colours.first, g / (_generations - 1))!;
      f.outside.add(BreathTree(lines, 0.016 * math.pow(0.72, g), c, 0.95 - 0.12 * g));
    }
    final tc = tendrilColours;
    if (tc != null) {
      // from the horizon inwards, arriving as the roots finish growing; the
      // last stretch shades from the horizon's blue into the roots' colour
      final t = ((progress - 0.15) / 0.85).clamp(0.0, 1.0);
      if (t > 0) {
        final outer = <List<Projected>>[], inner = <List<Projected>>[];
        for (final path in tendrils) {
          final pts = BreathFlow._sample(path, 0.012);
          final n = (t * (pts.length - 1)).round();
          if (n < 1) continue;
          final shown = pts.take(n + 1).toList();
          final cut = (pts.length * 0.8).round();
          outer.add([for (final v in shown.take(math.min(cut, shown.length))) p(v)]);
          if (shown.length > cut) inner.add([for (final v in shown.skip(cut - 1)) p(v)]);
        }
        final blue = tc.first;
        f.outside.add(BreathTree(outer, 0.009, blue, 0.85));
        if (inner.isNotEmpty) {
          f.outside.add(BreathTree(inner, 0.009, Color.lerp(blue, colours.last, 0.6)!, 0.9));
        }
      }
    }
    return f;
  }

  /// Fixed (seeded) roots for this body: a few from each sole, nearly level
  /// (the ground is seen almost edge on), each dividing as it goes; and a
  /// tendril for every fourth root tip, from far out on the ground (where it
  /// meets the horizon) winding in to that tip.
  static (List<List<_Branch>>, List<List<Vec3>>) _tree(BodyModel body) => _trees.putIfAbsent(body.top, () {
        final top = body.top;
        final rnd = math.Random(5);
        // each sole: the middle of the body's lowest points on that side (the
        // figures stand differently: the man's feet are wider apart)
        Vec3 sole(double side) {
          final low = [
            for (final v in body.vertices)
              if (v.z < 0.02 * top && v.x * side > 0 && v.x.abs() < 0.8) v,
          ];
          if (low.isEmpty) return Vec3(0.15 * side, 0, 0.005 * top);
          final sum = low.fold(const Vec3(0, 0, 0), (a, v) => a + v);
          return sum * (1 / low.length);
        }

        final gens = <List<_Branch>>[for (var i = 0; i < _generations; i++) []];
        Vec3 norm(Vec3 v) => v * (1 / math.sqrt(v.dot(v)));
        void grow(Vec3 from, Vec3 dir, double length, int g) {
          final to = from + dir * length;
          gens[g].add(_Branch(from, to));
          if (g == _generations - 1) return;
          for (var i = 0; i < 2; i++) {
            final turn = (rnd.nextDouble() - 0.5) * 1.3;
            final c = math.cos(turn), s = math.sin(turn);
            // turning about the vertical, dipping only a little
            final d = Vec3(dir.x * c - dir.y * s, dir.x * s + dir.y * c, dir.z - 0.06 * rnd.nextDouble());
            grow(to, norm(d), length * (0.68 + 0.15 * rnd.nextDouble()), g + 1);
          }
        }

        final centre = <double, Vec3>{};
        for (final side in [-1.0, 1.0]) {
          final from = sole(side);
          centre[side] = from;
          for (var k = 0; k < 4; k++) {
            // spread round, favouring the outer side of each foot
            final a = (side > 0 ? 0.0 : math.pi) + (k - 1.5) * 0.85 + (rnd.nextDouble() - 0.5) * 0.4;
            grow(from, norm(Vec3(math.cos(a), math.sin(a), -0.12)), 0.2 + 0.06 * rnd.nextDouble(), 0);
          }
        }
        // tendrils: from about a metre out, on the ground, winding in
        final tendrils = <List<Vec3>>[];
        final tips = gens.last;
        for (var i = 0; i < tips.length; i += 4) {
          final tip = tips[i].to;
          final c = centre[tip.x >= 0 ? 1.0 : -1.0]!;
          var out = Vec3(tip.x - c.x, tip.y - c.y, 0);
          final len = math.sqrt(out.dot(out));
          out = len < 1e-6 ? const Vec3(1, 0, 0) : out * (1 / len);
          final far = Vec3(c.x + out.x * 1.1, c.y + out.y * 1.1, 0.0);
          final side = Vec3(-out.y, out.x, 0) * ((rnd.nextDouble() - 0.5) * 0.25);
          final mid = (far + tip) * 0.5 + side;
          tendrils.add([far, mid, tip]);
        }
        return (gens, tendrils);
      });
}

/// Tree of Life (review #18): a tree of light grown on the body, in body
/// space so it turns with it: the trunk up the spine, branches out and UP
/// from the shoulders (where you are reaching), a leaf for each person who
/// matters and a fruit for each gift received, among the branches.
class LifeTree {
  final double grown;
  final int leaves, fruit;
  const LifeTree({required this.grown, this.leaves = 0, this.fruit = 0});

  static const _light = Color(0xFF9CFFB0);
  static const _leaf = Color(0xFF7CFFB2);
  static const _fruit = Color(0xFFFFB46B);

  /// The branches, in body space (x across, z height as a share of the
  /// body's height): the trunk up the spine; branches curving out across
  /// the chest and up to the shoulders, a little way onto the upper arms,
  /// with twigs; the crown is the chest and shoulders, a soft glow there.
  /// A tree IN the body (review: prongs above the head read as antlers).
  static List<(List<(double, double)>, double, double, bool)> get _branches => [
        ([(0, 0.42), (0.005, 0.52), (-0.004, 0.62), (0, 0.7), (0, 0.77)], 0, 0.3, true),
        for (final s in [-1.0, 1.0]) ...[
          // the big limbs: out from the trunk, sweeping up to the shoulder
          ([(0, 0.62), (s * 0.05, 0.66), (s * 0.1, 0.71), (s * 0.15, 0.76), (s * 0.19, 0.785)], 0.2, 0.55, true),
          // and on a little way down the upper arm, curling
          ([(s * 0.19, 0.785), (s * 0.215, 0.76), (s * 0.23, 0.725), (s * 0.235, 0.69)], 0.5, 0.75, false),
          // higher, smaller limbs towards the collarbones
          ([(0, 0.7), (s * 0.04, 0.735), (s * 0.08, 0.765), (s * 0.11, 0.785)], 0.35, 0.65, false),
          // twigs
          ([(s * 0.1, 0.71), (s * 0.115, 0.745), (s * 0.12, 0.77)], 0.5, 0.8, false),
          ([(s * 0.05, 0.66), (s * 0.075, 0.665), (s * 0.1, 0.675)], 0.55, 0.85, false),
          ([(s * 0.15, 0.76), (s * 0.17, 0.74), (s * 0.185, 0.725)], 0.65, 0.95, false),
        ],
      ];

  /// Where leaves and fruit come, in the order they're added (in the crown:
  /// along the limbs; fruit hanging just under them).
  static const _leafAt = [
    (0.12, 0.775), (-0.12, 0.775), (0.07, 0.69), (-0.07, 0.69), (0.17, 0.77), (-0.17, 0.77), (0.04, 0.745),
    (-0.04, 0.745), (0.215, 0.74), (-0.215, 0.74), (0.13, 0.73), (-0.13, 0.73), (0.09, 0.755), (-0.09, 0.755),
  ];
  static const _fruitAt = [
    (0.1, 0.695), (-0.1, 0.695), (0.165, 0.735), (-0.165, 0.735), (0.05, 0.645), (-0.05, 0.645), (0.225, 0.705),
    (-0.225, 0.705),
  ];

  BreathFrame frame(BodyModel body, double angle) {
    final f = BreathFrame(_light, 0);
    final top = body.top;
    Projected p(Vec3 v) => body.project(v, angle);
    Vec3 at((double, double) xz, [double y = -0.06]) => Vec3(xz.$1, y, xz.$2 * top);
    final big = <List<Projected>>[], small = <List<Projected>>[];
    for (final (pts, from, to, main) in _branches) {
      final t = ((grown - from) / (to - from)).clamp(0.0, 1.0);
      if (t <= 0) continue;
      final s = BreathFlow._sample([for (final q in pts) at(q)], 0.01);
      final n = math.max(1, (t * (s.length - 1)).round());
      (main ? big : small).add([for (final v in s.take(n + 1)) p(v)]);
    }
    // the crown: a soft glow over the chest and shoulders as it grows
    if (grown > 0.3) {
      final a = ((grown - 0.3) / 0.7).clamp(0.0, 1.0);
      for (final c in [at((0, 0.73), -0.02), at((0.12, 0.75), -0.02), at((-0.12, 0.75), -0.02)]) {
        f.outside.add(BreathOrb(p(c), 0.09, _light, 0.14 * a));
      }
    }
    if (big.isNotEmpty) f.outside.add(BreathTree(big, 0.01, _light, 0.9));
    if (small.isNotEmpty) f.outside.add(BreathTree(small, 0.005, _light, 0.85));
    final leafLines = <List<Projected>>[];
    for (var i = 0; i < math.min(leaves, _leafAt.length * 2); i++) {
      final c = at(_leafAt[i % _leafAt.length], i < _leafAt.length ? -0.07 : -0.05);
      final a = (i * 2.4) % math.pi;
      final d = Vec3(math.cos(a) * 0.008, 0, math.sin(a) * 0.008);
      leafLines.add([p(c - d), p(c + d)]);
    }
    if (leafLines.isNotEmpty) f.outside.add(BreathTree(leafLines, 0.02, _leaf, 0.95));
    final fruitLines = <List<Projected>>[];
    for (var i = 0; i < math.min(fruit, _fruitAt.length * 2); i++) {
      final c = at(_fruitAt[i % _fruitAt.length], -0.07) - Vec3(0, 0, 0.012 * top);
      fruitLines.add([p(c), p(c - Vec3(0, 0, 0.003))]);
    }
    if (fruitLines.isNotEmpty) f.outside.add(BreathTree(fruitLines, 0.022, _fruit, 1));
    return f;
  }
}
