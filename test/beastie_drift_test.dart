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
    expect(bumps, greaterThan(2));
    expect(g.over, isFalse);
  });

  testWidgets('on the smallest phone: the button sends light and does not pause; a tap elsewhere pauses', (tester) async {
    SharedPreferences.setMockInitialValues({'cave_flight_told': true});
    tester.binding.defaultBinaryMessenger.setMockMessageHandler(
        'dev.flutter.pigeon.wakelock_plus_platform_interface.WakelockPlusApi.toggle',
        (m) async => const StandardMessageCodec().encodeMessage(<Object?>[]));
    tester.view.physicalSize = const Size(640, 360);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const MaterialApp(home: CaveScreen(beasties: true)));
    await tester.pump(const Duration(milliseconds: 200));
    await tester.tap(find.byKey(const ValueKey('level-box')));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tap(find.byKey(const ValueKey('beastie-fire')));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.textContaining('Paused'), findsNothing);
    expect(find.byKey(const ValueKey('beastie-fire')), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.tapAt(const Offset(250, 200));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byKey(const ValueKey('beastie-fire')), findsNothing, reason: 'paused');
    await tester.pumpWidget(const SizedBox());
  });
}
