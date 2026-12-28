import 'dart:math' as math;

/// A level of Star Drift or Beastie Drift: a breathing approach, named as
/// such, and how far on in it. Its flight is that breath, growing a little
/// longer and deeper; the next level begins where this one ends (user, 28 Dec
/// 2026: breathing the pattern is how you win).
class BreathLevel {
  final BreathApproach approach;

  /// 1, 2 or 3.
  final int number;

  /// Seconds in, held full, out, held empty: in the first round, and in the
  /// last few.
  final List<double> from, to;
  const BreathLevel(this.approach, this.number, this.from, this.to);

  String get id => '${approach.id}_$number';
  String get name => '${approach.name}, Level $number';

  static double _sum(List<double> v) => v.fold(0, (a, b) => a + b);

  /// About three minutes of it.
  int get rounds => (180 / ((_sum(from) + 3 * _sum(to)) / 4)).round();

  List<double> at(int round) {
    // (at its longest for the last half)
    final k = math.min(1.0, round / math.max(1, rounds * 0.5));
    return [for (var i = 0; i < 4; i++) from[i] + (to[i] - from[i]) * k];
  }

  static String _s(double v) => v == v.roundToDouble() ? '${v.round()}' : '$v';

  /// "4, 4, 4, 4 growing to 5, 5, 5, 5" (the holds there are).
  String get words {
    String say(List<double> v) => [for (var i = 0; i < 4; i++) if (from[i] > 0) _s(v[i])].join('-');
    return '${say(from)}, growing to ${say(to)} seconds';
  }

  BreathLevel? get next => number < approach.levels.length ? approach.levels[number] : null;
}

class BreathApproach {
  final String id, name, words;
  final List<List<double>> _steps;
  const BreathApproach(this.id, this.name, this.words, this._steps);

  /// Each level from one step to the next.
  List<BreathLevel> get levels => [for (var i = 0; i + 1 < _steps.length; i++) BreathLevel(this, i + 1, _steps[i], _steps[i + 1])];
}

/// Easiest first. No hold is ever longer than 4-7-8's own seven seconds.
const breathApproaches = [
  BreathApproach('even', 'Even Breathing', 'In and out alike, smooth and round', [
    [4, 0, 4, 0],
    [5, 0, 5, 0],
    [6, 0, 6, 0],
    [7, 0, 7, 0],
  ]),
  BreathApproach('long', 'Longer Out-breath', 'Out for longer than in. For settling', [
    [4, 0, 6, 0],
    [4.5, 0, 7, 0],
    [5, 0, 8, 0],
    [6, 0, 10, 0],
  ]),
  BreathApproach('box', 'Box Breathing', 'In, hold, out, hold, all the same', [
    [4, 4, 4, 4],
    [5, 5, 5, 5],
    [6, 6, 6, 6],
    [7, 7, 7, 7],
  ]),
  BreathApproach('478', '4-7-8', 'In, a long hold, and out slowly. The deepest', [
    [3, 5, 6, 0],
    [3.5, 6, 7, 0],
    [4, 7, 8, 0],
    [5, 7, 10, 0],
  ]),
];

/// One stretch of a level: up with the breath in (part 0), held at the top
/// (1), down with the breath out (2), held at the foot (3).
class BreathLeg {
  final int round, part;
  final double start, seconds;
  const BreathLeg(this.round, this.part, this.start, this.seconds);
  double get end => start + seconds;
  bool get hold => part.isOdd;
}

/// The way through a level. It keeps in step with the wearer: at each turn it
/// waits for them, and if they turn sooner it hurries on to where they are.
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
  final BreathLevel level;
  final List<BreathLeg> legs = [];
  late final double end;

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

  double _waited = 0;
  bool waiting = false;
  static const hurry = 2.5, longestWait = 6.0;

  /// How much of [dt] the flight moves on, with the wearer's breath going
  /// [breathingIn] and their ship at [height].
  double step(double t, double dt, bool? breathingIn, double height) {
    waiting = false;
    if (breathingIn == null || t >= end) return dt;
    final i = _index(t);
    final l = i < 0 ? null : legs[i];
    final next = l == null ? legs.first : (i + 1 < legs.length ? legs[i + 1] : null);
    final left = (l?.end ?? leadIn) - t;
    // does this stretch end with the breath turning, and which way?
    final turn = next != null && !next.hold ? next.part == 0 : null;
    if (turn != null && breathingIn != turn) {
      if (left > dt) {
        _waited = 0;
        return dt;
      }
      // here already, and they haven't turned yet: it waits for them
      _waited += dt;
      if (_waited < longestWait || l == null) {
        waiting = true;
        return 0;
      }
    } else if (l != null) {
      final inward = l.part < 2;
      // turned before the way did: on to where they are (a breath cut short
      // near the start of its way isn't followed)
      if (breathingIn != inward && (l.hold || (inward ? height > 0.6 : height < 0.4))) {
        _waited = 0;
        return dt * hurry;
      }
    }
    _waited = 0;
    return dt;
  }

  static const _words = ['Breathe in', 'Hold', 'Breathe out', 'Hold'];

  /// What to do now, and for how long.
  String cue(double t) {
    final l = legAt(t);
    if (waiting) return l == null ? 'Breathe in to set off' : (l.part < 2 ? 'And out' : 'And in');
    if (l == null) return t < leadIn ? 'Get ready to breathe in' : 'Home';
    return '${_words[l.part]}  ${(l.end - t).ceil()}';
  }
}
