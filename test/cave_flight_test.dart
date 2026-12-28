// Cave Flight, played by simulated and real recorded breathing.
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mindart_flutter/games/cave_screen.dart';
import 'package:mindart_flutter/games/high_scores.dart';
import 'package:mindart_flutter/games/star_drift.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:mindart_flutter/games/cave_flight.dart';

/// Someone following the cave they see, turning [late] seconds after it does
/// (their own reaction and the glasses' together), give or take [sloppy].
CaveFlight fly(BreathPattern p, {double late = 0.5, double sloppy = 0, int seconds = 240, bool varied = false}) {
  final g = CaveFlight(p, varied: varied), r = math.Random(5);
  var goingIn = false, off = 0.0;
  for (var i = 0; i < seconds * 60 && !g.over; i++) {
    final t = g.time - late + off;
    final slope = g.middleAt(t + 0.05) - g.middleAt(t - 0.05);
    var want = slope > 0.002 ? true : (slope < -0.002 ? false : goingIn); // (a hold: no turn)
    if (g.hovering) want = (i / 60) % 5 < 2; // (in open water: their own breath)
    if (want != goingIn) off = (r.nextDouble() - 0.5) * 2 * sloppy;
    goingIn = want;
    g.tick(1 / 60, goingIn);
  }
  return g;
}

