// Treasure Dive's rules: a long breath out goes deep; a hold or a hard breath doesn't.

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
