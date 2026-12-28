import 'dart:math' as math;

import 'breath_way.dart';
import 'cave_flight.dart';
import 'star_drift.dart';

/// The feelings in the picture (assets/innerlands/beasties/feelings.png), in
/// its order: the hard ones first, to be lit; then the good ones, to pick up.
enum FeelingKind { cross, scared, sad, worried, lonely, happy, excited, calm }

/// A feeling as a beastie, drifting this way.
class FeelingBeastie {
  /// When it reaches the ship (it may drift nearer sooner), its middle
  /// height, its size, and which of the cast it is.
  double at;
  final double base, radius;
  FeelingKind feeling;
  final int cast, seed;

  /// Shots it still takes.
  int hits;
  double height;
  double hurt = -9; // when last hit
  double turned = -9; // when the light turned it into a good one
  FeelingBeastie(this.at, this.base, this.radius, this.feeling, this.cast, this.seed, {this.hits = 1}) : height = base;

  bool get good => feeling.index >= FeelingKind.happy.index;
}

class LightBolt {
  double at, height;
  LightBolt(this.at, this.height);
}

/// Something that has just happened to a beastie, to be shown for a moment.
enum PuffKind { bumped, takenIn, turned }

class Puff {
  final double at, height, radius, since;
  final PuffKind kind;
  final FeelingKind feeling;
  const Puff(this.at, this.height, this.radius, this.since, this.kind, this.feeling);
}

/// Beastie Drift: the shooter. The way through is the level's breath, just as
/// in Star Drift, with the good feelings along it and the hard ones beside it:
/// breathing that way alone gets home; the light makes it a good score. A
/// button fires light. A hard feeling hit by it softens and turns into a good
/// one; good ones are flown into and picked up (shots pass through them).
///
/// Nothing is destroyed, on purpose (28 Dec 2026): the rest of Inner Lands
/// teaches meeting a hard feeling, not getting rid of it, so here too light
/// changes them.
class BeastieDrift extends LevelFlight {
  BeastieDrift({int seed = 1, BreathLevel? level})
      : _rnd = math.Random(seed),
        super(level ?? breathLevels.first) {
    _grow();
  }

  final math.Random _rnd;

  @override
  String get id => 'beasties_${way.level.id}';

  static const ahead = 16.0;

  /// Seconds between shots with the button held; and how fast they fly
  /// (seconds of flight each second).
  static const reload = 0.3, boltSpeed = 7.0, boltReach = 11.0;

  /// So many good ones taken in mend a shield.
  static const mending = 6;

  final List<FeelingBeastie> beasties = [];
  final List<LightBolt> bolts = [];
  final List<Puff> puffs = [];

  /// The button is down.
  bool firing = false;
  bool _asked = false; // a tap, however short, is one shot
  double _ready = 0, _clock = 0;
  int _leg = 0, _made = 0;
  int turned = 0, takenIn = 0, streak = 0;

  /// How warm the ship glows, 0 to 1: good feelings taken in, fading slowly.
  double warmth = 0;

  void press() {
    firing = true;
    _asked = true;
  }

  void release() => firing = false;

  /// Nothing on the way itself touches one [radius] large at ([t], [h]).
  bool _clear(double t, double h, double radius) {
    for (var u = -1.0; u <= 1.0; u += 0.1) {
      final dx = u / StarDrift.heightInSeconds, dy = wayAt(t + u) - h, reach = radius * 0.75 + 0.15;
      if (dx * dx + dy * dy < reach * reach) return false;
    }
    return true;
  }

  FeelingKind _hard() => FeelingKind.values[_rnd.nextInt(5)];
  FeelingKind _good() => FeelingKind.values[5 + _rnd.nextInt(3)];

  void _grow() {
    while (_leg < way.legs.length && way.legs[_leg].start < time + ahead) {
      final l = way.legs[_leg++], k = way.along(l.start);
      void add(double t, double h, FeelingKind f, {double radius = 0.1, int hits = 1}) =>
          beasties.add(FeelingBeastie(t, h, radius, f, _rnd.nextInt(9), _made++, hits: hits));
      // good ones on the way itself: held level with, or met on the way there
      add(l.start + l.seconds * (0.35 + 0.3 * _rnd.nextDouble()), wayAt(l.start + l.seconds * 0.5), _good());
      if (l.round == 0 && l.part == 0) continue; // the first breath is clear
      // hard ones beside it: within the light's reach from the way, and
      // where a shallow or a hurried breath would be
      final big = l.part == (l.round.isEven ? 0 : 2) && l.round % 4 == 3;
      final count = big ? 1 : (l.seconds / 4 * (1.1 + 1.0 * k) + _rnd.nextDouble() * 0.6).floor();
      for (var i = 0; i < count; i++) {
        final radius = big ? 0.19 : 0.1;
        for (var tries = 0; tries < 20; tries++) {
          final t = l.start + l.seconds * (i + _rnd.nextDouble()) / count;
          // (mostly in the lower middle, where short breaths hover)
          final h = 0.12 + (_rnd.nextDouble() < 0.6 ? 0.4 : 0.76) * _rnd.nextDouble(), off = (h - wayAt(t)).abs();
          if (off > (big ? 0.62 : 0.5) || !_clear(t, h, radius)) continue;
          add(t, h, _hard(), radius: radius, hits: big ? 4 + (3 * k).round() : (_rnd.nextDouble() < 0.5 * k ? 2 : 1));
          break;
        }
      }
    }
  }

