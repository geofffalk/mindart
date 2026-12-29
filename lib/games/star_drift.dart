import 'dart:math' as math;

import 'breath_way.dart';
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

/// A flight whose way through is the breath of its level (Star Drift, Beastie
/// Drift). It never stops, and nobody is told when to breathe. Flown to its
/// end, it is won.
abstract class LevelFlight extends BreathFlight {
  LevelFlight(JourneyLevel level) : way = BreathWay(level);
  final BreathWay way;

  double wayAt(double t) => way.heightAt(t);
  @override
  JourneyLevel get level => way.level;
  @override
  bool get resting => false;

  /// Seconds of flight in view ahead, and a little: nothing appears nearer.
  static const inView = 11.0;

  /// The way has been laid from the wearer's own breath, so what comes into
  /// view is in step with them.
  bool laid = false;
  double? _inAt; // when they last began to breathe in
  bool? _breath;

  /// Lays it, from leg [leg] on, once there's a breath in to lay it from.
  void layFrom(int leg, bool? breathingIn) {
    if (breathingIn != null) {
      if (breathingIn && _breath != true) _inAt = time;
      _breath = breathingIn;
    }
    if (laid || leg >= way.legs.length) return;
    final from = _inAt;
    if (from == null && time < 6) return; // (no breath in yet: a moment more)
    way.lay(leg, from ?? time);
    laid = true;
  }

  /// How far the flight moves on in [dt].
  double onward(double dt, bool? breathingIn) => way.flow(time, dt, breathingIn, follow: laid);
  bool get home => laid && time >= way.end;

  bool? _wasIn;
  double _from = 0;

  // ---- holds. The glasses tell one half a second to a second after the breath
  // stopped, and the ship has sunk or climbed on meanwhile: it glides back to
  // where it was (user, 29 Dec 2026: "holds are getting read as exhales")
  bool _held = false, _wasHeld = false;
  double _heldSince = 0, _now = 0, _back = 0;
  final _been = <(double, double)>[]; // (when, height)

  /// How far the glide back moved it this frame: not the breath's doing.
  double glided = 0;

  /// What the glasses' own gates say, each frame before [tick]: the breath is
  /// [held], and since when.
  void hears({required bool held, required double since}) {
    _held = held;
    _heldSince = since;
  }

  void _settle(double dt) {
    _now += dt;
    glided = 0;
    if (_held && !_wasHeld) {
      final at = _now - math.min(_heldSince, 1.6);
      for (final (t, h) in _been) {
        if (t < at) continue;
        _back = h - height;
        break;
      }
    } else if (!_held) {
      _back = 0;
      _been.add((_now, height));
      _been.removeWhere((b) => b.$1 < _now - 1.8);
    }
    _wasHeld = _held;
    if (_back == 0) return;
    final step = _back * (1 - math.exp(-dt / 0.22));
    _back -= step;
    final before = height;
    height = (height + step).clamp(0.0, 1.0);
    glided = height - before;
  }

  /// This share of the height in one breath, in or out, is a long one.
  static const longSweep = 0.7;

  /// Steers, and moves time on in step with the breath. False when the
  /// flight is over: home.
  bool fly(double dt, bool? breathingIn, double? stroke, List<FlightEvent> events) {
    if (breathingIn != null) {
      steer(dt, breathingIn, 1 / way.riseFor(time), 1 / way.sinkFor(time), stroke);
      _settle(dt);
      final was = _wasIn;
      if (was != null && was != breathingIn) {
        // a long, full breath, in or out, is what these games are for: a
        // sweep of most of the height earns more than anything else
        if ((height - _from).abs() >= longSweep) {
          cleanBreaths++;
          score += 25;
          events.add(FlightEvent.cleanBreath);
        }
        _from = height;
      }
      _wasIn = breathingIn;
    }
    time += onward(dt, breathingIn);
    if (!home) return true;
    won = over = true;
    score += 200 + 50 * shields;
    events.add(FlightEvent.over);
    return false;
  }

  /// Bumped: a shield gone. (Nobody is out in the first half minute.)
  bool knocked(List<FlightEvent> events, double safeFor) {
    if (shields > 1 || time > 33) shields--;
    safeUntil = time + safeFor;
    events.add(FlightEvent.bump);
    if (shields > 0) return false;
    over = true;
    events.add(FlightEvent.over);
    return true;
  }
}

