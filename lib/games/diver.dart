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

enum DiverEvent { dived, treasure, missed, over }

enum TreasureKind { shell, coins, pearl, amphora, chest, gem, crown }

/// Treasure Dive's rules, with no widgets in them (test/diver_test.dart).
///
/// One breath out is one dive: the diver sinks for as long as air is leaving,
/// at an even pace (so it is a long breath that goes deep, not a hard one),
/// and swims up when it stops. Each treasure lies a little deeper than the
/// last. The first is within the wearer's own ordinary breath out.
///
/// Kept easy on the body: easy breaths at the surface between dives, small
/// steps, no reward for holding, and a floor.
class Diver {
  Diver({int seed = 1}) : _rnd = math.Random(seed);
  final math.Random _rnd;

  /// Metres down for each second of breath out.
  static const metres = 3.0;

  /// The deepest a treasure lies, in seconds of breath out. Beyond this it
  /// would ask for straining, not for calm.
  static const longest = 14.0;

  /// Stopped for this long: the dive is over (a waver isn't).
  static const spent = 0.7;
  static const riseFor = 3.0;

  DiverPart part = DiverPart.resting;
  double time = 0;

  /// Metres down now; of the treasure; and of the deepest one brought up.
  double depth = 0, deepest = 0;
  double get target => _seconds * metres;
  double _seconds = 0; // 0: the usual breath out isn't known yet
  bool get targetKnown => _seconds > 0;
  TreasureKind kind = TreasureKind.shell;
  bool carrying = false;

  int air = 3; // misses left
  int score = 0, breaths = 0, dives = 0;
  final List<(TreasureKind, double)> treasures = [];

  /// How many easy breaths in are still to take before the next dive.
  int get easyLeft => math.max(0, _need - _easy);
  int _easy = 0, _need = 3;
  bool? _was;
  double _outFor = 0, _stopped = 0, _from = 0, _rise = 0;
  final List<double> _outs = [];

  /// This dive, in seconds of breath out.
  double get outFor => part == DiverPart.diving ? _outFor : 0;

  void _place() {
    if (_seconds == 0) {
      final usual = _outs.isEmpty ? 3.0 : (List.of(_outs)..sort())[_outs.length ~/ 2];
      // about two thirds of an ordinary breath out: nobody starts too deep
      _seconds = (usual * 0.65).clamp(1.5, 3.0);
    }
    final far = ((_seconds - 2) / (longest - 2)).clamp(0.0, 1.0);
    final most = TreasureKind.values.length - 1;
    kind = TreasureKind.values[(far * most + _rnd.nextDouble() * 1.2).floor().clamp(0, most)];
  }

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
            _place();
            part = DiverPart.ready;
          }
        }
      case DiverPart.ready:
        if (turnedOut) {
          part = DiverPart.diving;
          dives++;
          _outFor = _stopped = depth = 0;
          carrying = false;
          events.add(DiverEvent.dived);
        }
      case DiverPart.diving:
        if (breathingOut) {
          _stopped = 0;
          _outFor += dt;
          depth = math.min(_outFor, longest + 2) * metres;
          if (!carrying && depth >= target) {
            carrying = true;
            events.add(DiverEvent.treasure);
          }
        } else if (breathingIn != null) {
          _stopped += dt;
        }
        if (turnedIn || _stopped > spent) {
          _from = depth;
          _rise = 0;
          part = DiverPart.rising;
          if (!carrying) {
            air--;
            events.add(DiverEvent.missed);
          }
        }
      case DiverPart.rising:
        _rise += dt / riseFor;
        final k = _rise.clamp(0.0, 1.0);
        depth = _from * (1 - k * k * (3 - 2 * k));
        if (_rise < 1) break;
        depth = 0;
        if (carrying) {
          treasures.add((kind, target));
          deepest = math.max(deepest, target);
          score += target.round() * 10;
          // a little deeper: smaller steps the longer the breath already is
          _seconds = math.min(longest, _seconds + math.max(0.25, 0.65 - 0.03 * _seconds));
          if (treasures.length % 5 == 0 && air < 3) air++;
        } else if (air <= 0) {
          part = DiverPart.over;
          events.add(DiverEvent.over);
          return events;
        }
        carrying = false;
        _easy = 0;
        // (a longer rest once the breaths are long)
        _need = _seconds > 8 ? 4 : 3;
        _outFor = 0;
        _place();
        part = DiverPart.resting;
      case DiverPart.over:
    }
    return events;
  }
}
