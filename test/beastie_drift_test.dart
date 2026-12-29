// Beastie Drift's rules: breath steers, a button sends light, hard feelings
// turn happy, happy ones are picked up and can't be fired on.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:mindart_flutter/games/beastie_drift.dart';
import 'package:mindart_flutter/games/breath_way.dart';
import 'package:mindart_flutter/games/cave_flight.dart';
import 'package:mindart_flutter/games/cave_screen.dart';
import 'package:mindart_flutter/games/star_drift.dart';

const f = 1 / 60;

BeastieDrift only(List<FeelingBeastie> b) => BeastieDrift()
  ..beasties.clear()
  ..beasties.addAll(b);

void main() {
  test('light turns a hard feeling into a good one, which is still there to pick up', () {
    final b = FeelingBeastie(2.6, 0.0, 0.1, FeelingKind.sad, 0, 1);
    final g = only([b])..press();
    g.release();
    for (var i = 0; i < 60 * 1; i++) {
      g.tick(f, false);
    }
    expect(b.good, isTrue);
    expect(g.beasties, contains(b));
    expect(g.turned, 1);
    for (var i = 0; i < 60 * 3; i++) {
      g.tick(f, false);
    }
    expect(g.beasties, isNot(contains(b)));
    expect(g.takenIn, 1);
    expect(g.shields, 3);
    expect(g.warmth, greaterThan(0));
  });

  test('happy ones are never fired on: light passes through to the one behind', () {
    final happy = FeelingBeastie(3, 0.0, 0.1, FeelingKind.happy, 0, 1), cross = FeelingBeastie(5, 0.0, 0.1, FeelingKind.cross, 1, 2);
    final g = only([happy, cross])..press();
    g.release();
    for (var i = 0; i < 60; i++) {
      g.tick(f, false);
    }
    expect(happy.feeling, FeelingKind.happy);
    expect(g.beasties, contains(happy));
    expect(cross.good, isTrue);
  });

  test('a big one takes several; held, the button goes on sending', () {
    final big = FeelingBeastie(9, 0.3, 0.19, FeelingKind.cross, 0, 3, hits: 5);
    final g = only([big])..height = 0.3;
    g.press();
    var shots = 0;
    for (var i = 0; i < 60; i++) {
      shots += g.tick(f, null).where((e) => e == FlightEvent.shot).length;
    }
    expect(shots, inInclusiveRange(3, 5));
    expect(big.good, isFalse);
    for (var i = 0; i < 120; i++) {
      g.tick(f, null);
    }
    expect(big.good, isTrue);
  });

  test('bumping into a hard one costs a shield, never the flight in the first half minute', () {
    final g = BeastieDrift(seed: 5);
    var bumps = 0;
    for (var i = 0; g.time < 32; i++) {
      // put in the way of the hard ones on purpose
      final next = g.beasties.where((b) => !b.good && b.at > g.time - 0.2).fold<FeelingBeastie?>(null, (a, b) => a == null || b.at < a.at ? b : a);
      if (next != null) g.height = next.height;
      bumps += g.tick(f, i % 480 < 240).where((e) => e == FlightEvent.bump).length;
    }
    expect(bumps, greaterThan(0));
    expect(g.over, isFalse);
  });

  testWidgets('on the smallest phone: the button sends light and does not pause; nor does a stray tap; the pause button does; never told how to breathe', (tester) async {
    SharedPreferences.setMockInitialValues({'cave_flight_told': true});
    tester.binding.defaultBinaryMessenger.setMockMessageHandler(
        'dev.flutter.pigeon.wakelock_plus_platform_interface.WakelockPlusApi.toggle',
        (m) async => const StandardMessageCodec().encodeMessage(<Object?>[]));
    tester.view.physicalSize = const Size(640, 360);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const MaterialApp(home: CaveScreen(beasties: true)));
    await tester.pump(const Duration(milliseconds: 200));
    await tester.tap(find.byKey(const ValueKey('fly-level-1')));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tap(find.byKey(const ValueKey('beastie-fire')));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.textContaining('Paused'), findsNothing);
    expect(find.byKey(const ValueKey('beastie-fire')), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.tapAt(const Offset(250, 200));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byKey(const ValueKey('beastie-fire')), findsOneWidget, reason: 'a stray tap does nothing');
    for (final word in ['reathe', 'Hold', 'And in', 'And out', 'Get ready']) {
      expect(find.textContaining(word), findsNothing);
    }
    await tester.tap(find.byKey(const ValueKey('flight-pause')));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byKey(const ValueKey('beastie-fire')), findsNothing, reason: 'paused');
    await tester.tapAt(const Offset(250, 200));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byKey(const ValueKey('beastie-fire')), findsOneWidget, reason: 'and on again');
    await tester.pumpWidget(const SizedBox());
  });

  test('it never stops, waits or leaps, however one breathes, bosses and all; and says nothing', () {
    for (final half in [1.2, 3.0, 4.0, 7.0, 15.0]) {
      final g = BeastieDrift(seed: 4);
      var before = 0.0, pace = 1.0, met = false;
      for (var i = 0; i < 60 * 700 && !g.over; i++) {
        g.shields = 3; // (only looking)
        g.height = g.boss == null ? g.wayAt(g.time) : g.height;
        g.tick(f, (i * f / half).floor().isOdd, stroke: 0);
        if (g.over) break;
        final now = (g.time - before) / f;
        expect(now, inInclusiveRange(0.74, 1.31), reason: 'half $half at ${g.time}');
        expect((now - pace).abs(), lessThan(0.02), reason: 'no jolts');
                before = g.time;
        pace = now;
        met = met || g.boss != null;
      }
      expect(met, isTrue, reason: 'half $half');
    }
  });

  test('with holds: beasties along the top held in, along the bottom held out; rocks only across the middle, only in holds', () {
    {
      for (var n = 1; n <= JourneyLevel.levels; n++) {
        final level = JourneyLevel.of(n);
        final g = BeastieDrift(seed: 3, level: level), rocks = <DriftRock>{}, met = <FeelingBeastie, double>{}, firstly = <FeelingBeastie, bool>{};
        final spans = <(double, double, int)>{};
        for (var i = 0; i < 60 * 500 && !g.over; i++) {
          g.shields = 3; // (only looking)
        g.height = g.boss == null ? g.wayAt(g.time) : g.height;
          final sides = level.at((g.way.legAt(g.time) ?? g.way.legs.first).round), all = sides.reduce((a, b) => a + b), into = (i * f) % all;
          g.tick(f, into < sides[0] + sides[1], stroke: g.boss != null ? 1 : 0);
          rocks.addAll(g.rocks);
          for (final b in g.beasties) {
            met.putIfAbsent(b, () => b.base);
            firstly.putIfAbsent(b, () => b.good);
          }
          final l = g.way.legAt(g.time);
          if (l != null && g.boss == null) spans.add((l.start, l.end, l.part));
        }
        // on the way up or down: nothing in Level 1, only to collect in Level 2, to shoot as well in Level 3
        final onTheWay = [
          for (final b in met.keys)
            if (spans.any((s) => s.$3.isEven && b.at > s.$1 + (s.$2 - s.$1) * 0.25 && b.at < s.$2 - (s.$2 - s.$1) * 0.25)) (b, firstly[b]!),
        ];
        if (level.number == 1) expect(onTheWay, isEmpty, reason: level.name);
        if (level.number > 1) expect(onTheWay.where((b) => b.$2).length, greaterThan(5), reason: level.name);
        if (level.number == 2) expect(onTheWay.where((b) => !b.$2), isEmpty, reason: level.name);
        if (level.number == 3) expect(onTheWay.where((b) => !b.$2).length, greaterThan(3), reason: level.name);
        // (how many depends on where in a breath the bosses end)
        expect(rocks.length, greaterThan(6), reason: level.name);
        for (final r in rocks) {
          expect(r.height, inInclusiveRange(0.3, 0.7));
          final inside = spans.where((s) => r.at > s.$1 && r.at < s.$2);
          if (inside.isNotEmpty) expect(inside.any((s) => s.$3.isOdd), isTrue, reason: '${level.name}: a rock while breathing');
        }
        for (final MapEntry(key: b, value: base) in met.entries.where((e) => e.key.radius < 0.15)) {
          final inside = spans.where((s) => b.at > s.$1 && b.at < s.$2);
          if (inside.isEmpty || !inside.every((s) => s.$3.isOdd)) continue;
          expect(inside.every((s) => s.$3 == 1) ? base : 1 - base, greaterThan(0.65), reason: level.name);
        }
      }
    }
  });

  test('sad ones in the ship\'s way are seen from far off, with time to turn them; most start off sad', () {
    for (var n = 1; n <= JourneyLevel.levels; n++) {
      final g = BeastieDrift(seed: n, level: JourneyLevel.of(n)), time = <FeelingBeastie, double>{}, seen = <FeelingBeastie, bool>{}, met = <FeelingBeastie>{};
      for (var i = 0; i < 60 * 300 && g.boss == null; i++) {
        g.shields = 3;
        g.safeUntil = 1e9; // (only looking)
        g.height = g.wayAt(g.time);
        final sides = g.way.level.at(0);
        g.tick(f, (i * f) % sides.reduce((a, b) => a + b) < sides[0] + sides[1], stroke: 0);
        for (final b in g.beasties) {
          if (!seen.containsKey(b)) {
            seen[b] = b.good;
            expect(b.at - g.time, greaterThan(9));
          }
          final ahead = b.at - g.time;
          if (!b.good && ahead > 0.4 && ahead < 5 && (b.height - g.height).abs() < b.radius + 0.4) time[b] = (time[b] ?? 0) + f;
          if (!b.good && ahead.abs() < 0.02 && (b.height - g.height).abs() < b.radius) met.add(b);
        }
      }
      expect(met, isNotEmpty);
      for (final b in met) {
        expect(time[b], greaterThan(2), reason: 'level $n: time to turn it');
      }
      final sad = seen.values.where((good) => !good).length / seen.length;
      expect(sad, inInclusiveRange(0.52, 0.92), reason: 'level $n');
    }
  });

  test('the breath fills the light: a full one gives plenty, short ones hardly any, and held down it runs dry', () {
    BeastieDrift dry() => only([])
      ..light = 0
      ..height = 0;
    double breathe(BeastieDrift g, double secs, int times) {
      for (var n = 0; n < times; n++) {
        for (final way in [true, false]) {
          for (var t = 0.0; t < secs; t += f) {
            g.tick(f, way, stroke: way ? 1 : -1);
          }
        }
      }
      return g.light;
    }

    expect(breathe(dry(), 4.2, 1), greaterThan(8));
    expect(breathe(dry(), 1.4, 3), lessThan(3));
    final g = only([])..press();
    var shots = 0;
    for (var i = 0; i < 60 * 12; i++) {
      shots += g.tick(f, true, stroke: 0).where((e) => e == FlightEvent.shot).length;
    }
    expect(shots, BeastieDrift.most.round());
  });

  test('a shot goes straight on, past a beastie above it', () {
    final g = only([FeelingBeastie(8, 0.8, 0.1, FeelingKind.sad, 0, 1)])
      ..height = 0.5
      ..press();
    final heights = <double>{};
    for (var i = 0; i < 60; i++) {
      g.tick(f, true, stroke: 0);
      heights.addAll(g.bolts.map((s) => s.height));
    }
    expect(heights, {0.5});
  });

  test('a rock takes a shield, and light does nothing to it', () {
    final g = only([])..height = 0.5;
    g.rocks.add(DriftRock(3, 0.5, 0.1, 1));
    g.press();
    var bumps = 0;
    for (var i = 0; i < 60 * 4; i++) {
      bumps += g.tick(f, true, stroke: 0).where((e) => e == FlightEvent.bump).length;
    }
    expect(bumps, 1);
    expect(g.turned, 0);
  });

  test('beasties only ever come in from the edge, after a boss too', () {
    final g = BeastieDrift(seed: 6), seen = <FeelingBeastie>{};
    for (var i = 0; i < 60 * 500 && !g.over; i++) {
      g.shields = 3; // (only looking)
        g.height = g.boss == null ? g.wayAt(g.time) : g.height;
      g.tick(f, (i * f / 4).floor().isEven, stroke: i % 3 == 0 ? 0 : 1);
      for (final b in g.beasties) {
        if (seen.add(b)) expect(b.at - g.time, greaterThan(9), reason: 'at ${g.time}');
      }
    }
    expect(seen.length, greaterThan(60));
  });

  group('Charge and Glow', () {
    GlowBoss boss() => GlowBoss(FeelingKind.cross, 0, beams: 3, inFor: 4, outFor: 6, hold: 0);
    int go(GlowBoss b, double a, double c, {double hold = 0, int most = 40}) {
      var n = 0;
      while (!b.happy && n < most) {
        for (var t = 0.0; t < a; t += f) {
          b.tick(f, true, true);
        }
        for (var t = 0.0; t < hold; t += f) {
          b.tick(f, true, false);
        }
        for (var t = 0.0; t < c; t += f) {
          b.tick(f, false, true);
        }
        n++;
      }
      return n;
    }

    test('a full breath in and a long one out is a full beam: three beams, three breaths', () {
      expect(go(boss(), 4, 6), 3);
      expect(go(boss(), 4, 9), 3, reason: 'longer still is no worse');
    });
    test('a hold is never needed, and loses nothing', () {
      expect(go(boss(), 4, 6, hold: 5), 3);
    });
    test('quick breaths hardly light it; but nobody is ever stuck', () {
      final b = boss();
      go(b, 1, 1, most: 5);
      expect(b.warmed, lessThan(0.4));
      expect(go(boss(), 1, 1), lessThanOrEqualTo(GlowBoss.patience + 1));
    });
    test('a dead star brought back to life: larger life and a happier face with every beam, never back again; the button does nothing', () {
      final b = boss();
      var life = 0.0, mood = 0.0;
      final faces = <int>{0};
      expect((b.life, b.mood), (0, 0));
      for (var n = 0; n < 4; n++) {
        for (final way in [true, false]) {
          for (var t = 0.0; t < (way ? 4 : 6); t += f) {
            b.tick(f, way, true);
            expect(b.life, greaterThanOrEqualTo(life - 1e-9));
            expect(b.life - life, lessThan(0.03), reason: 'gradually');
            expect(b.mood, greaterThanOrEqualTo(mood - 1e-9));
            life = b.life;
            mood = b.mood;
            if (mood == mood.roundToDouble()) faces.add(mood.round());
          }
        }
      }
      expect(faces, {0, 1, 2, 3}, reason: 'sad or scared, neutral, happy, excited');
      expect(life, closeTo(1, 0.02));

      final g = only([])..boss = boss();
      g.press();
      for (var i = 0; i < 120; i++) {
        expect(g.tick(f, true, stroke: 1).contains(FlightEvent.shot), isFalse);
      }
    });
    test('the ship swells with the breath in and always empties with the light, even if the breath out is cut short', () {
      for (final (out, held) in const [(6.0, 0.0), (2.0, 2.0)]) {
        final b = boss();
        var last = 0.0;
        void go(bool way, double s, {bool moving = true}) {
          for (var t = 0.0; t < s; t += f) {
            b.tick(f, way, moving);
            expect((b.full - last).abs(), lessThan(0.08), reason: 'no jump');
            last = b.full;
          }
        }

        go(true, 4);
        expect(b.full, greaterThan(0.9));
        go(false, out);
        go(false, held, moving: false);
        expect(b.full, lessThan(0.12), reason: 'out for $out s: back to its usual size');
        go(true, 4);
        expect(b.full, greaterThan(0.9), reason: 'and fills again');
      }
    });
    test('alive again it goes supernova: one burst, a moment after, its little ones all aboard before the flight goes on; the last is the greatest', () {
      final g = BeastieDrift(seed: 2), bursts = <double>[], finales = <bool>[];
      var alive = 0.0, had = 0;
      for (var i = 0; i < 60 * 600 && !g.over; i++) {
        g.shields = 3;
        g.height = g.boss == null ? g.wayAt(g.time) : g.height;
        final before = g.boss, was = before?.happy ?? false, aboard = g.takenIn;
        final events = g.tick(f, (i / 60) % 8 < 4, stroke: g.boss != null ? 1 : 0);
        if (g.boss?.happy ?? false) alive = was ? alive + f : f;
        if (events.contains(FlightEvent.nova)) {
          bursts.add(alive);
          finales.add(g.boss!.finale);
        }
        if (before != null && g.boss == null) {
          had++;
          expect(before.burst, greaterThan(4), reason: 'seen to its end');
          expect(g.takenIn - aboard, greaterThanOrEqualTo(GlowBoss.littleOnes));
        }
      }
      expect(had, 3);
      expect(bursts, hasLength(3), reason: 'once each');
      expect(bursts, everyElement(closeTo(GlowBoss.bang, 0.05)));
      expect(finales, [false, false, true]);
    });
    test('one between each way of breathing and one at the end, each harder; the flight goes on', () {
      final g = BeastieDrift(seed: 2);
      final met = <GlowBoss>[], at = <double>[];
      for (var i = 0; i < 60 * 600 && !g.over; i++) {
        g.shields = 3; // (only looking)
        g.height = g.boss == null ? g.wayAt(g.time) : g.height;
        final t = i / 60, into = t % 8;
        g.tick(f, into < 4, stroke: g.boss != null ? 1 : 0);
        if (g.boss case final b? when met.isEmpty || !identical(met.last, b)) {
          met.add(b);
          at.add(g.time);
        }
      }
      expect(g.won, isTrue);
      expect(met, hasLength(3));
      expect(met.map((b) => b.happy), everyElement(isTrue));
      expect(met.last.beams, met.first.beams + 2);
      expect(at.first / g.way.end, inInclusiveRange(0.15, 0.6));
    });
  });
}
