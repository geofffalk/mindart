import 'dart:math' as math;

/// What the lantern is doing.
enum LanternPart {
  /// On the ground (or drifting to it), before a breath in.
  waiting,

  /// A breath in: it rises.
  rising,

  /// The breath is held, but under the first platform: it hangs there.
  short,

  /// The hold is told: it has settled on the first platform.
  landed,

  /// The second platform, by the second breath in. (No hold is asked for: a long breath out comes straight after.)
  crowned,

  /// The breath out after both: down the trail of fireflies.
  gliding,

  /// A breath out without both: down, with nothing.
  sinking,
  over,
}

enum LanternEvent { landed, crowned, firefly, missed, over }

/// How far apart things are, a level at a time. The platforms get higher and
/// the way down longer; the second breath stays a small one, for nobody should
/// have to strain to fill the last of the lungs.
class LanternLevel {
  const LanternLevel._(this.number, this.inFor, this.outFor, this.first, this.second);
  final int number;

  /// Seconds of breathing in to the first platform, and out to the ground.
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
  String get id => 'lantern_$number';
}

/// One pair of platforms, and what became of it.
class LanternStep {
  /// The first platform reached.
  bool rested = false;

  /// Both platforms reached, in one double breath.
  bool lit = false;

  /// Fireflies gathered on the way down, of [LanternSteps.trail].
  int gathered = 0;

  /// It has been and gone.
  bool done = false;
}

/// Lantern Steps: a paper lantern that a double breath lifts (in, a rest, a
/// little more in, and one long breath out), with no widgets in it
/// (test/lantern_test.dart). The user's rules, 29 Dec 2026:
///
/// - It lands on the first platform only once the breath is told to be held,
///   never before; and only from there does it reach the second.
/// - A single breath in, then out, lands on nothing and wins nothing.
/// - The rest need only be a second (30 Dec 2026), which is often over before
///   it can be told. Then the top-up tells it, and the lantern lands and goes
///   on up at once: nobody has to wait for it.
/// - Fireflies on both platforms (30 Dec 2026).
/// - Both platforms are always there to see, so the pattern is plain from the
///   start.
///
/// It keeps no time of its own: the lantern waits for the wearer.
class LanternSteps {
  LanternSteps(this.level) : steps = List.generate(count, (_) => LanternStep());
  final LanternLevel level;
  final List<LanternStep> steps;

  /// Double breaths in a game: two to three minutes.
  static const count = 8;

  /// Fireflies on each platform, and along each way down.
  static const cluster = 4, trail = 10;
  static int get most => count * (2 * cluster + trail);

  // Along the ground, a step is [length] wide: up to the first platform, on to
  // the second, and down.
  static const firstAt = 0.95, secondAt = 1.6, length = 3.7;

  /// It stands on the first platform at least so long (seconds), to be seen
  /// there, when the top-up is told before the rest.
  static const touch = 0.35;

  /// A breath in shorter than this was a sniff: the way down goes on.
  static const sniff = 0.7;

  /// A breath out shorter than this (seconds), then held, was none.
  static const puff = 0.8;

  LanternPart part = LanternPart.waiting;
  double time = 0;

  /// Which pair it is at.
  int index = 0;
  int score = 0;
  int get litSteps => steps.where((s) => s.lit).length;
  LanternStep? get step => index < count ? steps[index] : null;

  /// Where the lantern is: along, and up (0 the ground, 1 the top).
  double x = 0, y = 0;

  /// Seconds in the present part.
  double since = 0;

  /// The breath out so far (seconds).
  double out = 0;

  /// The last breath was held, but too low for the first platform.
  bool tooLow = false;

  /// It has been forgiven a [puff] at this step.
  bool outAgain = false;

  // the top-up is told, and the last one that was
  bool _topped = false;
  double _rested = 0;

  double get _from => index * length;
  double _wantX = 0, _wantY = 0, _risen = 0;

