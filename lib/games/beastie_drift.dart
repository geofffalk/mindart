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

/// Charge and Glow: a boss, met half-way and at the end. It drifts along
/// with the ship and the flight goes on; the breath itself does the work: the
/// breath in gathers light, a hold keeps it, and a long breath out is the
/// beam. How long it shines is what counts, never how hard.
///
/// It comes as a dead star, small, shrunken and ashen, and every beam brings it
/// further back to life: larger, warmer, brighter, its face from sad or scared
/// to neutral to happy to excited (user, 28 Dec 2026). Then it goes supernova:
/// it draws the light in, shrinks to a point and bursts across the whole sky,
/// and happy little ones fly out of it to the ship (user, 29 Dec 2026).
class GlowBoss {
  GlowBoss(this.feeling, this.cast, {required this.beams, required this.inFor, required this.outFor, required this.hold});
  FeelingKind feeling;
  final int cast;

  /// Full beams it takes; and the breath that makes a full one (seconds).
  final int beams;
  final double inFor, outFor, hold;

  /// It gives way in the end, whatever: nobody is stuck here.
  static const patience = 12;

  /// Alive again, it goes supernova after this many seconds; and so many
  /// little ones come out of it.
  static const bang = 1.4, littleOnes = 8;

  /// Seconds since it burst; below 0, not yet.
  double get burst => happy ? happyFor - bang : -1;

  /// The last one of the flight: the greatest burst of all.
  bool finale = false;

  double warmed = 0; // in full beams
  double charge = 0, beam = 0; // the light held now; the beam's strength now
  double age = 0, happyFor = 0;
  int breaths = 0;

  /// Where it is, 0 to 1: it drifts after the ship, slowly.
  double height = 0.5;
  double _held = 0, _shone = 0, _in = 0, _out = 0, _this = 0;
  bool? _was;

  /// How far back to life it is shown, 0 to 1: following [softened] smoothly.
  double life = 0;

  /// How full of light the ship is shown, 0 to 1: it swells as the breath comes
  /// in and empties as the light goes out of it, always all the way back, so it
  /// asks for the next breath (user, 28 Dec 2026).
  double full = 0;

  /// Seconds since a full beam reached it: it swells a moment, past its size.
  double sinceBeam = 9;

  /// Its face: 0 sad or scared, 1 neutral, 2 happy, 3 excited, melting from
  /// one to the next.
  double get mood {
    double step(double at) => ((life - at) / 0.08 + 0.5).clamp(0.0, 1.0);
    return step(0.3) + step(0.58) + step(0.86);
  }

  // (a little short of full is full enough)
  bool get happy => warmed >= beams - 0.15;
  double get softened => (warmed / beams).clamp(0.0, 1.0);

  /// Moves on; true when a full beam has just been given.
  bool tick(double dt, bool? breathingIn, bool moving) {
    age += dt;
    sinceBeam += dt;
    // (a breath out cut short, or held: what is left of the light goes too)
    final fills = happy || _was == null ? 0.0 : (_was! || beam > 0.01 ? charge : (_shone > 0.02 ? 0.0 : charge));
    this.full += (fills - this.full) * (1 - math.exp(-dt / 0.22));
    life += ((happy ? 1.0 : softened) - life) * (1 - math.exp(-dt / 0.3));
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
    if (full) sinceBeam = 0;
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
}

/// Beastie Drift: the shooter. The way through is the level's breath, just as
/// in Star Drift, with the good feelings along it and the hard ones beside it:
/// breathing that way alone gets home; the light makes it a good score.
///
/// It never stops, waits or says when to breathe, and draws no line to follow
/// (user, 28 Dec 2026): where the good ones are is the only guide. A
/// button fires light. A hard feeling hit by it softens and turns into a good
/// one; good ones are flown into and picked up (shots pass through them).
///
/// Nothing is destroyed, on purpose (28 Dec 2026): the rest of Inner Lands
/// teaches meeting a hard feeling, not getting rid of it, so here too light
/// changes them.
class BeastieDrift extends LevelFlight {
  BeastieDrift({int seed = 1, JourneyLevel? level})
      : _rnd = math.Random(seed),
        super(level ?? JourneyLevel.of(1));

  final math.Random _rnd;

  @override
  String get id => 'beasties_${way.level.id}';

  static const ahead = 16.0;

  /// Seconds between shots with the button held; and how fast they fly
  /// (seconds of flight each second).
  static const reload = 0.3, boltSpeed = 7.0, boltReach = 11.0;

  /// So many good ones taken in mend a shield.
  static const mending = 10;

  static const inView = LevelFlight.inView;

