import 'dart:math' as math;

/// How the mist goes from one part of the body to the next: along the way up
/// through it, never fading out of one and into another (user, 28 Dec 2026:
/// "actually travelling up to the next areas, not just appearing").
///
/// A part is a window on the figure's route (areas.json): legs and torso 0 to
/// 0.55, the arms from the shoulder 0.55 to the fingertips 0.8, the neck and
/// head from 0.96. Its leading edge goes first and the rest is drawn after it.
class MistTravel {
  MistTravel._();
  static const seconds = 5.0;
  static const shoulder = 0.55, neck = 0.93;

  static double _ease(double t) {
    final k = t.clamp(0.0, 1.0);
    return k * k * (3 - 2 * k);
  }

  static double _mix(double a, double b, double k) => a + (b - a) * k;

  /// The windows the mist fills [t] (0 to 1) of the way, each with its
  /// strength.
  static List<((double, double), double)> at((double, double) from, (double, double) to, double t) {
    if (t <= 0) return [(from, 1)];
    if (t >= 1) return [(to, 1)];
    // (down again is the same way, backwards)
    if (to.$1 < from.$1) return at(to, from, 1 - t);
    if (from.$1 < neck && to.$1 >= neck) {
      // into the neck: up from the chest, and back up the arms, to the
      // shoulders; and on from there
      // (each window is soft at its edges: kept wide enough to be seen, and
      // the neck well lit before the shoulders go)
      final gather = _ease(t / 0.55), left = 1 - _ease((t - 0.6) / 0.35), lit = _ease((t - 0.25) / 0.25);
      final hi = math.min(from.$2, shoulder + 0.07);
      return [
        if (left > 0.001) ((_mix(from.$1, shoulder - 0.06, gather), _mix(from.$2, hi, gather)), left),
        if (lit > 0.001) ((neck, _mix(neck + 0.08, to.$2, _ease((t - 0.25) / 0.6))), lit),
      ];
    }
    return [((_mix(from.$1, to.$1, _ease((t - 0.25) / 0.75)), _mix(from.$2, to.$2, _ease(t / 0.7))), 1)];
  }
}
