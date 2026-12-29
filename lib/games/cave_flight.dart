import 'dart:math' as math;

import 'breath_way.dart';

/// Cave Flight's rules, with no widgets in them (test/cave_flight_test.dart
/// plays it with real recorded breathing).
///
/// Breathing in lifts the ship, breathing out lowers it, and the caves are
/// the shape of a breath: which way it goes and for how long, never how hard.
/// A hold is the wearer's to make: the ship keeps level only while the breath
/// is really held, and goes on up or down, off the way and into the rock, if it
/// isn't (user, 29 Dec 2026: "you just lock to the path instead of listening to
/// breath"). The caves are wide enough for a turn told a little late, and a whole breath of
/// cave is always in view.
/// One stretch of cave: the way through goes from [from] to [to] (0 the
/// lowest, 1 the highest) between [start] and [end] seconds. [lift] and
/// [sink] are how fast the ship rises and falls here (heights a second).
class CavePart {
  final double start, end, from, to, lift, sink;
  /// Half the opening's height.
  final double gap;
  final int breath;
  /// An open chamber: nothing to hit, breathe as you like.
  final bool rest;
  const CavePart(this.start, this.end, this.from, this.to, this.lift, this.sink, this.gap, this.breath,
      {this.rest = false});
}

class CaveLight {
  final double at, height;
  bool taken = false;
  CaveLight(this.at, this.height);
}

enum FlightEvent { light, bump, cleanBreath, over, shot, nova }

/// A flight steered by breathing (Cave Flight, Star Drift): what the screen
/// shows, and how the breath moves the ship.
abstract class BreathFlight {
  /// The glasses say a turn about this long after it began: made up for by
  /// moving a little quicker just after one.
  static const lateness = 0.45;

  /// The level it flies, and the way of breathing it is in now, by name.
  JourneyLevel get level;
  String? get stage;

  /// Its high scores' name.
  String get id;
  double time = 0;

  /// 0 the floor .. 1 the roof. It stays level only at either end, which is
  /// where every hold is.
  double height = 0;
  int shields = 3;
  int score = 0;
  int cleanBreaths = 0;
  bool over = false;
  final List<CaveLight> lights = [];

  /// Bumped a moment ago: can't be again yet.
  bool get shaken => time < safeUntil;
  double safeUntil = 0;

  /// Waiting for a breath in to set off.
  bool get hovering => false;

  /// Over because it was flown to its end.
  bool won = false;

  /// Nothing to avoid just now.
  bool get resting;

  /// Moves on [dt] seconds. [stroke]: 1 breathing in, -1 out, 0 still,
  /// whatever the strength (fine control); null: only the breath's direction
  /// is known.
  List<FlightEvent> tick(double dt, bool? breathingIn, {double? stroke});

  double _catchUp = 0, _undo = 2;
  bool? _wasIn;

  /// A little to spare, so the top is always reached.
  static const reach = 1.06;

  void steer(double dt, bool breathingIn, double lift, double sink, [double? stroke]) {
    if (stroke != null) {
      // the ship goes while the air goes, at one pace; still is still. How long a breath is, is how far it goes
      _wasIn = breathingIn;
      _catchUp = 0;
      height = (height + stroke * (stroke > 0 ? lift : sink) * reach * dt).clamp(0.0, 1.0);
      return;
    }
    if (_wasIn != null && _wasIn != breathingIn) {
      _catchUp = lateness;
      // (resting on the floor or roof there was no wrong way to undo)
      _undo = height < 0.02 || height > 0.98 ? 1 : 2;
    }
    _wasIn = breathingIn;
    // just after a turn: what it missed while the turn was on its way, and
    // what it did wrong meanwhile
    var go = dt;
    if (_catchUp > 0) {
      final extra = math.min(_catchUp, dt * 1.6);
      _catchUp -= extra;
      go += extra * _undo;
    }
    height = (height + (breathingIn ? lift : -sink) * go).clamp(0.0, 1.0);
  }

  void takeLights(List<FlightEvent> events) {
    for (final l in lights) {
      if (!l.taken && (l.at - time).abs() < 0.12 && (l.height - height).abs() < 0.2) {
        l.taken = true;
        score += 10;
        events.add(FlightEvent.light);
      }
    }
  }
}

class CaveFlight extends BreathFlight {
  CaveFlight(this.level, {int seed = 1}) : _rnd = math.Random(seed) {
    _parts.add(const CavePart(-20, leadIn, 0.0, 0.0, 0.4, 0.4, open, -1, rest: true));
    _grow();
  }

  @override
  final JourneyLevel level;
  @override
  String? get stage => level.stages[level.stageOf(math.max(0, partAt(time + 2).breath))].$1;

  /// From Level 3 no two breaths are quite alike, and there are lights on the
  /// way between too.
  bool get varied => level.number > 2;

  /// Open space, between one way of breathing and the next: no rock at all,
  /// only the mouth of the cave behind and of the next ahead (user, 28 Dec
  /// 2026: when one can breathe freely, "just an opening").
  static const open = 3.2;
  final math.Random _rnd;

