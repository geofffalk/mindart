// Lantern Steps' page and picture. (Its rules are tested where they are, in the breath_activities package.)
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mindart_flutter/games/lantern.dart';
import 'package:mindart_flutter/games/lantern_painter.dart';
import 'package:mindart_flutter/games/lantern_screen.dart';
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
