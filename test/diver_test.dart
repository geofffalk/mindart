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
  test('the first treasure lies within an ordinary breath out, whoever it is', () {
    for (final usual in [2.2, 3.0, 4.5]) {
      final p = Person(Diver())..dive(usual, usual: usual);
      expect(p.d.treasures, hasLength(1), reason: 'usual $usual');
      expect(p.d.score, greaterThan(0));
    }
  });

  test('each lies deeper than the last, in small steps, and none past the floor', () {
    final p = Person(Diver());
    for (var i = 0; i < 40; i++) {
      p.dive(Diver.longest + 1);
    }
    final deep = [for (final (_, m) in p.d.treasures) m];
    expect(deep, hasLength(40));
    for (var i = 1; i < deep.length; i++) {
      expect(deep[i], greaterThanOrEqualTo(deep[i - 1]));
      expect(deep[i] - deep[i - 1], lessThan(0.7 * Diver.metres));
    }
    expect(deep[4], lessThan(6 * Diver.metres), reason: 'a gentle start');
    expect(deep.last, Diver.longest * Diver.metres);
    expect({for (final (k, _) in p.d.treasures) k}.length, greaterThan(4));
  });

  test('holding goes no deeper than the breath did', () {
    final p = Person(Diver());
    p.dive(3);
    p.dive(1.2, hold: 6);
    expect(p.d.treasures, hasLength(1));
    expect(p.d.air, 2);
  });

  test('a waver in a long breath is forgiven', () {
    final p = Person(Diver());
    p.dive(3); // (up again, resting)
    while (p.d.part != DiverPart.ready) {
      p.go(true, 2);
      if (p.d.part != DiverPart.ready) p.go(false, 3);
    }
    p.go(true, 1);
    p.go(false, 2);
    p.go(false, 0.4, out: false);
    p.go(false, 2.5);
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
        expect(n, lessThanOrEqualTo(3 * BeastieRescue.bigNeeds));
      }
    });
    test('the big one takes three dives; every bubble on the way opens at once', () {
      final p = Person(BeastieRescue())..dive(9);
      expect(p.d.trapped.single.big, isTrue);
      expect(p.d.trapped.single.cracks, 1);
      p.dive(9);
      expect(p.d.sea, 1);
      p.dive(9);
      expect(p.d.sea, 2);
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
