// AI enhance in rounds: a kept image becomes the sheet to paint over (kept
// with the drawing), and every image kept from one drawing is a version in
// its single AI entry.
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:mindart_flutter/models/saved_session.dart';
import 'package:mindart_flutter/screens/paint_screen.dart';
import 'package:mindart_flutter/services/database_service.dart';
import 'package:mindart_flutter/services/drawing_store.dart';
import 'package:mindart_flutter/widgets/paint_canvas.dart';

/// A solid red PNG, [w] x [h].
Future<Uint8List> _redPng(int w, int h) async {
  final rec = ui.PictureRecorder();
  Canvas(rec).drawRect(Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble()), Paint()..color = const Color(0xFFFF0000));
  final img = await rec.endRecording().toImage(w, h);
  return (await img.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List();
}

Future<PaintCanvasState> _open(WidgetTester tester) async {
  SharedPreferences.setMockInitialValues({});
  tester.view.physicalSize = const Size(1080, 2220);
  tester.view.devicePixelRatio = 2.75;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(const MaterialApp(
    home: PaintScreen(meditationId: -1, meditationTitle: 'Drawing', sessionTime: 1, drawingIndex: 1),
  ));
  await tester.pumpAndSettle();
  return tester.state<PaintCanvasState>(find.byType(PaintCanvas));
}

void main() {
  testWidgets('a kept image becomes the sheet: painted over, saved and reopened with it', (tester) async {
    final st = await _open(tester);
    final r = tester.getRect(find.byType(PaintCanvas));
    await tester.dragFrom(r.center - const Offset(100, 100), const Offset(200, 200));
    await tester.pump(const Duration(milliseconds: 700));
    await tester.runAsync(() => st.export()); // as when saved for the AI
    expect(st.canUndo, isTrue);

    final red = (await tester.runAsync(() => _redPng(100, 100)))!;
    await tester.runAsync(() => st.paintOver(red));
    await tester.pump();
    // the strokes are gone (the image is the picture now), the image shows
    // where the drawing was, and it isn't something to undo
    expect(st.canUndo, isFalse);
    expect(st.hasBase, isTrue);
    // the drawing until then is kept as the first round of its replay
    expect(st.rounds, hasLength(1));
    expect(st.rounds.first.paths, isNotEmpty);
    expect(st.rounds.first.base, isNull);
    final c = await tester.runAsync(() => st.debugColourAt(r.center - r.topLeft));
    expect(c, const Color(0xFFFF0000));

    // painting on it
    await tester.dragFrom(r.center - const Offset(40, 0), const Offset(80, 0));
    await tester.pump(const Duration(milliseconds: 700));
    expect(st.canUndo, isTrue);

    // saved and reopened: the image comes back under the strokes
    final tmp = (await tester.runAsync(() => Directory.systemTemp.createTemp('drawings')))!;
    addTearDown(() => tmp.deleteSync(recursive: true));
    final store = DrawingStore(base: () async => tmp);
    final snap = st.snapshot()!;
    expect(snap.base, isNotNull);
    await tester.runAsync(() => store.save('d', snap.withEnhanceOf((5, 1))));
    final back = (await tester.runAsync(() => store.load('d')))!;
    expect(back.enhanceOf, (5, 1)); // the rounds carry on when it's reopened
    expect(back.base!.rect, snap.base!.rect);
    expect(back.base!.png, snap.base!.png);
    expect(back.paths.length, snap.paths.length);

    // Clear takes the image away too
    st.clear();
    await tester.pump();
    expect(st.hasBase, isFalse);
    expect(st.rounds, isEmpty, reason: 'started again: so is the replay');
  });

  test('an image fits inside the drawing\'s area, keeping its shape', () {
    final r = BaseImage.fitted(const Size(200, 100), const Rect.fromLTWH(0, 0, 100, 100));
    expect(r, const Rect.fromLTWH(0, 25, 100, 50));
  });

  group('versions', () {
    sqfliteFfiInit();
    late Directory dir;
    late DatabaseService db;
    setUp(() {
      dir = Directory.systemTemp.createTempSync('versions');
      db = DatabaseService(factory: databaseFactoryFfi, path: '${dir.path}/v.db');
    });
    tearDown(() => dir.deleteSync(recursive: true));
    Uint8List b(int n) => Uint8List.fromList(List.filled(4, n));

    test('images kept from one drawing are versions of one entry', () async {
      final a = await db.saveAiImage(title: 'Sky', image: b(1), sourceSessionTime: 10, sourceDrawingIndex: 1);
      final a2 = await db.saveAiImage(title: 'Sky', image: b(2), sourceSessionTime: 10, sourceDrawingIndex: 1);
      expect(a2, a);
      final other = await db.saveAiImage(title: 'Sea', image: b(9), sourceSessionTime: 20, sourceDrawingIndex: 1);
      expect(other, isNot(a));
      final entry = (await db.getSession(a))!;
      expect(entry.meditationId, SavedSession.aiImageId);
      expect(entry.validDrawings.length, 2);
      expect(await db.latestAiImageFor(10, 1), b(2));
    });

    test('the same enhanced drawing saved again updates its version, labelled (Enhanced)', () async {
      final a = await db.saveAiImage(
          title: 'Sky', image: b(1), sourceSessionTime: 10, sourceDrawingIndex: 1, label: 'Sky (Enhanced)');
      // painted over and saved again: the same version, not a new one
      final again = await db.saveAiImage(
          title: 'Sky',
          image: b(2),
          sourceSessionTime: 10,
          sourceDrawingIndex: 1,
          label: 'Sky (Enhanced)',
          replaceLast: true);
      expect(again, a);
      final entry = (await db.getSession(a))!;
      expect(entry.validDrawings, [b(2)]);
      expect(entry.drawingLabels.first, 'Sky (Enhanced)');
    });

    test('after ten versions a new entry starts', () async {
      final first = await db.saveAiImage(title: 'Sky', image: b(1), sourceSessionTime: 10, sourceDrawingIndex: 1);
      for (var i = 2; i <= 10; i++) {
        expect(await db.saveAiImage(title: 'Sky', image: b(i), sourceSessionTime: 10, sourceDrawingIndex: 1), first);
      }
      final eleventh = await db.saveAiImage(title: 'Sky', image: b(11), sourceSessionTime: 10, sourceDrawingIndex: 1);
      expect(eleventh, isNot(first));
      expect(await db.latestAiImageFor(10, 1), b(11));
    });
  });
}
