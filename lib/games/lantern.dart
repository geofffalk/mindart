import 'dart:math' as math;

/// What the lantern is doing.
enum LanternPart {
  /// On the water between one pair of platforms and the next: any breath will
  /// do, and nothing can be missed.
  free,

  /// At the jetty, and the platforms are alight: the next breath in is the
  /// double one. It waits.
  ready,

  /// A breath in: it rises.
  rising,

  /// The breath is held, but under the first platform: it hangs there.
  short,

  /// The hold is told: it has settled on the first platform.
  landed,

  /// The second platform, by the second breath in. (No hold is asked for: a
  /// long breath out comes straight after.)
  crowned,

  /// The breath out after both: down the trail of fireflies.
  gliding,

  /// A breath out without both: softly down to the water.
  sinking,
  over,
}

enum LanternEvent { ready, landed, crowned, firefly, missed, over }

/// How far apart things are, a level at a time. The platforms get higher and
/// the way down longer; the second breath stays a small one, for nobody should
/// have to strain to fill the last of the lungs.
class LanternLevel {
  const LanternLevel._(this.number, this.inFor, this.outFor, this.first, this.second);
  final int number;

  /// Seconds of breathing in to the first platform, and out to the water.
  final double inFor, outFor;

  /// Heights of the platforms, of the 1 there is.
  final double first, second;

  static const levels = 6;
  static LanternLevel of(int number) {
    final n = number.clamp(1, levels), k = (n - 1) / (levels - 1);
    return LanternLevel._(n, 1.8 + 1.7 * k, 4 + 4 * k, 0.3 + 0.27 * k, 0.5 + 0.44 * k);
  }

  /// A breath of this much of [inFor] is enough: held there, the lantern floats
  /// up the rest of the way by itself. (It took 0.9. But the lantern is tall,
  /// and looks to be there well before its foot is: user, 30 Dec 2026, "still
  /// dropping down even when I've reached first platform".)
  double get enough => inFor * (0.55 + 0.05 * (number - 1));

  LanternLevel? get next => number < levels ? of(number + 1) : null;
  String get id => 'lantern6_$number'; // (six pairs since 30 Dec 2026: eight's scores don't compare)
}

/// One pair of platforms, and what became of it.
class LanternStep {
  /// The first platform reached.
  bool rested = false;

  /// Both platforms reached, in one double breath.
  bool lit = false;

  /// Goes at it that came to nothing.
  int misses = 0;

  /// Fireflies gathered on the way down, of [LanternSteps.trail].
  int gathered = 0;

  /// It has been and gone.
  bool done = false;
}

/// Lantern Steps: a paper lantern that a double breath lifts (in, a rest, a
/// little more in, and one long breath out), with no widgets in it
/// (test/lantern_test.dart). The user's rules, 29 and 30 Dec 2026:
///
/// - It lands on the first platform only once the breath is told to be held,
///   never before; and only from there does it reach the second.
/// - A single breath in, then out, lands on nothing and wins nothing.
/// - The rest need only be a second, which is often over before it can be told.
///   Then the top-up tells it, and the lantern lands and goes on up at once:
///   nobody has to wait for it.
/// - Fireflies on both platforms.
/// - Between one double breath and the next, free breathing on still water ("the
///   game is really stressful": the next pair came whether or not the breath
///   had settled). It is counted in the wearer's own breaths, not seconds.
/// - The platforms are dark meanwhile, and light up as the last free breath
///   goes OUT: so there is a whole breath out to get ready for the double one.
/// - A miss doesn't go on to the next: it's the same pair again, once, after
///   free breathing. (Its platforms' fireflies have flown by then; the trail's
///   are still there.)
///
/// It keeps no time of its own: the lantern waits for the wearer.
class LanternSteps {
  LanternSteps(this.level) : steps = List.generate(count, (_) => LanternStep());
  final LanternLevel level;
  final List<LanternStep> steps;

  /// Double breaths in a game: three to four minutes with the free ones.
  static const count = 6;

  /// Free breaths before each, and goes at each.
  static const freeBreaths = 2, goes = 2;

  /// Fireflies on each platform, and along each way down.
  static const cluster = 4, trail = 10;
  static int get most => count * (2 * cluster + trail);

  // Along the water a step is [length] wide: to the jetty, up to the first
  // platform, on to the second, and down.
  static const jetty = 1.9, firstAt = 2.85, secondAt = 3.5, length = 5.6;

  /// It stands on the first platform at least so long (seconds), to be seen
  /// there, when the top-up is told before the rest.
  static const touch = 0.35;

  /// A breath in shorter than this was a sniff, and changes nothing.
  static const sniff = 0.7;

