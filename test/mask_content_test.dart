// Advanced masks: besides the brush, a fill, a shape or text can hide part
// of a layer; the eraser brings it back; they're saved, and Delete mask
// removes them.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:mindart_flutter/models/brush_settings.dart';
import 'package:mindart_flutter/models/canvas_items.dart';
import 'package:mindart_flutter/models/drawing_level.dart';
import 'package:mindart_flutter/screens/paint_screen.dart';
import 'package:mindart_flutter/services/drawing_store.dart';
import 'package:mindart_flutter/widgets/paint_canvas.dart';

Future<(PaintCanvasState, Rect)> open(WidgetTester tester, {CanvasSnapshot? initial}) async {
  SharedPreferences.setMockInitialValues({});
  tester.view.physicalSize = const Size(1080, 2220);
  tester.view.devicePixelRatio = 2.75;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(
    home: PaintScreen(
        meditationId: 1, meditationTitle: 't', sessionTime: 1, drawingIndex: 0,
        level: DrawingLevel.advanced, initialCanvas: initial),
  ));
  await tester.pumpAndSettle();
  return (tester.state<PaintCanvasState>(find.byType(PaintCanvas)), tester.getRect(find.byType(PaintCanvas)));
}

Future<Color?> at(WidgetTester tester, PaintCanvasState st, Offset global, Rect r) =>
    tester.runAsync(() => st.debugColourAt(global - r.topLeft)).then((c) => c);

Future<void> fillAt(WidgetTester tester, PaintCanvasState st, Offset p,
    {Color colour = Colors.red, double opacity = 1}) async {
  st.brushSettings = BrushSettings.forStyle(BrushStyle.fill).copyWith(color: colour, opacity: opacity);
  await tester.pump();
  await tester.runAsync(() async {
    await tester.tapAt(p);
    await Future<void>.delayed(const Duration(milliseconds: 1400));
  });
  await tester.pumpAndSettle();
}

Future<void> outlineBox(WidgetTester tester, PaintCanvasState st, Rect r) async {
  st.brushSettings = BrushSettings.forStyle(BrushStyle.shape);
  st.shapeSettings = const ShapeToolSettings(kind: ShapeKind.rectangle, strokeWidth: 6);
  await tester.pump();
  await tester.dragFrom(r.center - const Offset(120, 120), const Offset(240, 240));
  await tester.pumpAndSettle();
  st.deselect();
  await tester.pump();
}

List<CanvasItem> live(PaintCanvasState st) => [for (final i in st.debugItems) if (i != null) i];

