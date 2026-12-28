import 'dart:math' as math;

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

/// Beastie Drift: the shooter. The breath steers, just as in Star Drift; a
/// button fires light. A hard feeling hit by it softens and turns into a good
/// one; good ones are flown into and picked up (shots pass through them).
///
/// Nothing is destroyed, on purpose (28 Dec 2026): the rest of Inner Lands
/// teaches meeting a hard feeling, not getting rid of it, so here too light
/// changes them.
class BeastieDrift extends BreathFlight {
  BeastieDrift({int seed = 1}) : _rnd = math.Random(seed) {
    _grow();
  }

  final math.Random _rnd;

  @override
  String get id => 'beasties';

  static const ahead = 16.0, firstAt = 6.0;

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
  double _ready = 0;
  double _next = firstAt;
  double _bigAt = 58;
  int _made = 0;
  int turned = 0, takenIn = 0, streak = 0;
  bool? _wasInNow;

  /// How warm the ship glows, 0 to 1: good feelings taken in, fading slowly.
  double warmth = 0;

  static double hard(double t) => (t / 210).clamp(0.0, 1.0);

  @override
  bool get resting => false;

  void press() {
    firing = true;
    _asked = true;
  }

  void release() => firing = false;

  void _grow() {
    while (_next < time + ahead) {
      final t = _next, k = hard(t);
      if (t >= _bigAt) {
        // once a minute a big one, and room to deal with it
        beasties.add(FeelingBeastie(t + 3, 0.5, 0.19, FeelingKind.values[_made % 5], _made % 9, _made, hits: 5 + (3 * k).round()));
        _made++;
        _bigAt += 60;
        _next = t + 7;
        continue;
      }
      // (the first is a good one, the second not: what each is for shows at once)
      final good = _made == 0 || (_made != 1 && _rnd.nextDouble() < 0.42);
      final feeling = FeelingKind.values[good ? 5 + _rnd.nextInt(3) : _rnd.nextInt(5)];
      beasties.add(FeelingBeastie(t, 0.08 + 0.84 * _rnd.nextDouble(), 0.1, feeling, _rnd.nextInt(9), _made,
          hits: good || _rnd.nextDouble() > 0.45 * k ? 1 : 2));
      _made++;
      _next += (3.0 - 1.7 * k) * (0.75 + 0.5 * _rnd.nextDouble());
    }
  }

  @override
  List<FlightEvent> tick(double dt, bool? breathingIn, {double? stroke}) {
    if (over || dt <= 0) return const [];
    final events = <FlightEvent>[];
    time += dt;
    if (breathingIn != null) steer(dt, breathingIn, 1 / StarDrift.riseFor(time), 1 / StarDrift.sinkFor(time), stroke);
    if (breathingIn == true && _wasInNow == false) cleanBreaths++;
    _wasInNow = breathingIn ?? _wasInNow;
    warmth = math.max(0, warmth - dt / 40);

    _ready = math.max(0, _ready - dt);
    if ((firing || _asked) && _ready <= 0) {
      _asked = false;
      _ready = reload;
      bolts.add(LightBolt(time + 0.35, height));
      events.add(FlightEvent.shot);
    }

    for (final b in beasties) {
      // each bobs its own way; a hard feeling leans towards the ship, a good
      // one close by comes to meet it
      final near = b.at - time;
      final slow = 0.7 + 0.5 * ((b.seed * 0.618) % 1);
      final bob = (b.radius > 0.15 ? 0.2 : 0.05 + 0.05 * hard(time)) * math.sin(time * slow + b.seed * 1.7);
      final home = (b.base + bob).clamp(0.02, 0.98);
      final pull = near < 0 || near > 2.2 ? 0.0 : (b.good ? ((height - b.height).abs() < 0.3 ? 1.6 : 0.0) : 0.25);
      b.height += (home - b.height) * (1 - math.exp(-dt * 2)) + (height - b.height) * pull * dt;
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
          if (b.at > s.at && b.at - s.at < 2 && (b.height - s.height).abs() < b.radius + 0.1) {
            s.height += (b.height - s.height) * math.min(1, dt * 7);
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
      final reach = b.radius * (b.good ? 1.0 : 0.75) + (b.good ? 0.05 : 0.02);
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
          // (nobody is out in the first three quarters of a minute)
          if (shields > 1 || time > 45) shields--;
          safeUntil = time + 3;
          events.add(FlightEvent.bump);
          if (shields <= 0) {
            over = true;
            events.add(FlightEvent.over);
            return events;
          }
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