  /// Open water before the first cave: time to find the breath.
  static const leadIn = 6.0;

  /// This much cave always lies ahead.
  static const ahead = 24.0;

  @override
  String get id => 'cave_${level.id}';
  @override
  bool get resting => partAt(time).rest;

  static const restFor = 10.0;

  int streak = 0;
  double _hover = 0;
  bool _away = false;

  /// In the open, until the next breath in takes it into the cave.
  @override
  bool get hovering => _hover > 0.4;
  int _breathNow = -1;
  bool _bumpedThisBreath = false;

  /// How much of the pattern's full length is asked now: it starts well short
  /// (about an ordinary breath), lengthens while it goes well, and eases off
  /// after a bump. It never asks for quicker breathing as a challenge.
  double ease = 0.75;

  final List<CavePart> _parts = [];
  Iterable<CavePart> get parts => _parts;
  int _made = 0;

  void _grow() {
    while (_parts.last.end < time + ahead) {
      var t = _parts.last.end;
      var at = _parts.last.to;
      // open space between one way of breathing and the next, and at the end
      final between = _made > 0 && (_made >= level.rounds || level.stageOf(_made) != level.stageOf(_made - 1));
      if (between && !_parts.last.rest) {
        _parts.add(CavePart(t, t + (_made >= level.rounds ? 60 : restFor), at, 0, 0.35, 0.35, open, _made, rest: true));
        continue;
      }
      if (_made >= level.rounds) break; // (home)
      final e = ease, sides = level.at(_made);
      double uneven(double by) => 1 + (_rnd.nextDouble() - 0.5) * 2 * (varied ? by : 0.04);
      final inFor = sides[0] * e * uneven(0.16), out = sides[2] * e * uneven(0.16);
      double hold(double usual) => usual * e * uneven(0.1);
      final lift = 1 / inFor, sink = 1 / out;
      final gap = math.max(0.3, 0.42 - 0.012 * _made);
      void part(double seconds, double to) {
        if (seconds <= 0) return;
        // (steady caves are wider on the way up and down: the rock is for
        // the middle while the breath is held, not for passing through)
        _parts.add(CavePart(t, t + seconds, at, to, lift, sink, gap + (varied || at == to ? 0 : 0.1), _made));
        t += seconds;
        at = to;
      }

      final begins = t;
      part(inFor, 1);
      part(hold(sides[1]), 1);
      part(out, 0);
      // (a breath needs a moment at its foot, or the turn is a point)
      part(math.max(0.35, hold(sides[3])), 0);
      // the lights: along the top and the foot, where the holds and turns are
      // and a hold told late costs nothing; on the way between only in the
      // varied caves, the harder ones (user, 28 Dec 2026)
      void light(double s) => lights.add(CaveLight(s, middleAt(s)));
      final full = begins + inFor, sinks = _parts.lastWhere((p) => p.from == 1 && p.to == 0).start;
      if (varied) {
        light(begins + inFor * 0.5);
        light(sinks + out * 0.5);
      }
      light(full - 0.25);
      for (var s = full + 0.65; s < sinks; s += 0.9) {
        light(s);
      }
      light(sinks + 0.25);
      for (var s = sinks + out - 0.1; s < t; s += 0.9) {
        light(s);
      }
      _made++;
    }
    _parts.removeWhere((p) => p.end < time - 8);
    lights.removeWhere((l) => l.at < time - 8);
  }

  /// Makes the open space the ship is in [dt] longer: all beyond it moves on.
  void _stretch(double dt) {
    final here = _parts.lastIndexWhere((p) => p.start < time - dt && p.rest);
    if (here < 0) return;
    final from = _parts[here].end;
    for (var i = here; i < _parts.length; i++) {
      final p = _parts[i];
      _parts[i] = CavePart(i == here ? p.start : p.start + dt, p.end + dt, p.from, p.to, p.lift, p.sink, p.gap, p.breath, rest: p.rest);
    }
    for (var i = 0; i < lights.length; i++) {
      if (lights[i].at >= from - 0.5 && !lights[i].taken) lights[i] = CaveLight(lights[i].at + dt, lights[i].height);
    }
  }

  CavePart partAt(double t) => _parts.lastWhere((p) => p.start <= t, orElse: () => _parts.first);

  /// The middle of the way through at [t].
  double middleAt(double t) {
    final p = partAt(t);
    final k = ((t - p.start) / (p.end - p.start)).clamp(0.0, 1.0);
    // (the turns rounded a little)
    final soft = k * k * (3 - 2 * k);
    return p.from + (p.to - p.from) * (k * 0.7 + soft * 0.3);
  }

  double gapAt(double t) {
    // opening into and closing from a chamber gradually
    var sum = 0.0;
    for (var i = -3; i <= 3; i++) {
      sum += partAt(t + i * 0.25).gap;
    }
    return sum / 7;
  }

