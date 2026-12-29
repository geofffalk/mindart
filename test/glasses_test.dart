// The glasses in Inner Lands: their section comes and goes with them, their
// meditations follow the rules, and nothing carries another app's name.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glasses_kit/glasses_kit.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:mindart_flutter/config/flavor.dart';
import 'package:mindart_flutter/glasses/breath_follower.dart';
import 'package:mindart_flutter/glasses/glasses.dart';
import 'package:mindart_flutter/models/meditation.dart';
import 'package:mindart_flutter/models/meditation_segment.dart';
import 'package:mindart_flutter/screens/home_screen.dart';
import 'package:mindart_flutter/services/glasses_online.dart';
import 'package:mindart_flutter/services/meditation_service.dart';
import 'package:mindart_flutter/widgets/breath_descent.dart';
import 'package:mindart_flutter/widgets/glass_figure.dart';
import 'package:mindart_flutter/widgets/glasses_card.dart';
import 'package:mindart_flutter/widgets/horizon_scene.dart';
import 'package:mindart_flutter/widgets/paper_figure.dart';
import 'package:mindart_flutter/widgets/signal_scene.dart';

import 'support/player_harness.dart';

class TestGlasses extends Glasses {
  bool here = false, on = true;
  final did = <String>[];
  void set(bool v) {
    here = v;
    updatePresence();
    notifyListeners();
  }

  @override
  bool get enabled => on;
  @override
  Future<void> setEnabled(bool v) async => on = v;
  @override
  bool get connected => here;
  @override
  String get status => 'Looking';
  @override
  bool get heartSensed => here;
  @override
  bool get breathSensed => here;
  @override
  int get bpm => 64;
  @override
  VoidCallback follow(BreathFollower f) {
    did.add('follow');
    return () => did.add('unfollow');
  }

  @override
  List<(DateTime, int)> get beats => [(DateTime.now(), 900)];
  @override
  Future<void> beginActivity(int minutes) async => did.add('begin');
  @override
  Future<void> lights(GlassesLights mode, {int seconds = 60}) async => did.add(mode.name);
  @override
  Future<void> endActivity() async => did.add('end');
  @override
  Future<List<DayMoment>> today() async => [for (var i = 0; i < 300; i++) DayMoment(500 + i, (i % 60) / 60)];
  @override
  Future<List<DateTime>> stirredToday() async => [DateTime(2026, 12, 28, 11, 20)];
  @override
  Widget monitor() => const Text('monitor');
}

