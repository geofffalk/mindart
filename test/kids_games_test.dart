// Inner Beasties' breathing games: the glasses' breath plays them, nothing else; the real app, with a made-up wearer.
// KIDS_GAMES_PICTURES=<folder> also draws every screen there.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glasses_kit/breath.dart';
import 'package:mindart_flutter/config/flavor.dart';
import 'package:mindart_flutter/games/beastie_painter.dart';
import 'package:mindart_flutter/games/cave_screen.dart';
import 'package:mindart_flutter/glasses/breath_follower.dart';
import 'package:mindart_flutter/glasses/fine_follower.dart';
import 'package:mindart_flutter/glasses/glasses.dart';
import 'package:mindart_flutter/kids/kids_app.dart';
import 'package:mindart_flutter/kids/kids_voice.dart';
import 'package:mindart_flutter/screens/paint_screen.dart';
import 'package:mindart_flutter/services/audio_service.dart';
import 'package:mindart_flutter/services/breath_glasses.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fonts.dart';
import 'support/player_harness.dart' show serveProjectAssets;

/// Glasses whose wearer breathes just as [asks] says (seconds in, held, out, held).
class _Worn extends Glasses {
  bool on = true, near = true;
  final followers = <BreathFollower>{};
  List<double> asks = const [4, 0, 5, 0];
  int activities = 0;
  double _t = 0;

  void breathe(double dt) {
    _t += dt;
    var u = _t % asks.reduce((a, b) => a + b), part = 0;
    while (u >= asks[part]) {
      u -= asks[part++];
    }
    final way = part < 2 ? 1 : -1, going = part.isEven;
    for (final f in followers) {
      if (f is FineFollower) f.air(AirNow(going ? way * 0.55 : 0, way, going: going, since: u, rate: going ? 2 : 0));
    }
  }

  @override
  bool get enabled => on;
  @override
  Future<void> setEnabled(bool v) async {
    on = v;
    updatePresence();
    notifyListeners();
  }

  void arrive(bool here) {
    near = here;
    updatePresence();
    notifyListeners();
  }

  @override
  bool get connected => on && near;
  @override
  String get status => '';
  @override
  bool get heartSensed => false;
  @override
  bool get breathSensed => connected;
  @override
  int get bpm => 0;
  @override
  VoidCallback follow(BreathFollower f) {
    followers.add(f);
    return () => followers.remove(f);
  }

  @override
  List<(DateTime, int)> get beats => const [];
  @override
  Future<void> beginActivity(int minutes) async => activities++;
  @override
  Future<void> endActivity() async => activities--;
  @override
  Future<void> lights(GlassesLights mode, {int seconds = 60}) async {}
  @override
  Future<List<DayMoment>> today() async => const [];
  @override
  Future<List<DateTime>> stirredToday() async => const [];
  @override
  Widget monitor() => throw StateError('no readings for children');
}

final _shot = GlobalKey();
Future<void> _picture(WidgetTester tester, String name) async {
  expect(tester.takeException(), isNull, reason: name);
  final to = Platform.environment['KIDS_GAMES_PICTURES'];
  if (to == null) return;
  await tester.runAsync(() async {
    final img = await (_shot.currentContext!.findRenderObject()! as RenderRepaintBoundary).toImage(pixelRatio: 1.5);
    final png = await img.toByteData(format: ui.ImageByteFormat.png);
    File('$to/$name.png').writeAsBytesSync(png!.buffer.asUint8List());
  });
}

late List<List<String>> _turned; // the ways up asked for
void _size(WidgetTester tester, Size s) {
  tester.view.physicalSize = s * 2;
  tester.view.devicePixelRatio = 2;
}

Future<void> _app(WidgetTester tester, Glasses? g, {Map<String, Object> prefs = const {}, Size size = const Size(360, 640)}) async {
  Flavor.debugOverride = AppFlavor.kids;
  AudioService.debugNoBell = true;
  KidsVoice.debugSaid = (_) {};
  Glasses.instance = g;
  SharedPreferences.setMockInitialValues({...prefs});
  serveProjectAssets(tester);
  _turned = [];
  tester.binding.defaultBinaryMessenger
    ..setMockMessageHandler('dev.flutter.pigeon.wakelock_plus_platform_interface.WakelockPlusApi.toggle',
        (m) async => const StandardMessageCodec().encodeMessage(<Object?>[]))
    ..setMockMethodCallHandler(SystemChannels.platform, (c) async {
      if (c.method == 'SystemChrome.setPreferredOrientations') _turned.add((c.arguments as List).cast<String>());
      return null;
    });
  _size(tester, size);
  addTearDown(() {
    Flavor.debugOverride = null;
    KidsVoice.debugSaid = null;
    Glasses.instance = null;
    tester.view.reset();
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null);
  });
  await tester.pumpWidget(RepaintBoundary(key: _shot, child: const KidsApp()));
  await tester.pump(const Duration(seconds: 2));
  await settleFonts(tester);
}

