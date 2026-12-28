// Drives the meditation player in widget tests: a stand-in for the audio
// plug-in, wakelock answered, settings ready, and helpers to step through a
// meditation and describe what each step shows.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:just_audio/just_audio.dart' show PlayerState;
import 'package:mindart_flutter/config/flavor.dart';
import 'dart:ui' as ui;

import 'package:mindart_flutter/screens/meditation_player_screen.dart' show MeditationPlayerScreen;
import 'package:mindart_flutter/screens/paint_screen.dart' show PaintResult;
import 'package:mindart_flutter/services/audio_service.dart';
import 'package:mindart_flutter/services/meditation_service.dart';
import 'package:mindart_flutter/services/settings_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Audio that "plays" until the test says it has finished.
class FakeAudio implements AudioService {
  static FakeAudio? last;
  FakeAudio() {
    last = this;
  }

  final List<String> played = [];
  void Function()? _done;
  bool paused = false;
  bool stopped = false;

  /// The voice for the current step comes to its end.
  void finish() => _done?.call();

  @override
  Future<bool> playAsset(String audioName) async {
    played.add(audioName);
    paused = false;
    stopped = false;
    return true;
  }

  @override
  void onComplete(void Function() callback) => _done = callback;
  @override
  Future<void> pause() async => paused = true;
  @override
  Future<void> resume() async => paused = false;
  @override
  Future<void> stop() async {
    stopped = true;
    _done = null;
  }

  @override
  Future<void> seek(Duration position) async {}
  @override
  Future<void> setVolume(double volume) async {}
  @override
  void dispose() {}
  @override
  bool get isPlaying => !paused && !stopped;
  @override
  Duration get position => Duration.zero;
  @override
  Duration? get duration => null;
  @override
  Stream<PlayerState> get playerStateStream => const Stream.empty();
  @override
  Stream<Duration> get positionStream => const Stream.empty();
}

/// Flavour-only assets (Inner Lands' figures, Inner Beasties' paper) aren't
/// bundled for plain `flutter test`: serve them from the project, everything
/// else from the test bundle.
void serveProjectAssets(WidgetTester tester) {
  tester.binding.defaultBinaryMessenger.setMockMessageHandler('flutter/assets', (message) async {
    final key = Uri.decodeFull(utf8.decode(message!.buffer.asUint8List(message.offsetInBytes, message.lengthInBytes)));
    for (final f in [File(key), File('build/unit_test_assets/$key')]) {
      if (f.existsSync()) {
        final bytes = f.readAsBytesSync();
        return ByteData.sublistView(bytes);
      }
    }
    return null;
  });
  addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMessageHandler('flutter/assets', null));
}

/// Opens meditation [id] in the player, as [flavor] (and Inner Lands' [look]).
Future<void> openPlayer(WidgetTester tester, int id,
    {AppFlavor flavor = AppFlavor.mindart, InnerLandsLook look = InnerLandsLook.space, bool hinted = true}) async {
  SharedPreferences.setMockInitialValues({if (hinted) 'body_turn_hint_shown': true});
  await SettingsService().init();
  tester.binding.defaultBinaryMessenger.setMockMessageHandler(
      'dev.flutter.pigeon.wakelock_plus_platform_interface.WakelockPlusApi.toggle',
      (m) async => const StandardMessageCodec().encodeMessage(<Object?>[]));
  serveProjectAssets(tester);
  // an asset still loading when an earlier test ended stays cached as a
  // future that never completes (its fake clock is gone): load afresh
  rootBundle.clear();
  AudioService.debugCreate = FakeAudio.new;
  AudioService.debugNoBell = true;
  Flavor.debugOverride = flavor;
  Look.current = look;
  addTearDown(() {
    AudioService.debugCreate = null;
    AudioService.debugNoBell = false;
    Flavor.debugOverride = null;
    Look.current = InnerLandsLook.space;
  });
  tester.view.physicalSize = const Size(1080, 2220);
  tester.view.devicePixelRatio = 2.75;
  addTearDown(tester.view.reset);
  final info = MeditationService.loaded!.byId(id)!;
  await tester.pumpWidget(MaterialApp(home: MeditationPlayerScreen(meditationInfo: info)));
  // ready: a step shown, playing (or waiting for its drawing)
  await settleUntil(tester, () =>
      stepNumber(tester) != null &&
      (find.byIcon(Icons.pause).evaluate().isNotEmpty || find.byIcon(Icons.brush).evaluate().isNotEmpty));
  await settle(tester);
}

/// Waits (real time, up to [seconds]) until [done], drawing frames without
/// moving fake time on (so animations stand still while assets load).
Future<bool> settleUntil(WidgetTester tester, bool Function() done,
    {double seconds = 5, Duration step = Duration.zero}) async {
  final end = DateTime.now().add(Duration(milliseconds: (seconds * 1000).round()));
  while (!done()) {
    if (DateTime.now().isAfter(end)) return false;
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 10)));
    await tester.pump(step);
  }
  return true;
}

/// Lets asset loads finish and a few frames run (never waits for the
/// player's endless animations to stop).
Future<void> settle(WidgetTester tester, {int rounds = 4}) async {
  for (var i = 0; i < rounds; i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 5)));
    await tester.pump(const Duration(milliseconds: 50));
  }
}

Future<void> tapIcon(WidgetTester tester, IconData icon) async {
  await tester.tap(find.byIcon(icon).first, warnIfMissed: false);
  await settle(tester);
}

/// "Step 3 of 17" -> 3 (null when no step is shown).
int? stepNumber(WidgetTester tester) {
  for (final t in tester.widgetList<Text>(find.byType(Text))) {
    final m = RegExp(r'^Step (\d+) of (\d+)$').firstMatch(t.data ?? '');
    if (m != null) return int.parse(m.group(1)!);
  }
  return null;
}

/// A small drawing (a red disc on clear ground), as the paint screen hands
/// back once a drawing is saved.
Future<Uint8List> testDrawing(WidgetTester tester) async {
  return (await tester.runAsync(() async {
    final rec = ui.PictureRecorder();
    Canvas(rec).drawCircle(const Offset(40, 40), 30, Paint()..color = const Color(0xFFE0403A));
    final img = await rec.endRecording().toImage(80, 80);
    final png = await img.toByteData(format: ui.ImageByteFormat.png);
    img.dispose();
    return png!.buffer.asUint8List();
  }))!;
}

/// Taps the brush (a drawing step) and saves [png] as the drawing at once.
Future<void> makeDrawing(WidgetTester tester, Uint8List png) async {
  await tester.tap(find.byIcon(Icons.brush).first, warnIfMissed: false);
  // the paint screen's route is pushed by the tap: save straight away
  tester.state<NavigatorState>(find.byType(Navigator).first).pop(PaintResult(display: png));
  await settle(tester, rounds: 8);
}

/// Holds a finger still on the figure for [seconds], then lets go.
Future<void> holdOnFigure(WidgetTester tester, {double seconds = 3, Offset? at}) async {
  final size = tester.view.physicalSize / tester.view.devicePixelRatio;
  final p = at ?? Offset(size.width * 0.5, size.height * 0.33);
  final g = await tester.startGesture(p);
  for (var t = 0.0; t < seconds; t += 0.1) {
    await tester.pump(const Duration(milliseconds: 100));
  }
  await g.up();
  await settle(tester);
  // the player moves on a little after a place is chosen
  for (var t = 0.0; t < 4; t += 0.25) {
    await tester.pump(const Duration(milliseconds: 250));
  }
  await settle(tester);
}
