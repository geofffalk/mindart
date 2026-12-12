// Free drawings are saved with their strokes, fills, text and shapes, and
// come back exactly (so they can be edited later).
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:mindart_flutter/models/brush_settings.dart';
import 'package:mindart_flutter/models/canvas_items.dart';
import 'package:mindart_flutter/screens/paint_screen.dart';
import 'package:mindart_flutter/services/drawing_store.dart';
import 'package:mindart_flutter/widgets/paint_canvas.dart';

Future<PaintCanvasState> open(WidgetTester tester, {CanvasSnapshot? initial}) async {
  SharedPreferences.setMockInitialValues({});
  tester.view.physicalSize = const Size(1080, 2220);
  tester.view.devicePixelRatio = 2.75;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(
    home: PaintScreen(meditationId: -1, meditationTitle: 'Drawing', sessionTime: 1, drawingIndex: 1, initialCanvas: initial),
  ));
  await tester.pumpAndSettle();
  return tester.state<PaintCanvasState>(find.byType(PaintCanvas));
}

Future<List<int>> pixels(WidgetTester tester, PaintCanvasState st) async {
  final png = await tester.runAsync(() => st.export());
  final codec = await tester.runAsync(() => ui.instantiateImageCodec(png!));
  final img = (await tester.runAsync(() => codec!.getNextFrame()))!.image;
  final d = (await tester.runAsync(() => img.toByteData(format: ui.ImageByteFormat.rawStraightRgba)))!;
  return [img.width, img.height, ...d.buffer.asUint8List()];
}

void main() {
  testWidgets('a drawing saves and reopens exactly', (tester) async {
    final tmp = (await tester.runAsync(() => Directory.systemTemp.createTemp('drawings')))!;
    addTearDown(() => tmp.deleteSync(recursive: true));
    final store = DrawingStore(base: () async => tmp);

    final st = await open(tester);
    final r = tester.getRect(find.byType(PaintCanvas));
    // a stroke
    await tester.dragFrom(r.center - const Offset(120, 160), const Offset(200, 40));
    await tester.pump(const Duration(milliseconds: 700));
    // a fill
    st.brushSettings = BrushSettings.forStyle(BrushStyle.fill).copyWith(color: const Color(0xFFE0B040));
    await tester.pump();
    await tester.runAsync(() async {
      await tester.tapAt(r.topLeft + const Offset(20, 20));
      await Future<void>.delayed(const Duration(milliseconds: 500));
    });
    await tester.pumpAndSettle();
    // a shape filled inside, and a text
    await tester.tap(find.byTooltip('Shape'));
    await tester.pump();
    await tester.dragFrom(r.center, const Offset(100, 100));
    await tester.pumpAndSettle();
    st.updateSelected((i) => (i as ShapeItem).withInsideFill(colour: const Color(0xFF3060C0), opacity: 0.8));
    await tester.tap(find.byTooltip('Text'));
    await tester.pump();
    await tester.tapAt(r.center + const Offset(-100, 200));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(EditableText), 'Hello');
    await tester.pump();
    st.finishEditing();
    await tester.pump();

    final before = await pixels(tester, st);
    final snap = st.snapshot()!;
    await tester.runAsync(() => store.save('drawing_1', snap));
    expect(await tester.runAsync(() => store.exists('drawing_1')), isTrue);
    final loaded = (await tester.runAsync(() => store.load('drawing_1')))!;
    expect(loaded.history, snap.history);
    expect(loaded.paths, hasLength(snap.paths.length));
    expect(loaded.fills, hasLength(1));
    expect(loaded.items.whereType<TextItem>().single.text, 'Hello');
    expect(loaded.items.whereType<ShapeItem>().single.fillColor, const Color(0xFF3060C0));

    // reopened, it saves as the same picture
    final st2 = await open(tester, initial: loaded);
    final after = await pixels(tester, st2);
    expect(after.length, before.length);
    var differ = 0;
    for (var i = 2; i < before.length; i++) {
      if ((before[i] - after[i]).abs() > 3) differ++;
    }
    expect(differ / before.length, lessThan(0.002));

    await tester.runAsync(() => store.delete('drawing_1'));
    expect(await tester.runAsync(() => store.exists('drawing_1')), isFalse);
  });
}