void main() {
  final index = MeditationService.loaded!;
  final led = index.groups.singleWhere((g) => g.needsGlasses).options.map((o) => o.$2).toList();
  Meditation load(MeditationInfo i) => Meditation.fromJson(jsonDecode(File(i.assetPath).readAsStringSync()) as Map<String, dynamic>);
  tearDown(() => Glasses.instance = null);

  Future<void> home(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1080, 2220);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const MaterialApp(home: HomeScreen(showExplore: true, inlineList: true)));
    await tester.pump(const Duration(milliseconds: 300));
  }

  testWidgets('the Breathe tab is there only while the glasses are, and stays a little after a dropped link', (tester) async {
    Flavor.debugOverride = AppFlavor.innerlands;
    addTearDown(() => Flavor.debugOverride = null);
    serveProjectAssets(tester); // (Inner Lands' own logo)
    final g = TestGlasses();
    Glasses.instance = g;
    await home(tester);
    expect(find.text('Breathe'), findsNothing);
    g.set(true);
    await tester.pump();
    // the main menu itself doesn't change
    expect(find.text('Breath Calming'), findsNothing);
    await tester.tap(find.text('Breathe'));
    await tester.pump();
    expect(find.text('Live readings'), findsOneWidget);
    final list = find.byType(Scrollable).first;
    for (final t in ['Breath Art', 'Breath Boxes', 'Ridge Line', 'Cave Flight', 'Exercises', 'Box Breathing', 'Comfortable Pause', 'Breath Calming']) {
      await tester.scrollUntilVisible(find.text(t), 150, scrollable: list);
      expect(find.text(t), findsOneWidget);
    }
    expect(tester.takeException(), isNull);
    g.set(false);
    await tester.pump(const Duration(seconds: 30));
    expect(find.byKey(const ValueKey('breathe-tab')), findsOneWidget);
    await tester.pump(const Duration(seconds: 70));
    await tester.pump();
    expect(find.byKey(const ValueKey('breathe-tab')), findsNothing, reason: 'back on Meditate');
    expect(find.text('Quick Body Scan'), findsOneWidget);
  });

  testWidgets('without glasses in this app nothing of them is listed', (tester) async {
    await home(tester);
    expect(find.text('Breathe'), findsNothing);
    expect(find.text('Ridge Line'), findsNothing);
  });

  test('ten of them, free, Inner Lands only', () {
    expect(led.map((m) => m.id), List.generate(10, (i) => 36 + i));
    for (final m in led) {
      expect(index.isPlus(m.id), isFalse);
    }
    expect(index.groups.singleWhere((g) => g.needsGlasses).apps, ['innerlands']);
  });

  test('their words: no scores, claims or names for what stirred the body; a way out in each', () {
    for (final info in led) {
      final m = load(info);
      expect(m.look.glasses, isTrue, reason: info.title);
      final words = m.segments.map((s) => s.description).join(' ').toLowerCase();
      expect(words, isNot(matches(RegExp(r'\b(stress|stressed|score|well done|calmer|heal|cure|therapy|deep breath|deeper)\b'))),
          reason: info.title);
      expect(words, contains('too much'), reason: info.title);
      expect(m.segments.every((s) => s.duration > 0), isTrue);
    }
  });

  test('Breath Calming goes down without a gap, from the head into the earth', () {
    final d = [for (final s in load(led[1]).segments) if (s.look.descend != null) s.look.descend!];
    expect(d.first.$1, greaterThan(0.9));
    expect(d.last.$2, lessThan(-0.2));
    for (var i = 1; i < d.length; i++) {
      expect(d[i].$1, d[i - 1].$2);
      expect(d[i].$2, lessThanOrEqualTo(d[i].$1));
    }
    // at the head: only the neck and head; at the chest: the torso and arms
    expect(BreathDescent.windows(0.9, 1).single.$1, greaterThan(0.96));
    expect(BreathDescent.windows(0.55, 0.75), hasLength(2));
    expect(BreathDescent.windows(0.0, 0.2), hasLength(1));
    expect(BreathDescent.earthOf(0.5), 0);
    expect(BreathDescent.earthOf(-0.24), 1);
  });

  test("the day's stirred-up times: the longest stretches, a short gap forgiven", () {
    MinuteRow row(int minute, bool stirred) => MinuteRow(
        seq: minute, unix: DateTime(2026, 12, 28, 9).millisecondsSinceEpoch ~/ 1000 + minute * 60, boot: 1, upMin: minute,
        wornS: 60, flags: stirred ? MinuteRow.episode : 0, hr: 70, rmssd: 40, br10: 120, ex10: 30, ie10: 50, stress: 50,
        heartStress: 50, coherence: 50, activity: 0, talkS: 0, holds: 0, sighs: 0, prompts: 0, promptsFollowed: 0, spo2: 97);
    final rows = [for (var i = 0; i < 100; i++) row(i, (i >= 10 && i < 20 && i != 14) || i == 40 || (i >= 60 && i < 65) || (i >= 80 && i < 83))];
    expect([for (final t in KitGlasses.stirredTimes(rows)) t.hour * 60 + t.minute - 540], [10, 60, 80]);
  });

  test("nothing people see carries another app's name", () {
    final files = [
      ...Directory('lib').listSync(recursive: true).whereType<File>().where((f) => f.path.endsWith('.dart')),
      ...Directory('assets/meditations').listSync().whereType<File>(),
      File('ios/Runner/Info.plist'),
      File('android/app/src/innerlands/AndroidManifest.xml'),
    ];
    for (final f in files) {
      expect(f.readAsStringSync(), isNot(matches(RegExp(r'BreathSense|BREATHSENSE|breathsense|BREATHCRAFT'))), reason: f.path);
    }
  });

  for (final look in InnerLandsLook.values) {
    for (final info in led) {
      testWidgets('${info.title} plays through on ${look.name}', (tester) async {
        final g = TestGlasses()..here = true;
        Glasses.instance = g;
        final png = await testDrawing(tester);
        await openPlayer(tester, info.id, flavor: AppFlavor.innerlands, look: look);
        final m = load(info);
        for (var i = 0; i < m.segments.length; i++) {
          expect(stepNumber(tester), i + 1, reason: '${info.title} step ${i + 1}');
          expect(tester.takeException(), isNull);
          for (var k = 0; k < 6; k++) {
            await tester.pump(const Duration(milliseconds: 250));
          }
          // what the step describes is really on screen
          final s = m.segments[i], at = '${info.title} step ${i + 1}';
          if (s.look.signal != null) expect(find.byType(SignalScene), findsOneWidget, reason: at);
          if (s.look.lights.isNotEmpty) expect(find.byType(HorizonScene), findsOneWidget, reason: at);
          if (s.look.moments) expect(find.byType(MomentChoice), findsOneWidget, reason: at);
          if (s.look.breath != null || s.look.descend != null) {
            final flow = look == InnerLandsLook.paper
                ? tester.widget<PaperFigure>(find.byType(PaperFigure)).breath
                : tester.widget<GlassFigure>(find.byType(GlassFigure)).breath;
            // (Breathe into It's needs its place chosen, skipped here)
            if (s.look.breath?.then != 'place') expect(flow, isNotNull, reason: at);
          }
          if (i == m.segments.length - 1) break;
          if (m.segments[i].segmentType == SegmentType.recording) {
            await makeDrawing(tester, png);
          } else {
            await tapIcon(tester, Icons.skip_next);
          }
        }
        expect(tester.takeException(), isNull);
        expect(g.did.take(2), ['follow', 'begin']);
        await tester.pumpWidget(const SizedBox());
        expect(g.did, containsAllInOrder(['unfollow', 'end']));
        await tester.pump(const Duration(seconds: 5));
      });
    }
  }

  group('the glasses go to breath tracking for an activity, and back after', () {
    late Directory dir;
    setUp(() {
      SharedPreferences.setMockInitialValues({});
      sqfliteFfiInit();
      databaseFactory = databaseFactoryFfiNoIsolate;
      dir = Directory.systemTemp.createTempSync('glasses_mode');
      TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger.setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/path_provider'), (_) async => dir.path);
    });

    Future<(KitGlasses, BleService)> connected(String mode) async {
      final ble = BleService.pretend();
      final g = KitGlasses();
      await g.debugStart(ble);
      await Future<void>.delayed(const Duration(milliseconds: 900));
      await ble.send('M,$mode');
      return (g, ble);
    }

    test('the nose sensor hardly in the breath: said while something follows it', () async {
      final (g, ble) = await connected('N');
      var told = 0;
      g.addListener(() => told++);
      ble.debugLine('F,0,240,1');
      expect((g.nosePieceFaint, g.nosePieceOff), (true, false));
      expect(GlassesCard.line(g), Glasses.moveNosePiece);
      expect(told, greaterThan(0));
      await g.beginActivity(5);
      expect(g.nosePieceOff, isTrue);
      await g.lights(GlassesLights.heart);
      expect(g.nosePieceOff, isFalse, reason: 'led by the heart');
      await g.lights(GlassesLights.breath);
      expect(g.nosePieceOff, isTrue);
      ble.debugLine('F,0,240,0');
      expect(g.nosePieceOff, isFalse);
      ble.debugLine('F,0,240,1');
      await g.endActivity();
      expect(g.nosePieceOff, isFalse);
      await g.setEnabled(false);
    });

    for (final (letter, before) in const [('N', BreathingMode.nudge), ('H', BreathingMode.heart), ('F', BreathingMode.open)]) {
      test('from ${before.name}', () async {
        final (g, ble) = await connected(letter);
        expect(ble.currentMode, before);
        await g.beginActivity(20);
        expect(ble.currentMode, BreathingMode.open);
        expect(g.therapyPaused, isFalse, reason: 'its lights show the breath');
        // a step that wants the heart, one in the dark, and the breath again
        await g.lights(GlassesLights.heart);
        expect(ble.currentMode, BreathingMode.heart);
        await g.lights(GlassesLights.dark);
        expect(g.therapyPaused, isTrue);
        await g.lights(GlassesLights.breath);
        expect(g.therapyPaused, isFalse);
        expect(ble.currentMode, BreathingMode.open);
        await g.endActivity();
        expect(ble.currentMode, before);
        ble.dispose();
      });
    }

    test('left unfinished (the app closed): put back when the glasses next connect', () async {
      final (g, ble) = await connected('H');
      await g.beginActivity(20);
      expect(ble.currentMode, BreathingMode.open);
      ble.dispose();
      // a new start of the app; the glasses still in breath tracking
      final again = BleService.pretend();
      final g2 = KitGlasses();
      await again.send('M,F');
      await g2.debugStart(again);
      await Future<void>.delayed(const Duration(milliseconds: 1200));
      expect(again.currentMode, BreathingMode.heart);
      again.dispose();
    });
  });
}
