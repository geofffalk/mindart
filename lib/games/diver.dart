import 'dart:math' as math;

enum DiverPart {
  /// At the surface, breathing as one likes.
  resting,
  /// Rested: the next breath out is a dive.
  ready,
  diving,
  rising,
  over,
}

enum DiverEvent { dived, treasure, missed, over, freed, cracked, safe }

enum TreasureKind { shell, coins, pearl, amphora, chest, gem, crown }

/// Diving by breath (Treasure Dive, Beastie Rescue), with no widgets in it
/// (test/diver_test.dart).
///
/// One breath out is one dive: the diver sinks for as long as air is leaving,
/// at an even pace (so it is a long breath that goes deep, not a hard one),
/// and swims up when it stops.
///
/// Before each dive a countdown, 3, 2, 1: an easy breath, in and out, for each
/// number. The diver swims along on top meanwhile, and what there is to dive for
/// comes into view on the third breath out (user, 29 Dec 2026).
///
/// Kept easy on the body: easy breaths at the surface between dives, no
/// reward for holding, and a floor.
abstract class BreathDive {
  /// Metres down for each second of breath out.
  static const metres = 4.0;

  /// The deepest anything lies, in seconds of breath out. Beyond this it
  /// would ask for straining, not for calm.
  static const longest = 14.0;

  /// Stopped for this long: the dive is over (a waver isn't).
  static const spent = 0.7;
  static const riseFor = 3.0;

  DiverPart part = DiverPart.resting;
  double time = 0;

  /// Metres down now.
  double depth = 0;
  int score = 0, breaths = 0, dives = 0;

  /// How many easy breaths in are still to take before the next dive.
  int get easyLeft => math.max(0, _need - _easy);
  // (one more at first: the count begins with a breath in)
  int _easy = 0, _need = 4;

  /// The number to show, 3, 2 or 1; null: not counting.
  int? get count => part == DiverPart.resting && easyLeft <= 3 ? easyLeft : null;

  /// How far along the diver has swum, in widths of the screen; and where
  /// what lies below is straight under them.
  double swum = 0, restAt = 0;
  double _speed = 0;
  static const cruise = 0.3;

  /// What there is to dive for is in its place.
  bool get laid;
  void _lay() {
    if (laid) return;
    place();
    restAt = swum + 1.15;
  }

  void _swim(double dt) {
    final want = laid ? ((restAt - swum) * 1.7).clamp(0.0, 0.65) : (part == DiverPart.resting ? cruise : 0.0);
    _speed += (want - _speed) * (1 - math.exp(-dt / 0.35));
    swum += _speed * dt;
    // (never past it)
    if (laid && swum > restAt) swum = restAt;
  }

  bool? _was;
  double _outFor = 0, _stopped = 0, _from = 0, _rise = 0;
  final List<double> _outs = [];

  /// The wearer's ordinary breath out (seconds), from the ones at the surface.
  double get usualOut => _outs.isEmpty ? 3.0 : (List.of(_outs)..sort())[_outs.length ~/ 2];

  /// This dive, in seconds of breath out.
  double get outFor => part == DiverPart.diving ? _outFor : 0;

  /// The deepest breath out asked for now (seconds): long ones need a longer
  /// rest after.
  double get asks;

  /// Rested: whatever there is to dive for is put in its place.
  void place();

  /// A dive begins; it has gone deeper; it has ended down there.
  void begun() {}
  void deeper(List<DiverEvent> events);
  void ended(List<DiverEvent> events);

  /// Up again. True: the game is over.
  bool surfaced(List<DiverEvent> events);

  /// Moves on [dt] seconds. [breathingIn]: null when no breath is sensed;
  /// [breathingOut]: air is really leaving (a hold isn't).
  List<DiverEvent> tick(double dt, bool? breathingIn, {required bool breathingOut}) {
    if (part == DiverPart.over || dt <= 0) return const [];
    final events = <DiverEvent>[];
    time += dt;
    _swim(dt);
    final turnedIn = breathingIn == true && _was == false, turnedOut = breathingIn == false && _was == true;
    if (breathingIn != null) _was = breathingIn;
    if (turnedIn) breaths++;

    switch (part) {
      case DiverPart.resting:
        if (turnedOut) {
          _outFor = 0;
          if (easyLeft == 1) _lay();
        }
        if (breathingOut) _outFor += dt;
        if (turnedIn) {
          if (_outFor > 0.8 && _outFor < 8) _outs.add(_outFor);
          _easy++;
          if (_easy >= _need) {
            _lay();
            part = DiverPart.ready;
          }
        }
      case DiverPart.ready:
        if (turnedOut) {
          part = DiverPart.diving;
          dives++;
          _outFor = _stopped = depth = 0;
          begun();
          events.add(DiverEvent.dived);
        }
      case DiverPart.diving:
        if (breathingOut) {
          _stopped = 0;
          _outFor += dt;
          depth = math.min(_outFor, longest + 2) * metres;
          deeper(events);
        } else if (breathingIn != null) {
          _stopped += dt;
        }
        if (turnedIn || _stopped > spent) {
          _from = depth;
          _rise = 0;
          part = DiverPart.rising;
          ended(events);
        }
      case DiverPart.rising:
        _rise += dt / riseFor;
        final k = _rise.clamp(0.0, 1.0);
        depth = _from * (1 - k * k * (3 - 2 * k));
        if (_rise < 1) break;
        depth = 0;
        if (surfaced(events)) {
          part = DiverPart.over;
          events.add(DiverEvent.over);
          return events;
        }
        _easy = 0;
        // (a longer rest once the breaths are long)
        _need = asks > 8 ? 4 : 3;
        _outFor = 0;
        part = DiverPart.resting;
      case DiverPart.over:
    }
    return events;
  }
}