void main() {
  for (final p in caveCourses) {
    test('${p.name}: half a second late is no trouble, and it lengthens to the full pattern', () {
      final g = fly(p);
      expect(g.over, isFalse);
      expect(g.shields, 3);
      expect(g.ease, closeTo(1, 0.02));
      expect(g.cleanBreaths, greaterThan(10));
      expect(g.score, greaterThan(1500));
    });

    test('${p.name}, varied: still no trouble half a second late', () {
      final g = fly(p, varied: true);
      expect(g.over, isFalse);
      expect(g.shields, 3);
    });

    test('${p.name}: someone 0.6 s out either way still gets a good flight', () {
      final g = fly(p, sloppy: 0.6);
      expect(g.time, greaterThan(90), reason: '${g.time} s');
    });
  }

  test('ignoring the caves ends it: quick shallow breaths, or none', () {
    final quick = CaveFlight(caveCourses.first);
    for (var i = 0; i < 60 * 240 && !quick.over; i++) {
      quick.tick(1 / 60, (quick.time % 2) < 1);
    }
    expect(quick.over, isTrue);
    final still = CaveFlight(caveCourses.first);
    for (var i = 0; i < 60 * 240 && !still.over; i++) {
      still.tick(1 / 60, false);
    }
    expect(still.over, isTrue);
    expect(quick.score, lessThan(fly(caveCourses.first).score / 3));
  });

  test('no breath sensed: nothing can be hit', () {
    final g = CaveFlight(caveCourses.first);
    for (var i = 0; i < 60 * 120; i++) {
      g.tick(1 / 60, null);
    }
    expect(g.over, isFalse);
    expect(g.shields, 3);
  });

  test('it never asks for a breath quicker than an ordinary one, or a hold over 4 s; and gives rests', () {
    for (final p in caveCourses) {
      final g = fly(p, seconds: 200);
      expect(p.length * 0.55, greaterThan(5));
      expect(math.max(p.full, p.empty), lessThanOrEqualTo(4));
      expect(g.ease, lessThanOrEqualTo(1));
    }
    final g = CaveFlight(caveCourses.first);
    var rests = 0;
    for (var i = 0; i < 60 * 150; i++) {
      final was = g.partAt(g.time).rest;
      g.tick(1 / 60, null);
      if (!was && g.partAt(g.time).rest) rests++;
    }
    expect(rests, greaterThanOrEqualTo(2));
  });

  test('real recorded breathing moves the ship up and down with every breath', () {
    final lines = [for (final l in File('test/fixtures/breathe_normal.txt').readAsLinesSync()) l.split(',')];
    var g = CaveFlight(caveCourses.first);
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
      if (g.over) g = CaveFlight(caveCourses.first)..height = g.height;
      g.tick(1 / 60, phase == 1);
      if (t > 8) {
        top = math.max(top, g.height);
        low = math.min(low, g.height);
      }
    }
    expect(turns, greaterThan(15));
    expect(top - low, greaterThan(0.6), reason: 'an ordinary breath crosses most of the cave');
  });

  test('steady caves repeat one breath, with no holds; varied ones differ, with shelves to hold through', () {
    final steady = CaveFlight(caveCourses.first, seed: 4);
    for (var i = 0; i < 60 * 120; i++) {
      steady.tick(1 / 60, null);
      final p = steady.partAt(steady.time);
      if (!p.rest && p.from == p.to) expect(p.end - p.start, lessThan(0.5));
    }
    expect(steady.id, 'cave_swell');
    final g = CaveFlight(caveCourses.first, seed: 4, varied: true);
    expect(g.id, 'cave_swell_varied', reason: 'its own high scores');
    final ups = <double>[], holds = <double>[];
    for (var i = 0; i < 60 * 200; i++) {
      final p = g.partAt(g.time);
      if (!p.rest && p.start > (ups.isEmpty && holds.isEmpty ? -1 : 0)) {
        if (p.to > p.from && (ups.isEmpty || ups.last != p.end - p.start)) ups.add(p.end - p.start);
        if (p.to == p.from && p.end - p.start > 1 && (holds.isEmpty || holds.last != p.end - p.start)) holds.add(p.end - p.start);
      }
      g.tick(1 / 60, null);
    }
    expect(ups.reduce(math.max) - ups.reduce(math.min), greaterThan(0.4));
    expect(holds, isNotEmpty);
    expect(holds.reduce(math.max), lessThanOrEqualTo(4.6));
  });

  group('Star Drift', () {
    test('a few small rocks at first, more and larger later, and a clearing every minute', () {
      final g = StarDrift(seed: 3);
      final seen = <DriftRock>{};
      for (var i = 0; i < 60 * 300; i++) {
        g.tick(1 / 60, null);
        seen.addAll(g.rocks);
      }
      Iterable<DriftRock> between(double a, double b) => seen.where((r) => r.at >= a && r.at < b);
      expect(between(0, 9), isEmpty);
      final early = between(0, 45), late = between(240, 285);
      expect(early.length, lessThan(12));
      expect(late.length, greaterThan(early.length * 2));
      double mean(Iterable<DriftRock> r) => r.fold<double>(0, (a, b) => a + b.radius) / r.length;
      expect(mean(late), greaterThan(mean(early) * 1.7));
      expect(seen.where((r) => r.length > 0), isNotEmpty, reason: 'belts, to hold over or under');
      expect(seen.where((r) => r.length > 0).every((r) => r.length <= 4), isTrue);
      expect(seen.where((r) => StarDrift.clearing(r.at)), isEmpty);
    });

    test('there is always a comfortable way through, turning half a second late', () {
      for (var seed = 1; seed <= 12; seed++) {
        final g = StarDrift(seed: seed);
        var goingIn = false;
        for (var i = 0; i < 60 * 240 && !g.over; i++) {
          // steer for where the way will be, as it looked half a second ago
          final want = g.wayAt(g.time + 0.2), off = want - g.height;
          if (off.abs() > 0.1) goingIn = off > 0;
          g.tick(1 / 60, goingIn);
        }
        expect(g.over, isFalse, reason: 'seed $seed, ${g.time} s');
      }
    });

    test('just breathing normally is enough for a good while at the start', () {
      final lines = [for (final l in File('test/fixtures/breathe_normal.txt').readAsLinesSync()) int.parse(l.split(',')[2])];
      var bumps = 0;
      for (var seed = 1; seed <= 20; seed++) {
        final g = StarDrift(seed: seed);
        for (var i = 0; i < 45 * 60; i++) {
          final p = lines[(i ~/ 6) % lines.length];
          if (g.tick(1 / 60, p == 1).contains(FlightEvent.bump)) bumps++;
        }
        expect(g.over, isFalse, reason: 'seed $seed');
      }
      expect(bumps / 20, lessThan(1.5), reason: 'about a knock or less in the first 45 s, without even trying');
    });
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
    for (final c in caveCourses) {
      expect(find.text(c.name), findsOneWidget);
    }
    await tester.tap(find.byKey(const ValueKey('cave-Varied')));
    await tester.pump();
    expect(find.textContaining('with holds'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('course-square')));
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