Future<void> _breathe(WidgetTester tester, _Worn g, double seconds, {bool Function()? until}) async {
  for (var t = 0.0; t < seconds; t += 0.05) {
    g.breathe(0.05);
    await tester.pump(const Duration(milliseconds: 50));
    if (until?.call() ?? false) return;
  }
}

Future<void> _games(WidgetTester tester) async {
  await tester.scrollUntilVisible(find.byKey(const ValueKey('breathing-games')), 120, scrollable: find.byType(Scrollable).first);
  await tester.pump();
  await tester.tap(find.byKey(const ValueKey('breathing-games')));
  await tester.pump();
  await tester.pump(const Duration(seconds: 1));
  await tester.runAsync(() => FeelingSheet.load());
  await tester.pump(const Duration(milliseconds: 100));
}

Future<void> _open(WidgetTester tester, String id) async {
  final card = find.byKey(ValueKey('game-$id'));
  await tester.scrollUntilVisible(card, 120, scrollable: find.byType(Scrollable).last);
  await tester.pump();
  await tester.tap(card);
  for (var i = 0; i < 4; i++) {
    await tester.pump(const Duration(milliseconds: 300));
  }
}

int _score(WidgetTester tester, String key) => int.parse(tester.widget<Text>(find.byKey(ValueKey(key))).data!);

Future<void> _done(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(seconds: 1));
  await settleFonts(tester);
}

