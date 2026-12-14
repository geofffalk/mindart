// Advanced: shapes slant by handles midway along their edges (Standard
// keeps only the corner handles).
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:mindart_flutter/models/canvas_items.dart';
import 'package:mindart_flutter/models/drawing_level.dart';
import 'package:mindart_flutter/screens/paint_screen.dart';
import 'package:mindart_flutter/services/drawing_store.dart';
import 'package:mindart_flutter/widgets/paint_canvas.dart';

Future<(PaintCanvasState, Rect)> _open(WidgetTester tester, DrawingLevel level) async {
  SharedPreferences.setMockInitialValues({});
  tester.view.physicalSize = const Size(1080, 2220);
  tester.view.devicePixelRatio = 2.75;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(
    home: PaintScreen(meditationId: 1, meditationTitle: 't', sessionTime: 1, drawingIndex: 0, level: level),
  ));
  await tester.pumpAndSettle();
  return (tester.state<PaintCanvasState>(find.byType(PaintCanvas)), tester.getRect(find.byType(PaintCanvas)));
}

ShapeItem _shape(PaintCanvasState st) => st.debugItems.whereType<ShapeItem>().single;

/// A square drawn with the shape tool, selected.
Future<void> _square(WidgetTester tester, Rect r) async {
  await tester.tap(find.byTooltip('Shape'));
  await tester.pump();
  await tester.dragFrom(r.center - const Offset(80, 80), const Offset(160, 160));
  await tester.pumpAndSettle();
}

void main() {
  test('slant geometry: points go and come back; the outline and box follow', () {
    const s = ShapeItem(kind: ShapeKind.square, a: Offset(0, 0), b: Offset(100, 100), color: Colors.black, skewX: 0.5);
    // the top edge moves left, the bottom right, about the centre
    expect(s.corners[0], const Offset(-25, 0));
    expect(s.corners[2], const Offset(125, 100));
    expect(s.unslant(s.slant(const Offset(30, 70))), offsetMoreOrLessEquals(const Offset(30, 70)));
    expect(s.drawnBox, const Rect.fromLTRB(-25, 0, 125, 100));
    expect(s.outline.contains(const Offset(110, 95)), isTrue); // only inside once slanted
    expect(s.hits(const Offset(110, 95), 0), isTrue);
    expect(s.hits(const Offset(-10, 95), 0), isFalse);
  });

  testWidgets('Advanced: dragging the top edge\'s middle slants it; the bottom edge stays', (tester) async {
    final (st, r) = await _open(tester, DrawingLevel.advanced);
    await _square(tester, r);
    final before = _shape(st);
    final bottom = before.edgeMiddles[2];
    final top = st.debugToScreen(before.edgeMiddles[0]);
    await tester.dragFrom(top, const Offset(60, 0));
    await tester.pumpAndSettle();
    final after = _shape(st);
    expect(after.skewX, isNot(0));
    expect(after.skewY, 0);
    expect(after.edgeMiddles[2].dx, moreOrLessEquals(bottom.dx, epsilon: 0.5)); // bottom edge stayed
    expect(after.edgeMiddles[0].dx, greaterThan(before.edgeMiddles[0].dx + 20)); // top followed the finger
    // undo puts it straight again
    st.undo();
    await tester.pump();
    expect(_shape(st).skewX, 0);
  });

  testWidgets('Advanced: a slanted shape resizes from its corner, the opposite corner staying put', (tester) async {
    final (st, r) = await _open(tester, DrawingLevel.advanced);
    await _square(tester, r);
    await tester.dragFrom(st.debugToScreen(_shape(st).edgeMiddles[1]), const Offset(0, 50)); // right edge down
    await tester.pumpAndSettle();
    final slanted = _shape(st);
    expect(slanted.skewY, isNot(0));
    final fixed = slanted.corners[0]; // top-left
    await tester.dragFrom(st.debugToScreen(slanted.corners[2]), const Offset(40, 30));
    await tester.pumpAndSettle();
    final resized = _shape(st);
    expect(resized.corners[0].dx, moreOrLessEquals(fixed.dx, epsilon: 0.5));
    expect(resized.corners[0].dy, moreOrLessEquals(fixed.dy, epsilon: 0.5));
    expect(resized.skewY, slanted.skewY);
  });

  testWidgets('Standard: no slant handles (dragging an edge\'s middle moves the shape)', (tester) async {
    final (st, r) = await _open(tester, DrawingLevel.standard);
    await _square(tester, r);
    final before = _shape(st);
    await tester.dragFrom(st.debugToScreen(before.edgeMiddles[0]), const Offset(60, 0));
    await tester.pumpAndSettle();
    final after = _shape(st);
    expect(after.skewX, 0);
    expect(after.rect.left, moreOrLessEquals(before.rect.left + 60, epsilon: 8)); // moved
  });

  testWidgets('a slant is saved and comes back', (tester) async {
    final tmp = (await tester.runAsync(() => Directory.systemTemp.createTemp('slant')))!;
    addTearDown(() => tmp.deleteSync(recursive: true));
    final store = DrawingStore(base: () async => tmp);
    final (st, r) = await _open(tester, DrawingLevel.advanced);
    await _square(tester, r);
    await tester.dragFrom(st.debugToScreen(_shape(st).edgeMiddles[0]), const Offset(50, 0));
    await tester.pumpAndSettle();
    final k = _shape(st).skewX;
    await tester.runAsync(() => store.save('d', st.snapshot()!));
    final back = (await tester.runAsync(() => store.load('d')))!;
    expect(back.items.whereType<ShapeItem>().single.skewX, moreOrLessEquals(k));
  });
}
