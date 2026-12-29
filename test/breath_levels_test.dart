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

/// Follows a flight through its level: breathes whatever it asks for as it asks
/// for it ([k] times as long; or always [own]). [light]: true sent with
/// thought, false the button always down, null never.
Flown journey(LevelFlight g, {int seed = 1, bool? light = true, double k = 1, List<double>? own}) => fly(g,
    each: g is! BeastieDrift || light == null
        ? null
        : (_) {
            // (thoughtful: only when there's one ahead that light would reach)
            final wanted =
                light == false || g.beasties.any((b) => !b.good && b.at > g.time + 0.5 && b.at < g.time + 3.2 && (b.height - g.height).abs() < 0.3);
            wanted ? g.press() : g.release();
          }, (_) {
      if (own != null) return own;
      final b = g is BeastieDrift ? g.boss : null;
      final sides = b != null
          ? [b.inFor, b.hold, b.outFor, 0.0]
          : g.level.at((g.way.legs.where((l) => l.start <= g.time + 0.7).lastOrNull ?? g.way.legs.first).round);
      return [for (final s in sides) s * k];
    }, seed: seed);

BeastieDrift beasties(int n, {int seed = 1}) => BeastieDrift(seed: seed, level: JourneyLevel.of(n));
StarDrift star(int n, {int seed = 1, bool holds = true}) => StarDrift(seed: seed, level: JourneyLevel.of(n, holds: holds));

