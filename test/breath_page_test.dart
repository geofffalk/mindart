// The real Breath Boxes page, with a made-up wearer breathing through the raw sensor: it never stalls.
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:glasses_kit/glasses_kit.dart' show FineBreath;
import 'package:mindart_flutter/breathe/boxes_screen.dart';
import 'package:mindart_flutter/breathe/exercise_screen.dart';
import 'package:mindart_flutter/breathe/exercises.dart';
import 'package:mindart_flutter/breathe/rose_screen.dart';
import 'package:mindart_flutter/games/cave_screen.dart';
import 'package:mindart_flutter/glasses/breath_follower.dart';
import 'package:mindart_flutter/glasses/air_of.dart';
import 'package:mindart_flutter/glasses/fine_follower.dart';
import 'package:mindart_flutter/glasses/glasses.dart';

class _Worn extends Glasses {
  BreathFollower? f;
  double sooner = 0;
  @override
  set holdSensitivity(double v) => sooner = v;
  bool topping = false;
  @override
  set topUps(bool on) => topping = on;
  @override
  VoidCallback follow(BreathFollower x) {
    f = x;
    return () => f = null;
  }

  @override
  dynamic noSuchMethod(Invocation i) => i.memberName == #beats
      ? <(DateTime, int)>[]
      : i.isGetter
          ? (i.memberName == #bpm
              ? 60
              : i.memberName == #status
                  ? ''
                  : true)
          : Future<void>.value();
}

void main() {
  testWidgets('all three flights are told of a hold sooner', (tester) async {
    SharedPreferences.setMockInitialValues({'cave_flight_told': true});
    tester.binding.defaultBinaryMessenger.setMockMessageHandler(
        'dev.flutter.pigeon.wakelock_plus_platform_interface.WakelockPlusApi.toggle',
        (m) async => const StandardMessageCodec().encodeMessage(<Object?>[]));
    for (final page in const [CaveScreen(), CaveScreen(drift: true), CaveScreen(beasties: true)]) {
      final g = _Worn();
      Glasses.instance = g;
      await tester.pumpWidget(MaterialApp(key: UniqueKey(), home: page));
      await tester.pump(const Duration(milliseconds: 100));
      expect(g.sooner, 0.5);
      await tester.pumpWidget(const SizedBox());
    }
    Glasses.instance = null;
  });

  testWidgets('only Sighing listens for a top-up', (tester) async {
    tester.binding.defaultBinaryMessenger.setMockMessageHandler(
        'dev.flutter.pigeon.wakelock_plus_platform_interface.WakelockPlusApi.toggle',
        (m) async => const StandardMessageCodec().encodeMessage(<Object?>[]));
    for (final (page, wants) in [
      for (final e in breathExercises) (ExerciseScreen(exercise: e) as Widget, e.id == 'sigh'),
      (const BoxesScreen(), false),
      (const RoseScreen(), false),
    ]) {
      SharedPreferences.setMockInitialValues({});
      final g = _Worn();
      Glasses.instance = g;
      await tester.pumpWidget(MaterialApp(key: UniqueKey(), home: page));
      await tester.pump(const Duration(milliseconds: 100));
      expect(g.topping, wants, reason: '$page');
      await tester.pumpWidget(const SizedBox());
    }
    Glasses.instance = null;
  });

  testWidgets('Breath Boxes keeps up from the first breath, and draws box after box', (tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.binding.defaultBinaryMessenger.setMockMessageHandler(
        'dev.flutter.pigeon.wakelock_plus_platform_interface.WakelockPlusApi.toggle',
        (m) async => const StandardMessageCodec().encodeMessage(<Object?>[]));
    final g = _Worn();
    Glasses.instance = g;
    await tester.pumpWidget(const MaterialApp(home: BoxesScreen()));
    final r = math.Random(4), e = FineBreath();
    var bead = 27.0, from = 0.0, inn = 2.6, out = 3.4, force = 1.0, rest = 0.0;
    var words = '', same = 0.0;
    for (var i = 0; i < 25 * 60; i++) {
      final t = i * .04;
      var u = t - from;
      if (u > inn + out + rest) {
        from = t;
        u = 0;
        inn = 2.3 + r.nextDouble() * 1.5;
        out = 3 + r.nextDouble() * 2.6;
        force = .6 + r.nextDouble() * .9;
        rest = r.nextInt(3) == 0 ? 1.5 : 0;
      }
      final p = u < inn ? 1 : 2;
      final air = u > inn + out ? 0.0 : (p == 1 ? u / inn : (u - inn) / out);
      bead += .04 * (1.3 * force * math.sin(math.pi * math.pow(air, .7)) * ((p == 1 ? 21 : 33) - bead) + .03 * (26 - bead));
      e.add(t, bead + .1 * (r.nextDouble() - .5));
      (g.f as FineFollower).air(airOf(e));
      if (i % 3 == 0) g.f!.line(phase: p, flow: .9, unworn: false);
      await tester.pump(const Duration(milliseconds: 40));
      final now = tester
          .widgetList<Text>(find.byType(Text))
          .map((w) => w.data ?? '')
          .firstWhere((s) => RegExp(r'Breathe (in|out)  \d|^Hold|^And ').hasMatch(s), orElse: () => '');
      same = now == words && RegExp(r'\d').hasMatch(now) ? same + 0.04 : 0;
      words = now;
      expect(same, lessThan(1.4), reason: 'stuck on "$now" at ${t.toStringAsFixed(1)} s');
    }
    expect(find.textContaining('drawn'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    Glasses.instance = null;
  });
}