  final List<FeelingBeastie> beasties = [];
  final List<LightBolt> bolts = [];

  /// A shot this near a beastie's edge still reaches it (share of the height).
  static const nearEnough = 0.06;
  final List<Puff> puffs = [];

  /// Across the middle while the breath is held: light does nothing to them.
  final List<DriftRock> rocks = [];

  /// The light there is to send, in shots. The breath fills it: a full breath
  /// in gives [perIn], a full one out [perOut], a shallow one hardly any (it
  /// goes with how far the ship is carried). So holding the button down soon
  /// runs it dry, and long breaths are what give enough (28 Dec 2026).
  static const most = 12.0, perIn = 7.0, perOut = 5.0;
  double light = most;
  double _heightWas = 0;

  /// The button is down.
  bool firing = false;
  bool _asked = false; // a tap, however short, is one shot
  double _ready = 0, _clock = 0;
  int _leg = 0, _made = 0;
  int turned = 0, takenIn = 0, streak = 0;

  /// The boss, while there is one; and the rounds after which one comes.
  GlowBoss? boss;
  int bossesMet = 0;

  /// The leg the next boss comes before: where each way of breathing gives
  /// over to the next, and after them all.
  late final List<int> _bossBefore = [
    for (final (i, l) in way.legs.indexed)
      if (i > 0 && l.part == 0 && _stage(l.round) != _stage(way.legs[i - 1].round)) i,
    way.legs.length,
  ];
  int _stage(int round) => level.stageOf(round);
  @override
  String? get stage => level.stages[_stage(way.legs[(_leg - 1).clamp(0, way.legs.length - 1)].round)].$1;

  /// Most start off sad (user, 28 Dec 2026: "more challenging"): this share of
  /// those in the ship's own way, to be turned happy before it reaches them.
  double get gloom => math.min(0.88, 0.6 + 0.05 * way.level.number);

  @override
  bool get home => _bossBefore.isEmpty && boss == null && _leg >= way.legs.length && time >= way.end;
  @override
  double onward(double dt, bool? breathingIn) => way.flow(time, dt, breathingIn, follow: laid && boss == null);

  static const bossHappy = GlowBoss.bang + 4.4;

  void _meet() {
    final sides = way.level.at(way.legs[math.min(_bossBefore.first, way.legs.length - 1)].round);
    release(); // (its button goes: the breath is all that's needed)
    _asked = false;
    boss = GlowBoss(_rnd.nextBool() ? FeelingKind.sad : FeelingKind.scared, _rnd.nextInt(9),
        beams: math.min(6, 2 + (way.level.number + 1) ~/ 2 + bossesMet), inFor: sides[0], outFor: sides[2], hold: sides[1])
      ..height = height
      ..finale = _bossBefore.length == 1;
    bossesMet++;
  }

  /// The boss, alongside: the ship still flies, and the rest drifts by.
  void _bossRound(double dt, bool? breathingIn, double? stroke, List<FlightEvent> events) {
    final b = boss!, was = b.happy, before = b.burst;
    b.height += (0.5 + (height - 0.5) * 0.5 - b.height) * (1 - math.exp(-dt / 1.2));
    if (b.tick(dt, breathingIn, stroke == null || stroke != 0)) {
      score += 30;
      cleanBreaths++;
      events.add(FlightEvent.cleanBreath);
    }
    if (b.happy && !was) {
      b.feeling = _good();
      score += 100;
      if (shields < 3) shields++;
      turned++;
      events.add(FlightEvent.light);
    }
    if (before < 0 && b.burst >= 0) {
      warmth = 1;
      events.add(FlightEvent.nova);
    }
    if (b.happyFor > bossHappy) {
      takenIn += GlowBoss.littleOnes;
      boss = null;
      _bossBefore.removeAt(0);
      laid = false;
    }
  }

  // How much of a whole sweep this one has been so far, 0 to 1.
  double _swept = 0;
  double _sweep(double went) {
    if (went.sign != _swept.sign && _swept != 0) _swept = 0;
    _swept += went;
    return _swept.abs().clamp(0.0, 1.0);
  }

  /// How warm the ship glows, 0 to 1: good feelings taken in, fading slowly.
  double warmth = 0;

  void press() {
    firing = true;
    _asked = true;
  }

  void release() => firing = false;

  /// A breath may turn this much sooner or later than the way does (seconds),
  /// and still meet nothing hard.
  static const leeway = 0.9;

