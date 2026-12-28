// The levels of Star Drift and Beastie Drift: breathing the level's own pattern, softly or strongly, wins it; hurried
// breathing doesn't.
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:glasses_kit/glasses_kit.dart' show FineBreath;
import 'package:mindart_flutter/games/beastie_drift.dart';
import 'package:mindart_flutter/games/breath_way.dart';
import 'package:mindart_flutter/games/cave_flight.dart';
import 'package:mindart_flutter/games/star_drift.dart';
import 'package:mindart_flutter/glasses/air_of.dart';
import 'package:mindart_flutter/glasses/fine_follower.dart';

const frame = 1 / 60;

class Flown {
  final LevelFlight g;
  int lights = 0, bumps = 0;
  double seconds = 0;
  Flown(this.g);
}

/// Flies [g] breathing [sides] for each round (in, held, out, held), [uneven]
/// and starting [late], at [strong].
Flown fly(LevelFlight g, List<double> Function(int round) sides,
    {double strong = 0.5, double uneven = 0.08, double late = 0.8, int seed = 1, void Function(LevelFlight)? each}) {
  final f = FineFollower(), r = math.Random(seed), out = Flown(g);
  var reading = 0.0;
  void go(int way, bool moves, double secs) {
    for (final end = out.seconds + secs; out.seconds < end && !g.over; out.seconds += frame) {
      if (out.seconds >= reading) {
        reading += 0.04;
        f.air(AirNow(moves ? way * strong : 0, way, going: moves));
      }
      f.tick(frame);
      each?.call(g);
      for (final e in g.tick(frame, f.breathingIn, stroke: g is BeastieDrift ? f.helm : f.stroke)) {
        if (e == FlightEvent.light) out.lights++;
        if (e == FlightEvent.bump) out.bumps++;
      }
    }
  }

  go(-1, true, 1.5);
  go(-1, false, BreathWay.leadIn - 1.5 + late);
  for (var round = 0; round < 80 && !g.over; round++) {
    final s = sides(round);
    for (var part = 0; part < 4; part++) {
      if (s[part] <= 0) continue;
      go(part < 2 ? 1 : -1, part.isEven, s[part] * (1 + uneven * (2 * r.nextDouble() - 1)));
    }
  }
  return out;
}

/// Follows Beastie Drift's journey: breathes whatever it asks for as it asks
/// for it ([k] times as long; or always [own]). [light]: true sent with
/// thought, false the button always down, null never.
Flown journey(int number, {int seed = 1, bool? light = true, double k = 1, List<double>? own}) {
  final g = BeastieDrift(seed: seed, level: JourneyLevel.of(number));
  return fly(g, each: light == null ? null : (_) {
    // (thoughtful: only when there's one ahead that light would reach)
    final wanted = light == false || g.beasties.any((b) => !b.good && b.at > g.time + 0.5 && b.at < g.time + 3.2 && (b.height - g.height).abs() < 0.3);
    wanted ? g.press() : g.release();
  }, (_) {
    if (own != null) return own;
    final b = g.boss;
    final sides = b != null
        ? [b.inFor, b.hold, b.outFor, 0.0]
        : g.way.level.at((g.way.legs.where((l) => l.start <= g.time + 0.7).lastOrNull ?? g.way.legs.first).round);
    return [for (final s in sides) s * k];
  }, seed: seed);
}

final box = breathApproaches[2].levels.first;
final every = [for (final a in breathApproaches) ...a.levels];

