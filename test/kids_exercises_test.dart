// Inner Beasties' exercises 2-4 and My book. Never leading: no names for
// the beasties, no pen chosen for the child, each feeling asked once.
import 'dart:convert';
import 'dart:math' as math;
import 'dart:io';
import 'dart:ui' as ui;

import 'package:mindart_flutter/kids/calm_screen.dart';
import 'package:mindart_flutter/kids/break_screen.dart';
import 'package:mindart_flutter/kids/glow_screen.dart';
import 'package:mindart_flutter/kids/squeeze_screen.dart';
import 'package:mindart_flutter/kids/tree_feet_screen.dart';
import 'package:mindart_flutter/kids/pizza_screen.dart';
import 'package:mindart_flutter/kids/before_after_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mindart_flutter/kids/kids_voice.dart';
import 'package:mindart_flutter/config/flavor.dart';
import 'package:mindart_flutter/kids/balloon_screen.dart';
import 'package:mindart_flutter/kids/checkin_screen.dart';
import 'package:mindart_flutter/kids/child_body.dart';
import 'package:mindart_flutter/kids/choose_beastie.dart';
import 'package:mindart_flutter/kids/beastie_carousel.dart';
import 'package:mindart_flutter/kids/body_marks.dart';
import 'package:mindart_flutter/kids/feeling_beastie.dart';
import 'package:mindart_flutter/kids/head_screen.dart';
import 'package:mindart_flutter/kids/kids_widgets.dart';
import 'package:mindart_flutter/kids/kids_app.dart';
import 'package:mindart_flutter/kids/kids_draw.dart';
import 'package:mindart_flutter/kids/maker_screen.dart';
import 'package:mindart_flutter/kids/beastie.dart';
import 'package:mindart_flutter/kids/beastie_figure.dart';
import 'package:mindart_flutter/kids/my_book_screen.dart';
import 'package:mindart_flutter/kids/pause_screen.dart';
import 'package:mindart_flutter/kids/where_screen.dart';
import 'package:mindart_flutter/kids/worry_screen.dart';
import 'package:mindart_flutter/screens/paint_screen.dart';
import 'package:mindart_flutter/services/database_service.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'support/player_harness.dart' show serveProjectAssets;
import 'support/fonts.dart';

const _grit = Beastie('grit', 'Grit', Color(0xFF2E2B3A), Size(800, 1040));
const _sly = Beastie('sly', 'Sly', Color(0xFF3F8C7A), Size(800, 1040), mouth: Offset(400, 300));
const _third = Beastie('fuzz', 'Fuzz', Color(0xFF6A4FB0), Size(800, 1040));
const _fourth = Beastie('bat', 'Bat', Color(0xFF8A4F70), Size(800, 1040));
const _spiky = Beastie('spiky', 'Spiky', Color(0xFFE08A3C), Size(800, 1040));
// a 1x1 PNG
final _png = base64Decode('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==');

Future<void> _pumpScreen(WidgetTester tester, Widget screen) async {
  Flavor.debugOverride = AppFlavor.kids;
  SharedPreferences.setMockInitialValues({});
  addTearDown(() => Flavor.debugOverride = null);
  tester.view.physicalSize = const Size(1080, 2220);
  tester.view.devicePixelRatio = 2.75;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(home: screen));
  await tester.pump();
  // (the fonts finish loading in the background: let them, before frames
  // are counted on)
  await settleFonts(tester);
}

Future<void> _done(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  await settleFonts(tester);
}

