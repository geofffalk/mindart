import 'dart:ui' as ui;
// The Draw tab (free drawings, kept as a draft when closed unfinished) and
// the Journal (only free drawings can be edited again).
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:mindart_flutter/models/saved_session.dart';
import 'package:mindart_flutter/config/flavor.dart';
import 'package:mindart_flutter/models/visual_theme.dart';
import 'package:mindart_flutter/screens/draw_screen.dart';
import 'package:mindart_flutter/screens/gallery_screen.dart';
import 'package:mindart_flutter/screens/paint_screen.dart';
import 'package:mindart_flutter/services/drawing_store.dart';
import 'package:mindart_flutter/widgets/paint_canvas.dart';

/// A real (tiny) PNG, for thumbnails.
Future<Uint8List> realPng() async {
  final rec = ui.PictureRecorder();
  Canvas(rec).drawRect(const Rect.fromLTWH(0, 0, 4, 4), Paint()..color = Colors.purple);
  final img = await rec.endRecording().toImage(4, 4);
  return (await img.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List();
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('closing a new drawing keeps it as a draft to carry on', (tester) async {
    tester.view.physicalSize = const Size(1080, 2220);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);
    final tmp = (await tester.runAsync(() => Directory.systemTemp.createTemp('draw')))!;
    addTearDown(() => tmp.deleteSync(recursive: true));
    final store = DrawingStore(base: () async => tmp);

    await tester.pumpWidget(MaterialApp(home: Scaffold(body: DrawScreen(store: store))));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
    await tester.pumpAndSettle();
    expect(find.text('Carry on drawing'), findsNothing);

    await tester.tap(find.text('New drawing'));
    await tester.pumpAndSettle();
    expect(find.byType(PaintScreen), findsOneWidget);
    final r = tester.getRect(find.byType(PaintCanvas));
    await tester.dragFrom(r.center, const Offset(80, 40));
    await tester.pump(const Duration(milliseconds: 700));

    // close: kept as the draft
    await tester.runAsync(() async {
      await tester.tap(find.byTooltip('Close'));
      await Future<void>.delayed(const Duration(milliseconds: 600));
    });
    // saving the draft is real file work: give it real time
    for (var i = 0; i < 15; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
      await tester.pump(const Duration(milliseconds: 100)); // and the page's closing animation
    }
    expect(find.byType(PaintScreen), findsNothing, reason: 'closed');
    expect(await tester.runAsync(() => store.exists(DrawingStore.draft)), isTrue);
    for (var i = 0; i < 5; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.text('Carry on drawing'), findsOneWidget);

    // carry on: the stroke is there
    await tester.runAsync(() async {
      await tester.tap(find.text('Carry on drawing'));
      await Future<void>.delayed(const Duration(milliseconds: 400));
    });
    await tester.pumpAndSettle();
    expect(tester.state<PaintCanvasState>(find.byType(PaintCanvas)).debugHistoryLength, 1);
  });

  for (final (free, innerLands) in [(true, true), (false, true), (true, false)]) {
    testWidgets(
        '${innerLands ? 'Inner Lands' : 'Mind Art'}: a ${free ? 'free drawing' : 'meditation'} entry '
        '${innerLands ? 'can' : 'cannot'} be edited', (tester) async {
      Flavor.debugOverride = innerLands ? AppFlavor.innerlands : AppFlavor.mindart;
      addTearDown(() => Flavor.debugOverride = null);
      final png = Uint8List.fromList(const [
        0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x00, 0x00, 0x00, 0x0D, 0x49, 0x48, 0x44, 0x52,
        0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01, 0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4,
        0x89, 0x00, 0x00, 0x00, 0x0D, 0x49, 0x44, 0x41, 0x54, 0x78, 0x9C, 0x63, 0x60, 0x00, 0x02, 0x00,
        0x00, 0x05, 0x00, 0x01, 0xE9, 0xFA, 0xDC, 0xD8, 0x00, 0x00, 0x00, 0x00, 0x49, 0x45, 0x4E, 0x44,
        0xAE, 0x42, 0x60, 0x82,
      ]);
      final session = SavedSession(
        meditationId: free ? SavedSession.freeDrawingId : 4,
        meditationTitle: free ? 'Drawing' : 'Transformation - Long',
        sessionTime: 1,
        drawings: [png],
      );
      await tester.pumpWidget(MaterialApp(
        home: SessionDetailScreen(session: session, visualTheme: AppVisualTheme.pencil),
      ));
      await tester.pump();
      // (user: in Inner Lands any drawing can be opened in the drawing screen)
      expect(find.byTooltip('Edit'), innerLands ? findsOneWidget : findsNothing);
    });
  }

  test('free drawings are titled by their own title', () {
    const s = SavedSession(meditationId: SavedSession.freeDrawingId, meditationTitle: 'Drawing', sessionTime: 1);
    expect(s.isFreeDrawing, isTrue);
    expect(s.displayTitle, 'Drawing');
  });

  testWidgets('saving a free drawing asks for its title, starting with My Drawing', (tester) async {
    tester.view.physicalSize = const Size(1080, 2220);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const MaterialApp(
      home: PaintScreen(
          meditationId: SavedSession.freeDrawingId,
          meditationTitle: 'My Drawing',
          sessionTime: 1,
          drawingIndex: 1,
          asksTitle: true),
    ));
    await tester.pumpAndSettle();
    final r = tester.getRect(find.byType(PaintCanvas));
    await tester.dragFrom(r.center, const Offset(80, 40));
    await tester.pump(const Duration(milliseconds: 700));
    await tester.tap(find.byTooltip('Save'));
    await tester.pumpAndSettle();
    expect(find.text('Name your drawing'), findsOneWidget);
    expect(tester.widget<TextField>(find.byType(TextField)).controller!.text, 'My Drawing');
    // cancel: still drawing, nothing saved
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(find.text('Name your drawing'), findsNothing);
    expect(find.byType(PaintScreen), findsOneWidget);
  });

  testWidgets('Recent drawings lists the five newest free drawings', (tester) async {
    tester.view.physicalSize = const Size(1080, 2220);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);
    final tmp = (await tester.runAsync(() => Directory.systemTemp.createTemp('draw')))!;
    addTearDown(() => tmp.deleteSync(recursive: true));
    final png = (await tester.runAsync(realPng))!;
    final sessions = [
      for (var i = 1; i <= 6; i++)
        SavedSession(
            meditationId: SavedSession.freeDrawingId, meditationTitle: 'Drawing $i', sessionTime: i * 1000, drawings: [png]),
      SavedSession(meditationId: 4, meditationTitle: 'Transformation - Long', sessionTime: 99999, drawings: [png]),
    ];
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: DrawScreen(store: DrawingStore(base: () async => tmp), loadSessions: () async => sessions),
      ),
    ));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
    await tester.pumpAndSettle();
    expect(find.text('Recent drawings'), findsOneWidget);
    for (var i = 2; i <= 6; i++) {
      expect(find.text('Drawing $i'), findsOneWidget, reason: 'Drawing $i');
    }
    expect(find.text('Drawing 1'), findsNothing); // the sixth newest
    expect(find.text('Transformation'), findsNothing); // meditations aren't listed
    // newest first
    expect(tester.getTopLeft(find.text('Drawing 6')).dy, lessThan(tester.getTopLeft(find.text('Drawing 2')).dy));
  });

  Future<void> openSaved(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1080, 2220);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const MaterialApp(
      home: PaintScreen(
          meditationId: SavedSession.freeDrawingId,
          meditationTitle: 'Morning calm',
          sessionTime: 1,
          drawingIndex: 1,
          asksTitle: true,
          savedBefore: true),
    ));
    await tester.pumpAndSettle();
    final r = tester.getRect(find.byType(PaintCanvas));
    await tester.dragFrom(r.center, const Offset(80, 40));
    await tester.pump(const Duration(milliseconds: 700));
    await tester.tap(find.byTooltip('Save'));
    await tester.pumpAndSettle();
  }

  testWidgets('resaving under the same name asks to replace it', (tester) async {
    await openSaved(tester);
    expect(tester.widget<TextField>(find.byType(TextField)).controller!.text, 'Morning calm');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.text('Replace "Morning calm"?'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(find.byType(PaintScreen), findsOneWidget); // still drawing
  });

  testWidgets('resaving under a new name saves a new drawing without asking', (tester) async {
    await openSaved(tester);
    await tester.enterText(find.byType(TextField), 'Evening calm');
    await tester.tap(find.text('Save'));
    await tester.pump();
    expect(find.textContaining('Replace'), findsNothing);
  });

  testWidgets('swiping a recent drawing away deletes it (after asking)', (tester) async {
    tester.view.physicalSize = const Size(1080, 2220);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);
    final tmp = (await tester.runAsync(() => Directory.systemTemp.createTemp('draw')))!;
    addTearDown(() => tmp.deleteSync(recursive: true));
    final png = (await tester.runAsync(realPng))!;
    final sessions = [
      for (var i = 1; i <= 6; i++)
        SavedSession(
            meditationId: SavedSession.freeDrawingId, meditationTitle: 'Drawing $i', sessionTime: i * 1000, drawings: [png]),
    ];
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: SizedBox(
            height: 1400,
            child: DrawScreen(
              store: DrawingStore(base: () async => tmp),
              loadSessions: () async => List.of(sessions),
              deleteSession: (t) async => sessions.removeWhere((s) => s.sessionTime == t),
            ),
          ),
        ),
      ),
    ));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
    await tester.pumpAndSettle();
    expect(find.text('Drawing 1'), findsNothing);
    await tester.drag(find.text('Drawing 6'), const Offset(-500, 0));
    await tester.pumpAndSettle();
    expect(find.text('Delete "Drawing 6"?'), findsOneWidget);
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    for (var i = 0; i < 3; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.text('Drawing 6'), findsNothing);
    expect(sessions.any((s) => s.meditationTitle == 'Drawing 6'), isFalse);
    expect(find.text('Drawing 1'), findsOneWidget); // the next most recent moves up
  });

  testWidgets('a free drawing\'s title shows once on its page', (tester) async {
    final png = (await tester.runAsync(realPng))!;
    final session = SavedSession(
      meditationId: SavedSession.freeDrawingId,
      meditationTitle: 'Morning calm',
      sessionTime: 1,
      drawings: [png],
      drawingLabels: const ['Morning calm'],
    );
    await tester.pumpWidget(MaterialApp(
      home: SessionDetailScreen(session: session, visualTheme: AppVisualTheme.pencil),
    ));
    await tester.pump();
    expect(find.text('Morning calm'), findsOneWidget);
    expect(find.text('1 of 1'), findsNothing);
  });

  testWidgets('a drawing and the AI image made from it are one entry, swiped through', (tester) async {
    Flavor.debugOverride = AppFlavor.innerlands;
    addTearDown(() => Flavor.debugOverride = null);
    final png = Uint8List.fromList(const [
      0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x00, 0x00, 0x00, 0x0D, 0x49, 0x48, 0x44, 0x52,
      0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01, 0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4,
      0x89, 0x00, 0x00, 0x00, 0x0D, 0x49, 0x44, 0x41, 0x54, 0x78, 0x9C, 0x63, 0x60, 0x00, 0x02, 0x00,
      0x00, 0x05, 0x00, 0x01, 0xE9, 0xFA, 0xDC, 0xD8, 0x00, 0x00, 0x00, 0x00, 0x49, 0x45, 0x4E, 0x44,
      0xAE, 0x42, 0x60, 0x82,
    ]);
    final drawing = SavedSession(
        meditationId: SavedSession.freeDrawingId, meditationTitle: 'Snails', sessionTime: 1, drawings: [png]);
    final ai = SavedSession(
        meditationId: SavedSession.aiImageId,
        meditationTitle: 'Snails',
        sessionTime: 2,
        drawings: [png],
        sourceSessionTime: 1,
        sourceDrawingIndex: 1);
    await tester.pumpWidget(MaterialApp(
      home: SessionDetailScreen(session: drawing, versions: [ai], visualTheme: AppVisualTheme.blueNeon),
    ));
    await tester.pump();
    expect(find.text('1 of 2'), findsOneWidget);
    await tester.drag(find.byType(PageView), const Offset(-500, 0));
    await tester.pumpAndSettle();
    expect(find.text('2 of 2'), findsOneWidget);
    expect(find.text('Snails (Enhanced)'), findsOneWidget);
  });
}