/// A treasure on its ledge.
class SunkenTreasure {
  final TreasureKind kind;

  /// Metres down, and how far across (0 to 1).
  final double metres, x;

  /// When it was taken up (on the game's clock); null: not yet.
  double? takenAt;
  SunkenTreasure(this.kind, this.metres, this.x);
  bool get taken => takenAt != null;
}

/// Treasure Dive. Four treasures at each dive, at different depths: the first
/// within an ordinary breath out, the last a long one, each worth more than the
/// one above it. All those reached come up with the diver; one is enough to go
/// on, and then they lie a little deeper.
class Diver extends BreathDive {
  Diver({int seed = 1}) : _rnd = math.Random(seed);
  final math.Random _rnd;

  static const metres = BreathDive.metres, longest = BreathDive.longest, each = 4;

  /// The nearest never lies further than this (seconds): there is always one
  /// that a calm breath reaches, and longer ones for those who like.
  static const nearestMost = 8.0;

  List<SunkenTreasure> sunken = const [];
  double _seconds = 0; // of the nearest; 0: the usual breath out isn't known yet
  bool _laid = false;

  Iterable<SunkenTreasure> get taken => sunken.where((t) => t.taken);
  bool get carrying => sunken.any((t) => t.taken);
  bool get allTaken => sunken.isNotEmpty && sunken.every((t) => t.taken);

  /// The next one down; null: none left.
  SunkenTreasure? get next => sunken.where((t) => !t.taken).firstOrNull;

  /// The deepest one brought up so far, in metres; how many the last dive
  /// brought up.
  double deepest = 0;
  int lately = 0;

  int air = 3; // misses left
  int _good = 0; // dives that brought something up
  final List<(TreasureKind, double)> treasures = [];

  @override
  double get asks => math.max(_seconds, _from / metres);
  @override
  bool get laid => _laid;

  @override
  void place() {
    _laid = true;
    // about two thirds of an ordinary breath out: nobody starts too deep
    if (_seconds == 0) _seconds = (usualOut * 0.65).clamp(1.5, 3.0);
    final usual = usualOut.clamp(2.0, 5.0), room = math.min(1.0, (longest - _seconds) / (usual * 1.5));
    final most = TreasureKind.values.length - 1, left = _rnd.nextBool();
    sunken = [
      for (final (i, further) in const [0.0, 0.35, 0.8, 1.5].indexed)
        () {
          final secs = _seconds + further * usual * room, far = ((secs - 2) / (longest - 4)).clamp(0.0, 1.0);
          return SunkenTreasure(TreasureKind.values[(far * most + _rnd.nextDouble() * 1.2).floor().clamp(0, most)], secs * metres,
              (i.isEven == left ? 0.2 : 0.7) + 0.08 * _rnd.nextDouble());
        }(),
    ];
  }

  @override
  void deeper(List<DiverEvent> events) {
    for (final t in sunken) {
      if (t.taken || depth < t.metres) continue;
      t.takenAt = time;
      events.add(DiverEvent.treasure);
    }
  }

  @override
  void ended(List<DiverEvent> events) {
    if (carrying) return;
    air--;
    events.add(DiverEvent.missed);
  }

  @override
  bool surfaced(List<DiverEvent> events) {
    lately = taken.length;
    for (final t in taken) {
      treasures.add((t.kind, t.metres));
      deepest = math.max(deepest, t.metres);
      score += t.metres.round() * 10;
    }
    if (carrying) {
      // a little deeper, and further on for one who took them all
      _seconds = math.min(nearestMost, _seconds + math.max(0.25, 0.65 - 0.03 * _seconds) * (allTaken ? 2 : 1));
      if (++_good % 5 == 0 && air < 3) air++;
    } else if (air <= 0) {
      return true;
    }
    // (what was left behind stays there as the diver swims on)
    sunken = [for (final t in sunken) if (!t.taken) t];
    _laid = false;
    return false;
  }
}