/// Star Drift: open space, and rocks. The way through is the level's breath,
/// growing longer and deeper, and the lights lie along it; the rocks are
/// where a shallow or a hurried breath would leave the ship.
class StarDrift extends LevelFlight {
  StarDrift({int seed = 1, JourneyLevel? level})
      : _rnd = math.Random(seed),
        super(level ?? JourneyLevel.of(1));

  final math.Random _rnd;

  @override
  String get id => 'drift_${way.level.id}';

  /// Seconds across the space the rules measure a rock's radius in: one
  /// height is this many seconds long, so a rock is round on the screen.
  static const heightInSeconds = 3.6;
  static const ahead = 16.0;

  final List<DriftRock> rocks = [];

  @override
  String? get stage => level.stages[level.stageOf(way.legs[(_leg - 1).clamp(0, way.legs.length - 1)].round)].$1;
  @override
  bool get home => super.home && _leg >= way.legs.length;

  /// Lights there have been.
  int lit = 0;
  int _leg = 0, _seeds = 0;

  /// How near the way through a rock may come.
  double room(double t) => 0.34 - 0.06 * way.along(t);

  void _grow() {
    if (!laid) return;
    while (_leg < way.legs.length && way.legs[_leg].start < time + ahead) {
      final l = way.legs[_leg++], k = way.along(l.start);
      // the lights: along the top and the foot, where a hold is (told a little
      // late, it costs nothing there: the ship can go no further), and where
      // the breath turns; on the way up and down only from Level 2 (user, 28
      // Dec 2026)
      void light(double t) {
        if (t < time + LevelFlight.inView) return; // (never out of nowhere)
        lights.add(CaveLight(t, wayAt(t)));
        lit++;
      }

      final first = way.level.number == 1, next = _leg < way.legs.length ? way.legs[_leg] : null;
      final turns = !l.hold && !(next?.hold ?? false);
      if (l.hold || !first) {
        for (var t = l.start + 0.5; t < l.end; t += l.hold ? 1.0 : 1.5) {
          light(t);
        }
      }
      if (turns && first && next != null) {
        light(l.end - 0.35);
        light(l.end + 0.35);
      }
      if (l.round == 0 && l.part < 1) continue; // the first breath is clear
      if (l.hold && l.round > 1 && _rnd.nextDouble() < 0.4) {
        // a belt along the other side: this is where the holding is
        _rock(DriftRock(l.start + 0.4, 1 - wayAt(l.start + 0.1).roundToDouble(), 0.12 + 0.07 * k, _seeds++, length: l.seconds - 0.8));
      }
      // more of them, and larger, as it goes on
      final count = (l.seconds / 4 * (l.hold ? 0.9 + 1.5 * k : 0.45 + 1.0 * k) + _rnd.nextDouble() * 0.6).floor();
      for (var i = 0; i < count; i++) {
        final radius = (0.045 + 0.075 * k) * (0.8 + 0.4 * _rnd.nextDouble());
        for (var tries = 0; tries < 12; tries++) {
          final t = l.start + l.seconds * (i + _rnd.nextDouble()) / count;
          // (in a hold, across the middle: nobody holding is there)
          final h = l.hold ? 0.32 + 0.36 * _rnd.nextDouble() : _rnd.nextDouble();
          if (!_clear(t - radius * heightInSeconds, t + radius * heightInSeconds, h, radius)) continue;
          _rock(DriftRock(t, h, radius, _seeds++));
          break;
        }
      }
    }
    rocks.removeWhere((r) => r.end < time - 8);
    lights.removeWhere((l) => l.at < time - 8);
  }

  void _rock(DriftRock r) {
    if (r.at - r.radius * heightInSeconds > time + LevelFlight.inView) rocks.add(r);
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
    layFrom(_leg, breathingIn);
    if (!fly(dt, breathingIn, stroke, events)) return events;
    takeLights(events);
    for (final r in rocks) {
      if (r.passed || r.end > time) {
        if (!shaken && breathingIn != null && hits(r)) {
          _clean = 0;
          if (knocked(events, 3)) return events;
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
}