  /// Nothing on the way itself touches one [radius] large at ([t], [h]).
  bool _clear(double t, double h, double radius) {
    for (var u = -1.0 - leeway; u <= 1.0 + leeway; u += 0.1) {
      final dx = math.max(0.0, u.abs() - leeway) / StarDrift.heightInSeconds, dy = wayAt(t + u) - h, reach = radius * 0.75 + 0.15;
      if (dx * dx + dy * dy < reach * reach) return false;
    }
    return true;
  }

  FeelingKind _hard() => FeelingKind.values[_rnd.nextInt(5)];
  FeelingKind _good() => FeelingKind.values[5 + _rnd.nextInt(3)];

  void _grow() {
    if (!laid) return;
    while (_leg < _bossBefore.fold(way.legs.length, math.min) && way.legs[_leg].start < time + ahead) {
      final l = way.legs[_leg++], k = way.along(l.start);
      void add(double t, double h, FeelingKind f, {double radius = 0.1, int hits = 1}) {
        if (t < time + inView) return; // (never out of nowhere)
        beasties.add(FeelingBeastie(t, h, radius, f, _rnd.nextInt(9), _made++, hits: hits));
      }

      l.hold ? _along(l, k, add) : _through(l, k, add);
    }
  }

  /// A breath in or out: the way up or down. In Level 1 it is left clear, and
  /// everything is where the breath turns, at the top and the foot. Level 2
  /// has one to collect on the way; Level 3 hard ones too, to be shot from
  /// well before and never in the ship's own way, so that missing them is no
  /// harm (user, 28 Dec 2026).
  void _through(BreathLeg l, double k, void Function(double, double, FeelingKind, {double radius, int hits}) add) {
    final number = way.level.number;
    if (number > 1) {
      final t = l.start + l.seconds * (0.45 + 0.15 * _rnd.nextDouble());
      add(t, wayAt(t), _good());
    }
    if (number > 2) _beside(l.start + l.seconds * 0.5, l.seconds * 0.2, 0.1, _rnd.nextDouble() < 0.5 * k ? 2 : 1, add, from: l.part == 0 ? -1 : 1);
    // the turn, where no hold follows
    final next = _leg < way.legs.length ? way.legs[_leg] : null;
    if (next != null && next.hold) return;
    for (final (i, off) in const [-0.7, 0.7].indexed) {
      // (the second in the ship's own way, and most often sad)
      final sad = i == 1 && l.round > 0 && _rnd.nextDouble() < gloom;
      add(l.end + off, wayAt(l.end + off), sad ? _hard() : _good());
    }
    if (l.round == 0 && l.part == 0) return;
    // (at the foot, one high up: for whoever breathes short and stays there)
    if (l.part == 2) add(l.end, 0.76 + 0.1 * _rnd.nextDouble(), _hard());
    final big = l.round % 4 == 2 && l.part == (l.round % 8 == 2 ? 0 : 2);
    if (big) return _beside(l.end, 0.3, 0.19, 4 + (3 * k).round(), add);
    for (final off in const [-0.45, 0.45]) {
      _beside(l.end + off, 0.15, 0.1, _rnd.nextDouble() < 0.5 * k ? 2 : 1, add);
    }
  }

  /// A hard one near [t], as near the way as it can be without ever being in
  /// it, and within the light's reach. [from]: the side the ship comes from
  /// (-1 below, 1 above), so it is in reach for long enough; 0: the middle's.
  void _beside(double t, double give, double radius, int hits, void Function(double, double, FeelingKind, {double radius, int hits}) add, {int from = 0}) {
    for (var off = 0.25; off < 0.6; off += 0.04) {
      final at = t + give * (2 * _rnd.nextDouble() - 1), h = wayAt(at);
      // (towards the middle, where a short breath would be)
      final to = from != 0 ? h + from * off : (h > 0.5 ? h - off : h + off);
      if (to < 0.02 || to > 0.98 || !_clear(at, to, radius)) continue;
      add(at, to, _hard(), radius: radius, hits: hits);
      return;
    }
  }

