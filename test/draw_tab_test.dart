// The Draw tab (free drawings, kept as a draft when closed unfinished) and
// the Journal (only free drawings can be edited again).
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:mindart_flutter/models/saved_session.dart';
import 'package:mindart_flutter/models/visual_theme.dart';
import 'package:mindart_flutter/screens/draw_screen.dart';
import 'package:mindart_flutter/screens/gallery_screen.dart';
import 'package:mindart_flutter/screens/paint_screen.dart';
import 'package:mindart_flutter/services/drawing_store.dart';
import 'package:mindart_flutter/widgets/paint_canvas.dart';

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

  for (final free in [true, false]) {
    testWidgets('a ${free ? 'free drawing' : 'meditation'} entry ${free ? 'can' : 'cannot'} be edited', (tester) async {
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
      expect(find.byTooltip('Edit'), free ? findsOneWidget : findsNothing);
    });
  }

  test('free drawings are titled by their own title', () {
    const s = SavedSession(meditationId: SavedSession.freeDrawingId, meditationTitle: 'Drawing', sessionTime: 1);
    expect(s.isFreeDrawing, isTrue);
    expect(s.displayTitle, 'Drawing');
  });
}
