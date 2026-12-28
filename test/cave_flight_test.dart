// Cave Flight, played by simulated and real recorded breathing.
import 'dart:io';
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
  for (var n = 1; n <= JourneyLevel.levels; n++) {
    for (final holds in [true, false]) {
      test('Level $n${holds ? '' : ', no holds'}: from one way of breathing to the next by itself, and home; half a second late is no trouble', () {
        final stages = <String>[];
        final g = fly(n, holds: holds, each: (g) {
          if (stages.isEmpty || stages.last != g.stage) stages.add(g.stage!);
        });
        expect(g.won, isTrue, reason: '${g.time} s, ${g.shields} shields');
        expect(g.shields, greaterThanOrEqualTo(2));
        expect(stages, g.level.stages.map((s) => s.$1));
        expect(g.ease, closeTo(1, 0.05), reason: 'it lengthens to the full breath');
        expect(g.id, 'cave_journey_$n${holds ? '' : '_open'}');
      });
    }
    test('Level $n: someone 0.6 s out either way still gets a good flight', () {
      expect(fly(n, sloppy: 0.6).time, greaterThan(60));
    });
  }

  test('between one way of breathing and the next there is no rock at all: open space, with a mouth either side', () {
    final opened = <CavePart>{};
    var shut = 0;
    fly(1, each: (g) {
      final p = g.partAt(g.time);
      if (!p.rest) {
        if (g.gapAt(g.time) < 0.6) shut++;
        return;
      }
      opened.add(p);
      if (g.time > p.start + 1 && g.time < p.end - 1) {
        // (the page is 1.5 heights tall about the ship's middle)
        expect(g.middleAt(g.time) + g.gapAt(g.time), greaterThan(2));
        expect(g.middleAt(g.time) - g.gapAt(g.time), lessThan(-1));
      }
    });
    expect(opened.length, greaterThanOrEqualTo(3));
    expect(shut, greaterThan(60 * 60));
  });

  test('it never stops, not even at the mouth of a cave: the open space goes on until a breath in', () {
    final g = CaveFlight(one);
    var before = 0.0;
    double mouth() => g.parts.firstWhere((p) => !p.rest).start - g.time;
    for (var i = 0; i < 60 * 14; i++) {
      g.tick(1 / 60, false); // (breathing out all the while)
      expect(g.time - before, closeTo(1 / 60, 1e-6));
      before = g.time;
    }
    expect(mouth(), greaterThan(0), reason: 'still in the open');
    g.tick(1 / 60, true);
    for (var i = 0; i < 60; i++) {
      g.tick(1 / 60, true);
    }
    expect(g.partAt(g.time).rest, isFalse, reason: 'in it goes');
  });

  test('lights lie along the top and the foot; on the way between only from Level 3', () {
    for (var n = 1; n <= JourneyLevel.levels; n++) {
      final seen = <CaveLight>{};
      fly(n, each: (g) => seen.addAll(g.lights));
      final between = seen.where((l) => l.height > 0.25 && l.height < 0.75).length;
      expect(seen.length, greaterThan(30), reason: 'level $n');
      n > 2 ? expect(between, greaterThan(10), reason: 'level $n') : expect(between, 0, reason: 'level $n');
    }
  });

  test('ignoring the caves ends it: quick shallow breaths, or none', () {
    final quick = CaveFlight(one);
    for (var i = 0; i < 60 * 240 && !quick.over; i++) {
      quick.tick(1 / 60, (quick.time % 2) < 1);
    }
    expect(quick.won, isFalse);
    expect(quick.over, isTrue);
    final still = CaveFlight(one);
    for (var i = 0; i < 60 * 240 && !still.over; i++) {
      still.tick(1 / 60, false);
    }
    expect(still.over && !still.won, isTrue);
    expect(quick.score, lessThan(fly(1).score / 3));
  });

  test('no breath sensed: nothing can be hit', () {
    final g = CaveFlight(one);
    for (var i = 0; i < 60 * 120; i++) {
      g.tick(1 / 60, null);
    }
    expect(g.over, isFalse);
    expect(g.shields, 3);
  });

  test('real recorded breathing moves the ship up and down with every breath', () {
    final lines = [for (final l in File('test/fixtures/breathe_normal.txt').readAsLinesSync()) l.split(',')];
    var g = CaveFlight(one);
    final from = int.parse(lines.first[1]) / 1000;
    var i = 0, phase = 1, turns = 0;
    var top = 0.0, low = 1.0;
    for (var t = 0.0; t < 55; t += 1 / 60) {
      while (i < lines.length && int.parse(lines[i][1]) / 1000 - from <= t) {
        final p = int.parse(lines[i++][2]);
        if (p != 0 && p != phase) turns++;
        if (p != 0) phase = p;
      }
      // (they weren't playing, only breathing: a new flight when one ends)
      if (g.over) g = CaveFlight(one)..height = g.height;
      g.tick(1 / 60, phase == 1);
      if (t > 8) {
        top = math.max(top, g.height);
        low = math.min(low, g.height);
      }
    }
    expect(turns, greaterThan(15));
    expect(top - low, greaterThan(0.6), reason: 'an ordinary breath crosses most of the cave');
  });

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