/// A beastie shut in a bubble under the sea.
class TrappedBeastie {
  /// Metres down (it may come up a little to meet the diver), and how far
  /// across (0 to 1).
  double depth;
  final double x;

  /// Which feeling (of the hard ones), and which of the cast.
  final int feeling, cast;

  /// How often its bubble must be reached: the deeper, the tougher.
  final int needs;
  final bool big;
  int cracks = 0;

  /// When it came free (on the game's clock); null: not yet.
  double? freeAt;
  TrappedBeastie(this.depth, this.x, this.feeling, this.cast, {this.needs = 1, this.big = false});
  bool get free => freeAt != null;
}

/// Beastie Rescue: worried beasties in bubbles, some near the surface and
/// some a really long way down, and a big one at the bottom whose bubble takes a few dives.
/// Every bubble a breath out reaches is opened on the way. Nobody is lost and
/// nothing runs out: what can't be reached comes up a little to meet them.
class BeastieRescue extends BreathDive {
  BeastieRescue({int seed = 1}) : _rnd = math.Random(seed);
  final math.Random _rnd;

  static const seas = 3, bigNeeds = 3;

  /// Which sea this is, from 1: each deeper than the last.
  int sea = 1;
  final List<TrappedBeastie> beasties = [];
  int rescued = 0;
  int _reached = 0, _divesHere = 0;
  bool won = false;

  Iterable<TrappedBeastie> get trapped => beasties.where((b) => !b.free);

  /// The nearest still shut in: the next to try for.
  TrappedBeastie? get nearest => trapped.isEmpty ? null : trapped.reduce((a, b) => a.depth < b.depth ? a : b);

  @override
  double get asks => beasties.isEmpty ? 0 : (nearest?.depth ?? 0) / BreathDive.metres;

  @override
  bool get laid => beasties.isNotEmpty;

  @override
  void place() {
    _divesHere = 0;
    // from well inside an ordinary breath out to a good deal past it
    final usual = usualOut.clamp(2.0, 5.0), count = 3 + sea;
    final from = usual * (0.45 + 0.15 * sea), to = math.min(BreathDive.longest - 2.7, usual * (1.2 + 0.45 * sea));
    for (var i = 0; i < count; i++) {
      final secs = from + (to - from) * i / (count - 1);
      beasties.add(TrappedBeastie(secs * BreathDive.metres, i.isEven ? 0.2 + 0.08 * _rnd.nextDouble() : 0.72 + 0.08 * _rnd.nextDouble(),
          1 + _rnd.nextInt(4), _rnd.nextInt(9), needs: cracksFor(secs / usual)));
    }
    beasties.add(TrappedBeastie((to + 1.0) * BreathDive.metres, 0.5, _rnd.nextInt(5), _rnd.nextInt(9), needs: bigNeeds, big: true));
  }

  /// How many cracks a bubble takes, lying so many usual breaths out down:
  /// one, or two or three for those really low (user, 29 Dec 2026).
  static int cracksFor(double breaths) => breaths < 1.4 ? 1 : (breaths < 2 ? 2 : 3);

  @override
  void begun() {
    _reached = 0;
    _divesHere++;
    _touched.clear();
  }

  final Set<TrappedBeastie> _touched = {};

  @override
  void deeper(List<DiverEvent> events) {
    for (final b in beasties) {
      if (b.free || depth < b.depth || !_touched.add(b)) continue;
      _reached++;
      b.cracks++;
      if (b.cracks < b.needs) {
        score += 30;
        events.add(DiverEvent.cracked);
        continue;
      }
      b.freeAt = time;
      rescued++;
      score += b.big ? 150 : 20 + b.depth.round();
      events.add(DiverEvent.freed);
    }
  }

  @override
  void ended(List<DiverEvent> events) {
    if (_reached > 0) return;
    events.add(DiverEvent.missed);
    // not far enough this time: they come up to meet them
    for (final b in trapped) {
      b.depth = math.max(1.5 * BreathDive.metres, b.depth * 0.87);
    }
  }

  @override
  bool surfaced(List<DiverEvent> events) {
    if (trapped.isNotEmpty) return false;
    // fewer, longer breaths: worth more
    score += 25 * math.max(0, beasties.length + 1 - _divesHere);
    events.add(DiverEvent.safe);
    if (sea == seas) return won = true;
    sea++;
    beasties.clear();
    return false;
  }
}
