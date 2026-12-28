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
/// Kept easy on the body: easy breaths at the surface between dives, no
/// reward for holding, and a floor.
abstract class BreathDive {
  /// Metres down for each second of breath out.
  static const metres = 3.0;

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
  int _easy = 0, _need = 3;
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
    final turnedIn = breathingIn == true && _was == false, turnedOut = breathingIn == false && _was == true;
    if (breathingIn != null) _was = breathingIn;
    if (turnedIn) breaths++;

    switch (part) {
      case DiverPart.resting:
        if (turnedOut) _outFor = 0;
        if (breathingOut) _outFor += dt;
        if (turnedIn) {
          if (_outFor > 0.8 && _outFor < 8) _outs.add(_outFor);
          _easy++;
          if (_easy >= _need) {
            place();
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
        place();
        part = DiverPart.resting;
      case DiverPart.over:
    }
    return events;
  }
}

/// Treasure Dive. Each treasure lies a little deeper than the last; the first
/// is within the wearer's own ordinary breath out.
class Diver extends BreathDive {
  Diver({int seed = 1}) : _rnd = math.Random(seed);
  final math.Random _rnd;

  static const metres = BreathDive.metres, longest = BreathDive.longest;

  /// Metres down of the treasure, and of the deepest one brought up.
  double get target => _seconds * metres;
  double deepest = 0;
  double _seconds = 0; // 0: the usual breath out isn't known yet
  bool get targetKnown => _seconds > 0;
  TreasureKind kind = TreasureKind.shell;
  bool carrying = false;

  int air = 3; // misses left
  final List<(TreasureKind, double)> treasures = [];

  @override
  double get asks => _seconds;

  @override
  void place() {
    // about two thirds of an ordinary breath out: nobody starts too deep
    if (_seconds == 0) _seconds = (usualOut * 0.65).clamp(1.5, 3.0);
    final far = ((_seconds - 2) / (longest - 2)).clamp(0.0, 1.0);
    final most = TreasureKind.values.length - 1;
    kind = TreasureKind.values[(far * most + _rnd.nextDouble() * 1.2).floor().clamp(0, most)];
  }

  @override
  void begun() => carrying = false;

  @override
  void deeper(List<DiverEvent> events) {
    if (carrying || depth < target) return;
    carrying = true;
    events.add(DiverEvent.treasure);
  }

  @override
  void ended(List<DiverEvent> events) {
    if (carrying) return;
    air--;
    events.add(DiverEvent.missed);
  }

  @override
  bool surfaced(List<DiverEvent> events) {
    if (carrying) {
      treasures.add((kind, target));
      deepest = math.max(deepest, target);
      score += target.round() * 10;
      // a little deeper: smaller steps the longer the breath already is
      _seconds = math.min(longest, _seconds + math.max(0.25, 0.65 - 0.03 * _seconds));
      if (treasures.length % 5 == 0 && air < 3) air++;
    } else if (air <= 0) {
      return true;
    }
    carrying = false;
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

  /// How often its bubble must be reached: the big one's takes a few dives.
  final int needs;
  int cracks = 0;

  /// When it came free (on the game's clock); null: not yet.
  double? freeAt;
  TrappedBeastie(this.depth, this.x, this.feeling, this.cast, {this.needs = 1});
  bool get big => needs > 1;
  bool get free => freeAt != null;
}

/// Beastie Rescue: worried beasties in bubbles, some near the surface and
/// some far down, and a big one at the bottom whose bubble takes a few dives.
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
  void place() {
    if (beasties.isNotEmpty) return;
    _divesHere = 0;
    // from well inside an ordinary breath out to a good deal past it
    final usual = usualOut.clamp(2.0, 5.0), count = 3 + sea;
    final from = usual * (0.45 + 0.15 * sea), to = math.min(BreathDive.longest - 1.5, usual * (0.95 + 0.4 * sea));
    for (var i = 0; i < count; i++) {
      final secs = from + (to - from) * i / (count - 1);
      beasties.add(TrappedBeastie(secs * BreathDive.metres, i.isEven ? 0.2 + 0.08 * _rnd.nextDouble() : 0.72 + 0.08 * _rnd.nextDouble(),
          1 + _rnd.nextInt(4), _rnd.nextInt(9)));
    }
    beasties.add(TrappedBeastie((to + 1.0) * BreathDive.metres, 0.5, _rnd.nextInt(5), _rnd.nextInt(9), needs: bigNeeds));
  }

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
    // not far enough this time: it comes up to meet them
    final b = nearest;
    if (b != null) b.depth = math.max(1.5 * BreathDive.metres, b.depth * 0.88);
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