void main() {
  // every line said has its spoken clip (tool/kids_lines.py lists them)
  final said = <String>{};
  setUpAll(() => KidsVoice.debugSaid = said.add);
  tearDownAll(() {
    KidsVoice.debugSaid = null;
    final listed = (jsonDecode(File(KidsVoice.listAsset).readAsStringSync()) as Map).keys.toSet();
    final missing = said.where((l) => !listed.contains(l.trim())).toList();
    expect(missing, isEmpty, reason: 'lines with no clip: re-run tool/kids_lines.py and gen_tts_audio.py kids');
    expect(said, isNotEmpty);
  });

  testWidgets('Where does it live: up to three feelings, each its own beastie, coloured on the child body', (tester) async {
    await _pumpScreen(tester, WhereScreen(cast: const [_grit, _sly, _third, _fourth], draw: (_) async => null));
    expect(find.text('Pick a feeling you have today.'), findsOneWidget);
    expect(find.textContaining('Grit'), findsNothing);
    List<BodyMark> marks() => tester.widget<BodyMapCanvas>(find.byType(BodyMapCanvas)).marks;

    Future<void> place(String feeling, {bool colour = true}) async {
      // picked: a beastie arrives to be it, then straight on to colouring
      await tester.tap(find.text(feeling));
      for (var i = 0; i < 8; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(find.text('Here is your $feeling feeling.'), findsOneWidget);
      for (var i = 0; i < 28; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(find.text('Where do you feel the $feeling feeling? Colour where it is.'), findsOneWidget);
      GestureDetector rubOut() => tester.widget<GestureDetector>(find.byKey(const ValueKey('rub-out')));
      expect(rubOut().onTap, isNull, reason: 'nothing of this feeling yet');
      if (colour) {
        await tester.tap(find.bySemanticsLabel('Pen').at(2));
        await tester.pump();
        await tester.dragFrom(tester.getCenter(find.byType(BodyMapCanvas)), const Offset(30, 30));
        await tester.pump();
        expect(rubOut().onTap, isNotNull);
      }
      // the choices, said in turn
      await tester.pump(const Duration(milliseconds: 6100));
      expect(find.text('It can be in lots of places, everywhere, or nowhere.'), findsOneWidget);
      await tester.pump(const Duration(seconds: 6));
      expect(find.text('Hold your finger still to make it stronger.'), findsOneWidget);
    }

    await place('worried');
    await tester.tap(find.text('Add a feeling'));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Pick another feeling.'), findsOneWidget);
    expect(find.text('worried').hitTestable(), findsNothing, reason: 'each feeling once');
    await place('sad', colour: false);
    // not in the body at all: fine
    await tester.tap(find.byKey(const ValueKey('not-in-body')));
    await tester.pump();
    expect(marks().last.kind, MarkKind.outside);
    await tester.tap(find.text('Add a feeling'));
    await tester.pump(const Duration(milliseconds: 400));
    await place('happy');
    // every feeling its own beastie, wearing it; none fixed to a feeling
    final shown = tester.widgetList<FeelingBeastie>(find.byType(FeelingBeastie)).toList();
    expect(shown.map((b) => b.feeling), [Feeling.worried, Feeling.sad, Feeling.happy]);
    expect(shown.map((b) => b.beastie.id).toSet().length, 3);
    // three is the most: only Draw it now (drawing is always next)
    expect(find.text('Add a feeling'), findsNothing);
    expect(find.text('Draw it'), findsOneWidget);
    await tester.tap(find.text('Draw it'));
    for (var i = 0; i < 35; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    // closed unsaved: it just ends; sad was one of them, so the grown-up line
    expect(find.text('Feeling sad? Telling a grown-up you trust can really help.'), findsOneWidget);
    expect(find.text('Back home'), findsOneWidget);
    await _done(tester);
  });

  test('a feeling never gets a fixed beastie: picks vary, and the spiky one is never auto-worried', () {
    final cast = FeelingCast(const [_grit, _sly, _third, _spiky], math.Random(3));
    final picks = {for (var i = 0; i < 40; i++) cast.pick(Feeling.sad)!.id};
    expect(picks.length, greaterThan(1));
    for (var i = 0; i < 40; i++) {
      expect(cast.pick(Feeling.worried)!.id, isNot('spiky'));
    }
    expect(cast.pick(Feeling.happy, taken: const [_grit, _sly, _third])!.id, 'spiky');
  });

  testWidgets('Balloon belly: five breaths, in for 4 and out for 5, with the count', (tester) async {
    await _pumpScreen(tester, const BalloonScreen(beastie: _grit));
    // the how, said once; then the breaths begin by themselves
    expect(find.text('Start'), findsNothing);
    expect(find.text('Hand on your tummy. In through your nose, then out slowly.'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 7000));
    expect(find.text('In through your nose…'), findsOneWidget);
    expect(find.text('1'), findsWidgets);
    // the child's body, its tummy filling; the buddy resting on it
    expect(find.byKey(const ValueKey('buddy')), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
    final body = tester.widget<ChildBodyFigure>(find.byKey(const ValueKey('balloon-body')));
    expect(body.pose['tummyOut'], greaterThan(0.6));
    expect(body.lit['tummy']!.strength, greaterThan(body.lit['chest']!.strength));
    // its breath toy, while it breathes
    expect(find.byKey(const ValueKey('breath-toys')), findsOneWidget);
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Out slowly, like bubbles…'), findsOneWidget);
    expect(find.text('1'), findsWidgets);
    for (var i = 0; i < 42; i++) {
      await tester.pump(const Duration(seconds: 1));
    }
    expect(find.text('Five balloon breaths. Nice work.'), findsOneWidget);
    expect(find.text('Back home'), findsOneWidget);
    expect(find.byKey(const ValueKey('breath-toys')), findsNothing); // done: gone
    await _done(tester);
  });

  testWidgets('My worry monster: optional name, size, breathe smaller, let go as the child chooses', (tester) async {
    final img = (await tester.runAsync(() async {
      final rec = ui.PictureRecorder();
      Canvas(rec).drawRect(const Rect.fromLTWH(0, 0, 40, 30), Paint()..color = const Color(0xFF884422));
      return rec.endRecording().toImage(40, 30);
    }))!;
    // asked to draw it, no monster is shown: that would suggest one
    await _pumpScreen(tester, const WorryScreen());
    expect(find.byKey(const ValueKey('not-today')), findsOneWidget, reason: 'no worry today is fine');
    expect(find.byKey(const ValueKey('unknown-worry')), findsOneWidget);
    expect(find.byType(BeastieFigure), findsNothing);
    await tester.pumpWidget(const SizedBox());

    await _pumpScreen(tester, WorryScreen(debugWorry: img));
    // sizing it, with a name of its own if they like (never suggested)
    expect(find.textContaining('How big is your worry monster?'), findsOneWidget);
    await tester.enterText(find.byKey(const ValueKey('worry-name')), 'Grumble');
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.textContaining('How big is Grumble?'), findsOneWidget);

    final before = tester.getSize(find.byKey(const ValueKey('worry'))).width;
    await tester.drag(find.byKey(const ValueKey('worry')), const Offset(0, 60));
    await tester.pump();
    final sized = tester.getSize(find.byKey(const ValueKey('worry'))).width;
    expect(sized, lessThan(before), reason: 'dragging down makes it smaller');

    // only the child and their worry: they blow it smaller themselves
    await tester.tap(find.text('Blow it smaller'));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byType(BeastieFigure), findsNothing);
    expect(find.byKey(const ValueKey('own-breath')), findsOneWidget);
    expect(find.text('Breathe in…'), findsOneWidget);
    for (var i = 0; i < 9 * 3 + 5; i++) {
      await tester.pump(const Duration(seconds: 1));
    }
    // breathed small: straight on to letting it go, one more breath offered
    expect(find.text('One more breath'), findsOneWidget);
    expect(tester.getSize(find.byKey(const ValueKey('worry'))).width, lessThan(sized));
    expect(find.text('Look how much smaller it is. You made it smaller.'), findsOneWidget);
    expect(find.text('Pop it'), findsOneWidget);
    // floating away is the first choice; never "gone"
    expect(tester.getTopLeft(find.text('Float it away')).dx, lessThan(tester.getTopLeft(find.text('Pop it')).dx));
    await tester.tap(find.text('Float it away'));
    for (var i = 0; i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    // they were themselves all along: no stepping out, straight to the end
    expect(find.text('Worries can come back. Now you know how to make them smaller.'), findsOneWidget);
    expect(find.textContaining('Gone'), findsNothing);
    expect(find.text('Back home'), findsOneWidget);
    await tester.pump(const Duration(seconds: 6));
    expect(find.text('Telling a grown-up you trust can really help.'), findsOneWidget);
    await _done(tester);
  });

  testWidgets('My book shows the drawings, newest first, and opens one large', (tester) async {
    sqfliteFfiInit();
    final dir = Directory.systemTemp.createTempSync('book');
    addTearDown(() => dir.deleteSync(recursive: true));
    final db = DatabaseService(factory: databaseFactoryFfi, path: '${dir.path}/b.db');
    await tester.runAsync(() async {
      await db.saveDrawing(meditationId: 1001, meditationTitle: 'Beastie check-in', sessionTime: 1000,
          drawingIndex: 1, drawingName: 'My beastie today', drawing: _png);
      await db.saveDrawing(meditationId: 1003, meditationTitle: 'My worry monster', sessionTime: 2000,
          drawingIndex: 1, drawingName: 'My worry monster', drawing: _png);
      // (from a breathing game, which are gone: its picture stays)
      await db.saveDrawing(meditationId: 1012, meditationTitle: 'Rose Window', sessionTime: 500,
          drawingIndex: 1, drawingName: 'Rose Window', drawing: _png);
      // named by the child after drawing it: its page takes the name
      await db.setDrawingLabel(2000, 1, 'Grumble');
    });
    await _pumpScreen(tester, MyBookScreen(database: db));
    await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 300)));
    await tester.pump();
    expect(find.text('Grumble'), findsOneWidget);
    expect(find.text('My beastie today'), findsOneWidget);
    expect(find.text('Rose Window'), findsOneWidget);
    expect(tester.getTopLeft(find.text('Grumble')).dx, lessThan(tester.getTopLeft(find.text('My beastie today')).dx));
    await tester.tap(find.text('Grumble'));
    await tester.pumpAndSettle();
    expect(find.text('Grumble'), findsOneWidget); // its own page, titled
    expect(find.byType(Image), findsOneWidget);
    await _done(tester);
  });

  for (final (name, size) in const [('a small phone', Size(360, 640)), ('a tablet', Size(820, 1180)), ('a tablet on its side', Size(1180, 820)), ('a small tablet on its side', Size(1024, 700))]) {
  testWidgets('every kids screen fits $name', (tester) async {
    SharedPreferences.setMockInitialValues({});
    Flavor.debugOverride = AppFlavor.kids;
    addTearDown(() => Flavor.debugOverride = null);
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    for (final screen in <Widget>[
      const KidsHome(),
      const CheckInScreen(cast: [_grit]),
      const WhereScreen(cast: [_grit]),
      const WorryScreen(),
      const BalloonScreen(beastie: _grit),
      const MakerScreen(),
      const HeadScreen(cast: [_grit]),
      ChooseBeastie(title: 'x', cast: const [_grit, _sly], exercise: (_) => const SizedBox()),
      const CalmPlaceScreen(),
      const GlowScanScreen(),
      const SqueezeScreen(),
      const TreeFeetScreen(),
      const PizzaScreen(),
      const BeforeAfterScreen(cast: [_grit]),
      BreakScreen(place: _png, lookUp: false),
      const PauseSkillScreen(),
    ]) {
      await tester.pumpWidget(MaterialApp(home: screen));
      await tester.pump(const Duration(milliseconds: 100));
      expect(tester.takeException(), isNull, reason: '${screen.runtimeType}');
    }
    // the busiest steps: the pens, and the feelings chosen
    await tester.pumpWidget(const MaterialApp(home: WhereScreen(cast: [_grit])));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tap(find.text('worried'));
    for (var i = 0; i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.text('Draw it'), findsOneWidget, reason: 'the pens and buttons are up');
    expect(tester.takeException(), isNull);
    await _done(tester);
  });
  }

  testWidgets('My book: Edit renames a page or takes it out (asked first)', (tester) async {
    sqfliteFfiInit();
    final dir = Directory.systemTemp.createTempSync('book2');
    addTearDown(() => dir.deleteSync(recursive: true));
    final db = DatabaseService(factory: databaseFactoryFfi, path: '${dir.path}/b.db');
    await tester.runAsync(() async {
      await db.saveDrawing(meditationId: 1001, meditationTitle: 'Beastie check-in', sessionTime: 1000,
          drawingIndex: 1, drawingName: 'My beastie today', drawing: _png);
      await db.saveDrawing(meditationId: 1002, meditationTitle: 'Where does it live?', sessionTime: 2000,
          drawingIndex: 1, drawingName: 'My feelings map', drawing: _png);
    });
    Future<void> settle() async {
      for (var i = 0; i < 12; i++) {
        await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 100)));
        await tester.pump(const Duration(milliseconds: 150));
      }
    }

    await _pumpScreen(tester, MyBookScreen(database: db));
    await settle();
    await tester.tap(find.byKey(const ValueKey('book-edit')));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Done'), findsOneWidget);

    // a tap renames
    await tester.tap(find.text('My feelings map'));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.enterText(find.byKey(const ValueKey('page-name')), 'Stormy day');
    await tester.tap(find.text('Save'));
    await settle();
    expect(find.text('Stormy day'), findsOneWidget);

    // the bin asks first; Keep it keeps it
    await tester.tapAt(tester.getTopLeft(find.byKey(const ValueKey('remove-1000-1'))) + const Offset(9, 9)); // (its outer edge too)
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('Keep it'));
    await settle();
    expect(find.text('My beastie today'), findsOneWidget);
    await tester.tapAt(tester.getTopLeft(find.byKey(const ValueKey('remove-1000-1'))) + const Offset(9, 9)); // (its outer edge too)
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('Take it out'));
    await settle();
    expect(find.text('My beastie today'), findsNothing);
    expect(await tester.runAsync(() => db.getSession(1000)), isNull);
    await _done(tester);
  });

  test('a page remembers its beastie and the first feeling (none for a worry)', () async {
    SharedPreferences.setMockInitialValues({});
    final scribble = Scribble(const Color(0xFF4D6BFF))
      ..points.addAll(const [Offset(10.4, 20), Offset(11, 21), Offset(60, 80)]);
    await KidsPageNote.save(100, KidsPageNote('fuzz', Feeling.sad, [scribble]));
    await KidsPageNote.save(200, const KidsPageNote('drip', null));
    final notes = await KidsPageNote.load();
    expect((notes[100]!.beastieId, notes[100]!.feeling), ('fuzz', Feeling.sad));
    // and where it was felt (points on top of each other left out)
    expect(notes[100]!.scribbles.single.colour, const Color(0xFF4D6BFF));
    expect(notes[100]!.scribbles.single.points, const [Offset(10, 20), Offset(60, 80)]);
    expect((notes[200]!.beastieId, notes[200]!.feeling), ('drip', null));
    expect(notes[200]!.scribbles, isEmpty);
  });

  testWidgets('a drawing just made flies into its page; every page keeps its beastie on the corner', (tester) async {
    sqfliteFfiInit();
    final dir = Directory.systemTemp.createTempSync('book3');
    addTearDown(() => dir.deleteSync(recursive: true));
    final db = DatabaseService(factory: databaseFactoryFfi, path: '${dir.path}/b.db');
    Beastie.all = const [_grit];
    addTearDown(() => Beastie.all = const []);
    await tester.runAsync(() async {
      for (final t in [1000, 2000, 3000]) {
        await db.saveDrawing(meditationId: 1001, meditationTitle: 'Beastie check-in', sessionTime: t,
            drawingIndex: 1, drawingName: 'Page $t', drawing: _png);
      }
    });
    await _pumpScreen(tester, const SizedBox());
    // (1000: from before pages kept their beastie)
    await KidsPageNote.save(2000, const KidsPageNote('grit', Feeling.sad));
    await KidsPageNote.save(3000, const KidsPageNote('grit', Feeling.happy));
    await tester.pumpWidget(MaterialApp(home: MyBookScreen(database: db, arriving: 3000)));
    for (var i = 0; i < 20 && find.byKey(const ValueKey('flying-page')).evaluate().isEmpty; i++) {
      await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 60)));
      await tester.pump(const Duration(milliseconds: 60));
    }
    final flying = find.byKey(const ValueKey('flying-page'));
    final big = tester.getSize(flying).width;
    await tester.pump(const Duration(milliseconds: 1550));
    expect(tester.getSize(flying).width, lessThan(big), reason: 'on its way to its place');
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(milliseconds: 700));
    expect(flying, findsNothing, reason: 'landed');
    expect(find.text('Page 3000'), findsOneWidget);
    expect(find.byKey(const ValueKey('page-owner-3000')), findsOneWidget);
    expect(find.byKey(const ValueKey('page-owner-2000')), findsOneWidget);
    expect(find.byKey(const ValueKey('page-owner-1000')), findsNothing);
    await _done(tester);
  });

  testWidgets("Who's in my head: one page, the drawing with the head in its corner; taken out together", (tester) async {
    sqfliteFfiInit();
    final dir = Directory.systemTemp.createTempSync('book4');
    addTearDown(() => dir.deleteSync(recursive: true));
    final db = DatabaseService(factory: databaseFactoryFfi, path: '${dir.path}/b.db');
    await tester.runAsync(() async {
      for (final (i, name) in [(1, 'What sad said'), (HeadScreen.headIndex, 'In my head today')]) {
        await db.saveDrawing(meditationId: HeadScreen.exerciseId, meditationTitle: HeadScreen.title, sessionTime: 1000,
            drawingIndex: i, drawingName: name, drawing: _png);
      }
      // nothing drawn: the head is the page
      await db.saveDrawing(meditationId: HeadScreen.exerciseId, meditationTitle: HeadScreen.title, sessionTime: 2000,
          drawingIndex: 1, drawingName: 'Only a head', drawing: _png);
    });
    await _pumpScreen(tester, MyBookScreen(database: db));
    Future<void> settle() async {
      for (var i = 0; i < 10; i++) {
        await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 40)));
        await tester.pump(const Duration(milliseconds: 60));
      }
    }

    await settle();
    expect(find.text('What sad said'), findsOneWidget);
    expect(find.text('In my head today'), findsNothing);
    expect(find.byKey(const ValueKey('page-head-1000')), findsOneWidget);
    expect(find.text('Only a head'), findsOneWidget);
    expect(find.byKey(const ValueKey('page-head-2000')), findsNothing);
    await tester.tap(find.byKey(const ValueKey('book-edit')));
    await settle();
    await tester.tapAt(tester.getTopLeft(find.byKey(const ValueKey('remove-1000-1'))) + const Offset(9, 9)); // (its outer edge too)
    await settle();
    await tester.tap(find.text('Take it out'));
    await settle();
    expect(find.text('What sad said'), findsNothing);
    expect(find.text('In my head today'), findsNothing);
    expect(await tester.runAsync(() => db.getSession(1000)), isNull);
    await _done(tester);
  });

  testWidgets('Pick a breathing buddy: swipe to another, This one; remembered (no becoming)', (tester) async {
    Beastie? been;
    await _pumpScreen(
        tester,
        ChooseBeastie(
            title: 'x',
            pickWords: 'Pick a breathing buddy.',
            cast: const [_grit, _sly],
            exercise: (b) {
              been = b;
              return const Text('begun');
            }));
    Future<void> pump(int tenths) async {
      for (var i = 0; i < tenths; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    await pump(20);
    expect(find.text('Pick a breathing buddy.'), findsOneWidget);
    expect(find.byKey(const ValueKey('become-print')), findsNothing);
    await tester.drag(find.byType(BeastieCarousel), const Offset(-170, 0));
    await pump(25);
    expect(find.text('begun'), findsNothing);
    await tester.tap(find.byKey(const ValueKey('this-one')));
    await pump(10);
    expect(find.text('begun'), findsOneWidget);
    expect(been?.id, 'sly');
    expect((await SharedPreferences.getInstance()).getString('kids_buddy'), 'sly');
    await _done(tester);
  });

  testWidgets("Who's in my head: up to four, louder and quieter, the loudest heard, the child in charge", (tester) async {
    Feeling? drew;
    final pic = (await tester.runAsync(() async {
      final rec = ui.PictureRecorder();
      Canvas(rec).drawRect(const Rect.fromLTWH(0, 0, 20, 20), Paint()..color = const Color(0xFF3060E0));
      return rec.endRecording().toImage(20, 20);
    }))!;
    await _pumpScreen(tester, HeadScreen(cast: const [_grit, _sly], debugDraw: (f) async {
      drew = f;
      return pic;
    }));
    Future<void> pump(int tenths) async {
      for (var i = 0; i < tenths; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    double size(String f) => tester.getSize(find.byKey(ValueKey('part-$f'))).width;
    expect(find.text("This is your head. Who's in it today?"), findsOneWidget);
    expect(find.text("That's all"), findsNothing, reason: 'nobody suggested');
    await tester.tap(find.text('worried'));
    await pump(6);
    await tester.tap(find.text('cross'));
    await pump(15);
    // still offered, ticked; tapped again it's taken out, and can come back
    await tester.tap(find.text('happy'));
    await pump(6);
    expect(find.byKey(const ValueKey('part-happy')), findsOneWidget);
    await tester.tap(find.text('happy'));
    await pump(10);
    expect(find.byKey(const ValueKey('part-happy')), findsNothing);
    // four is the most; it waits for the child, who can still change it
    for (final f in ['happy', 'sad', 'calm']) {
      await tester.tap(find.text(f));
      await pump(4);
    }
    await pump(15);
    expect(find.byKey(const ValueKey('part-calm')), findsNothing);
    expect(find.text('A full head! Tap one again to take it out.'), findsOneWidget);
    for (final f in ['happy', 'sad']) {
      await tester.tap(find.text(f));
      await pump(10);
    }
    await tester.tap(find.text("That's all"));
    await pump(8);
    // dragged up: louder
    final before = size('worried');
    await tester.drag(find.byKey(const ValueKey('part-worried')), const Offset(0, -60), warnIfMissed: false);
    await pump(12);
    expect(size('worried'), greaterThan(before));
    // they make room: not on top of each other, and inside the head
    final a = tester.getRect(find.byKey(const ValueKey('part-worried')));
    final b = tester.getRect(find.byKey(const ValueKey('part-cross')));
    expect((a.center - b.center).distance, greaterThan((a.width + b.width) / 2 * 0.75));

    await tester.tap(find.text('Next'));
    await pump(5);
    final loud = size('worried');
    final finger = await tester.startGesture(a.center);
    await pump(5);
    expect(find.text('What does the worried one want you to know?'), findsOneWidget);
    // it comes nearer; lifting only pauses, and putting it back carries on
    await pump(10);
    expect(size('worried'), greaterThan(loud));
    await finger.up();
    await pump(10);
    expect(find.text('Put your finger back to carry on.'), findsOneWidget);
    expect(size('worried'), closeTo(loud, 2));
    final again = await tester.startGesture(a.center);
    await pump(40);
    expect(find.text('Is it trying to help you somehow?'), findsOneWidget, reason: 'the question parts work asks');
    await pump(80);
    await again.up();
    await pump(30);
    expect(find.text('You listened to the worried one. Draw what it said, or what it wants.'), findsOneWidget);
    expect(find.text('Draw it'), findsOneWidget);
    expect(size('worried'), closeTo(loud, 2), reason: 'it stays the size the child gave it');
    await pump(60);
    expect(drew, isNull, reason: 'only when the child asks');
    await tester.tap(find.text('Draw it'));
    await pump(3);
    expect(drew, Feeling.worried);
    expect(find.text("You're in charge. Put them where you like."), findsOneWidget);
    await pump(8);
    expect(
        find.descendant(of: find.byKey(const ValueKey('part-worried')), matching: find.byKey(const ValueKey('holding'))), findsOneWidget,
        reason: 'held up by the one it is from');
    // dragged about, right into the other: neither flickers in shape
    double shape(String f) {
      final m = tester.widget<Transform>(find.byKey(ValueKey('stretch-$f'))).transform.storage;
      return m[5] / m[0];
    }

    final move = await tester.startGesture(tester.getCenter(find.byKey(const ValueKey('part-worried'))));
    var was = {for (final f in ['worried', 'cross']) f: shape(f)};
    for (var i = 0; i < 90; i++) {
      // (towards the other and back; a finger doesn't move every frame)
      if (i % 3 != 2) await move.moveBy(Offset(0, i % 30 < 15 ? 5 : -5));
      await tester.pump(const Duration(milliseconds: 16));
      for (final f in ['worried', 'cross']) {
        expect((shape(f) - was[f]!).abs(), lessThan(0.02), reason: '$f at frame $i');
        was[f] = shape(f);
      }
    }
    expect(shape('worried'), closeTo(1, 0.02), reason: 'the one held stays as it is');
    await move.up();
    await tester.tap(find.text('Keep it in My book'));
    await pump(5);
    expect(find.text('All of them belong. Kept in My book.'), findsOneWidget);
    await pump(8);
    expect(find.byKey(const ValueKey('holding')), findsNothing, reason: 'put down before the head is kept');
    await pump(30);
    expect(find.textContaining('grown-up'), findsNothing, reason: 'worried and cross: not said');
    await _done(tester);
  });

  test('after lonely, sad or scared, telling a grown-up is mentioned (once, the first of them)', () {
    expect(grownUpWords([Feeling.happy, Feeling.cross]), isNull);
    expect(grownUpWords([null]), isNull);
    expect(grownUpWords([Feeling.worried, Feeling.scared]), 'Feeling scared? Telling a grown-up you trust can really help.');
    expect(grownUpWords([Feeling.scared, Feeling.lonely]), startsWith('Feeling lonely?'));
  });

  testWidgets('Calm place: think of it, draw it, go there and notice, kept in My book', (tester) async {
    final img = (await tester.runAsync(() async {
      final rec = ui.PictureRecorder();
      Canvas(rec).drawRect(const Rect.fromLTWH(0, 0, 60, 40), Paint()..color = const Color(0xFF8FD3A7));
      return rec.endRecording().toImage(60, 40);
    }))!;
    await _pumpScreen(tester, CalmPlaceScreen(draw: (_) async => img));
    expect(find.text('Close your eyes if you like, and think of a place where you feel calm.'), findsOneWidget);
    // the blank sheet the place will be drawn on, breathing softly; no figure yet
    expect(find.byKey(const ValueKey('calm-sheet')), findsOneWidget);
    expect(find.byType(ChildBodyFigure), findsNothing);
    expect(find.byKey(const ValueKey('pause')), findsOneWidget);
    expect(find.text('Draw it'), findsNothing, reason: 'a moment to think first');
    for (var i = 0; i < 13; i++) {
      await tester.pump(const Duration(seconds: 1));
    }
    expect(find.text('Draw your calm place.'), findsOneWidget);
    await tester.tap(find.text('Draw it'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byKey(const ValueKey('calm-place')), findsOneWidget);
    // the child puts themselves in it: dragged to a spot, sized by the handle
    expect(find.text('Drag yourself to your spot. Pinch to change your size.'), findsOneWidget);
    await tester.pump(const Duration(seconds: 3)); // (walked in)
    final before = tester.getRect(find.byKey(const ValueKey('calm-me')));
    await tester.drag(find.byKey(const ValueKey('calm-place')), const Offset(-80, -60));
    await tester.pump();
    await tester.drag(find.byKey(const ValueKey('calm-size')), const Offset(40, -40));
    await tester.pump();
    final after = tester.getRect(find.byKey(const ValueKey('calm-me')));
    expect(after.center.dx, lessThan(before.center.dx), reason: 'moved where the child put it');
    expect(after.height, greaterThan(before.height), reason: 'made bigger');
    await tester.tap(find.text('Here!'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Now settle in.'), findsOneWidget);
    // the child themselves in their place (no beastie)
    expect(find.byType(BeastieFigure), findsNothing);
    for (final words in ['Look around. What colours can you see?', 'What can you hear?', 'What can you smell?',
        'Is it warm or cool there?', 'How does your body feel here? Where do you feel it most?',
        'Pick a special word for this place. Say it in your head.', 'Your calm place is in My book. Come back any time.']) {
      for (var i = 0; i < 34 && find.text(words).evaluate().isEmpty; i++) {
        await tester.pump(const Duration(milliseconds: 500));
      }
      expect(find.text(words), findsOneWidget);
    }
    // (then stepping out, and on into My book by itself: not followed here,
    // there's no database in widget tests; the ritual's own timers run out)
    await _done(tester);
    await tester.pump(const Duration(seconds: 10));
  });

  testWidgets('Calm place: the drawing closed unsaved ends gently', (tester) async {
    await _pumpScreen(tester, CalmPlaceScreen(draw: (_) async => null));
    for (var i = 0; i < 13; i++) {
      await tester.pump(const Duration(seconds: 1));
    }
    await tester.tap(find.text('Draw it'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.text("That's OK. You can come back any time."), findsOneWidget);
    expect(find.text('Back home'), findsOneWidget);
    await _done(tester);
    await tester.pump(const Duration(seconds: 3));
  });

  String words(WidgetTester tester) => tester.widget<KidsStage>(find.byType(KidsStage).first).words;

  testWidgets('Pause really pauses: nothing moves on, nothing is said, until Carry on', (tester) async {
    await _pumpScreen(tester, const BalloonScreen(beastie: _grit));
    await tester.pump(const Duration(milliseconds: 1500));
    final before = words(tester);
    expect(find.byKey(const ValueKey('pause')), findsOneWidget);
    expect(find.text(PauseTip.words), findsOneWidget, reason: 'told once, the first time');
    await tester.tap(find.byKey(const ValueKey('pause')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text("Paused. That's OK."), findsOneWidget);
    said.clear();
    // a long pause: the breaths would all be over by now
    for (var i = 0; i < 60; i++) {
      await tester.pump(const Duration(seconds: 1));
    }
    expect(said, isEmpty, reason: 'nothing is said while paused');
    expect(find.byType(BalloonScreen), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('pause-carry-on')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text("Paused. That's OK."), findsNothing);
    expect(words(tester), before, reason: 'carries on where it was');
    expect(said, contains(before), reason: 'the line is said again');
    // and then it moves on as before
    await tester.pump(const Duration(seconds: 6));
    expect(words(tester), isNot(before));
    await _done(tester);
  });

  testWidgets('Pause, Stop for now: a kind word, then home', (tester) async {
    await tester.pumpWidget(const SizedBox());
    Flavor.debugOverride = AppFlavor.kids;
    SharedPreferences.setMockInitialValues({});
    addTearDown(() => Flavor.debugOverride = null);
    await tester.pumpWidget(MaterialApp(
      home: Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const BalloonScreen(beastie: _grit))),
            child: const Text('open'),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('open'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    await settleFonts(tester);
    await tester.tap(find.byKey(const ValueKey('pause')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.byKey(const ValueKey('pause-stop')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Well done for listening to yourself.'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('pause-home')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.byType(BalloonScreen), findsNothing);
    expect(find.text('open'), findsOneWidget);
    await _done(tester);
  });

  testWidgets('Pause, Something calming: a quiet glow, no instructions at first; back, still paused till then', (tester) async {
    await _pumpScreen(tester, const BalloonScreen(beastie: _grit));
    await tester.pump(const Duration(milliseconds: 1500));
    final before = words(tester);
    await tester.tap(find.byKey(const ValueKey('pause')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.byKey(const ValueKey('pause-calm')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.byType(BreakScreen), findsOneWidget);
    expect(find.byKey(const ValueKey('break-glow')), findsOneWidget);
    expect(find.text('Breathe with it if you like.'), findsNothing);
    expect(find.byKey(const ValueKey('pause')), findsNothing, reason: 'nothing to pause there');
    await tester.pump(const Duration(seconds: 6));
    expect(find.text('Breathe with it if you like.'), findsOneWidget);
    await tester.pump(const Duration(seconds: 60));
    await tester.tap(find.text("I'm ready"));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.byType(BreakScreen), findsNothing);
    expect(words(tester), before);
    await _done(tester);
  });

  testWidgets('Something calming: in front of their own calm place, labelled, if they drew one', (tester) async {
    await _pumpScreen(tester, BreakScreen(place: _png, lookUp: false));
    expect(find.byKey(const ValueKey('break-place')), findsOneWidget);
    expect(find.text('Your calm place'), findsOneWidget);
    await _done(tester);
    await _pumpScreen(tester, const BreakScreen(lookUp: false));
    expect(find.byKey(const ValueKey('break-place')), findsNothing);
    await _done(tester);
  });

  testWidgets('a paused timer keeps its place: time paused does not count', (tester) async {
    final p = KidsPauser();
    var fired = 0;
    p.after(const Duration(seconds: 3), () => fired++);
    await tester.pump(const Duration(seconds: 2));
    p.pause();
    await tester.pump(const Duration(seconds: 30));
    expect(fired, 0);
    p.resume();
    await tester.pump(const Duration(milliseconds: 900));
    expect(fired, 0);
    await tester.pump(const Duration(milliseconds: 200));
    expect(fired, 1);
    p.dispose();
  });


  testWidgets('the child body: each part is where it should be, and the parts tile the body', (tester) async {
    final pts = ChildBody.points();
    final body = ChildBody.outline(pts).getBounds();
    Rect r(String p) => ChildBody.part(p, pts).getBounds();
    // top to bottom, as on a body (y down)
    expect(r('head').center.dy, lessThan(r('shoulders').center.dy));
    expect(r('shoulders').center.dy, lessThan(r('chest').center.dy));
    expect(r('chest').center.dy, lessThan(r('tummy').center.dy));
    expect(r('tummy').center.dy, lessThan(r('legs').center.dy));
    expect(r('legs').center.dy, lessThan(r('feet').center.dy));
    expect(r('hands').center.dy, greaterThan(r('arms').center.dy));
    // the head about a sixth of the height; the feet at the bottom
    expect(r('head').height / body.height, inInclusiveRange(0.14, 0.2));
    expect(r('feet').bottom, closeTo(body.bottom, 1));
    // arms and hands are out at the sides, the trunk parts in the middle
    expect(r('hands').width, greaterThan(r('tummy').width));
    expect(ChildBody.partAt(Offset(body.center.dx, r('tummy').center.dy)), 'tummy');
    expect(ChildBody.partAt(Offset(body.center.dx, r('chest').center.dy)), 'chest');
    expect(ChildBody.partAt(r('face').center), 'face');
    // a hand: left of the body, at the hand's height (outside the trunk)
    final left = ChildBody.part('hands', pts).getBounds().left + 12;
    expect(ChildBody.partAt(Offset(left, r('hands').center.dy)), 'hands');
    // the tummy stops at the waist: below it (the pelvis) is no part of its own
    final pelvis = Offset(body.center.dx, (r('tummy').bottom + r('legs').top) / 2);
    expect(ChildBody.partAt(pelvis), 'body');
    expect(ChildBody.partAt(Offset(body.right + 10, body.center.dy)), isNull);
    // gaps between the arms and the trunk, and between the legs
    expect(ChildBody.partAt(Offset(r('tummy').right + 8, r('tummy').center.dy)), isNull, reason: 'arms away from the body');
    expect(ChildBody.partAt(Offset(body.center.dx, r('legs').bottom - 30)), isNull, reason: 'a gap between the legs');
  });

  test('the child body: poses morph the same outline (shoulders rise, fists are smaller)', () {
    final relaxed = ChildBody.points();
    final up = ChildBody.points({'shouldersUp': 1});
    expect(up.length, relaxed.length);
    expect(ChildBody.at('shoulder', up).dy, lessThan(ChildBody.at('shoulder', relaxed).dy - 25));
    expect(ChildBody.at('shoulder', up, left: true).dy, lessThan(ChildBody.at('shoulder', relaxed, left: true).dy - 25));
    final fist = ChildBody.part('hands', ChildBody.points({'fists': 1})).getBounds();
    // shown at the demo's half strength, still plainly a fist: much shorter, rounder
    final demo = ChildBody.part('hands', ChildBody.points({'fists': 0.9})).getBounds();
    final open = ChildBody.part('hands', relaxed).getBounds();
    expect(fist.height, lessThan(open.height * 0.7));
    expect(demo.height / demo.width, lessThan(open.height / open.width * 0.8), reason: 'rounder');
    // the shoulders clearly up at the demo (the neck shorter); let go, they drop
    final shown = ChildBody.points({'shouldersUp': 0.75});
    expect(ChildBody.at('shoulderTop', relaxed).dy - ChildBody.at('shoulderTop', shown).dy, greaterThan(40));
    expect(ChildBody.at('shoulderTop', ChildBody.points({'shouldersDown': 1})).dy, greaterThan(ChildBody.at('shoulderTop', relaxed).dy + 8));
    // the hands open wide on letting go; the tummy pulls in; the toes curl up
    expect(ChildBody.part('hands', ChildBody.points({'handsOpen': 1})).getBounds().width, greaterThan(open.width + 10));
    expect(ChildBody.part('tummy', ChildBody.points({'tummyTight': 0.7})).getBounds().width,
        lessThan(ChildBody.part('tummy', relaxed).getBounds().width - 10));
    expect(ChildBody.part('feet', ChildBody.points({'toesCurled': 0.8})).getBounds().bottom,
        lessThan(ChildBody.part('feet', relaxed).getBounds().bottom - 12));
    final full = ChildBody.part('tummy', ChildBody.points({'tummyOut': 1})).getBounds();
    expect(full.width, greaterThan(ChildBody.part('tummy', relaxed).getBounds().width + 20));
  });

  testWidgets('Glow scan: the light comes into each part in turn, feet to head, on the child body', (tester) async {
    await _pumpScreen(tester, const GlowScanScreen());
    expect(find.text("Let's send a warm glow up through your body, feet to head."), findsOneWidget);
    expect(find.byType(BeastieFigure), findsNothing, reason: 'the child body, not a beastie');
    await tester.pump(const Duration(milliseconds: 4600));
    double? lastY;
    final pts = ChildBody.points();
    for (final (parts, words, notice) in GlowScanScreen.parts) {
      for (var i = 0; i < 40 && find.text(words).evaluate().isEmpty; i++) {
        await tester.pump(const Duration(milliseconds: 500));
      }
      expect(find.text(words), findsOneWidget);
      await tester.pump(const Duration(milliseconds: 2400)); // the light comes in
      final lit = tester.widget<ChildBodyFigure>(find.byKey(const ValueKey('glow-body'))).lit;
      // the part named is the brightest thing lit
      for (final p in parts) {
        expect(lit[p]!.strength, greaterThan(0.7), reason: words);
        for (final MapEntry(:key, :value) in lit.entries) {
          if (!parts.contains(key)) expect(value.strength, lessThan(0.3), reason: '$words: only $parts bright');
        }
      }
      if (!parts.contains('arms')) {
        final y = ChildBody.part(parts.first, pts).getBounds().center.dy;
        if (lastY != null) expect(y, lessThan(lastY), reason: '$words: going up');
        lastY = y;
      }
      // time to notice
      for (var i = 0; i < 24 && find.text(notice).evaluate().isEmpty; i++) {
        await tester.pump(const Duration(milliseconds: 500));
      }
      expect(find.text(notice), findsOneWidget);
    }
    for (var i = 0; i < 20 && find.text('Now your whole self, all at once.').evaluate().isEmpty; i++) {
      await tester.pump(const Duration(milliseconds: 500));
    }
    await tester.pump(const Duration(seconds: 3));
    final all = tester.widget<ChildBodyFigure>(find.byKey(const ValueKey('glow-body'))).lit;
    expect(all.keys.toSet(), {'body'}, reason: 'all of you, glowing (the pelvis too: never a band left out)');
    await tester.pump(const Duration(seconds: 8));
    expect(find.text('Back home'), findsOneWidget);
    await _done(tester);
  });

  testWidgets('Squeeze and flop: shown gently, held quietly, let go: the named part, by shape', (tester) async {
    await _pumpScreen(tester, const SqueezeScreen());
    expect(find.text("Put your phone down where you can still see it. Let's squeeze and let go."), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 6100));
    expect(find.text('Squeeze just a bit, not so hard it hurts. Keep breathing.'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 5800));
    ChildBodyFigure body() => tester.widget<ChildBodyFigure>(find.byKey(const ValueKey('squeeze-body')));
    for (final p in SqueezeScreen.parts) {
      for (var i = 0; i < 40 && find.text(p.squeeze).evaluate().isEmpty; i++) {
        await tester.pump(const Duration(milliseconds: 500));
      }
      expect(find.text(p.squeeze), findsOneWidget);
      for (var i = 0; i < 53; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      // shown at about half strength, then quiet: only that part lit
      expect(find.text('Close your eyes if you like, and feel the squeeze.'), findsOneWidget);
      final shown = p.pose == 'scrunch' ? body().scrunch : body().pose[p.pose]!;
      expect(shown, inInclusiveRange(0.4, 0.95), reason: p.squeeze);
      expect(body().lit.keys, [p.part]);
      await tester.pump(const Duration(seconds: 2));
      expect(p.pose == 'scrunch' ? body().scrunch : body().pose[p.pose], closeTo(shown, 0.01), reason: 'held still, no trembling');
      // let go: the big moment, the part softening and its light spreading
      for (var i = 0; i < 10 && find.text(p.letGo).evaluate().isEmpty; i++) {
        await tester.pump(const Duration(milliseconds: 500));
      }
      expect(find.text(p.letGo), findsOneWidget);
      await tester.pump(const Duration(seconds: 3));
      expect(body().lit[p.part]!.spread, greaterThan(0.5));
      expect((p.pose == 'scrunch' ? body().scrunch : body().pose[p.pose]!).abs(), lessThan(0.15));
      for (var i = 0; i < 10 && find.text(p.notice).evaluate().isEmpty; i++) {
        await tester.pump(const Duration(milliseconds: 500));
      }
      expect(find.text(p.notice), findsOneWidget);
    }
    for (var i = 0; i < 30 && find.text('Back home').evaluate().isEmpty; i++) {
      await tester.pump(const Duration(milliseconds: 500));
    }
    expect(find.text('All soft and floppy. Nice work.'), findsOneWidget);
    await _done(tester);
  });

  testWidgets('Tree feet: stand and press, roots in a colour picked, the breath rising up the body', (tester) async {
    await _pumpScreen(tester, const TreeFeetScreen());
    expect(find.text('Stand up if you can, and put your phone down where you can see it.'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 5100));
    expect(find.text('Push your feet into the floor. Feel the floor pushing back.'), findsOneWidget);
    await tester.pump(const Duration(seconds: 2));
    expect(tester.widget<ChildBodyFigure>(find.byKey(const ValueKey('tree-body'))).lit.keys, ['feet']);
    await tester.pump(const Duration(seconds: 7));
    expect(find.text('Imagine roots growing down from your feet, deep into the ground.'), findsOneWidget);
    await tester.pump(const Duration(seconds: 7));
    expect(find.text('Pick a colour for your roots.'), findsOneWidget);
    await tester.tap(find.byType(PenButton).at(2));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('Ready'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Breathe in… feel tall and strong.'), findsOneWidget);
    await tester.pump(const Duration(seconds: 3));
    final full = tester.widget<ChildBodyFigure>(find.byKey(const ValueKey('tree-body')));
    expect(full.fillColour, kidsPens[2]);
    expect(full.fill, greaterThan(0.6), reason: 'risen up through the body');
    expect(full.pose['branches'], greaterThan(0.3), reason: 'standing tall');
    await tester.pump(const Duration(seconds: 2));
    expect(find.text('Breathe out… feel heavy and steady.'), findsOneWidget);
    for (var i = 0; i < 45; i++) {
      await tester.pump(const Duration(seconds: 1));
    }
    expect(find.text('Strong roots, steady feet. Nice work.'), findsOneWidget);
    expect(find.text('Back home'), findsOneWidget);
    await _done(tester);
  });


  testWidgets('Pause, the skill: stop, notice the body, one slow breath', (tester) async {
    await _pumpScreen(tester, const PauseSkillScreen());
    expect(find.text('When a feeling gets really big, you can pause.'), findsOneWidget);
    for (final w in ['First, stop. Stay still for a moment.', 'Notice your body. What is it doing?',
        'Now take one slow breath, in… and out.', "That's a pause. You can do it any time, anywhere."]) {
      for (var i = 0; i < 24 && find.text(w).evaluate().isEmpty; i++) {
        await tester.pump(const Duration(milliseconds: 500));
      }
      expect(find.text(w), findsOneWidget);
    }
    expect(find.text('Back home'), findsOneWidget);
    await _done(tester);
  });

  testWidgets('Feelings pizza: paused while an emoji flies, it still lands after Carry on', (tester) async {
    await _pumpScreen(tester, const PizzaScreen());
    await tester.tap(find.text('happy'));
    await tester.pump();
    await tester.tap(find.text("That's all"));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.byType(PenButton).at(1));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200)); // mid-flight
    await tester.tap(find.byKey(const ValueKey('pause')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(seconds: 5));
    await tester.tap(find.byKey(const ValueKey('pause-carry-on')));
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.text('Drag a slice up to make it bigger, or down to make it smaller.'), findsOneWidget,
        reason: 'landed, and on to sizing (not stuck)');
    await _done(tester);
  });

  testWidgets('Feelings pizza: feelings picked, coloured by the child, sized, then drawn', (tester) async {
    await _pumpScreen(tester, const PizzaScreen());
    expect(find.text('Which feelings are in you today? Pick up to four.'), findsOneWidget);
    expect(tester.widget<KidsButton>(find.widgetWithText(KidsButton, "That's all")).onTap, isNull, reason: 'one first');
    await tester.tap(find.text('happy'));
    await tester.tap(find.text('worried'));
    await tester.pump();
    await tester.tap(find.text("That's all"));
    await tester.pump(const Duration(milliseconds: 400));
    // a colour of their own for each, asked one at a time (none suggested)
    expect(find.text('Pick a colour for happy, if you like.'), findsOneWidget);
    // just the picked ones now, up at the top; the pizza empty below
    expect((tester.widget<CustomPaint>(find.byKey(const ValueKey('pizza'))).painter! as PizzaPainter).slices, isEmpty);
    expect(tester.widget<PenRow>(find.byType(PenRow)).chosen, isNull);
    await tester.tap(find.byType(PenButton).at(2));
    for (var i = 0; i < 16; i++) {
      await tester.pump(const Duration(milliseconds: 100)); // flies down into the pizza, then on
    }
    expect(find.text('Pick a colour for worried, if you like.'), findsOneWidget);
    // a colour is optional: skipped, a plain slice
    await tester.tap(find.byKey(const ValueKey('pizza-skip-colour')).last);
    for (var i = 0; i < 16; i++) {
      await tester.pump(const Duration(milliseconds: 100)); // flies down into the pizza, then on
    }
    expect(find.text('Drag a slice up to make it bigger, or down to make it smaller.'), findsOneWidget);
    final pizza = tester.widget<CustomPaint>(find.byKey(const ValueKey('pizza'))).painter! as PizzaPainter;
    expect(pizza.slices.map((s) => s.$1), [Feeling.happy, Feeling.worried]);
    expect(pizza.arrows, isTrue, reason: 'each slice shows it can be dragged');
    // worried is the second slice: the left half; dragged up, it grows
    final box = tester.getRect(find.byKey(const ValueKey('pizza')));
    await tester.dragFrom(box.center - Offset(box.width * 0.25, 0), const Offset(0, -160));
    for (var i = 0; i < 40; i++) {
      await tester.pump(const Duration(milliseconds: 16)); // (easing frame by frame)
    }
    final sized = tester.widget<CustomPaint>(find.byKey(const ValueKey('pizza'))).painter! as PizzaPainter;
    expect(sized.slices.last.$3, greaterThan(sized.slices.first.$3 + 1.5), reason: 'worried is the bigger slice');
    expect(find.text('Draw it'), findsOneWidget);
    await _done(tester);
  });


  testWidgets('Before and after: a feeling drawn, five breaths, drawn again, side by side', (tester) async {
    final drawn = <int>[];
    final img = (await tester.runAsync(() async {
      final rec = ui.PictureRecorder();
      Canvas(rec).drawCircle(const Offset(20, 20), 15, Paint()..color = const Color(0xFF4D6BFF));
      return rec.endRecording().toImage(40, 40);
    }))!;
    await _pumpScreen(tester, BeforeAfterScreen(cast: const [_grit], draw: (_, which) async {
      drawn.add(which);
      return img;
    }));
    expect(find.text('What big feeling do you have right now?'), findsOneWidget);
    await tester.tap(find.text('scared'));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Here is your scared feeling.'), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 2100));
    expect(find.text('Draw your scared feeling.'), findsOneWidget);
    await tester.tap(find.text('Draw it'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Breathe in…'), findsOneWidget);
    // the face keeps the feeling, breathing
    expect(tester.widget<BeastieFigure>(find.byKey(const ValueKey('before-after-beastie'))).feeling, Feeling.scared);
    for (var i = 0; i < 46; i++) {
      await tester.pump(const Duration(seconds: 1));
    }
    expect(find.text('Now draw it again, just as it is now.'), findsOneWidget);
    await tester.tap(find.text('Draw it again'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(drawn, [1, 2]);
    expect(find.text('Look at both. Is anything different, or the same? Both are OK.'), findsOneWidget);
    expect(find.byKey(const ValueKey('drawing-Before')), findsOneWidget);
    expect(find.byKey(const ValueKey('drawing-After')), findsOneWidget);
    for (var i = 0; i < 30 && find.text('Feeling scared? Telling a grown-up you trust can really help.').evaluate().isEmpty; i++) {
      await tester.pump(const Duration(milliseconds: 500));
    }
    expect(find.text('Feeling scared? Telling a grown-up you trust can really help.'), findsOneWidget);
    // (then stepping out and on into My book: no database in widget tests)
    await _done(tester);
    await tester.pump(const Duration(seconds: 10));
  });


  testWidgets('the menu: every card fully shown once it has popped in, the last too', (tester) async {
    tester.view.physicalSize = const Size(1080, 2220);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);
    await _pumpScreen(tester, const KidsHome());
    await tester.pump(const Duration(milliseconds: 1200));
    // (scrolled down to the end, where the last cards are)
    await tester.drag(find.byType(ListView), const Offset(0, -3000));
    await tester.pump(const Duration(milliseconds: 500));
    final opacities = tester.widgetList<Opacity>(
        find.ancestor(of: find.text('My book'), matching: find.byType(Opacity)));
    expect(opacities, isNotEmpty);
    expect(opacities.every((o) => o.opacity == 1), isTrue, reason: 'My book, the last card, fully shown');
    await _done(tester);
  });


  for (final (name, size) in const [('a small phone', Size(360, 640)), ('a phone', Size(392, 807)), ('a tablet', Size(820, 1180)), ('a tablet on its side', Size(1180, 820))]) {
    testWidgets('the menu shows there is more below on $name: the next row peeks in', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await _pumpScreen(tester, const KidsHome());
      await tester.pump(const Duration(milliseconds: 1200));
      final screen = tester.getRect(find.byType(ListView));
      final cards = [for (final e in find.textContaining(' min').evaluate()) tester.getRect(find.byWidget(e.widget)).top];
      expect(cards, isNotEmpty);
      // a card row cut by the bottom edge, with about half of it showing
      final rows = {
        for (final o in find.ancestor(of: find.textContaining(' min'), matching: find.byType(Opacity)).evaluate())
          tester.getRect(find.byWidget(o.widget)),
      };
      final cut = rows.where((r) => r.top < screen.bottom && r.bottom > screen.bottom).toList();
      expect(cut, isNotEmpty, reason: 'a row peeking in at the bottom');
      final showing = (screen.bottom - cut.first.top) / cut.first.height;
      expect(showing, inInclusiveRange(0.25, 0.75), reason: 'about half of it');
      await _done(tester);
    });
  }


  testWidgets('the menu beasties really move (they stood frozen: user)', (tester) async {
    tester.view.physicalSize = const Size(1080, 2220);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);
    serveProjectAssets(tester); // (the cast's pictures)
    rootBundle.clear(); // (a load left pending by an earlier test never finishes)
    await _pumpScreen(tester, const KidsHome());
    for (var i = 0; i < 20 && find.byType(CornerBeastie).evaluate().isEmpty; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pump(const Duration(milliseconds: 100));
    }
    await tester.pump(const Duration(milliseconds: 1200));
    Offset hand() => tester.widgetList<CornerBeastie>(find.byType(CornerBeastie)).firstWhere((c) => c.arms != null).arms!.right.end;
    final first = hand();
    await tester.pump(const Duration(milliseconds: 400));
    expect(hand(), isNot(first), reason: 'the waving hand has moved');
    await _done(tester);
  });

}
