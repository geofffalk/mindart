import 'dart:math' as math;

/// A level of the three flights (Beastie Drift, Star Drift, Cave Flight): not
/// one way of breathing, chosen beforehand, but a run of them, each for about a
/// minute (user, 28 Dec 2026: "a mixture with levels, cycling through the
/// breathing styles - starting with box breathing"; "we don't want user to
/// preselect pattern"). Each level asks a little longer of all three.
class JourneyLevel {
  JourneyLevel._(this.number, this.holds, this.stages);

  /// 1 to [levels].
  final int number;

  /// False for whoever should leave breath-holds out: three ways of breathing
  /// without any, and scores of their own.
  final bool holds;

  /// Each stage: its name, its breath (seconds in, held, out, held), and how
  /// many of them.
  final List<(String, List<double>, int)> stages;
  static const levels = 6;

  static JourneyLevel of(int number, {bool holds = true}) {
    number = number.clamp(1, levels);
    final n = number - 1.0, side = 4 + 0.5 * n;
    (String, List<double>, int) stage(String name, List<double> sides) =>
        (name, sides, math.max(3, (58 / sides.reduce((a, b) => a + b)).round()));
    return JourneyLevel._(
        number,
        holds,
        holds
            ? [
                stage('Box Breathing', [side, side, side, side]),
                stage('Longer Out-breath', [4 + 0.35 * n, 0, 6 + 0.7 * n, 0]),
                // (no hold is ever longer than 4-7-8's own seven seconds)
                stage('4-7-8', [3 + 0.35 * n, math.min(7, 5 + 0.5 * n), 6 + 0.7 * n, 0]),
              ]
            : [
                stage('Longer Out-breath', [4 + 0.35 * n, 0, 6 + 0.6 * n, 0]),
                stage('Long Swell', [4.5 + 0.4 * n, 0, 5.5 + 0.5 * n, 0]),
                stage('Deep Sigh', [4 + 0.3 * n, 0, 7 + 0.7 * n, 0]),
              ]);
  }

  String get id => 'journey_$number${holds ? '' : '_open'}';
  String get name => 'Level $number';
  int get rounds => stages.fold(0, (a, s) => a + s.$3);
  JourneyLevel? get next => number < levels ? of(number + 1, holds: holds) : null;

  /// The stage [round] is in.
  int stageOf(int round) {
    var r = round;
    for (final (i, s) in stages.indexed) {
      if (r < s.$3) return i;
      r -= s.$3;
    }
    return stages.length - 1;
  }

  List<double> at(int round) => stages[stageOf(round)].$2;
}

/// One stretch of a level: up with the breath in (part 0), held at the top
/// (1), down with the breath out (2), held at the foot (3).
class BreathLeg {
  final int round, part;
  final double start, seconds;
  const BreathLeg(this.round, this.part, this.start, this.seconds);
  double get end => start + seconds;
  bool get hold => part.isOdd;
}

/// The way through a level. It keeps in step with the wearer without ever
/// stopping ([flow]).
class BreathWay {
  BreathWay(this.level) {
    var t = leadIn;
    for (var r = 0; r < level.rounds; r++) {
      final sides = level.at(r);
      for (var part = 0; part < 4; part++) {
        if (sides[part] <= 0) continue;
        legs.add(BreathLeg(r, part, t, sides[part]));
        t += sides[part];
      }
    }
    end = t;
  }

  static const leadIn = 3.0;
  final JourneyLevel level;
  final List<BreathLeg> legs = [];
  late double end;

  int _index(double t) {
    if (t < leadIn || t >= end) return -1;
    return legs.indexWhere((l) => t < l.end);
  }

  /// The leg at [t]; null before the first breath in, and after the last.
  BreathLeg? legAt(double t) {
    final i = _index(t);
    return i < 0 ? null : legs[i];
  }

  List<double> _sides(double t) => level.at(legAt(t)?.round ?? (t < leadIn ? 0 : level.rounds - 1));

  /// Seconds the breath in, and out, should take about now.
  double riseFor(double t) => _sides(t)[0];
  double sinkFor(double t) => _sides(t)[2];

  /// 0 the floor .. 1 the roof.
  double heightAt(double t) {
    final l = legAt(t);
    if (l == null) return 0;
    final k = (t - l.start) / l.seconds;
    return switch (l.part) { 0 => k, 1 => 1, 2 => 1 - k, _ => 0 };
  }

  /// How far through it all, 0 to 1: how hard it may be.
  double along(double t) => (t / end).clamp(0.0, 1.0);

  /// Moves the legs from [index] on, so that the first of them starts at
  /// [start]: a round laid where the wearer's own breath is.
  void lay(int index, double start) {
    if (index >= legs.length) return;
    final by = start - legs[index].start;
    for (var i = index; i < legs.length; i++) {
      final l = legs[i];
      legs[i] = BreathLeg(l.round, l.part, l.start + by, l.seconds);
    }
    end = legs.last.end;
  }

  bool? _was;
  double _pace = 1, _usual = 1, _owed = 0;
  static const slowest = 0.75, quickest = 1.3;

  /// How fast the flight goes just now; it only ever changes gently.
  double get pace => _pace;

  /// How much of [dt] the flight moves on. It never waits and never leaps:
  /// turning sooner or later than the way does only makes it go a little
  /// quicker or slower for a while.
  double flow(double t, double dt, bool? breathingIn, {bool follow = true}) {
    if (breathingIn != null) {
      if (follow && _was != null && _was != breathingIn) {
        double? off;
        for (final l in legs) {
          if (l.part != (breathingIn ? 0 : 2)) continue;
          if (off == null || (l.start - t).abs() < off.abs()) off = l.start - t;
        }
        // (further out than this it's another breath altogether)
        if (off != null && off.abs() < 5) {
          _owed = off;
          _usual = (_usual + off * 0.05).clamp(0.8, 1.25);
        }
      }
      _was = breathingIn;
    }
    if (!follow) _owed = 0;
    final want = (_usual + _owed / 3).clamp(slowest, quickest);
    _pace += (want - _pace) * (1 - math.exp(-dt / 0.7));
    _owed -= (_pace - _usual) * dt;
    return dt * _pace;
  }
}
