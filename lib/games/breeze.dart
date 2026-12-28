import 'dart:math' as math;

/// What stands in the air of the breath, least easily moved first.
enum BreezeThing {
  windmill('Windmill', 'Turns only for a real puff', 1.02, 0.92),
  feather('Feather', 'Lifts at anything brisk', 0.95, 0.85),
  dandelion('Dandelion', 'Lets go of its seeds. The most delicate', 0.9, 0.8);

  final String title, words;

  /// How strong a breath it stands, as a share of the wearer's own ordinary
  /// one: at the start, and by the end.
  final double from, to;
  const BreezeThing(this.title, this.words, this.from, this.to);
}

enum BreezePart { learning, playing, over }

enum BreezeEvent { calm, stirred, over }

/// Barely a Breeze: breathing so softly that a feather lies still.
///
/// What is measured is how fast the bead in the nose warms and cools, beside
/// the wearer's own ordinary breaths a moment before, in the same room: the
/// surest sign of a soft breath there is (gentle out-breaths 0.64 to 0.81 of
/// usual, puffs over 1.05, in the cued recording).
///
/// Kept kind to the body: it is each whole soft breath that counts, and a
/// longer one for more; holding still earns nothing, and neither do quick
/// little breaths. After a puff it all settles again.
class Breeze {
  Breeze(this.thing, {int seed = 1}) : _rnd = math.Random(seed) {
    for (var i = 0; i < seedCount; i++) {
      seeds.add(DandelionSeed(i));
    }
  }

  final BreezeThing thing;
  final math.Random _rnd;

  static const lasts = 150.0, learnFrom = 3, seedCount = 46;

  /// A whole breath, in and out, shorter than this isn't a calm one.
  static const shortest = 5.0;

  BreezePart part = BreezePart.learning;
  double time = 0;

  /// The wearer's ordinary breaths: how quickly the bead goes, in and out.
  final List<double> _in = [], _out = [];
  double _usualIn = 0, _usualOut = 0;
  int get learnLeft => math.max(0, learnFrom - math.min(_in.length, _out.length));

  bool? _was;
  double _peak = 0, _half = 0, _lastPeak = 0, _lastHalf = 0;
  double _still = 0;

  /// The air on it now, 1 = an ordinary breath at its strongest; and how much
  /// of that is more than it stands (0: it lies still).
  double push = 0, gust = 0;
  double get stands => thing.from + (thing.to - thing.from) * (time / lasts).clamp(0.0, 1.0);

  int breaths = 0, calm = 0, streak = 0, best = 0, score = 0;
  bool get full => part == BreezePart.over;

  /// Not breathing for a while: a reminder, never a reward.
  bool get holding => _still > 5;

  // ---- how it moves
  double angle = 0, spin = 0; // the windmill
  double lift = 0, drift = 0, _rise = 0, _drifts = 0; // the feather: up, along
  final List<DandelionSeed> seeds = [];
  int get seedsOn => seeds.where((s) => !s.off).length;

  static double _mid(List<double> v) => (List.of(v)..sort())[v.length ~/ 2];

  /// Moves on [dt] seconds. [rate]: how fast the bead warms or cools;
  /// [moving]: air is going at all.
  List<BreezeEvent> tick(double dt, bool? breathingIn, {required double rate, required bool moving}) {
    if (dt <= 0 || part == BreezePart.over) return const [];
    final events = <BreezeEvent>[];
    if (breathingIn == null) {
      push = gust = 0;
      _move(dt, false);
      return events;
    }
    _still = moving ? 0 : _still + dt;
    if (_was != null && _was != breathingIn) _turned(breathingIn, events);
    _was = breathingIn;
    if (moving) _half += dt;
    _peak = math.max(_peak, rate);
    if (part == BreezePart.playing) {
      time += dt;
      final usual = breathingIn ? _usualIn : _usualOut;
      final now = moving && usual > 0 ? rate / usual : 0.0;
      push += (now - push) * (1 - math.exp(-dt / 0.06));
      gust = math.max(0, push - stands);
      if (time >= lasts) {
        part = BreezePart.over;
        score += thing == BreezeThing.dandelion ? seedsOn * 2 : 0;
        events.add(BreezeEvent.over);
      }
    }
    _move(dt, breathingIn);
    return events;
  }

  void _turned(bool nowIn, List<BreezeEvent> events) {
    final peak = _peak, half = _half;
    if (part == BreezePart.learning) {
      // (sniffs aren't breaths)
      if (half > 0.8 && peak > 0) (nowIn ? _out : _in).add(peak);
      if (learnLeft == 0 && nowIn) {
        _usualIn = _mid(_in);
        _usualOut = _mid(_out);
        part = BreezePart.playing;
      }
    } else if (nowIn) {
      // a whole breath: the in before, and this out
      breaths++;
      final hard = math.max(_lastPeak / _usualIn, peak / _usualOut), long = _lastHalf + half;
      if (hard <= stands && long >= shortest) {
        calm++;
        streak++;
        best = math.max(best, streak);
        // (a longer one is worth more than its share: long is what's asked)
        final l = long.clamp(shortest, 14.0);
        score += (l * l / 4 * (1 + 0.05 * math.min(streak, 10))).round();
        // it settles: a seed finds its way back
        for (final s in seeds) {
          if (!s.off) continue;
          s.off = false;
          break;
        }
        events.add(BreezeEvent.calm);
      } else {
        streak = 0;
        events.add(BreezeEvent.stirred);
      }
    }
    _lastPeak = peak;
    _lastHalf = half;
    _peak = _half = 0;
  }

  void _move(double dt, bool breathingIn) {
    // out blows it away, in draws it a little nearer
    final way = breathingIn ? -0.6 : 1.0;
    // (a breath it stands still shows, just: a tremble, so it's seen to live)
    spin += (gust * 34 * way) * dt - spin * dt * 0.7;
    angle += spin * dt + 0.02 * push * math.sin(time * 7) * dt;
    _rise += (gust * 9 - lift * 0.5 - _rise * 1.6) * dt;
    lift = (lift + _rise * dt).clamp(0.0, 1.0);
    if (lift == 0) _rise = math.max(0, _rise);
    _drifts += (gust * 5 * way - drift * 0.8 - _drifts * 1.5) * dt;
    drift = (drift + _drifts * dt).clamp(-1.0, 1.0);
    if (gust > 0) {
      for (final s in seeds) {
        if (!s.off && _rnd.nextDouble() < gust * 3.2 * dt) {
          s
            ..off = true
            ..away = 0
            ..vx = (0.12 + 0.3 * gust) * way * (0.6 + 0.8 * _rnd.nextDouble())
            ..vy = -0.05 - 0.12 * _rnd.nextDouble();
        }
      }
    }
    for (final s in seeds) {
      s.away = s.off ? s.away + dt : math.max(0, math.min(s.away, 2.5) - dt * 1.5);
    }
  }
}

/// One of the dandelion's seeds: on it, or off on the air.
class DandelionSeed {
  final int i;
  bool off = false;

  /// Seconds since it went (falling back to 0 as it finds its way home).
  double away = 0, vx = 0, vy = 0;
  DandelionSeed(this.i);
}
