// Cave Flight, played by simulated and real recorded breathing.
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mindart_flutter/games/breath_way.dart';
import 'package:mindart_flutter/games/cave_screen.dart';
import 'package:mindart_flutter/games/high_scores.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:mindart_flutter/games/cave_flight.dart';

/// Someone following the cave they see, turning [late] seconds after it does
/// (their own reaction and the glasses' together), give or take [sloppy].
CaveFlight fly(int level, {bool holds = true, double late = 0.5, double sloppy = 0, int seconds = 600, void Function(CaveFlight)? each}) {
  final g = CaveFlight(JourneyLevel.of(level, holds: holds)), r = math.Random(5);
  var goingIn = false, off = 0.0;
  for (var i = 0; i < seconds * 60 && !g.over; i++) {
    final t = g.time - late + off;
    final slope = g.middleAt(t + 0.05) - g.middleAt(t - 0.05);
    var want = slope > 0.002 ? true : (slope < -0.002 ? false : goingIn); // (a hold: no turn)
    if (g.hovering) want = (i / 60) % 5 < 2; // (in the open: their own breath)
    if (want != goingIn) off = (r.nextDouble() - 0.5) * 2 * sloppy;
    goingIn = want;
    g.tick(1 / 60, goingIn);
    each?.call(g);
  }
  return g;
}

final one = JourneyLevel.of(1);

void main() {

  test('high scores: the best five of each course', () async {
    SharedPreferences.setMockInitialValues({});
    HighScore h(int n) => HighScore(n, 3, DateTime(2026, 12, 28));
    expect(await HighScores.add('a', h(300)), 0);
    expect(await HighScores.add('a', h(500)), 0);
    expect(await HighScores.add('a', h(400)), 1);
    for (final n in [350, 450]) {
      await HighScores.add('a', h(n));
    }
    expect(await HighScores.add('a', h(100)), isNull);
    expect([for (final s in await HighScores.of('a')) s.score], [500, 450, 400, 350, 300]);
    expect(await HighScores.of('b'), isEmpty);
  });

  testWidgets('always landscape while open, however the phone is held; let go of after', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final asked = <List<dynamic>>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (c) async {
      if (c.method == 'SystemChrome.setPreferredOrientations') asked.add(c.arguments as List);
      return null;
    });
    tester.binding.defaultBinaryMessenger.setMockMessageHandler(
        'dev.flutter.pigeon.wakelock_plus_platform_interface.WakelockPlusApi.toggle',
        (m) async => const StandardMessageCodec().encodeMessage(<Object?>[]));
    // the smallest phones, on their side
    tester.view.physicalSize = const Size(640, 360);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const MaterialApp(home: CaveScreen()));
    await tester.pump(const Duration(milliseconds: 100));
    expect(asked.single, ['DeviceOrientation.landscapeLeft', 'DeviceOrientation.landscapeRight']);
    // the advice first, once
    await tester.ensureVisible(find.byKey(const ValueKey('cave-told')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('cave-told')));
    await tester.pump();
    for (var n = 1; n <= JourneyLevel.levels; n++) {
      expect(find.text('Level $n'), findsOneWidget);
    }
    expect(find.textContaining('Box Breathing to Longer Out-breath to 4-7-8'), findsOneWidget);
    // whoever should leave holds out can
    await tester.tap(find.byKey(const ValueKey('flights-holds')));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.textContaining('Box Breathing'), findsNothing);
    expect(find.text('In 4, out 6'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('fly-level-1')));
    await tester.pump();
    expect(find.byKey(const ValueKey('cave-score')), findsOneWidget);
    // no breath sensed: it waits, and says so
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(find.textContaining('Waiting for your breath'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    expect(asked.last, isEmpty);
  });

}
