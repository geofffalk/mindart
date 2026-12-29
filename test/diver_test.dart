// Treasure Dive's rules: a long breath out goes deep; a hold or a hard breath doesn't.
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:mindart_flutter/games/diver.dart';
import 'package:mindart_flutter/games/diver_screen.dart';

const f = 1 / 60;

class Person<T extends BreathDive> {
  final T d;
  Person(this.d) {
    d.tick(f, false, breathingOut: false);
  }
  final events = <DiverEvent>[];
  void go(bool inward, double seconds, {bool? out}) {
    for (var i = 0; i < (seconds * 60).round(); i++) {
      events.addAll(d.tick(f, inward, breathingOut: out ?? !inward));
    }
  }

  /// Easy breaths until it's time, then a breath in and [out] seconds out.
  void dive(double out, {double hold = 0, double usual = 3}) {
    var n = 0;
    while (d.part != DiverPart.ready && d.part != DiverPart.over && n++ < 20) {
      go(true, 2);
      if (d.part == DiverPart.ready) break;
      go(false, usual);
    }
    go(true, 2);
    go(false, out);
    if (hold > 0) go(false, hold, out: false);
    go(true, 3.5);
  }
}

void main() {
  test('four treasures at each dive, at different depths: an ordinary breath out reaches the first, whoever it is, and a long one them all', () {
    for (final usual in [2.2, 3.0, 4.5]) {
      final p = Person(Diver())..dive(usual, usual: usual), some = p.d.treasures.length;
      expect(some, inInclusiveRange(1, 3), reason: 'usual $usual');
      final q = Person(Diver())..dive(usual * 2.6, usual: usual);
      expect(q.d.treasures, hasLength(4), reason: 'usual $usual');
      expect(q.d.score, greaterThan(p.d.score * 2), reason: 'worth the longer breath');
      final deep = [for (final (_, m) in q.d.treasures) m];
      for (var i = 1; i < 4; i++) {
        expect(deep[i] - deep[i - 1], greaterThan(2.5));
      }
    }
  });

  test('they lie deeper each time, in small steps, but the first always within a calm breath and none past the floor', () {
    final p = Person(Diver());
    var was = 0.0;
    for (var i = 0; i < 40; i++) {
      final n = p.d.treasures.length;
      p.dive(Diver.longest + 1);
      final deep = [for (final (_, m) in p.d.treasures.skip(n)) m];
      expect(deep, hasLength(4), reason: 'dive $i');
      expect(deep.first, greaterThanOrEqualTo(was));
      if (i > 0) expect(deep.first - was, lessThan(1.3 * Diver.metres));
      expect(deep.first, lessThanOrEqualTo(Diver.nearestMost * Diver.metres));
      expect(deep.last, lessThanOrEqualTo(Diver.longest * Diver.metres + 1e-6));
      was = deep.first;
    }
    expect({for (final (k, _) in p.d.treasures) k}.length, greaterThan(4));
  });

  for (final rescue in [false, true]) {
    test('${rescue ? 'rescue: ' : ''}a countdown, 3, 2, 1, a whole breath each; swimming along; and nothing below till the third breath out', () {
      final BreathDive d = rescue ? BeastieRescue() : Diver();
      final p = Person(d);
      expect(d.count, isNull);
      for (final n in [3, 2, 1]) {
        final from = d.swum;
        p.go(true, 2);
        expect(d.count, n);
        expect(d.laid, isFalse, reason: 'breath in, $n');
        p.go(false, 3);
        expect(d.count, n);
        expect(d.laid, n == 1, reason: 'breath out, $n');
        expect(d.swum - from, greaterThan(0.6));
      }
      expect(d.restAt - d.swum, lessThan(0.05), reason: 'in place by the end of it');
      p.go(true, 2);
      expect(d.part, DiverPart.ready);
      p.go(false, 2.5);
      expect(d.part, DiverPart.diving);
      final still = d.swum;
      p.go(false, 1);
      expect(d.swum - still, lessThan(0.01), reason: 'straight down');
    });
  }

  test('holding goes no deeper than the breath did', () {
    final p = Person(Diver());
    p.dive(1.2, hold: 6);
    expect(p.d.treasures, isEmpty);
    expect(p.d.air, 2);
  });

  test('a waver in a long breath is forgiven', () {
    final p = Person(Diver());
    while (p.d.part != DiverPart.ready) {
      p.go(true, 2);
      if (p.d.part != DiverPart.ready) p.go(false, 3);
    }
    p.go(true, 1);
    p.go(false, 1);
    p.go(false, 0.4, out: false);
    p.go(false, 1.5);
    expect(p.d.carrying, isTrue);
  });

  test('three easy breaths at least between dives, four once they are long', () {
    final d = Diver();
    final p = Person(d);
    var between = 0, last = 0;
    for (var i = 0; i < 25; i++) {
      p.dive(Diver.longest + 1);
      between = d.breaths - last;
      last = d.breaths;
      if (i > 0) expect(between, greaterThanOrEqualTo(3));
    }
    expect(between, greaterThanOrEqualTo(4));
  });

  test('three misses and it is over', () {
    final p = Person(Diver());
    for (var i = 0; i < 3; i++) {
      p.dive(0.8);
    }
    expect(p.d.part, DiverPart.over);
    expect(p.events.last, DiverEvent.over);
  });

  group('Beastie Rescue', () {
    test('all three seas are cleared by breaths no longer than about twice the usual', () {
      for (final usual in [2.4, 3.2, 4.5]) {
        final p = Person(BeastieRescue(seed: usual.round()));
        var n = 0;
        while (p.d.part != DiverPart.over && n++ < 60) {
          p.dive(math.min(12.4, usual * 2.6), usual: usual);
        }
        expect(p.d.won, isTrue, reason: 'usual $usual');
        expect(p.d.rescued, 4 + 1 + 5 + 1 + 6 + 1);
        expect(n, lessThanOrEqualTo(5 * BeastieRescue.bigNeeds));
      }
    });
    test('the deeper, the tougher: really low ones take two or three cracks, and one long breath cracks every bubble on its way', () {
      final p = Person(BeastieRescue());
      for (var sea = 1; sea <= 3; sea++) {
        p.go(true, 0.1);
        final here = <TrappedBeastie>{};
        for (var n = 1; n <= 3; n++) {
          expect(p.d.sea, sea);
          p.dive(12.4);
          here.addAll(p.d.beasties);
          if (n < 3) expect(p.d.trapped.every((b) => b.cracks == n && b.needs > n), isTrue);
        }
        final deep = here.toList()..sort((a, b) => a.depth.compareTo(b.depth));
        final needs = [for (final b in deep) b.needs];
        expect(needs, [...needs]..sort());
        expect(needs.first, 1);
        expect(deep[deep.length - 2].needs, sea == 1 ? 2 : 3);
        expect(deep.last.big, isTrue);
        expect(deep.last.depth, greaterThan(const [0, 20, 26, 32][sea]), reason: 'really deep');
      }
      expect(p.d.won, isTrue);
    });
    test('with ordinary breaths only, what is out of reach comes up, and nobody is left', () {
      final p = Person(BeastieRescue());
      var n = 0;
      while (p.d.part != DiverPart.over && n++ < 120) {
        p.dive(3.2, usual: 3.2);
      }
      expect(p.d.won, isTrue);
      expect(n, greaterThan(15), reason: 'long breaths do it far sooner');
    });
    test('longer breaths, fewer dives, better score', () {
      int of(double out) {
        final p = Person(BeastieRescue());
        while (p.d.part != DiverPart.over) {
          p.dive(out);
        }
        return p.d.score;
      }

      expect(of(9), greaterThan(of(3.2)));
    });
  });

  for (final rescue in [false, true]) for (final size in const [Size(360, 640), Size(640, 360)]) {
    testWidgets('${rescue ? 'rescue ' : ''}fits ${size.width.round()} x ${size.height.round()}, with larger text', (tester) async {
      SharedPreferences.setMockInitialValues({});
      tester.binding.defaultBinaryMessenger.setMockMessageHandler(
          'dev.flutter.pigeon.wakelock_plus_platform_interface.WakelockPlusApi.toggle',
          (m) async => const StandardMessageCodec().encodeMessage(<Object?>[]));
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MaterialApp(
          home: MediaQuery(
              data: MediaQueryData(size: size, textScaler: const TextScaler.linear(1.4)), child: DiverScreen(rescue: rescue))));
      await tester.pump(const Duration(milliseconds: 100));
      await tester.ensureVisible(find.byKey(const ValueKey('diver-start')));
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('diver-start')));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Waiting for your breath'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    });
  }
}
