// Lantern Steps' rules: only a double breath, with a rest between, lands on both platforms.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glasses_kit/glasses_kit.dart' show FineBreath;
import 'package:mindart_flutter/games/lantern.dart';
import 'package:mindart_flutter/games/lantern_painter.dart';
import 'package:mindart_flutter/games/lantern_screen.dart';
import 'package:mindart_flutter/glasses/air_of.dart';
import 'package:mindart_flutter/glasses/breath_follower.dart';
import 'package:mindart_flutter/glasses/fine_follower.dart';
import 'package:mindart_flutter/glasses/glasses.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'glasses_test.dart' show TestGlasses;

const f = 1 / 60;

/// Breathes for [secs]; says what happened.
List<LanternEvent> go(LanternSteps g, double secs, bool? way, {bool held = false, double told = 0, void Function()? each}) {
  final all = <LanternEvent>[];
  for (var t = 0.0; t < secs; t += f) {
    all.addAll(g.tick(f, way, held: held, told: told + t));
    each?.call();
  }
  return all;
}

/// The free breaths over the water, to the platforms lighting up.
List<LanternEvent> free(LanternSteps g) {
  final all = <LanternEvent>[];
  while (g.part != LanternPart.ready && g.part != LanternPart.over) {
    all.addAll([...go(g, 2, true), ...go(g, 2.5, false)]);
  }
  return all;
}

/// A double breath, from the jetty.
List<LanternEvent> sigh(LanternSteps g, {double? inn, double rest = 1.5, double top = 1, double? out}) => [
      ...go(g, inn ?? g.level.inFor + 0.3, true),
      ...go(g, rest, true, held: true),
      ...go(g, top, true),
      ...go(g, out ?? g.level.outFor + 0.3, false),
    ];

/// At the jetty of the first pair.
LanternSteps ready(int level) {
  final g = LanternSteps(LanternLevel.of(level));
  free(g);
  expect(g.part, LanternPart.ready);
  return g;
}

class _Lamp extends TestGlasses {
  BreathFollower? f;
  double sooner = 0;
  bool topping = false;
  @override
  set holdSensitivity(double v) => sooner = v;
  @override
  set topUps(bool on) => topping = on;
  @override
  VoidCallback follow(BreathFollower x) {
    f = x;
    return () => f = null;
  }
}

