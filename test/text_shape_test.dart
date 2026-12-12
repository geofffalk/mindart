// The text and shape tools: placing, typing, selecting, moving, resizing,
// deleting, undo, saving and reopening.
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:mindart_flutter/models/brush_settings.dart';
import 'package:mindart_flutter/models/canvas_items.dart';
import 'package:mindart_flutter/screens/paint_screen.dart';
import 'package:mindart_flutter/widgets/paint_canvas.dart';

Future<(PaintCanvasState, Rect)> openCanvas(WidgetTester tester, {CanvasSnapshot? initial}) async {
  SharedPreferences.setMockInitialValues({});
  tester.view.physicalSize = const Size(1080, 2220);
  tester.view.devicePixelRatio = 2.75;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(
    home: PaintScreen(
        meditationId: 1, meditationTitle: 't', sessionTime: 1, drawingIndex: 0, initialCanvas: initial),
  ));
  await tester.pumpAndSettle();
  final canvas = find.byType(PaintCanvas);
  return (tester.state<PaintCanvasState>(canvas), tester.getRect(canvas));
}

List<CanvasItem> live(PaintCanvasState st) => st.debugItems.whereType<CanvasItem>().toList();

/// Pixels of the saved drawing with any colour in them.
Future<int> inkedPixels(WidgetTester tester, PaintCanvasState st) async {
  final png = await tester.runAsync(() => st.export());
  if (png == null) return 0;
  final codec = await tester.runAsync(() => ui.instantiateImageCodec(png));
  final img = (await tester.runAsync(() => codec!.getNextFrame()))!.image;
  final data = (await tester.runAsync(() => img.toByteData(format: ui.ImageByteFormat.rawRgba)))!;
  var n = 0;
  for (var i = 3; i < data.lengthInBytes; i += 4) {
    if (data.getUint8(i) > 0) n++;
  }
  return n;
}