  /// A hold (user, 28 Dec 2026): all there is to collect and to
  /// shoot is along the top while the breath is held in and along the bottom
  /// while it is held out, with rocks across the middle meanwhile, where
  /// nobody holding should be. In between, the middle is open to pass through.
  /// So a hold told a little late costs nothing: the ship is there already.
  void _along(BreathLeg l, double k, void Function(double, double, FeelingKind, {double radius, int hits}) add) {
    final top = l.part < 2;
    double from(double off) => top ? 1 - off : off;
    // in the ship's own way: a happy one to begin with, then mostly sad ones,
    // to be turned before it meets them. They're a good second and a half
    // apart, and the first sad one is well after the ship has got there
    final lane = math.max(2, (l.seconds / (1.3 + 0.05 * way.level.number)).round());
    for (var i = 0; i < lane; i++) {
      final t = l.start + l.seconds * (i + 0.5) / lane, sad = _rnd.nextDouble() < (i > 0 ? gloom : (l.round == 0 ? 0 : gloom * 0.6));
      add(t, from(0.07 * _rnd.nextDouble()), sad ? _hard() : _good(), hits: sad && _rnd.nextDouble() < 0.075 * way.level.number + 0.2 * k ? 2 : 1);
    }
    if (l.round == 0 && top) return; // the first hold is easy
    // and more beside it, as it goes on
    final hards = ((l.seconds / 4) * (0.4 + 0.08 * way.level.number + 0.6 * k) + 0.5 * _rnd.nextDouble()).round();
    for (var i = 0; i < hards; i++) {
      add(l.start + 0.8 + (l.seconds - 1.8) * (i + 0.3 + 0.4 * _rnd.nextDouble()) / hards, from(0.27 + 0.06 * _rnd.nextDouble()), _hard(),
          hits: _rnd.nextDouble() < 0.5 * k ? 2 : 1);
    }
    // the middle: a huge one now and then, else rocks. (It opens in time for
    // whoever breathes on a little early, or comes a little late)
    final a = l.start + 0.8, b = l.end - 0.8;
    if (l.round % 4 == 2 && top == (l.round % 8 == 2)) {
      add((a + b) / 2, 0.45 + (top ? -0.05 : 0.15), _hard(), radius: 0.19, hits: 4 + (3 * k).round());
      return;
    }
    final many = math.max(2, ((b - a) / (1.5 - 0.4 * k)).round());
    for (var i = 0; i < many; i++) {
      final at = a + (b - a) * (i + 0.25 + 0.5 * _rnd.nextDouble()) / many;
      if (at < time + inView) continue;
      final radius = (0.065 + 0.035 * k) * (0.85 + 0.3 * _rnd.nextDouble());
      rocks.add(DriftRock(at, 0.5 + (top ? -0.05 : 0.05) + 0.16 * (_rnd.nextDouble() - 0.5), radius, _made++));
    }
  }

  @override
  List<FlightEvent> tick(double dt, bool? breathingIn, {double? stroke}) {
    if (over || dt <= 0) return const [];
    final events = <FlightEvent>[];
    boss == null ? layFrom(_leg, breathingIn) : layFrom(way.legs.length, breathingIn);
    // (it comes as the last of the others go by)
    if (boss == null && laid && _bossBefore.isNotEmpty && _leg == _bossBefore.first && time >= way.legs[_leg - 1].end - 4) _meet();
    if (boss != null) _bossRound(dt, breathingIn, stroke, events);
    if (!fly(dt, breathingIn, stroke, events)) return events;
    warmth = math.max(0, warmth - dt / 40);

    _clock += dt;
    _ready = math.max(0, _ready - dt);
    // (the last of a long breath gives the most: half a sweep is worth an
    // eighth of a whole one)
    final went = height - _heightWas - glided;
    _heightWas = height;
    if (went != 0) light = math.min(most, light + went.abs() * (went > 0 ? perIn : perOut) * 3 * math.pow(_sweep(went), 2));
    if (_asked && (light < 1 || boss != null)) _asked = false;
    if ((firing || _asked) && boss == null && _ready <= 0 && light >= 1) {
      _asked = false;
      _ready = reload;
      light -= 1;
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

    // the shots: straight on (user, 29 Dec 2026; they used to bend to a beastie
    // near by), and a near miss is a hit
    for (final s in [...bolts]) {
      final from = s.at;
      s.at += boltSpeed * dt;
      FeelingBeastie? hit;
      for (final b in beasties) {
        if (b.good) continue; // never fired on
        final wide = b.radius * StarDrift.heightInSeconds;
        if (b.at + wide < from || b.at - wide > s.at) continue;
        if ((b.height - s.height).abs() > b.radius + nearEnough) continue;
        if (hit == null || b.at < hit.at) hit = b;
      }
      if (rocks.any((r) => r.at > from && r.at <= s.at && (r.height - s.height).abs() < r.radius && (hit == null || r.at < hit.at))) {
        bolts.remove(s); // (a rock is only a rock)
      } else if (hit != null) {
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
    for (final r in rocks) {
      final dx = (r.at - time) / StarDrift.heightInSeconds, dy = r.height - height, reach = r.radius + 0.02;
      if (!shaken && breathingIn != null && dx * dx + dy * dy < reach * reach) {
        streak = 0;
        if (knocked(events, 3)) return events;
      }
    }
    rocks.removeWhere((r) => r.at < time - 4);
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