void main() {
  test('a double breath and a long one out: both platforms, and every firefly, at every level', () {
    for (var n = 1; n <= LanternLevel.levels; n++) {
      final g = LanternSteps(LanternLevel.of(n)), all = <LanternEvent>[];
      for (var i = 0; i < LanternSteps.count; i++) {
        all.addAll([...free(g), ...sigh(g)]);
      }
      expect(g.part, LanternPart.over, reason: 'level $n');
      expect(g.litSteps, LanternSteps.count);
      expect(g.score, LanternSteps.most);
      for (final e in [LanternEvent.ready, LanternEvent.landed, LanternEvent.crowned]) {
        expect(all.where((x) => x == e).length, LanternSteps.count);
      }
      expect(all, isNot(contains(LanternEvent.missed)));
      expect(all.where((e) => e == LanternEvent.over).length, 1);
    }
  });

  test('free breathing first, and between: two breaths of any kind, however slow, and it lights up as the last goes out', () {
    for (final (inn, out) in [(1.0, 1.0), (3.0, 5.0), (9.0, 14.0)]) {
      final g = LanternSteps(LanternLevel.of(1));
      expect((g.part, g.alight, g.breathsLeft), (LanternPart.free, false, 2));
      expect(go(g, inn, true), isEmpty);
      expect(go(g, 6, true, held: true), isEmpty, reason: 'a hold here is only a hold');
      expect(go(g, out, false), isEmpty);
      expect((g.part, g.breathsLeft), (LanternPart.free, 1));
      expect(go(g, 0.4, true), isEmpty, reason: 'a sniff');
      expect(go(g, out, false), isEmpty);
      expect(go(g, inn, true), isEmpty);
      expect(go(g, f, false), [LanternEvent.ready], reason: 'at the start of the breath out: all of it to get ready in');
      expect(g.alight, isTrue);
      // and there it waits
      expect(go(g, 30, false), isEmpty);
      expect(g.part, LanternPart.ready);
      expect(g.x, closeTo(LanternSteps.jetty, 0.05));
    }
  });

  test('a single breath in, then out, lands on nothing and wins nothing, however long; the same pair comes again, once', () {
    for (final long in [2.0, 4.0, 9.0]) {
      final g = ready(1);
      expect([...go(g, long, true), ...go(g, 5, false)], [LanternEvent.missed]);
      expect((g.score, g.index, g.part), (0, 0, LanternPart.free), reason: 'free breathing first');
      expect(g.alight, isFalse);
      free(g);
      expect((g.index, g.part), (0, LanternPart.ready));
      expect([...go(g, long, true), ...go(g, 5, false)], [LanternEvent.missed]);
      expect((g.score, g.index, g.part), (0, 1, LanternPart.free), reason: 'and now the next');
      expect(g.step!.misses, 0);
    }
    // a game of nothing but misses ends all the same
    final g = LanternSteps(LanternLevel.of(1));
    for (var i = 0; i < 2 * LanternSteps.count; i++) {
      free(g);
      go(g, 2, true);
      go(g, 4, false);
    }
    expect((g.part, g.score), (LanternPart.over, 0));
  });

  test('the second go: both platforms and the trail, but the fireflies of the platforms have flown', () {
    final g = ready(2);
    go(g, 3, true);
    go(g, 3, false);
    free(g);
    sigh(g);
    expect(g.steps[0].lit, isTrue);
    expect(g.score, LanternSteps.trail);
  });

  test('it lands only once the hold is told, and hangs over the platform till then', () {
    final g = ready(3);
    go(g, 3.2, true);
    expect(g.part, LanternPart.rising);
    expect(g.inLeft, 0);
    expect(g.y, inExclusiveRange(g.level.first, g.level.second));
    expect(go(g, f, true, held: true), [LanternEvent.landed]);
    go(g, 1.5, true, held: true);
    expect(g.y, closeTo(g.level.first, 0.01));
    expect(g.x, closeTo(LanternSteps.firstAt, 0.02));
    expect(g.score, LanternSteps.cluster, reason: 'the fireflies there');
  });

  test('in, a rest, and out: only the fireflies of the first. The second is only reached from there', () {
    final g = ready(1);
    go(g, 2.4, true);
    go(g, 2, true, held: true);
    expect(go(g, 5, false), [LanternEvent.missed]);
    expect((g.score, g.litSteps), (LanternSteps.cluster, 0));
    // too short a breath for the first: it hangs under it, and may go on
    final h = ready(4);
    go(h, 1, true);
    expect(go(h, 1, true, held: true), isEmpty);
    expect(h.part, LanternPart.short);
    expect(h.y, lessThan(h.level.first));
    go(h, 2.4, true);
    expect(go(h, 0.5, true, held: true), [LanternEvent.landed]);
  });

  test('a rest of a second, told only by the top-up after it: both platforms at once, and nobody waits', () {
    final g = ready(1);
    expect(go(g, 2 + 1 + 0.5, true), isEmpty, reason: 'the hold is never told');
    final all = <LanternEvent>[];
    void on(double secs, bool way, double rested) {
      for (var t = 0.0; t < secs; t += f) {
        all.addAll(g.tick(f, way, rested: rested, told: t));
      }
    }

    on(0.1, true, 1);
    expect(all, [LanternEvent.landed]);
    // (out already: it still has its due)
    on(1, false, 0);
    expect(all.take(2), [LanternEvent.landed, LanternEvent.crowned]);
    expect(g.part, LanternPart.gliding);
    on(5, false, 0);
    expect(g.score, 2 * LanternSteps.cluster + LanternSteps.trail);
    // one from under the first platform doesn't count
    final h = ready(6);
    go(h, 1, true);
    for (var t = 0.0; t < 1; t += f) {
      expect(h.tick(f, true, rested: 0.6), isEmpty);
    }
    expect(h.part, LanternPart.rising);
  });

  test('a short breath in, held, is floated up the rest of the way; one far too short says so', () {
    for (var n = 1; n <= LanternLevel.levels; n++) {
      final g = ready(n);
      go(g, g.level.enough + 0.1, true);
      expect(g.y, lessThan(g.level.first));
      expect(go(g, 1.5, true, held: true), [LanternEvent.landed], reason: 'level $n');
      expect(g.y, closeTo(g.level.first, 0.01));
    }
    expect(LanternLevel.of(1).enough, lessThan(1));
    final g = ready(6);
    go(g, 1, true);
    go(g, 1, true, held: true);
    expect(g.tooLow, isFalse);
    go(g, 3, false);
    expect(g.tooLow, isTrue);
    free(g);
    go(g, 3, true);
    expect(g.tooLow, isFalse);
  });

  test("it isn't strict: a faint top-up seen only from the breath out counts, a puff in a hold drops nothing, nor a sniff at the jetty", () {
    final g = ready(1);
    go(g, 2, true);
    go(g, 1, true, held: true);
    for (var t = 0.0; t < 5; t += f) {
      g.tick(f, false, rested: 1, told: t);
    }
    expect(g.litSteps, 1);
    expect(g.steps[0].gathered, LanternSteps.trail);

    // told as a breath out for a moment, as it is held
    final h = ready(1);
    go(h, 2, true);
    expect(go(h, 0.5, false), isEmpty);
    expect(go(h, 1, false, held: true, told: 0.2), [LanternEvent.landed]);
    expect(h.y, closeTo(h.level.first, 0.02));
    expect(go(h, 1, true), [LanternEvent.crowned]);

    // a real breath out, and the rest after it, is still a breath out
    final i = ready(1);
    go(i, 2, true);
    expect(go(i, 3, false), [LanternEvent.missed]);
    expect(go(i, 1, false, held: true, told: 0.5), isEmpty);
    expect(i.score, 0);

    final j = ready(1);
    go(j, 0.4, true);
    expect(go(j, 2, false), isEmpty);
    expect(j.part, LanternPart.ready);
  });

  test('a longer breath out gathers more; one that pauses goes on; a sniff on the way down spoils nothing', () {
    int after(double secs) {
      final g = ready(4);
      sigh(g, out: secs);
      return g.steps[0].gathered;
    }

    expect(after(2), inInclusiveRange(1, 4));
    expect(after(4), greaterThan(after(2)));
    expect(after(8), LanternSteps.trail);
    final g = ready(1);
    sigh(g, out: 2);
    go(g, 1.5, false, held: true);
    go(g, 0.3, true);
    expect(g.index, 0);
    go(g, 3, false);
    expect(g.steps[0].gathered, LanternSteps.trail);
    expect(g.index, 0);
    // the breath in after it is the first of the free ones
    go(g, 1.5, true);
    expect((g.index, g.part, g.breathsLeft), (1, LanternPart.free, 2));
    go(g, 1, false);
    expect(g.breathsLeft, 1);
  });

  test('it never jumps, drifts gently over the water, and waits while nothing is sensed', () {
    final g = LanternSteps(LanternLevel.of(6));
    var x = g.x, y = g.y;
    void soft() {
      final water = g.part == LanternPart.free || g.part == LanternPart.ready || g.part == LanternPart.sinking;
      expect((g.x - x).abs(), lessThan(water ? 0.8 * f : 0.07));
      expect((g.y - y).abs(), lessThan(0.035));
      (x, y) = (g.x, g.y);
    }

    for (var i = 0; i < 14; i++) {
      final sighs = i % 3 == 0;
      for (final (secs, way, held) in [(3.8, true, false), if (sighs) (1.5, true, true), if (sighs) (1.0, true, false), (5.0, false, false), (0.4, true, false), (1.0, false, false)]) {
        go(g, secs, way, held: held, each: soft);
      }
    }
    final part = g.part, score = g.score;
    expect(part, isNot(LanternPart.over));
    go(g, 20, null, each: soft);
    expect((g.part, g.score), (part, score));
  });

  test('levels: higher, further apart and longer, the second breath never', () {
    for (var n = 2; n <= LanternLevel.levels; n++) {
      final a = LanternLevel.of(n - 1), b = LanternLevel.of(n);
      expect(b.first, greaterThan(a.first));
      expect(b.second - b.first, greaterThan(a.second - a.first));
      expect(b.outFor, greaterThan(a.outFor));
      expect(b.enough, greaterThan(a.enough));
    }
    expect(LanternLevel.of(6).second, lessThan(0.97));
    expect(LanternLevel.of(6).inFor, lessThanOrEqualTo(3.5));
    expect(LanternLevel.of(6).next, isNull);
  });

  /// A made-up nose: the bead warms and cools as in test/top_up_test.dart of glasses_kit, through the glasses' own rule.
  test('through the real rule: rests of under a second light every step too', () {
    final e = FineBreath()
      ..holdSensitivity = 0.5
      ..topUps = true;
    final b = FineFollower(), g = LanternSteps(LanternLevel.of(1));
    var bead = 25.0, t = 0.0, on = false;
    void air(double secs, double to, double quick) {
      for (var u = 0.0; u < secs; u += 0.04) {
        bead += (to - bead) * quick * 0.04;
        e.add(t += 0.04, bead + ((t * 25).round().isEven ? 0.02 : -0.02));
        b.air(airOf(e));
        b.tick(0.04);
        if (on) g.tick(0.04, b.live ? b.breathingIn : null, held: b.held, air: b.pace ?? 1, told: b.since, rested: b.rested);
      }
    }

    for (var i = 0; i < 4; i++) {
      air(3, 20.5, 1.1);
      air(4, 29.5, 1.0);
    }
    on = true;
    for (var i = 0; i < LanternSteps.count + 1; i++) {
      for (var k = 0; k < LanternSteps.freeBreaths; k++) {
        air(3, 20.5, 1.1);
        air(4, 29.5, 1.0);
      }
      air(3, 20.5, 1.1);
      air(0.7, 26, 0.22);
      air(1.4, 20.5, 0.9);
      air(6, 29.5, 1.0);
    }
    expect(g.litSteps, LanternSteps.count);
    expect(g.steps.every((s) => s.misses == 0), isTrue);
  });

  test('through the real rule: a wearer sighing lights every step, and one breathing plainly none', () {
    (int, int) play(bool sighs) {
      final e = FineBreath()
        ..holdSensitivity = 0.5
        ..topUps = true;
      final b = FineFollower(), g = LanternSteps(LanternLevel.of(1));
      var bead = 25.0, t = 0.0;
      var on = false;
      void air(double secs, double to, double quick) {
        for (var u = 0.0; u < secs; u += 0.04) {
          bead += (to - bead) * quick * 0.04;
          e.add(t += 0.04, bead + ((t * 25).round().isEven ? 0.02 : -0.02));
          b.air(airOf(e));
          for (var i = 0; i < 2; i++) {
            b.tick(0.02);
            if (on) g.tick(0.02, b.live ? b.breathingIn : null, held: b.held, air: b.pace ?? 1, told: b.since, rested: b.rested);
          }
        }
      }

      for (var i = 0; i < 4; i++) {
        air(3, 20.5, 1.1);
        air(4, 29.5, 1.0);
      }
      on = true;
      for (var i = 0; i < LanternSteps.count + 1; i++) {
        for (var k = 0; k < LanternSteps.freeBreaths; k++) {
          air(3, 20.5, 1.1);
          air(4, 29.5, 1.0);
        }
        air(3, 20.5, 1.1);
        if (sighs) {
          air(2.2, 26, 0.22);
          air(1.6, 20.5, 0.5);
        }
        air(6, 29.5, 1.0);
      }
      return (g.litSteps, g.score);
    }

    final (lit, score) = play(true);
    expect(lit, LanternSteps.count);
    expect(score, greaterThan(LanternSteps.most * 0.8));
    expect(play(false), (0, 0));
  });

  for (final size in const [Size(568, 320), Size(844, 390)]) {
    testWidgets('it fits a phone on its side ($size), turns it there and back, and asks for top-ups', (tester) async {
      SharedPreferences.setMockInitialValues({});
      final turned = <Object?>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (m) async {
        if (m.method == 'SystemChrome.setPreferredOrientations') turned.add(m.arguments);
        return null;
      });
      tester.binding.defaultBinaryMessenger.setMockMessageHandler(
          'dev.flutter.pigeon.wakelock_plus_platform_interface.WakelockPlusApi.toggle',
          (m) async => const StandardMessageCodec().encodeMessage(<Object?>[]));
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final lamp = _Lamp();
      Glasses.instance = lamp;
      addTearDown(() => Glasses.instance = null);
      await tester.pumpWidget(const MaterialApp(home: LanternScreen()));
      await tester.pump(const Duration(milliseconds: 100));
      expect((lamp.sooner, lamp.topping), (0.5, true));
      expect(turned.single.toString(), contains('landscape'));
      expect(find.text('Level 1'), findsOneWidget);
      await tester.ensureVisible(find.byKey(const ValueKey('lantern-harder')));
      await tester.tap(find.byKey(const ValueKey('lantern-harder')));
      await tester.pump();
      expect(find.text('Level 2'), findsOneWidget);
      await tester.ensureVisible(find.byKey(const ValueKey('lantern-start')));
      await tester.tap(find.byKey(const ValueKey('lantern-start')));
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.byKey(const ValueKey('lantern-score')), findsOneWidget);
      expect(tester.takeException(), isNull);

      // a whole game, breathed by the raw sensor
      final b = lamp.f! as FineFollower;
      Future<void> air(double secs, int way, {bool held = false}) async {
        for (var u = 0.0; u < secs; u += 0.05) {
          b.air(AirNow(held ? 0 : way * 0.8, way, going: !held, since: u));
          await tester.pump(const Duration(milliseconds: 50));
        }
      }

      await air(2, -1);
      for (var i = 0; i < LanternSteps.count; i++) {
        for (var k = 0; k < LanternSteps.freeBreaths; k++) {
          expect(find.text('Breathe freely'), findsWidgets);
          expect(find.text('Double breath'), findsOneWidget);
          await air(2, 1);
          await air(3, -1);
        }
        expect(find.text('Exhale'), findsOneWidget);
        await air(0.6, 1);
        expect(find.text('Rest'), findsOneWidget);
        expect(find.byKey(const ValueKey('lantern-seconds')), findsOneWidget);
        await air(2.4, 1);
        await air(1.5, 1, held: true);
        await air(1.2, 1);
        await air(6, -1);
      }
      for (var i = 0; i < 40; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(find.text('${LanternSteps.most}'), findsOneWidget);
      expect(find.byKey(const ValueKey('lantern-next')), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
      expect(turned.length, 2);
    });
  }

  test('the picture of the whole way is painted', () async {
    final g = LanternSteps(LanternLevel.of(2));
    for (var i = 0; i < LanternSteps.count; i++) {
      free(g);
      i == 3 ? sigh(g, top: 0) : sigh(g);
    }
    final img = await LanternPainter.picture(g, paper: false);
    expect(img.width, greaterThan(img.height));
    img.dispose();
  });
}