  // the way down it was on, in case a breath in is only a sniff
  LanternPart? _was;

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
      final top = rested > 0 && rested != _rested;
      _rested = rested;
      _breathe(dt, inn, held, outward, air, told, top ? rested : 0, events);
    }
    if (part != LanternPart.over) _move(dt);
    return events;
  }

  void _breathe(double dt, bool inn, bool held, bool outward, double air, double told, double top, List<LanternEvent> events) {
    switch (part) {
      case LanternPart.waiting:
        if (inn) _rise(told);
      case LanternPart.rising:
        if (outward) {
          if (_was case final was? when since < sniff) {
            // only a sniff: on down
            _was = null;
            _to(was);
            break;
          }
          _settleLast(events);
          if (part != LanternPart.over) _to(LanternPart.sinking);
        } else if (top > 0 && _risen - top >= level.enough) {
          // the rest is over, and only now known
          _settleLast(events);
          if (part == LanternPart.over) break;
          _land(events);
          _topped = true;
        } else if (held) {
          _settleLast(events);
          if (part == LanternPart.over) break;
          if (_risen >= level.enough) {
            _land(events);
          } else {
            _to(LanternPart.short);
          }
        } else {
          if (since > sniff) tooLow = false;
          _risen += dt * (0.6 + 0.4 * air.clamp(0.0, 1.4));
          if (since >= sniff) _settleLast(events);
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
          step!.lit = true;
          score += cluster;
          _to(LanternPart.crowned);
          events.add(LanternEvent.crowned);
        } else if (outward && !held) {
          _to(LanternPart.sinking);
        }
      case LanternPart.crowned:
        if (outward) {
          out = told.clamp(0.0, 1.5);
          _to(LanternPart.gliding);
        }
      case LanternPart.gliding:
        // (a breath out that only pauses goes on; the next one in ends it)
        if (inn) {
          _next();
        } else if (outward && !held) {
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
        if (held && !outAgain && _risen >= level.enough && since - told < puff) {
          outAgain = true;
          step!.rested ? _to(LanternPart.landed) : _land(events);
          break;
        }
        if (inn) _next();
        // (the last one isn't waited for beyond the ground)
        if (index == count - 1 && part == LanternPart.sinking && since > 3) _finish(events);
      case LanternPart.over:
    }
  }

  void _land(List<LanternEvent> events) {
    _topped = false;
    step!.rested = true;
    score += cluster;
    _to(LanternPart.landed);
    events.add(LanternEvent.landed);
  }

  // The first breath in after a step: on to the next, once it is more than a sniff.
  void _next() {
    _was = part;
    outAgain = false;
    _risen = 0;
    _to(LanternPart.rising);
  }

  void _settleLast(List<LanternEvent> events) {
    if (_was == null) return;
    _was = null;
    final s = step!..done = true;
    if (!s.lit) events.add(LanternEvent.missed);
    if (index == count - 1) return _finish(events);
    index++;
  }

  void _rise(double told) {
    _risen = told.clamp(0.0, 0.5);
    _to(LanternPart.rising);
  }

  void _finish(List<LanternEvent> events) {
    final s = steps[count - 1]..done = true;
    if (!s.lit) events.add(LanternEvent.missed);
    _to(LanternPart.over);
    events.add(LanternEvent.over);
  }

  // ---- where it goes: always softly, whatever the breath does
  void _move(double dt) {
    // (a breath in just begun may be a sniff: it stays with the step it is on)
    final maybe = part == LanternPart.rising && _was != null;
    final from = _from + (maybe ? length : 0);
    var quick = 0.35;
    switch (part) {
      case LanternPart.waiting:
        _wantX = from;
        _wantY = 0.02 + 0.012 * math.sin(time * 1.3);
      case LanternPart.rising:
      case LanternPart.short:
        final k = _risen / level.inFor;
        _wantX = from + firstAt * (1 - math.exp(-2.2 * k));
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
        // (gently, as long as a breath out takes: it raced)
        _wantX = from + math.max(x - from, length * (since / (level.outFor + 2)).clamp(0.0, 1.0));
        _wantY = 0.02;
      case LanternPart.over:
    }
    if (part == LanternPart.rising && since < 2) quick = 0.6; // (from wherever the last way down had got to)
    final e = 1 - math.exp(-dt / quick);
    x += (_wantX - x) * e;
    y += (_wantY - y) * e;
  }
}