  /// A breath out shorter than this (seconds), then held, was none.
  static const puff = 0.8;

  LanternPart part = LanternPart.free;
  double time = 0;

  /// Which pair it is at.
  int index = 0;
  int score = 0;
  int get litSteps => steps.where((s) => s.lit).length;
  LanternStep? get step => index < count ? steps[index] : null;

  /// Free breaths taken since the water, and still to take.
  int taken = 0;
  int get breathsLeft => math.max(1, freeBreaths - taken);

  /// The pair ahead is alight: it is time, or under way.
  bool get alight => switch (part) { LanternPart.free || LanternPart.sinking || LanternPart.over => false, _ => true };

  /// Seconds of breath in still wanted for the first platform, and of breath
  /// out for the last firefly.
  double get inLeft => math.max(0, level.inFor - _risen);
  double get outLeft => math.max(0, level.outFor - out);

  /// Where the lantern is: along, and up (0 the water, 1 the top).
  double x = 0, y = 0;

  /// Seconds in the present part, and since the last miss.
  double since = 0, sinceMiss = 99;

  /// The breath out so far (seconds).
  double out = 0;

  /// The last breath was held, but too low for the first platform.
  bool tooLow = false;

  /// It has been forgiven a [puff] in this go.
  bool _forgiven = false;

  // the top-up is told, and the last one that was
  bool _topped = false;
  double _rested = 0;

  double get _from => index * length;
  double _wantX = 0, _wantY = 0, _risen = 0;
  double _inFor = 0; // a breath in where none is asked for yet, so far
  bool _inhaled = false;

  /// The way down from the second platform, [k] of it (0 to 1): its place in
  /// this step.
  (double, double) way(double k) {
    final e = k.clamp(0.0, 1.0);
    return (secondAt + (length - secondAt) * e, level.second * (1 - e * e * (3 - 2 * e)));
  }

  /// Where the fireflies of the trail are, as shares of the way down.
  static double flyAt(int i) => 0.1 + 0.88 * i / (trail - 1);

  void _to(LanternPart p) {
    part = p;
    since = 0;
  }

  /// Moves on [dt] seconds. [breathingIn] null: nothing sensed (it waits);
  /// [held]: the glasses' own word that the breath is held; [air]: how strongly
  /// it goes, about 1; [told]: seconds the present breath had gone on already
  /// when it was told; [rested]: this breath in is a top-up, after a rest so
  /// long.
  List<LanternEvent> tick(double dt, bool? breathingIn, {bool held = false, double air = 1, double told = 0, double rested = 0}) {
    if (part == LanternPart.over || dt <= 0) return const [];
    final events = <LanternEvent>[];
    time += dt;
    final inn = breathingIn == true && !held, outward = breathingIn == false;
    if (breathingIn != null) {
      since += dt;
      sinceMiss += dt;
      final top = rested > 0 && rested != _rested;
      _rested = rested;
      _breathe(dt, inn, held, outward, air, told, top ? rested : 0, events);
    }
    if (part != LanternPart.over) _move(dt);
    return events;
  }