void main() {
  test('approaches by name, three levels each: every one longer than the last, slow from the start, within safe holds', () {
    expect(breathApproaches.map((l) => l.name), ['Even Breathing', 'Longer Out-breath', 'Box Breathing', '4-7-8']);
    for (final a in breathApproaches) {
      expect(a.levels, hasLength(3));
      var before = 0.0;
      for (final l in a.levels) {
        expect(l.name, '${a.name}, Level ${l.number}');
        for (var r = 0; r < l.rounds; r++) {
          final s = l.at(r), all = s.reduce((a, b) => a + b);
          expect(all, greaterThanOrEqualTo(before));
          expect(60 / all, lessThan(7.6), reason: 'slow from the start');
          expect(math.max(s[1], s[3]), lessThanOrEqualTo(7));
          before = all;
        }
        expect(l.at(l.rounds - 1), l.to);
        expect(BreathWay(l).end, inInclusiveRange(150, 210), reason: '${l.name}: about three minutes');
        expect(l.next?.from, l.number < 3 ? l.to : null);
      }
    }
    expect(box.from, [4, 4, 4, 4]);
    expect(box.words, '4-4-4-4, growing to 5-5-5-5 seconds');
  });

  final games = <String, LevelFlight Function(int, BreathLevel)>{
    'Star Drift': (s, l) => StarDrift(seed: s, level: l),
  };
  for (final MapEntry(key: name, value: make) in games.entries) {
    for (final l in every) {
      test('$name, ${l.name}: breathing it wins, soft or strong, a little uneven, never firing', () {
        for (var seed = 1; seed <= 4; seed++) {
          for (final strong in [0.12, 2.0]) {
            final done = fly(make(seed, l), l.at, strong: strong, seed: seed), g = done.g;
            expect(g.won, isTrue, reason: 'seed $seed at $strong: ${g.time.round()} of ${g.way.end.round()} s, ${done.bumps} bumps');
            expect(done.bumps, lessThanOrEqualTo(g is StarDrift ? 1 : 2), reason: 'seed $seed at $strong');
            if (g is StarDrift) {
              final all = g.laid;
              expect(done.lights / all, greaterThan(0.85), reason: 'seed $seed: ${done.lights} of $all lights');
            } else {
              expect(done.lights / g.way.legs.length, greaterThan(0.85), reason: 'seed $seed: happy ones picked up');
            }
          }
        }
      });
    }

    test('$name: hurried, shallow breathing does not win', () {
      var won = 0;
      for (var seed = 1; seed <= 6; seed++) {
        for (final strong in [0.5, 2.0]) {
          if (fly(make(seed, box), (_) => [1.3, 0, 1.3, 0], strong: strong, seed: seed).g.won) won++;
        }
      }
      expect(won, lessThanOrEqualTo(2), reason: 'of 12');
    });
  }

  test('it waits for a slow breather at each turn', () {
    final done = fly(StarDrift(seed: 2, level: box), (r) => [for (final s in box.at(r)) s * 1.25]);
    expect(done.g.won, isTrue);
    expect(done.seconds, greaterThan(done.g.way.end * 1.1));
  });

  test("Beastie Drift's journey: box, then longer out, then 4-7-8, each level a little longer; no hold over seven seconds", () {
    for (var n = 1; n <= JourneyLevel.levels; n++) {
      final l = JourneyLevel.of(n);
      expect(l.stages.map((s) => s.$1), ['Box Breathing', 'Longer Out-breath', '4-7-8']);
      for (var r = 0; r < l.rounds; r++) {
        expect(math.max(l.at(r)[1], l.at(r)[3]), lessThanOrEqualTo(7));
      }
      if (n > 1) {
        for (var i = 0; i < 3; i++) {
          double all(JourneyLevel l) => l.stages[i].$2.reduce((a, b) => a + b);
          expect(all(l), greaterThan(all(JourneyLevel.of(n - 1))));
        }
      }
      expect(l.next == null, n == JourneyLevel.levels);
    }
    expect(JourneyLevel.of(1).at(0), [4, 4, 4, 4]);
  });

  for (var n = 1; n <= JourneyLevel.levels; n++) {
    test('Beastie Drift, Level $n: breathing with it and minding the light wins; without light, or hurried, it does not', () {
      var won = 0, hurried = 0;
      for (var seed = 1; seed <= 4; seed++) {
        if (journey(n, seed: seed).g.won) won++;
        expect(journey(n, seed: seed, light: null).g.won, isFalse, reason: 'most of them start off sad');
        if (journey(n, seed: seed, own: [1.4, 0, 1.4, 0]).g.won) hurried++;
      }
      expect(won, greaterThanOrEqualTo(n < 5 ? 4 : 3));
      expect(hurried, lessThanOrEqualTo(n < 3 ? 2 : 1));
    });
  }

  test('someone rather quicker or slower than Level 1 still gets home', () {
    for (final k in [0.85, 1.2]) {
      expect(journey(1, seed: 2, k: k).g.won, isTrue, reason: 'x$k');
    }
  });

  test('a real wearer, box breathing to a voice (28 Dec 2026, three rounds): top to bottom each time, not a knock', () {
    for (final MapEntry(key: name, value: make) in games.entries) {
      final e = FineBreath(), f = FineFollower(), g = make(4, box);
      var part = '', bumps = 0, lights = 0;
      double? last;
      final tops = <double>[], lows = <double>[];
      var was = false, reach = 0.0;
      for (final l in File('test/fixtures/raw_cued.txt').readAsLinesSync()) {
        if (l.startsWith('#')) {
          if (part == 'usual') e.use(e.profile);
          part = l.substring(1);
          continue;
        }
        final p = l.split(','), t = int.parse(p[0]) / 1000;
        e.add(t, int.parse(p[1]) / 100);
        f.air(airOf(e));
        final n = last == null ? 2 : ((t - last) * 60).round();
        last = t;
        for (var i = 0; i < n; i++) {
          f.tick(frame);
          if (part != 'box') continue;
          for (final ev in g.tick(frame, f.breathingIn, stroke: g is BeastieDrift ? f.helm : f.stroke)) {
            if (ev == FlightEvent.bump) bumps++;
            if (ev == FlightEvent.light) lights++;
          }
          if (f.breathingIn != was) {
            (was ? tops : lows).add(reach);
            was = f.breathingIn;
            reach = g.height;
          }
          reach = was ? math.max(reach, g.height) : math.min(reach, g.height);
        }
      }
      expect(bumps, 0, reason: name);
      expect(tops, everyElement(greaterThan(0.8)), reason: name);
    }
  });
}