void main() {
  test('six levels, box first, then longer out, then 4-7-8, each a little longer; no hold over seven seconds; or no holds at all', () {
    for (final holds in [true, false]) {
      for (var n = 1; n <= JourneyLevel.levels; n++) {
        final l = JourneyLevel.of(n, holds: holds);
        expect(l.stages.map((s) => s.$1),
            holds ? ['Box Breathing', 'Longer Out-breath', '4-7-8'] : ['Longer Out-breath', 'Long Swell', 'Deep Sigh']);
        for (var r = 0; r < l.rounds; r++) {
          expect(math.max(l.at(r)[1], l.at(r)[3]), lessThanOrEqualTo(holds ? 7 : 0));
          expect(60 / l.at(r).reduce((a, b) => a + b), lessThanOrEqualTo(6), reason: 'slow from the start');
        }
        if (n > 1) {
          for (var i = 0; i < 3; i++) {
            double all(JourneyLevel l) => l.stages[i].$2.reduce((a, b) => a + b);
            expect(all(l), greaterThan(all(JourneyLevel.of(n - 1, holds: holds))));
          }
        }
        expect(BreathWay(l).end, inInclusiveRange(150, 230), reason: 'about three minutes');
        expect(l.next?.number, n < JourneyLevel.levels ? n + 1 : null);
        expect(l.next?.holds ?? holds, holds);
      }
    }
    expect(JourneyLevel.of(1).at(0), [4, 4, 4, 4]);
  });

  for (var n = 1; n <= JourneyLevel.levels; n++) {
    test('Beastie Drift, Level $n: breathing with it and minding the light wins; without light, or hurried, it does not', () {
      var won = 0, hurried = 0;
      for (var seed = 1; seed <= 4; seed++) {
        if (journey(beasties(n, seed: seed), seed: seed).g.won) won++;
        expect(journey(beasties(n, seed: seed), seed: seed, light: null).g.won, isFalse, reason: 'most of them start off sad');
        if (journey(beasties(n, seed: seed), seed: seed, own: [1.4, 0, 1.4, 0]).g.won) hurried++;
      }
      expect(won, greaterThanOrEqualTo(n < 5 ? 4 : 3));
      expect(hurried, lessThanOrEqualTo(n < 3 ? 2 : 1));
    });

    test('Star Drift, Level $n: breathing with it wins, holds or none, and gathers most of the lights; hurried does not', () {
      var hurried = 0;
      for (var seed = 1; seed <= 4; seed++) {
        for (final holds in [true, false]) {
          final done = journey(star(n, seed: seed, holds: holds), seed: seed), g = done.g as StarDrift;
          expect(g.won, isTrue, reason: 'seed $seed, holds $holds: ${g.time.round()} s, ${done.bumps} bumps');
          expect(done.bumps, lessThanOrEqualTo(1), reason: 'seed $seed, holds $holds');
          expect(done.lights / g.lit, greaterThan(0.75), reason: 'seed $seed, holds $holds: ${done.lights} of ${g.lit}');
        }
        if (journey(star(n, seed: seed), seed: seed, own: [1.4, 0, 1.4, 0]).g.won) hurried++;
      }
      expect(hurried, lessThanOrEqualTo(1));
    });
  }

  test('someone rather quicker or slower than Level 1 still gets home', () {
    for (final k in [0.85, 1.2]) {
      expect(journey(beasties(1, seed: 2), seed: 2, k: k).g.won, isTrue, reason: 'beasties x$k');
      expect(journey(star(1, seed: 2), seed: 2, k: k).g.won, isTrue, reason: 'star x$k');
    }
  });

  test('Star Drift never stops or jolts, and everything comes in from the edge', () {
    final g = star(2, seed: 3), seen = <Object>{};
    var before = 0.0, pace = 1.0;
    for (var i = 0; i < 60 * 300 && !g.over; i++) {
      g.shields = 3;
      g.tick(frame, (i * frame / 3.4).floor().isEven, stroke: (i * frame / 3.4).floor().isEven ? 1 : -1);
      final now = (g.time - before) / frame;
      if (!g.over) {
        expect(now, inInclusiveRange(0.74, 1.31));
        expect((now - pace).abs(), lessThan(0.02));
      }
      before = g.time;
      pace = now;
      for (final l in g.lights) {
        if (seen.add(l)) expect(l.at - g.time, greaterThan(9));
      }
      for (final r in g.rocks) {
        if (seen.add(r)) expect(r.at - r.radius * StarDrift.heightInSeconds - g.time, greaterThan(9));
      }
    }
    expect(seen.length, greaterThan(60));
  });

  test('a real wearer, box breathing to a voice (28 Dec 2026, three rounds): top to bottom each time, not a knock', () {
    for (final (name, make) in <(String, LevelFlight Function())>[('Star Drift', () => star(1, seed: 4)), ('Beastie Drift', () => beasties(1, seed: 4))]) {
      final e = FineBreath()..holdSensitivity = 0.5, f = FineFollower(), g = make();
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
          if (g is BeastieDrift) g.shields = 3; // (nobody minds its light here)
          g.hears(held: f.held, since: f.since);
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
      if (name == 'Star Drift') expect(bumps, 0, reason: name);
      expect(tops, everyElement(greaterThan(0.8)), reason: name);
    }
  });

  test('real holds: the ship comes back to where it was when the breath really stopped, and stays', () {
    // When the bead turned back, by hand: seconds into the box part
    const stops = {
      'raw_cued': [5.2, 13.2, 20.9, 29.1, 37.1, 45.3],
      'raw_holds': [5.4, 12.1, 20.9, 30.5, 37.3, 47.5, 53.3, 61.1],
    };
    for (final MapEntry(key: file, value: at) in stops.entries) {
      var before = 0.0;
      for (final drifts in [false, true]) {
        final e = FineBreath()..holdSensitivity = 0.5, f = FineFollower(), g = star(1);
        var part = '', began = 0.0;
        double? last;
        final then = <double, double>{}, off = <double>[];
        for (final l in File('test/fixtures/$file.txt').readAsLinesSync()) {
          if (l.startsWith('#')) {
            part = l.substring(1);
            began = 0;
            continue;
          }
          final p = l.split(','), t = int.parse(p[0]) / 1000;
          if (began == 0) began = t;
          e.add(t, int.parse(p[1]) / 100);
          f.air(airOf(e));
          final n = last == null ? 2 : ((t - last) * 60).round();
          last = t;
          for (var i = 0; i < n; i++) {
            f.tick(frame);
            if (part != 'box') continue;
            g.rocks.clear(); // (only flying)
            if (drifts) g.hears(held: f.held, since: f.since);
            g.tick(frame, f.breathingIn, stroke: f.stroke);
          }
          for (final s in part == 'box' ? at : const <double>[]) {
            if (t - began >= s && !then.containsKey(s)) then[s] = g.height;
            // (1.9 s on, it is told and settled)
            if (t - began >= s + 1.9 && then.containsKey(s) && then[s]! >= 0) {
              off.add((g.height - then[s]!).abs());
              then[s] = -1;
            }
          }
        }
        final all = off.reduce((a, b) => a + b);
        // ignore: avoid_print
        print('$file ${drifts ? 'glides back' : 'as it was'}: ${off.map((v) => v.toStringAsFixed(2)).join(' ')}');
        drifts ? expect(all, lessThan(before * 0.8), reason: file) : before = all;
      }
    }
  });
}