  void _breathe(double dt, bool inn, bool held, bool outward, double air, double told, double top, List<LanternEvent> events) {
    switch (part) {
      case LanternPart.free:
        if (inn) {
          _inFor += dt;
          if (_inFor >= sniff) _inhaled = true;
        } else if (outward) {
          _inFor = 0;
          if (!_inhaled) break;
          _inhaled = false;
          if (++taken < freeBreaths) break;
          _to(LanternPart.ready);
          events.add(LanternEvent.ready);
        }
      case LanternPart.ready:
        if (inn) {
          _risen = told.clamp(0.0, 0.5);
          tooLow = _forgiven = false;
          _to(LanternPart.rising);
        }
      case LanternPart.rising:
        if (outward) {
          // (only a sniff: it is still at the jetty)
          _to(since < sniff ? LanternPart.ready : LanternPart.sinking);
        } else if (top > 0 && _risen - top >= level.enough) {
          // the rest is over, and only now known
          _land(events);
          _topped = true;
        } else if (held) {
          _risen >= level.enough ? _land(events) : _to(LanternPart.short);
        } else {
          _risen += dt * (0.6 + 0.4 * air.clamp(0.0, 1.4));
        }
      case LanternPart.short:
        // (on in again: it was only a pause, and it rises on)
        if (inn) {
          _to(LanternPart.rising);
        } else if (outward) {
          tooLow = true;
          _to(LanternPart.sinking);
        }
      case LanternPart.landed:
        // (told is enough, even looking back from the breath out: for by then it is well under way)
        if (inn || top > 0) _topped = true;
        if (_topped) {
          if (since < touch) break;
          final s = step!..lit = true;
          if (s.misses == 0) score += cluster;
          _to(LanternPart.crowned);
          events.add(LanternEvent.crowned);
        } else if (outward && !held) {
          _to(LanternPart.sinking);
        }
      case LanternPart.crowned:
        if (outward) {
          out = told.clamp(0.0, 1.5);
          _inFor = 0;
          _to(LanternPart.gliding);
        }
      case LanternPart.gliding:
        // (a breath out that only pauses goes on, and so does one with a sniff in it; the next breath in ends it)
        if (inn) {
          _inFor += dt;
          if (_inFor >= sniff) _next(events);
        } else if (outward && !held) {
          _inFor = 0;
          out += dt;
          final s = step!, k = out / level.outFor;
          while (s.gathered < trail && k >= flyAt(s.gathered)) {
            s.gathered++;
            score++;
            events.add(LanternEvent.firefly);
          }
          if (index == count - 1 && s.gathered == trail) _finish(events);
        }
      case LanternPart.sinking:
        // (held again after hardly any breath out: the hold was a hold all along)
        if (held && !_forgiven && _risen >= level.enough && since - told < puff) {
          _forgiven = true;
          step!.rested ? _to(LanternPart.landed) : _land(events);
          break;
        }
        // (told as a miss once it surely is one)
        if (since > puff + 0.6 || inn) {
          final s = step!;
          s.misses++;
          sinceMiss = 0;
          events.add(LanternEvent.missed);
          if (s.misses >= goes) return _next(events, inhaled: false);
          _water();
        }
      case LanternPart.over:
    }
  }

  void _land(List<LanternEvent> events) {
    _topped = false;
    final s = step!;
    if (!s.rested && s.misses == 0) score += cluster;
    s.rested = true;
    _to(LanternPart.landed);
    events.add(LanternEvent.landed);
  }

  void _water({bool inhaled = false}) {
    taken = 0;
    _inFor = 0;
    _inhaled = inhaled;
    _to(LanternPart.free);
  }

  // On to the next pair, over the water.
  void _next(List<LanternEvent> events, {bool inhaled = true}) {
    if (index == count - 1) return _finish(events);
    step!.done = true;
    index++;
    _water(inhaled: inhaled);
  }

  void _finish(List<LanternEvent> events) {
    steps[count - 1].done = true;
    _to(LanternPart.over);
    events.add(LanternEvent.over);
  }

  // ---- where it goes: always softly, whatever the breath does
  void _move(double dt) {
    final from = _from;
    var quick = 0.35, quickX = 0.35;
    switch (part) {
      case LanternPart.free:
      case LanternPart.ready:
        // (over the water with each breath, and riding up a little on the breath in)
        final back = step!.misses > 0 ? jetty - 1.0 : 0.0;
        _wantX = from + (part == LanternPart.ready ? jetty : back + (jetty - back) * 0.75 * (taken / freeBreaths));
        _wantY = 0.03 + 0.012 * math.sin(time * 1.3) + (_inFor > 0 ? 0.05 * (1 - math.exp(-_inFor / 1.5)) : 0);
        quick = 0.9;
        quickX = 1.4;
      case LanternPart.rising:
      case LanternPart.short:
        final k = _risen / level.inFor;
        _wantX = from + jetty + (firstAt - jetty) * (1 - math.exp(-2.2 * k));
        // (as fast as the platform is high; past it slower and slower, so that it
        // hangs just over the platform as it stops, and only a very long breath
        // carries it by the second)
        _wantY = k <= 1 ? level.first * k : level.first + (0.97 - level.first) * (1 - math.exp(-(k - 1) / 4));
        // (over it, not in it)
        if (k >= 0.9) _wantY = math.max(_wantY, level.first + 0.05);
      case LanternPart.landed:
        _wantX = from + firstAt;
        _wantY = level.first;
      case LanternPart.crowned:
        _wantX = from + secondAt;
        _wantY = level.second;
      case LanternPart.gliding:
        final (dx, up) = way(out / level.outFor);
        _wantX = from + dx;
        _wantY = up;
      case LanternPart.sinking:
        quick = 1.1;
        quickX = 1.4;
        _wantY = 0.03;
      case LanternPart.over:
    }
    // (over the water it drifts, however far it has to go)
    final most = (quickX > 1 ? 0.75 : 4.0) * dt;
    x += ((_wantX - x) * (1 - math.exp(-dt / quickX))).clamp(-most, most);
    y += (_wantY - y) * (1 - math.exp(-dt / quick));
  }
}