  /// Moves on [dt] seconds with the breath going [breathingIn] (null: no
  /// breath sensed; the ship drifts level and nothing can be hit).
  @override
  List<FlightEvent> tick(double dt, bool? breathingIn, {double? stroke}) {
    if (over || dt <= 0) return const [];
    final events = <FlightEvent>[];
    // out of a chamber only on a breath in, so every run of caves begins in
    // step with the wearer (or after a while, whatever the breath does)
    final turnedIn = breathingIn == true && _wasIn == false;
    if (_made >= level.rounds && _parts.last.rest && time > _parts.last.start + 3) {
      won = over = true;
      score += 200 + 50 * shields;
      return [FlightEvent.over];
    }
    final leaving = partAt(time).rest && !partAt(time + 0.3).rest;
    if (!leaving) _away = false;
    if (leaving && (turnedIn || _hover > 9)) _away = true;
    if (breathingIn != null && leaving && !_away) {
      // the open space goes on: it never stops (the mouth keeps its distance)
      _hover += dt;
      time += dt;
      _stretch(dt);
    } else {
      _hover = 0;
      time += dt;
    }
    final here = partAt(time);
    var into = false;
    if (breathingIn != null) {
      if (stroke != null) {
        into = _follow(dt, breathingIn, stroke, here);
      } else {
        // (only the breath's direction is known: a hold can't be told, so the
        // ship stops by itself at the top and the foot)
        steer(dt, breathingIn, here.lift, here.sink);
        into = (height - middleAt(time)).abs() > gapAt(time);
      }
    }

    // breaths begun and ended
    if (here.breath != _breathNow) {
      if (_breathNow >= 0 && !_bumpedThisBreath && !_wasRest) {
        cleanBreaths++;
        streak++;
        score += 50 + 10 * math.min(streak, 10);
        ease = math.min(1.0, ease + 0.045);
        events.add(FlightEvent.cleanBreath);
      }
      _breathNow = here.breath;
      _bumpedThisBreath = false;
    }
    _wasRest = here.rest;

    takeLights(events);

    // (the first breath of all is for finding out how it goes)
    if (!here.rest && here.breath > 0 && breathingIn != null && !shaken && into) {
      _pressed = 0;
      shields--;
      streak = 0;
      _bumpedThisBreath = true;
      safeUntil = time + 5;
      ease = math.max(0.55, ease - 0.08);
      events.add(FlightEvent.bump);
      if (shields <= 0) {
        over = true;
        events.add(FlightEvent.over);
      }
    }
    _grow();
    return events;
  }

  bool _wasRest = true;

  // ---- by the measured breath
  bool _held = false;
  double _heldSince = 0;

  /// What the glasses' own gates say, each frame before [tick]: the breath is
  /// [held], and how long this breath or hold has gone on.
  void hears({required bool held, required double since}) {
    _held = held;
    _heldSince = since;
  }

  int? _going; // 1 up, -1 down, 0 held, as last told
  double _goingFor = 0, _give = 0, _pressed = 0;

  /// The rock may be leant on this long: a hold is told a little late, and the
  /// ship is still on its way meanwhile.
  static const leaning = 0.5;

  /// How far past the way it may go where there is no hold to make.
  static const past = 0.12;

  /// Moves the ship by [stroke]. True: into the rock.
  bool _follow(double dt, bool breathingIn, double stroke, CavePart here) {
    _wasIn = breathingIn;
    double rate(int way) => way > 0 ? here.lift * BreathFlight.reach : (way < 0 ? -here.sink * BreathFlight.reach : 0);
    final going = _held ? 0 : (breathingIn ? 1 : -1), was = _going;
    if (was != null && going != was) {
      // it changed, and really a moment ago: put right, softly
      _give += (rate(going) - rate(was)) * math.min(math.min(_heldSince, _goingFor), 1.6);
      _goingFor = 0;
    }
    _going = going;
    _goingFor += dt;
    final back = _give * (1 - math.exp(-dt / 0.22));
    _give -= back;
    height += (stroke > 0 ? rate(1) : -rate(-1)) * stroke * dt + back;
    if (here.rest) {
      // (in the open: anywhere on the page)
      if (height > 1) height += (1 - height) * (1 - math.exp(-dt / 0.3));
      if (height < 0) height -= height * (1 - math.exp(-dt / 0.3));
      height = height.clamp(-0.4, 1.4);
      _pressed = 0;
      return false;
    }
    final way = middleAt(time), sides = level.at(here.breath);
    // a hold really held where one is asked for settles, very slowly, to the way
    if (going == 0 && here.from == here.to) height += (way - height) * (1 - math.exp(-dt / 3));
    if (sides[1] == 0) height = math.min(height, 1 + past);
    if (sides[3] == 0) height = math.max(height, -past);
    // the rock is solid
    final gap = gapAt(time), to = height.clamp(way - gap, way + gap).toDouble();
    _pressed = to == height ? math.max(0, _pressed - dt * 2) : _pressed + dt;
    height = to;
    return _pressed > leaning;
  }
}
