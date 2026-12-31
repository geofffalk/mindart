// Beastie Drift's rules: breath steers, a button sends light, hard feelings
// turn happy, happy ones are picked up and can't be fired on.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:mindart_flutter/games/beastie_drift.dart';
import 'package:mindart_flutter/games/cave_screen.dart';

const f = 1 / 60;

BeastieDrift only(List<FeelingBeastie> b) => BeastieDrift()
  ..beasties.clear()
  ..beasties.addAll(b);

void main() {

  testWidgets('on the smallest phone: the button sends light and does not pause; nor does a stray tap; the pause button does; never told how to breathe', (tester) async {
    SharedPreferences.setMockInitialValues({'cave_flight_told': true});
    tester.binding.defaultBinaryMessenger.setMockMessageHandler(
        'dev.flutter.pigeon.wakelock_plus_platform_interface.WakelockPlusApi.toggle',
        (m) async => const StandardMessageCodec().encodeMessage(<Object?>[]));
    tester.view.physicalSize = const Size(640, 360);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const MaterialApp(home: CaveScreen(beasties: true)));
    await tester.pump(const Duration(milliseconds: 200));
    await tester.tap(find.byKey(const ValueKey('fly-level-1')));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tap(find.byKey(const ValueKey('beastie-fire')));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.textContaining('Paused'), findsNothing);
    expect(find.byKey(const ValueKey('beastie-fire')), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.tapAt(const Offset(250, 200));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byKey(const ValueKey('beastie-fire')), findsOneWidget, reason: 'a stray tap does nothing');
    for (final word in ['reathe', 'Hold', 'And in', 'And out', 'Get ready']) {
      expect(find.textContaining(word), findsNothing);
    }
    await tester.tap(find.byKey(const ValueKey('flight-pause')));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byKey(const ValueKey('beastie-fire')), findsNothing, reason: 'paused');
    await tester.tapAt(const Offset(250, 200));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byKey(const ValueKey('beastie-fire')), findsOneWidget, reason: 'and on again');
    await tester.pumpWidget(const SizedBox());
  });

}
