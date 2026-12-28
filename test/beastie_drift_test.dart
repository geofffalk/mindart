// Beastie Drift's rules: breath steers, a button sends light, hard feelings
// turn happy, happy ones are picked up and can't be fired on.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:mindart_flutter/games/beastie_drift.dart';
import 'package:mindart_flutter/games/cave_flight.dart';
import 'package:mindart_flutter/games/cave_screen.dart';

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
    await tester.tap(find.byKey(const ValueKey('fly-box')));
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
    await tester.tap(find.byKey(const ValueKey('beastie-pause')));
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
      for (var i = 0; i < 60 * 400 && !g.over; i++) {
        g.height = g.boss == null ? g.wayAt(g.time) : g.height;
        g.tick(f, (i * f / half).floor().isOdd, stroke: 0);
        if (g.over) break;
        final now = (g.time - before) / f;
        expect(now, inInclusiveRange(0.74, 1.31), reason: 'half $half at ${g.time}');
        expect((now - pace).abs(), lessThan(0.02), reason: 'no jolts');
        expect(g.cue, isNull);
        before = g.time;
        pace = now;
        met = met || g.boss != null;
      }
      expect(met, isTrue, reason: 'half $half');
    }
  });

  test('beasties only ever come in from the edge, after a boss too', () {
    final g = BeastieDrift(seed: 6), seen = <FeelingBeastie>{};
    for (var i = 0; i < 60 * 300 && !g.over; i++) {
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
    test('one comes half-way and one at the end, the second harder; each leaves the flight as it was', () {
      final g = BeastieDrift(seed: 2);
      final met = <GlowBoss>[], at = <double>[];
      for (var i = 0; i < 60 * 600 && !g.over; i++) {
        g.height = g.boss == null ? g.wayAt(g.time) : g.height;
        final t = i / 60, into = t % 8;
        g.tick(f, into < 4, stroke: g.boss != null ? 1 : 0);
        if (g.boss case final b? when met.isEmpty || !identical(met.last, b)) {
          met.add(b);
          at.add(g.time);
        }
      }
      expect(g.won, isTrue);
      expect(met, hasLength(2));
      expect(met.map((b) => b.happy), everyElement(isTrue));
      expect(met.last.beams, met.first.beams + 1);
      expect(at.first / g.way.end, inInclusiveRange(0.3, 0.65));
    });
  });
}