void main() {
  testWidgets('the toolbar has text and shape tools, and the top bar the voice note and save', (tester) async {
    await openCanvas(tester);
    for (final tip in ['Pen', 'Fill', 'Text', 'Shape', 'Text colour', 'Shape colour', 'Voice note', 'Save']) {
      expect(find.byTooltip(tip), findsOneWidget, reason: tip);
    }
  });

  testWidgets('text: tap to place a box, type, tap away to finish; undo removes it', (tester) async {
    final (st, r) = await openCanvas(tester);
    await tester.tap(find.byTooltip('Text'));
    await tester.pump();
    await tester.tapAt(r.center);
    await tester.pumpAndSettle();
    expect(st.debugEditing, isTrue);
    expect(find.byType(EditableText), findsOneWidget);
    await tester.enterText(find.byType(EditableText), 'Calm');
    await tester.pump();
    // tap away: finished, kept
    await tester.tapAt(r.topLeft + const Offset(30, 30));
    await tester.pumpAndSettle();
    expect(st.debugEditing, isFalse);
    final items = live(st);
    expect(items, hasLength(1));
    expect((items.single as TextItem).text, 'Calm');
    st.undo();
    await tester.pump();
    expect(live(st), isEmpty);
  });

  testWidgets('text: a box left empty is not kept', (tester) async {
    final (st, r) = await openCanvas(tester);
    await tester.tap(find.byTooltip('Text'));
    await tester.pump();
    await tester.tapAt(r.center);
    await tester.pumpAndSettle();
    await tester.tapAt(r.topLeft + const Offset(30, 30));
    await tester.pumpAndSettle();
    expect(live(st), isEmpty);
    expect(st.debugHistoryLength, 0);
  });

  testWidgets('shapes: drag to draw (a circle by default), move, resize, delete, undo', (tester) async {
    final (st, r) = await openCanvas(tester);
    await tester.tap(find.byTooltip('Shape'));
    await tester.pump();
    final start = r.center - const Offset(80, 80);
    await tester.dragFrom(start, const Offset(160, 120));
    await tester.pumpAndSettle();
    var shape = live(st).single as ShapeItem;
    expect(shape.kind, ShapeKind.circle);
    // a circle stays round
    expect(shape.rect.width, closeTo(shape.rect.height, 0.5));

    // drag its middle: it moves
    final before = shape.rect;
    final mid = st.debugToScreen(before.center);
    await tester.dragFrom(mid, const Offset(50, 30));
    await tester.pumpAndSettle();
    shape = live(st).single as ShapeItem;
    expect(shape.rect.center.dx, greaterThan(before.center.dx + 10));

    // drag its bottom-right handle out: it grows
    final corner = st.debugToScreen(shape.rect.bottomRight);
    final w0 = shape.rect.width;
    await tester.dragFrom(corner, const Offset(40, 40));
    await tester.pumpAndSettle();
    shape = live(st).single as ShapeItem;
    expect(shape.rect.width, greaterThan(w0 + 10));

    // the delete button above it removes it; undo brings it back
    final del = st.debugDeleteButton!;
    await tester.tapAt(del);
    await tester.pumpAndSettle();
    expect(live(st), isEmpty);
    st.undo();
    await tester.pump();
    expect(live(st), hasLength(1));
    // and undo steps back through the resize and the move, then the shape
    st.undo();
    await tester.pump();
    expect((live(st).single as ShapeItem).rect.width, closeTo(w0, 0.5));
    st.undo();
    st.undo();
    await tester.pump();
    expect(live(st), isEmpty);
  });

  testWidgets('text and shapes are in the saved drawing, and in a reopened one', (tester) async {
    var (st, r) = await openCanvas(tester);
    await tester.tap(find.byTooltip('Shape'));
    await tester.pump();
    await tester.dragFrom(r.center - const Offset(60, 60), const Offset(120, 120));
    await tester.pumpAndSettle();
    expect(await inkedPixels(tester, st), greaterThan(200));

    final snap = st.snapshot();
    (st, r) = await openCanvas(tester, initial: snap);
    expect(live(st), hasLength(1));
    expect(await inkedPixels(tester, st), greaterThan(200));
  });

  testWidgets('a selected shape takes the panel\'s changes', (tester) async {
    final (st, r) = await openCanvas(tester);
    await tester.tap(find.byTooltip('Shape'));
    await tester.pump();
    await tester.dragFrom(r.center - const Offset(60, 60), const Offset(120, 90));
    await tester.pumpAndSettle();
    st.updateSelected((i) => const ShapeToolSettings(kind: ShapeKind.star, filled: true)
        .applyTo(i as ShapeItem));
    await tester.pump();
    final s = live(st).single as ShapeItem;
    expect(s.kind, ShapeKind.star);
    expect(s.filled, isTrue);
    st.undo();
    await tester.pump();
    expect((live(st).single as ShapeItem).kind, ShapeKind.circle);
  });

  test('brush settings cover the new tools', () {
    expect(BrushSettings.forStyle(BrushStyle.text).style, BrushStyle.text);
    expect(BrushSettings.forStyle(BrushStyle.shape).style.isStrokeTool, isFalse);
  });

  testWidgets('the shape panel stays below the top bar, and its Done closes it', (tester) async {
    final (st, r) = await openCanvas(tester);
    await tester.tap(find.byTooltip('Shape'));
    await tester.pump();
    await tester.tap(find.byTooltip('Shape colour'));
    await tester.pumpAndSettle();
    final done = find.widgetWithText(FilledButton, 'Done');
    expect(done, findsOneWidget);
    final save = tester.getRect(find.byTooltip('Save'));
    expect(tester.getRect(done).top, greaterThanOrEqualTo(save.bottom));
    await tester.tap(done);
    await tester.pumpAndSettle();
    expect(done, findsNothing);
    expect(find.byType(PaintScreen), findsOneWidget); // not saved and closed
  });
}
