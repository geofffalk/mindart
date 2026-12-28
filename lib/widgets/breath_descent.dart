import 'dart:math' as math;
import 'dart:ui';

import '../models/body_model.dart';
import 'breath_flow.dart';

/// Breath Calming (Inner Lands): a cloud of mist that starts high, about the
/// head, and is breathed down through the body: each out-breath presses it
/// lower, each in-breath lifts it a touch and gathers it, until it sinks out
/// of the soles into the earth (the roots carry it on: [earthOf]). Its colour
/// cools on the way down.
///
/// [levelOf]: the height of its middle, 1 the crown, 0 the soles, below 0
/// gone into the ground.
class BreathDescent extends BreathFlow {
  final double Function() levelOf;
  final Color high, low;
  /// On Paper, whose route map runs on from the arms to the neck with no gap
  /// (the glass one's is moved on by 0.16).
  final bool paper;

  const BreathDescent({
    required this.levelOf,
    required super.phaseOf,
    required this.high,
    required this.low,
    required super.look,
    this.paper = false,
  }) : super(soothe: low, old: high, changeOf: _none);

  static double _none() => 0;

  /// Half the cloud's height.
  static const half = 0.13;

  /// How far it has gone into the ground (0..1) at [level].
  static double earthOf(double level) => ((0.06 - level) / 0.3).clamp(0.0, 1.0);

  /// Its colour at a height: from [high] through rose and violet to [low]
  /// (straight from orange to blue it would go grey halfway).
  static Color colourAt(Color high, Color low, double level) {
    const rose = Color(0xFFF0719E), violet = Color(0xFF9C78F5);
    final t = ((0.9 - level) / 0.75).clamp(0.0, 1.0) * 3;
    if (t < 1) return Color.lerp(high, rose, t)!;
    if (t < 2) return Color.lerp(rose, violet, t - 1)!;
    return Color.lerp(violet, low, t - 2)!;
  }

  /// The stretch of the body between heights [lo] and [hi], as windows on
  /// the route maps (see areas.json): neck and head, the torso and legs,
  /// and the arms, whose route runs from the shoulder out to the fingertips
  /// while their height runs down.
  static List<(double, double)> windows(double lo, double hi, {bool paper = false}) {
    const neck = 0.835, shoulder = 0.8, fingers = 0.43;
    final out = <(double, double)>[];
    if (hi > neck) {
      final from = paper ? 0.8 : 0.96;
      double r(double h) => from + (h - neck) / (1 - neck) * 0.2;
      // (on Paper the neck starts right where the fingertips end: a little
      // above it, so the hands don't light with the head)
      final a = r(math.max(lo, neck));
      out.add((paper ? math.max(a, 0.84) : (lo < neck ? 0.92 : a), hi >= 0.99 ? 1.2 : r(hi)));
    }
    if (lo < neck && hi > 0) {
      double r(double h) => (h / neck * 0.55).clamp(0.0, 0.55);
      // (a little past its top while it crosses the neck: the windows' soft
      // edges would leave the collarbones bare)
      out.add((r(math.max(lo, 0)), hi >= neck ? 0.6 : r(hi)));
    }
    if (lo < shoulder && hi > fingers) {
      double r(double h) => 0.55 + (shoulder - h) / (shoulder - fingers) * 0.25;
      out.add((r(math.min(hi, shoulder)), r(math.max(lo, fingers))));
    }
    return out;
  }

  @override
  BreathFrame frameOn({required double top, required Projected Function(Vec3) project, required Vec3 place}) {
    final level = levelOf();
    final ph = phaseOf() % 1.0;
    // full at the end of the in-breath: gathered and bright
    final full = ph < 0.5 ? ph * 2 : 2 - ph * 2;
    final colour = colourAt(high, low, level);
    final f = BreathFrame(colour, 0);
    final gone = earthOf(level);
    final strength = (0.62 + 0.28 * full) * (1 - gone);
    if (strength > 0.01) {
      final h = half * (1 + 0.12 * full);
      final parts = windows(level - h, level + h, paper: paper);
      for (final (i, (a, b)) in parts.indexed) {
        if (i == 0) {
          f.diffuse = (a, b, strength);
        } else {
          f.alsoDiffuse.add((a, b, strength));
        }
      }
    }
    // the breath itself, a small light at the nostrils: in, then out
    final at = Vec3(0, -0.104, 0.902 * top);
    if (ph < 0.5) {
      final from = Vec3(0, -0.25, 0.885 * top);
      final u = ph * 2;
      f.outside.add(BreathOrb(project(from + (at - from) * u), 0.03 - 0.012 * u, low, 0.55 * (1 - u * 0.5)));
    } else {
      final u = (ph - 0.5) * 2;
      final to = Vec3(0, -0.24, 0.86 * top);
      f.outside.add(BreathOrb(project(at + (to - at) * u), 0.018 + 0.02 * u, colour, 0.45 * (1 - u)));
    }
    return f;
  }
}