void main() {
  testWidgets('no games until the glasses are here: only the way to connect them', (tester) async {
    final g = _Worn()
      ..on = false
      ..near = false;
    await _app(tester, g);
    await _picture(tester, 'home');
    await _games(tester);
    expect(find.textContaining('breathing glasses'), findsOneWidget);
    expect(find.byKey(const ValueKey('game-treasure')), findsNothing);
    await _picture(tester, 'connect');
    await tester.ensureVisible(find.byKey(const ValueKey('glasses-connect')));
    await tester.tap(find.byKey(const ValueKey('glasses-connect')));
    await tester.pump(const Duration(milliseconds: 400));
    expect(g.on, isTrue);
    expect(find.textContaining('Looking for your glasses'), findsOneWidget);
    await _picture(tester, 'looking');
    g.arrive(true);
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byKey(const ValueKey('game-treasure')), findsOneWidget);
    expect(find.byType(KidsCard), findsNWidgets(8));
    await _picture(tester, 'games');
    expect(find.textContaining('finger'), findsNothing);
    await tester.drag(find.byType(Scrollable).last, const Offset(0, -900));
    await tester.pump(const Duration(milliseconds: 600));
    await _picture(tester, 'games_foot');
    await _done(tester);
  });

  testWidgets('every game opens, is led by the breath, and gives the glasses back', (tester) async {
    final g = _Worn();
    await _app(tester, g, prefs: {'breath_holds_told': true});
    g.arrive(true);
    await _games(tester);
    for (final id in ['treasure', 'rescue']) {
      await _open(tester, id);
      expect(find.textContaining('Grown-ups'), findsOneWidget);
      expect(find.textContaining('pregnant'), findsNothing);
      await _picture(tester, '${id}_start');
      await tester.ensureVisible(find.byKey(const ValueKey('diver-start')));
      await tester.tap(find.byKey(const ValueKey('diver-start')));
      await _breathe(tester, g, 41);
      await _picture(tester, '${id}_dive');
      await _breathe(tester, g, 50, until: () => _score(tester, 'diver-score') > 0);
      expect(_score(tester, 'diver-score'), greaterThan(0), reason: id);
      await tester.tap(find.byType(BackButton));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
    }
    g.asks = const [4, 4, 4, 4];
    for (final id in ['rose', 'boxes']) {
      await _open(tester, id);
      await _picture(tester, '${id}_start');
      await _breathe(tester, g, 72);
      await _picture(tester, id);
      if (id == 'boxes') expect(find.textContaining('drawn'), findsOneWidget);
      if (id == 'rose') expect(tester.widget<FilledButton>(find.byKey(const ValueKey('complete-drawing'))).onPressed, isNotNull);
      await tester.tap(find.byType(BackButton));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
    }
    g.asks = const [4, 0, 5, 0];
    await _open(tester, 'breeze');
    await _picture(tester, 'breeze_start');
    await tester.tap(find.byKey(const ValueKey('breeze-dandelion')));
    await _breathe(tester, g, 30);
    expect(find.textContaining('Waiting'), findsNothing);
    await _picture(tester, 'breeze');
    await tester.tap(find.byType(BackButton));
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    expect(g.activities, 0);
    expect(g.followers, isEmpty);
    await _done(tester);
  });

  testWidgets('the flights are flown on their side, and the phone comes upright again', (tester) async {
    final g = _Worn();
    await _app(tester, g);
    g.arrive(true);
    await _games(tester);
    for (final id in ['beasties', 'star', 'cave']) {
      _turned.clear();
      await _open(tester, id);
      _size(tester, const Size(640, 360));
      await tester.pump(const Duration(milliseconds: 300));
      expect(_turned.last, everyElement(contains('landscape')), reason: 'nothing underneath turns it back');
      if (id == 'beasties') {
        expect(find.textContaining('Grown-ups'), findsOneWidget);
        await _picture(tester, 'flight_care');
        await tester.ensureVisible(find.byKey(const ValueKey('cave-told')));
        await tester.tap(find.byKey(const ValueKey('cave-told')));
        await tester.pump(const Duration(milliseconds: 300));
      }
      await _picture(tester, '${id}_levels');
      await tester.tap(find.byKey(const ValueKey('fly-level-1')));
      g.asks = const [4, 4, 4, 4];
      await _breathe(tester, g, 38);
      await _picture(tester, id);
      if (id != 'cave') expect(_score(tester, 'cave-score'), greaterThan(0), reason: id);
      await tester.tap(find.byTooltip('Levels'));
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(find.byTooltip('Close'));
      _size(tester, const Size(360, 640));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.byType(CaveScreen), findsNothing);
      expect(_turned.last, ['DeviceOrientation.portraitUp']);
    }
    await _done(tester);
  });

  testWidgets('a picture is finished in the simple drawing screen, with no title asked and no AI', (tester) async {
    final g = _Worn()..asks = const [4, 4, 4, 4];
    await _app(tester, g, prefs: {'breath_holds_told': true});
    g.arrive(true);
    await _games(tester);
    await _open(tester, 'boxes');
    await _breathe(tester, g, 40);
    await tester.ensureVisible(find.byKey(const ValueKey('complete-drawing')));
    await tester.tap(find.byKey(const ValueKey('complete-drawing')));
    for (var i = 0; i < 8; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 60)));
      await tester.pump(const Duration(milliseconds: 200));
    }
    final paint = tester.widget<PaintScreen>(find.byType(PaintScreen));
    expect(paint.asksTitle, isFalse);
    expect(paint.level?.name, 'basic');
    expect(find.textContaining('AI'), findsNothing);
    await _picture(tester, 'finish');
    await _done(tester);
  });

  testWidgets('the first game with holds has a word for grown-ups', (tester) async {
    final g = _Worn();
    await _app(tester, g);
    g.arrive(true);
    await _games(tester);
    await _open(tester, 'rose');
    expect(find.textContaining('Grown-ups'), findsOneWidget);
    expect(find.textContaining('pregnant'), findsNothing);
    await _picture(tester, 'holds_care');
    await _done(tester);
  });

  // the real glasses, over the stand-in link: they lead, and nothing is asked about the child
  testWidgets('Inner Beasties\' glasses read the breath, and never say who wears them', (tester) async {
    Flavor.debugOverride = AppFlavor.kids;
    SharedPreferences.setMockInitialValues({});
    final g = BreathGlasses(), ble = _Listened();
    await g.debugStart(ble);
    final f = FineFollower();
    final stop = g.follow(f);
    ble.debugLine('F,0,310,1');
    // ignore: invalid_use_of_protected_member
    expect(g.breathFaint, isTrue);
    ble.debugLine('F,0,310,0');
    // ignore: invalid_use_of_protected_member
    expect(g.breathFaint, isFalse);
    for (var i = 0; i < 40; i++) {
      ble.debugLine('B,${i * 100},${i % 40 < 20 ? 1 : 2},0.8,1');
      f.tick(0.1);
    }
    expect(f.live, isTrue);
    expect(ble.sent.where((l) => l.startsWith('U,') || l.startsWith('Y,')), isEmpty);
    expect(await g.today(), isEmpty);
    expect(g.monitor(), isA<SizedBox>());
    stop();
    Flavor.debugOverride = null;
  });

  test('its glasses reach nothing that records or goes online', () {
    final code = File('lib/services/breath_glasses.dart').readAsStringSync();
    expect(code, contains("package:glasses_kit/breath.dart"));
    expect(code, isNot(contains('glasses_kit/glasses_kit.dart')));
    final swap = File('tool/kids_build/glasses_online.dart').readAsStringSync();
    expect(swap, isNot(contains('glasses_kit')));
  });
}

class _Listened extends BleService {
  _Listened() : super.silent();
  final sent = <String>[];
  @override
  Future<void> send(String line) async => sent.add(line);
}