  @override
  List<FlightEvent> tick(double dt, bool? breathingIn, {double? stroke}) {
    if (over || dt <= 0) return const [];
    final events = <FlightEvent>[];
    if (!fly(dt, breathingIn, stroke, events)) return events;
    warmth = math.max(0, warmth - dt / 40);

    _clock += dt;
    _ready = math.max(0, _ready - dt);
    if ((firing || _asked) && _ready <= 0) {
      _asked = false;
      _ready = reload;
      bolts.add(LightBolt(time + 0.35, height));
      events.add(FlightEvent.shot);
    }

    for (final b in beasties) {
      // each bobs its own way; a good one close by comes to meet the ship
      final near = b.at - time;
      final bob = (b.radius > 0.15 ? 0.03 : 0.035) * math.sin(b.seed * 1.7 + _clock * (0.7 + 0.5 * ((b.seed * 0.618) % 1)));
      final home = (b.base + bob).clamp(0.0, 1.0);
      final pull = b.good && near > -0.3 && near < 2.2 && (height - b.height).abs() < 0.5 ? 1.8 : 0.0;
      b.height += (home - b.height) * (1 - math.exp(-dt * (pull > 0 ? 0.4 : 2))) + (height - b.height) * pull * dt;
    }

    // the shots, with a little help to aim
    for (final s in [...bolts]) {
      final from = s.at;
      s.at += boltSpeed * dt;
      FeelingBeastie? hit;
      for (final b in beasties) {
        if (b.good) continue; // never fired on
        final wide = b.radius * StarDrift.heightInSeconds;
        if (b.at + wide < from || b.at - wide > s.at) {
          if (b.at > s.at && b.at - s.at < 5 && (b.height - s.height).abs() < b.radius + 0.4) {
            s.height += (b.height - s.height) * math.min(1, dt * 6);
          }
          continue;
        }
        if ((b.height - s.height).abs() > b.radius + 0.03) continue;
        if (hit == null || b.at < hit.at) hit = b;
      }
      if (hit != null) {
        bolts.remove(s);
        _strike(hit, events);
      } else if (s.at > time + boltReach) {
        bolts.remove(s);
      }
    }

    // meeting the ship
    for (final b in [...beasties]) {
      final dx = (b.at - time) / StarDrift.heightInSeconds, dy = b.height - height;
      final reach = b.radius * (b.good ? 1.0 : 0.75) + (b.good ? 0.05 : 0.0);
      if (dx * dx + dy * dy < reach * reach) {
        if (b.good) {
          _gone(b, PuffKind.takenIn);
          takenIn++;
          streak++;
          warmth = math.min(1, warmth + 0.2);
          score += 20 + 5 * math.min(streak, 8);
          if (takenIn % mending == 0 && shields < 3) shields++;
          events.add(FlightEvent.light);
        } else if (!shaken && breathingIn != null) {
          _gone(b, PuffKind.bumped);
          streak = 0;
          if (knocked(events, 3)) return events;
        }
      }
    }
    beasties.removeWhere((b) => b.at < time - 3);
    puffs.removeWhere((p) => p.since < time - 1.2);
    _grow();
    return events;
  }

  void _strike(FeelingBeastie b, List<FlightEvent> events) {
    b.hurt = time;
    b.hits--;
    if (b.hits > 0) return;
    puffs.add(Puff(b.at, b.height, b.radius, time, PuffKind.turned, b.feeling));
    b.feeling = FeelingKind.values[FeelingKind.happy.index + b.seed % 3];
    b.turned = time;
    turned++;
    score += b.radius > 0.15 ? 60 : 10;
    events.add(FlightEvent.cleanBreath);
  }

  void _gone(FeelingBeastie b, PuffKind how) {
    beasties.remove(b);
    puffs.add(Puff(b.at, b.height, b.radius, time, how, b.feeling));
  }
}
