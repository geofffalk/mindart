import 'dart:math' as math;

/// Cave Flight's rules, with no widgets in them (test/cave_flight_test.dart
/// plays it with real recorded breathing).
///
/// Breathing in lifts the ship, breathing out lowers it, and the caves are
/// the shape of a breathing pattern. What the glasses measure decides what
/// the game asks (from the wearer's own recordings): WHICH WAY the breath is
/// going and for HOW LONG read well, about half a second late; how HARD it
/// goes doesn't, and a held breath looks like one still going the same way.
/// So height comes only from time spent breathing each way, it stops by
/// itself at the top and bottom (where the holds are), the caves are wide
/// enough for the lateness, and a whole breath of cave is always in view.
class BreathPattern {
  final String id, name, words;

  /// Seconds in, held full, out, held empty, once it is up to its full length.
  final double inFor, full, out, empty;
  const BreathPattern(this.id, this.name, this.words, this.inFor, this.full, this.out, this.empty);
  double get length => inFor + full + out + empty;
}

const caveCourses = [
  BreathPattern('swell', 'Long Swell', 'In for 4, out for 6. The easiest to stay with', 4, 0, 6, 0),
  BreathPattern('even', 'Even Tide', 'In for 5, out for 5: six breaths a minute', 5, 0, 5, 0),
  BreathPattern('square', 'Square Caves', 'Box breathing: in, hold, out, hold, 4 each', 4, 4, 4, 4),
  BreathPattern('sigh', 'Deep Sigh', 'In, a little more in, then a long slow out', 4, 0, 7, 1),
];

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

enum FlightEvent { light, bump, cleanBreath, over, shot }

/// A flight steered by breathing (Cave Flight, Star Drift): what the screen
/// shows, and how the breath moves the ship.
abstract class BreathFlight {
  /// The glasses say a turn about this long after it began: made up for by
  /// moving a little quicker just after one.
  static const lateness = 0.45;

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

  /// What to do now, where the flight says (box breathing); null: nothing.
  String? get cue => null;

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
  CaveFlight(this.pattern, {int seed = 1, this.varied = false}) : _rnd = math.Random(seed) {
    _parts.add(const CavePart(-20, leadIn, 0.0, 0.0, 0.4, 0.4, 0.75, -1, rest: true));
    _grow();
  }

  final BreathPattern pattern;

  /// Steady (false): the same breath over and over. Varied: no two alike,
  /// with shelves at the top and flats at the foot to hold through.
  final bool varied;
  final math.Random _rnd;

  /// Open water before the first cave: time to find the breath.
  static const leadIn = 6.0;

  /// This much cave always lies ahead.
  static const ahead = 24.0;

  @override
  String get id => idOf(pattern, varied);
  static String idOf(BreathPattern p, bool varied) => 'cave_${p.id}${varied ? '_varied' : ''}';
  @override
  bool get resting => partAt(time).rest;

  /// Every so many breaths, an open chamber.
  static const restEvery = 6;
  static const restFor = 9.0;

  int streak = 0;
  double _hover = 0;
  bool _away = false;

  /// Waiting in open water for the next breath in.
  @override
  bool get hovering => _hover > 0.4;
  int _breathNow = -1;
  bool _bumpedThisBreath = false;

  /// How much of the pattern's full length is asked now: it starts well short
  /// (about an ordinary breath), lengthens while it goes well, and eases off
  /// after a bump. It never asks for quicker breathing as a challenge.
  double ease = 0.62;

  final List<CavePart> _parts = [];
  Iterable<CavePart> get parts => _parts;
  int _made = 0;

  void _grow() {
    while (_parts.last.end < time + ahead) {
      var t = _parts.last.end;
      var at = _parts.last.to;
      if (_made > 0 && _made % restEvery == 0 && !_parts.last.rest) {
        _parts.add(CavePart(t, t + restFor, at, 0, 0.35, 0.35, 0.8, _made, rest: true));
        continue;
      }
      final e = ease;
      double uneven(double by) => 1 + (_rnd.nextDouble() - 0.5) * 2 * (varied ? by : 0.04);
      final inFor = pattern.inFor * e * uneven(0.16), out = pattern.out * e * uneven(0.16);
      double hold(double usual) {
        if (usual > 0) return usual * e * uneven(0.12);
        return varied && _made > 0 && _rnd.nextDouble() < 0.45 ? 1.2 + _rnd.nextDouble() * 1.8 : 0;
      }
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
      part(hold(pattern.full), 1);
      part(out, 0);
      // (a breath needs a moment at its foot, or the turn is a point)
      part(math.max(0.35, hold(pattern.empty)), 0);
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
    final leaving = partAt(time).rest && !partAt(time + 0.3).rest;
    if (!leaving) _away = false;
    if (leaving && (turnedIn || _hover > 9)) _away = true;
    if (breathingIn != null && leaving && !_away) {
      _hover += dt;
    } else {
      _hover = 0;
      time += dt;
    }
    final here = partAt(time);
    if (breathingIn != null) {
      steer(dt, breathingIn, here.lift, here.sink, stroke);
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
    if (!here.rest && here.breath > 0 && breathingIn != null && !shaken && (height - middleAt(time)).abs() > gapAt(time)) {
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
}