void main() {
  testWidgets('a mask fill hides an area of the layer; the eraser brings it back', (tester) async {
    final (st, r) = await open(tester);
    await outlineBox(tester, st, r);
    await fillAt(tester, st, r.center); // inside the box
    await fillAt(tester, st, r.center + const Offset(100, 250), colour: Colors.green); // outside
    expect(await at(tester, st, r.center, r), isNotNull);

    st.maskMode = true;
    await fillAt(tester, st, r.center, opacity: 0.4); // see-through: still hides completely
    expect(st.snapshot()!.fills.last.mask, isTrue);
    expect(st.hasMask(st.activeLayer), isTrue);
    expect(await at(tester, st, r.center, r), isNull, reason: 'the inside is hidden');
    expect(await at(tester, st, r.center + const Offset(100, 250), r), isNotNull, reason: 'outside still shows');

    st.brushSettings = BrushSettings.forStyle(BrushStyle.eraser).copyWith(size: 60);
    await tester.pump();
    await tester.dragFrom(r.center - const Offset(0, 40), const Offset(0, 80));
    await tester.pump(const Duration(milliseconds: 700));
    expect(await at(tester, st, r.center, r), isNotNull, reason: 'brought back');
  });

  testWidgets('a mask shape hides what is under it, and can be moved', (tester) async {
    final (st, r) = await open(tester);
    await fillAt(tester, st, r.center); // the whole page
    st.maskMode = true;
    st.brushSettings = BrushSettings.forStyle(BrushStyle.shape);
    st.shapeSettings = const ShapeToolSettings(kind: ShapeKind.rectangle, filled: true);
    await tester.pump();
    await tester.dragFrom(r.center - const Offset(60, 60), const Offset(120, 120));
    await tester.pumpAndSettle();
    final shape = live(st).single as ShapeItem;
    expect(shape.mask, isTrue);
    expect(await at(tester, st, r.center, r), isNull, reason: 'hidden by the shape');
    expect(await at(tester, st, r.center + const Offset(0, 200), r), isNotNull);
    // move it away: the middle shows again
    st.deselect();
    await tester.pump();
    await tester.dragFrom(r.center, const Offset(0, 300));
    await tester.pumpAndSettle();
    expect(await at(tester, st, r.center, r), isNotNull, reason: 'the shape moved');
    expect(await at(tester, st, r.center + const Offset(0, 300), r), isNull);
  });

  testWidgets('mask text hides in the shape of its letters', (tester) async {
    final (st, r) = await open(tester);
    await fillAt(tester, st, r.center);
    st.maskMode = true;
    st.brushSettings = BrushSettings.forStyle(BrushStyle.text);
    st.textSettings = const TextToolSettings(size: 120, font: TextFont.serif); // a test font with solid glyphs
    await tester.pump();
    await tester.tapAt(r.center);
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(EditableText), 'MM');
    await tester.pump();
    await tester.tapAt(r.topLeft + const Offset(30, 70));
    await tester.pumpAndSettle();
    final text = live(st).single as TextItem;
    expect(text.mask, isTrue);
    final c = st.debugToScreen(text.bounds.center) + r.topLeft;
    expect(await at(tester, st, c, r), isNull, reason: 'hidden by the letters');
    expect(await at(tester, st, r.center + const Offset(0, 200), r), isNotNull);
  });

  testWidgets('outside mask editing, the mask shapes cannot be picked up', (tester) async {
    final (st, r) = await open(tester);
    st.maskMode = true;
    st.brushSettings = BrushSettings.forStyle(BrushStyle.shape);
    st.shapeSettings = const ShapeToolSettings(kind: ShapeKind.rectangle, filled: true);
    await tester.pump();
    await tester.dragFrom(r.center - const Offset(60, 60), const Offset(120, 120));
    await tester.pumpAndSettle();
    st.maskMode = false;
    await tester.pump();
    final before = (live(st).single as ShapeItem).rect;
    await tester.dragFrom(r.center, const Offset(0, 300)); // draws a new shape instead
    await tester.pumpAndSettle();
    expect((live(st).first as ShapeItem).rect, before);
    expect(live(st).last.mask, isFalse);
  });

  testWidgets('mask fills and shapes are saved; Delete mask removes them (undoable)', (tester) async {
    final tmp = (await tester.runAsync(() => Directory.systemTemp.createTemp('maskc')))!;
    addTearDown(() => tmp.deleteSync(recursive: true));
    final store = DrawingStore(base: () async => tmp);
    var (st, r) = await open(tester);
    await outlineBox(tester, st, r);
    st.maskMode = true;
    await fillAt(tester, st, r.center);
    st.brushSettings = BrushSettings.forStyle(BrushStyle.shape);
    st.shapeSettings = const ShapeToolSettings(kind: ShapeKind.circle, filled: true);
    await tester.pump();
    await tester.dragFrom(r.center + const Offset(0, 250), const Offset(80, 80));
    await tester.pumpAndSettle();
    final snap = st.snapshot()!;
    await tester.runAsync(() => store.save('d', snap));
    final loaded = (await tester.runAsync(() => store.load('d')))!;
    expect(loaded.fills.single.mask, isTrue);
    expect(loaded.items.whereType<ShapeItem>().map((s) => s.mask), [false, true]);

    (st, r) = await open(tester, initial: loaded);
    expect(st.hasMask(st.activeLayer), isTrue);
    st.deleteMask(st.activeLayer);
    await tester.pump();
    expect(st.hasMask(st.activeLayer), isFalse);
    expect(live(st), hasLength(1), reason: 'the ordinary box stays');
    st.undo();
    await tester.pump();
    expect(st.hasMask(st.activeLayer), isTrue);
  });
}
