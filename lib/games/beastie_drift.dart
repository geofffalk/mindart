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

/// Charge and Glow: a boss, met half-way and at the end. All else stops, and
/// the breath itself does the work: the breath in gathers light, a hold (if
/// the level has one, and never needed) keeps it, and a long breath out is
/// the beam. How long it shines is what counts, never how hard. Each beam
/// softens the boss a little; after enough of them it is happy, and bursts
/// into happy little ones.
class GlowBoss {
  GlowBoss(this.feeling, this.cast, {required this.beams, required this.inFor, required this.outFor, required this.hold});
  FeelingKind feeling;
  final int cast;

  /// Full beams it takes; and the breath that makes a full one (seconds).
  final int beams;
  final double inFor, outFor, hold;

  /// It gives way in the end, whatever: nobody is stuck here.
  static const patience = 12;

  double warmed = 0; // in full beams
  double charge = 0, beam = 0; // the light held now; the beam's strength now
  double age = 0, happyFor = 0;
  int breaths = 0;
  double _held = 0, _shone = 0, _in = 0, _out = 0, _this = 0;
  bool? _was;

  // (a little short of full is full enough)
  bool get happy => warmed >= beams - 0.15;
  double get softened => (warmed / beams).clamp(0.0, 1.0);

  /// Moves on; true when a full beam has just been given.
  bool tick(double dt, bool? breathingIn, bool moving) {
    age += dt;
    if (happy) {
      happyFor += dt;
      beam = math.max(0, beam - dt * 3);
      return false;
    }
    if (breathingIn == null) {
      beam = 0;
      return false;
    }
    var full = false;
    if (_was != breathingIn) {
      if (breathingIn) {
        full = _was == false && _this >= 0.75;
        if (_was == false && _this > 0) breaths++;
        if (breaths >= patience) warmed = beams.toDouble();
        charge = _held = _in = _this = 0;
      } else {
        _held = charge;
        _shone = _out = 0;
      }
      _was = breathingIn;
    }
    if (breathingIn) {
      beam = 0;
      if (moving) {
        _in += dt;
        charge = math.min(1, _in / inFor);
      }
    } else if (moving && _held > 0 && _shone < 1) {
      // (a little to spare, so a full breath is a full beam)
      _out += dt;
      final now = math.min(1.0, _out / outFor * 1.06), more = (now - _shone) * _held;
      _shone = now;
      _this += more;
      warmed += more;
      charge = _held * (1 - _shone);
      beam = _held;
    } else {
      beam = math.max(0, beam - dt * 4);
    }
    return full;
  }

  String get cue {
    if (happy) return 'It is happy again';
    if (_was != false) {
      if (charge < 1) return 'Breathe in: gather light';
      return hold > 0 ? 'Hold it, if you like' : 'And out: let it shine';
    }
    return _shone < 1 ? 'Out, long and easy: let it shine' : 'And in';
  }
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
        super(level ?? breathApproaches.first.levels.first) {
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

  /// The boss, while there is one; and the rounds after which one comes.
  GlowBoss? boss;
  int bossesMet = 0;
  late final List<double> _bossAt = [
    way.legs.firstWhere((l) => l.round == way.level.rounds ~/ 2).start,
    way.end,
  ];
  static const bossHappy = 2.6;

  @override
  String get cue => boss?.cue ?? super.cue;

  void _meet() {
    final sides = way.level.at(way.legAt(time)?.round ?? way.level.rounds - 1);
    boss = GlowBoss(_hard(), _rnd.nextInt(9),
        beams: 2 + way.level.number + bossesMet, inFor: sides[0], outFor: sides[2], hold: sides[1]);
    bossesMet++;
    bolts.clear();
  }

  /// With a boss: everything waits but the breath, the light and it.
  void _bossRound(double dt, bool? breathingIn, double? stroke, List<FlightEvent> events) {
    final b = boss!, was = b.happy;
    height += (0.5 - height) * (1 - math.exp(-dt / 0.8));
    if (b.tick(dt, breathingIn, stroke == null || stroke != 0)) {
      score += 30;
      cleanBreaths++;
      events.add(FlightEvent.cleanBreath);
    }
    if (b.happy && !was) {
      b.feeling = _good();
      score += 100;
      warmth = 1;
      if (shields < 3) shields++;
      turned++;
      events.add(FlightEvent.light);
    }
    if (b.happyFor > bossHappy) {
      takenIn += 5;
      boss = null;
      _bossAt.removeAt(0);
    }
  }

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
      final big = l.part == (l.round.isEven ? 0 : 2) && l.round % 4 == 2;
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
    if (boss != null || (_bossAt.isNotEmpty && time >= _bossAt.first - 0.05)) {
      if (boss == null) _meet();
      _clock += dt;
      _bossRound(dt, breathingIn, stroke, events);
      puffs.removeWhere((p) => p.since < time - 1.2);
      if (boss != null) return events;
      height = math.min(height, 0.5);
    }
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
