// The one panel that says what to do with the breath: this one, its countdown, and the next, apart.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mindart_flutter/breathe/boxes_screen.dart';
import 'package:mindart_flutter/breathe/breath_cue.dart';
import 'package:mindart_flutter/breathe/exercise_screen.dart';
import 'package:mindart_flutter/breathe/exercises.dart';
import 'package:mindart_flutter/breathe/rose_screen.dart';
import 'package:mindart_flutter/config/flavor.dart';
import 'package:mindart_flutter/games/cave_screen.dart';
import 'package:mindart_flutter/glasses/breath_follower.dart';
import 'package:mindart_flutter/glasses/fine_follower.dart';
import 'package:mindart_flutter/glasses/glasses.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'glasses_test.dart' show TestGlasses;

class _Worn extends TestGlasses {
  BreathFollower? f;
  @override
  VoidCallback follow(BreathFollower x) {
    f = x;
    return () => f = null;
  }
}

void main() {
  /// The words in a panel; null if there is none.
  String? panel(WidgetTester t, String key) {
    final found = find.descendant(of: find.byKey(ValueKey(key)), matching: find.byType(Text));
    return found.evaluate().isEmpty ? null : t.widgetList<Text>(found).map((w) => w.data).join(' ');
  }

  Future<Future<void> Function(double, int)> wear(WidgetTester t, Widget page, Size size) async {
    SharedPreferences.setMockInitialValues({'cave_flight_told': true});
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (m) async => null);
    t.binding.defaultBinaryMessenger.setMockMessageHandler('dev.flutter.pigeon.wakelock_plus_platform_interface.WakelockPlusApi.toggle',
        (m) async => const StandardMessageCodec().encodeMessage(<Object?>[]));
    t.view.physicalSize = size;
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final g = _Worn();
    Glasses.instance = g;
    addTearDown(() => Glasses.instance = null);
    await t.pumpWidget(MaterialApp(home: page));
    await t.pump(const Duration(milliseconds: 100));
    return (double secs, int way) async {
      for (var u = 0.0; u < secs; u += 0.05) {
        (g.f! as FineFollower).air(AirNow(way * 0.8, way, going: true, since: u));
        await t.pump(const Duration(milliseconds: 50));
      }
    };
  }

  testWidgets("words, countdown and next are apart, in a child's own words for children, and fit", (t) async {
    addTearDown(() => Flavor.debugOverride = null);
    for (final kids in [false, true]) {
      Flavor.debugOverride = kids ? AppFlavor.kids : AppFlavor.innerlands;
      for (final compact in [false, true]) {
        await t.pumpWidget(MaterialApp(
            key: UniqueKey(),
            home: Center(
                child: SizedBox(
                    width: 300, child: BreathCue('Inhale', count: 12, unit: 'breaths', next: 'Exhale', note: 'Softly', change: true, compact: compact, onPicture: compact)))));
        expect(panel(t, 'cue-word'), kids ? 'Breathe in' : 'Inhale');
        expect(panel(t, 'cue-seconds'), '12 breaths');
        expect(panel(t, 'cue-next'), kids ? 'Next Breathe out' : 'Next Exhale');
        expect(t.takeException(), isNull);
      }
    }
  });

  testWidgets('Breath Boxes and Rose Window: this side, its seconds, and the next', (t) async {
    for (final (page, id) in [(const BoxesScreen(), 'box'), (const RoseScreen(), 'rose')]) {
      final air = await wear(t, page, const Size(360, 640));
      await air(1, -1);
      expect((panel(t, '$id-word'), panel(t, '$id-seconds'), panel(t, '$id-next')), ('Inhale', '4', 'Next Hold'));
      await air(2.2, 1);
      expect((panel(t, '$id-word'), panel(t, '$id-seconds'), panel(t, '$id-next')), ('Inhale', '2', 'Next Hold'));
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox());
    }
  });

  testWidgets('the exercises count each part, with what follows it', (t) async {
    final e = breathExercises.first;
    final air = await wear(t, ExerciseScreen(exercise: e), const Size(360, 640));
    expect(panel(t, 'cue-word'), 'Get comfortable');
    await air(6, 1);
    final words = [for (final p in e.parts) BreathCue.say(p.$1)], at = words.indexOf(panel(t, 'cue-word')!);
    expect(at, isNot(-1));
    expect(int.parse(panel(t, 'cue-seconds')!), inInclusiveRange(1, e.parts[at].$2.ceil()));
    expect(panel(t, 'cue-next'), 'Next ${words[(at + 1) % words.length]}');
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('Cave Flight and Star Drift say it over the way, on the smallest phone; Beastie Drift never does', (t) async {
    for (final (page, says) in [(const CaveScreen(), true), (const CaveScreen(drift: true), true), (const CaveScreen(beasties: true), false)]) {
      final air = await wear(t, page, const Size(568, 320));
      await t.tap(find.byKey(const ValueKey('fly-level-1')));
      final said = <String>{};
      for (var i = 0; i < 24; i++) {
        await air(1, i % 8 < 4 ? 1 : -1);
        final word = panel(t, 'flight-word');
        if (word != null) said.add(word);
      }
      expect(t.takeException(), isNull);
      says ? expect(said, containsAll(['Inhale', 'Hold', 'Exhale'])) : expect(said, isEmpty);
      await t.pumpWidget(const SizedBox());
    }
  });
}
