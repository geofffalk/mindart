import 'dart:math' as math;

import 'cave_flight.dart';

/// Something to steer round: a rock, or ([length] > 0) a belt of them along
/// the floor or the roof, to be held above or below.
class DriftRock {
  final double at, height, radius, length;
  /// For its shape and turning.
  final int seed;
  bool passed = false;
  DriftRock(this.at, this.height, this.radius, this.seed, {this.length = 0});

  double get end => at + length;
}

/// Star Drift: open space, and rocks. The easy one: at first a few small
/// rocks and all the room to breathe as you like; slowly more of them, and
/// larger, and belts that ask for a pause.
///
/// Fair by how it's made: a comfortable way through (ordinary breaths, uneven,
/// with some pauses) is laid out first, and nothing is ever put near it. The
/// player needn't find that one: at the start nearly any way will do.
class StarDrift extends BreathFlight {
  StarDrift({int seed = 1}) : _rnd = math.Random(seed) {
    _way.add((0.0, 0.0));
    _grow();
  }

  final math.Random _rnd;

  @override
  String get id => 'drift';

  /// Seconds from floor to roof, and back: a slow, easy breath from the
  /// start, and slower as it goes on (user, 28 Dec 2026: an ordinary breath's
  /// length was far too quick to breathe slowly by).
  static double riseFor(double t) => 4.2 + 1.3 * hard(t);
  static double sinkFor(double t) => 5.0 + 1.5 * hard(t);

  /// Seconds across the space the rules measure a rock's radius in: one
  /// height is this many seconds long, so a rock is round on the screen.
  static const heightInSeconds = 3.6;
  static const ahead = 24.0, firstRock = 9.0;

  final List<DriftRock> rocks = [];
  final List<(double, double)> _way = []; // the way through: (time, height)
  double _nextRock = firstRock, _nextLight = 4;
  int _seeds = 0;

  /// How hard it is at [t]: 0 at the start, 1 after about four minutes.
  static double hard(double t) => (t / 240).clamp(0.0, 1.0);

  /// Every minute, a clearing.
  static bool clearing(double t) => t > 30 && t % 60 > 50;
  @override
  bool get resting => time > 30 && clearing(time);

  /// How near the way through a rock may come.
  static double room(double t) => 0.36 - 0.1 * hard(t);

  double wayAt(double t) {
    for (var i = _way.length - 1; i > 0; i--) {
      final (t0, h0) = _way[i - 1];
      final (t1, h1) = _way[i];
      if (t >= t0) return h0 + (h1 - h0) * ((t - t0) / (t1 - t0)).clamp(0.0, 1.0);
    }
    return _way.first.$2;
  }

  void _grow() {
    while (_way.last.$1 < time + ahead + 12) {
      final (t, h) = _way.last;
      final up = h < 0.5;
      // sometimes a pause first: longer ones as it goes on, never over 4 s
      if (_rnd.nextDouble() < 0.25 + 0.3 * hard(t) && _way.length > 2 && _way[_way.length - 2].$2 != h) {
        _way.add((t + 1.5 + _rnd.nextDouble() * (1 + 1.5 * hard(t)), h));
        continue;
      }
      final far = up ? 1 - 0.2 * _rnd.nextDouble() : 0.2 * _rnd.nextDouble();
      final usual = (far - h).abs() * (up ? riseFor(t) : sinkFor(t));
      _way.add((t + usual * (1.05 + 0.5 * _rnd.nextDouble()), far));
    }
    while (_nextRock < time + ahead) {
      final t = _nextRock, k = hard(t);
      _nextRock += (6.5 - 5.3 * math.sqrt(k)) * (0.7 + 0.6 * _rnd.nextDouble());
      if (clearing(t) || clearing(t + 3)) continue;
      if (t > 40 && _rnd.nextDouble() < 0.12 + 0.12 * k) {
        // a belt, where the way through stays clear of it all along
        final low = _rnd.nextBool();
        final long = 2.0 + 2 * k;
        final edge = low ? 0.0 : 1.0;
        final radius = 0.12 + 0.08 * k;
        if (_clear(t - 0.4, t + long + 0.4, edge, radius)) {
          rocks.add(DriftRock(t, edge, radius, _seeds++, length: long));
          continue;
        }
      }
      final radius = (0.032 + 0.1 * k) * (0.75 + 0.5 * _rnd.nextDouble());
      for (var tries = 0; tries < 8; tries++) {
        final h = -0.05 + 1.1 * _rnd.nextDouble();
        if (!_clear(t - radius * heightInSeconds, t + radius * heightInSeconds, h, radius)) continue;
        rocks.add(DriftRock(t, h, radius, _seeds++));
        break;
      }
    }
    while (_nextLight < time + ahead) {
      lights.add(CaveLight(_nextLight, wayAt(_nextLight)));
      _nextLight += 1.6 + _rnd.nextDouble();
    }
    rocks.removeWhere((r) => r.end < time - 8);
    lights.removeWhere((l) => l.at < time - 8);
    while (_way.length > 2 && _way[1].$1 < time - 8) {
      _way.removeAt(0);
    }
  }

  bool _clear(double from, double to, double h, double radius) {
    for (var t = from; t <= to; t += 0.1) {
      if ((wayAt(t) - h).abs() < radius + room(t)) return false;
    }
    return true;
  }

  /// The ship is inside [r] (a little kinder than it looks).
  bool hits(DriftRock r) {
    if (time < r.at - r.radius * heightInSeconds || time > r.end + r.radius * heightInSeconds) return false;
    final along = time < r.at ? r.at - time : (time > r.end ? time - r.end : 0.0);
    final dx = along / heightInSeconds, dy = height - r.height;
    return math.sqrt(dx * dx + dy * dy) < r.radius + 0.02;
  }

  double _clean = 0;

  @override
  List<FlightEvent> tick(double dt, bool? breathingIn, {double? stroke}) {
    if (over || dt <= 0) return const [];
    final events = <FlightEvent>[];
    time += dt;
    final was = _wasInNow;
    if (breathingIn != null) steer(dt, breathingIn, 1 / riseFor(time), 1 / sinkFor(time), stroke);
    // a long, full breath, in or out, is what this game is for: a sweep of
    // most of the height earns more than any light or rock
    if (breathingIn != null) {
      if (was != null && was != breathingIn) {
        if ((height - _from).abs() >= longSweep) {
          cleanBreaths++;
          score += 25;
          events.add(FlightEvent.cleanBreath);
        }
        _from = height;
      }
    }
    _wasInNow = breathingIn ?? _wasInNow;
    takeLights(events);
    for (final r in rocks) {
      if (r.passed || r.end > time) {
        if (!shaken && breathingIn != null && hits(r)) {
          // (nobody is out in the first three quarters of a minute)
          if (shields > 1 || time > 45) shields--;
          safeUntil = time + 4;
          _clean = 0;
          events.add(FlightEvent.bump);
          if (shields <= 0) {
            over = true;
            events.add(FlightEvent.over);
            return events;
          }
        }
        continue;
      }
      r.passed = true;
      score += 5 + (100 * r.radius).round();
    }
    // three quarters of a minute untouched mends a shield
    _clean += dt;
    if (_clean > 45 && shields < 3) {
      shields++;
      _clean = 0;
    }
    _grow();
    return events;
  }

  bool? _wasInNow;
  double _from = 0;

  /// This share of the height in one breath, in or out, is a long one.
  static const longSweep = 0.7;
}
