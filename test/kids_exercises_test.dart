// Inner Beasties' exercises 2-4 and My book. Never leading: no names for
// the beasties, no pen chosen for the child, each feeling asked once.
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mindart_flutter/config/flavor.dart';
import 'package:mindart_flutter/kids/balloon_screen.dart';
import 'package:mindart_flutter/kids/checkin_screen.dart';
import 'package:mindart_flutter/kids/feed_beastie.dart';
import 'package:mindart_flutter/kids/kids_app.dart';
import 'package:mindart_flutter/kids/kids_draw.dart';
import 'package:mindart_flutter/kids/maker_screen.dart';
import 'package:mindart_flutter/kids/beastie.dart';
import 'package:mindart_flutter/kids/beastie_figure.dart';
import 'package:mindart_flutter/kids/my_book_screen.dart';
import 'package:mindart_flutter/kids/where_screen.dart';
import 'package:mindart_flutter/kids/worry_screen.dart';
import 'package:mindart_flutter/screens/paint_screen.dart';
import 'package:mindart_flutter/services/database_service.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'support/fonts.dart';

const _grit = Beastie('grit', 'Grit', Color(0xFF2E2B3A), Size(800, 1040));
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

/// Straight past becoming the beastie.
Future<void> _skipRitual(WidgetTester tester) async {
  await tester.tap(find.byKey(const ValueKey('ritual-skip')));
  for (var i = 0; i < 4; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// The end of an exercise: its last words, then shaking out and stepping
/// back out of the beastie; only then the way home.
Future<void> _stepsOut(WidgetTester tester, String lastWords) async {
  var last = false, shake = false;
  for (var i = 0; i < 120 && find.text('Back home').evaluate().isEmpty; i++) {
    await tester.pump(const Duration(milliseconds: 100));
    last |= find.text(lastWords).evaluate().isNotEmpty;
    shake |= find.text('Shake your hands out!').evaluate().isNotEmpty;
  }
  expect((last, shake), (true, true));
  await tester.pump(const Duration(milliseconds: 400));
  expect(find.text("Step back out. You're you again."), findsOneWidget);
  expect(find.text('Back home'), findsOneWidget);
}

void main() {
  testWidgets('Where does it live: up to three feelings, each asked once, each scribbled by the child', (tester) async {
    await _pumpScreen(tester, const WhereScreen(beastie: _grit));
    await _skipRitual(tester);
    expect(find.text('Pick a feeling you have today.'), findsOneWidget);
    expect(find.textContaining('Grit'), findsNothing);

    Future<void> place(String feeling, {bool scribble = true}) async {
      // picked: straight on to scribbling (no Next)
      await tester.tap(find.text(feeling));
      for (var i = 0; i < 8; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(find.text('You feel $feeling.'), findsOneWidget);
      for (var i = 0; i < 25; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(find.textContaining('Where does $feeling live in you?'), findsOneWidget);
      GestureDetector rubOut() => tester.widget<GestureDetector>(find.byKey(const ValueKey('rub-out')));
      expect(rubOut().onTap, isNull, reason: 'nothing of this feeling yet');
      if (scribble) {
        await tester.tap(find.bySemanticsLabel('Pen').at(2));
        await tester.pump();
        await tester.dragFrom(tester.getCenter(find.byType(CustomPaint).first), const Offset(30, 30));
        await tester.pump();
        expect(rubOut().onTap, isNotNull);
      }
    }

    await place('worried');
    // another feeling is offered beside Draw it (no "another feeling?" step)
    await tester.tap(find.text('Add a feeling'));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Pick another feeling.'), findsOneWidget);
    expect(find.text('worried').hitTestable(), findsNothing, reason: 'each feeling once');
    await place('sad', scribble: false);
    await tester.tap(find.text('Add a feeling'));
    await tester.pump(const Duration(milliseconds: 400));
    await place('happy');
    // three is the most: only Draw it now (drawing is always next)
    expect(find.text('Add a feeling'), findsNothing);
    expect(find.text('Draw it'), findsOneWidget);
    expect(find.textContaining('Want to draw'), findsNothing);
    // on to drawing: the corner beastie keeps the face it had
    await tester.tap(find.text('Draw it'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    tester.takeException(); // (the kids' paper isn't there in tests)
    final corner = find.descendant(of: find.byType(PaintScreen), matching: find.byType(BeastieFigure));
    expect(tester.widget<BeastieFigure>(corner).feeling, Feeling.happy);
    await _done(tester);
    tester.takeException();
  });

  testWidgets('Balloon belly: five breaths, in for 4 and out for 5, with the count', (tester) async {
    await _pumpScreen(tester, const BalloonScreen(beastie: _grit));
    // becoming the beastie, then the breaths begin by themselves
    await _skipRitual(tester);
    expect(find.text('Start'), findsNothing);
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Breathe in…'), findsOneWidget);
    expect(find.text('1'), findsWidgets);
    await tester.pump(const Duration(seconds: 4));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('And out…'), findsOneWidget);
    expect(find.text('1'), findsWidgets);
    for (var i = 0; i < 38; i++) {
      await tester.pump(const Duration(seconds: 1));
    }
    await _stepsOut(tester, 'Five balloon breaths. Nice work.');
    await _done(tester);
  });

  testWidgets('My worry monster: optional name, size, breathe smaller, let go as the child chooses', (tester) async {
    final img = (await tester.runAsync(() async {
      final rec = ui.PictureRecorder();
      Canvas(rec).drawRect(const Rect.fromLTWH(0, 0, 40, 30), Paint()..color = const Color(0xFF884422));
      return rec.endRecording().toImage(40, 30);
    }))!;
    // asked to draw it, no monster is shown: that would suggest one
    await _pumpScreen(tester, const WorryScreen(startDrawing: false));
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
    expect(find.text('Float it away'), findsOneWidget);
    await tester.tap(find.text('Pop it'));
    for (var i = 0; i < 25; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    // they were themselves all along: no stepping out, straight to the end
    expect(find.text('Gone. Telling a grown-up you trust can really help.'), findsOneWidget);
    expect(find.text('Back home'), findsOneWidget);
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
      // named by the child after drawing it: its page takes the name
      await db.setDrawingLabel(2000, 1, 'Grumble');
    });
    await _pumpScreen(tester, MyBookScreen(database: db));
    await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 300)));
    await tester.pump();
    expect(find.text('Grumble'), findsOneWidget);
    expect(find.text('My beastie today'), findsOneWidget);
    expect(tester.getTopLeft(find.text('Grumble')).dx, lessThan(tester.getTopLeft(find.text('My beastie today')).dx));
    await tester.tap(find.text('Grumble'));
    await tester.pumpAndSettle();
    expect(find.text('Grumble'), findsOneWidget); // its own page, titled
    expect(find.byType(Image), findsOneWidget);
    await _done(tester);
  });

  testWidgets('every kids screen fits a small phone (360 x 640)', (tester) async {
    SharedPreferences.setMockInitialValues({});
    Flavor.debugOverride = AppFlavor.kids;
    addTearDown(() => Flavor.debugOverride = null);
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    for (final screen in <Widget>[
      const KidsHome(),
      const CheckInScreen(beastie: _grit),
      const WhereScreen(beastie: _grit),
      const WorryScreen(startDrawing: false),
      const BalloonScreen(beastie: _grit),
      const MakerScreen(),
    ]) {
      await tester.pumpWidget(MaterialApp(home: screen));
      await tester.pump(const Duration(milliseconds: 100));
      expect(tester.takeException(), isNull, reason: '${screen.runtimeType}');
    }
    // the busiest steps: the pens, and the feelings chosen
    await tester.pumpWidget(const MaterialApp(home: WhereScreen(beastie: _grit)));
    await tester.pump(const Duration(milliseconds: 100));
    await _skipRitual(tester);
    await tester.tap(find.text('worried'));
    for (var i = 0; i < 30; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.text('Draw it'), findsOneWidget, reason: 'the pens and buttons are up');
    expect(tester.takeException(), isNull);
    await _done(tester);
  });

  testWidgets('feeding the beastie: dropped short it slides back; in the mouth it is kept', (tester) async {
    final img = (await tester.runAsync(() async {
      final rec = ui.PictureRecorder();
      Canvas(rec).drawRect(const Rect.fromLTWH(0, 0, 40, 30), Paint()..color = const Color(0xFF3060E0));
      return rec.endRecording().toImage(40, 30);
    }))!;
    var fed = false;
    const fedBeastie = Beastie('grit', 'Grit', Color(0xFF2E2B3A), Size(800, 1040), mouth: Offset(400, 300));
    await _pumpScreen(
        tester,
        Scaffold(
            body: SizedBox(
                width: 400,
                height: 600,
                child: FeedBeastie(beastie: fedBeastie, drawing: img, onFed: () => fed = true))));
    final card = find.byKey(const ValueKey('feed-card'));
    final start = tester.getCenter(card);
    // dropped away from the mouth: back to its place
    await tester.drag(card, const Offset(-60, 0));
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(tester.getCenter(card), offsetMoreOrLessEquals(start, epsilon: 6)); // (it bobs gently)
    // into the mouth (400,300 of 800x1040, fitted into 400x600)
    final box = tester.getRect(find.byType(FeedBeastie));
    final k = 600 / 1040;
    final mouth = box.center + Offset((400 - 400) * k, (300 - 520) * k);
    await tester.drag(card, mouth - start);
    for (var i = 0; i < 60; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(card, findsNothing, reason: 'gulped');
    expect(fed, isTrue);
    await _done(tester);
  });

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
    await tester.tap(find.byKey(const ValueKey('remove-1000-1')));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('Keep it'));
    await settle();
    expect(find.text('My beastie today'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('remove-1000-1')));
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
}
