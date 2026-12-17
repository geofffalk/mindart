// Inner Beasties' drawing screen: Basic plus a Shapes tool; the beastie in
// the corner can be swiped off to the side and brought back.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:mindart_flutter/models/brush_settings.dart';
import 'package:mindart_flutter/models/canvas_items.dart';
import 'package:mindart_flutter/models/drawing_level.dart';
import 'package:mindart_flutter/screens/paint_screen.dart';
import 'package:mindart_flutter/widgets/paint_canvas.dart';

Future<void> _open(WidgetTester tester, {bool shapes = true, Widget? corner}) async {
  SharedPreferences.setMockInitialValues({});
  tester.view.physicalSize = const Size(1080, 2220);
  tester.view.devicePixelRatio = 2.75;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(
    home: PaintScreen(
        meditationId: 1001,
        meditationTitle: 't',
        sessionTime: 1,
        drawingIndex: 1,
        level: DrawingLevel.basic,
        basicShapes: shapes,
        corner: corner),
  ));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('Basic is unchanged without Shapes', (tester) async {
    await _open(tester, shapes: false);
    expect(find.byKey(const ValueKey('basic-shapes')), findsNothing);
  });

  testWidgets('Shapes: draws a shape; tapped again, choose the shape and fill', (tester) async {
    await _open(tester);
    final st = tester.state<PaintCanvasState>(find.byType(PaintCanvas));
    await tester.tap(find.byKey(const ValueKey('basic-shapes')));
    await tester.pumpAndSettle();
    expect(st.brushSettings.style, BrushStyle.shape);

    await tester.tap(find.byKey(const ValueKey('basic-shapes')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('basic-shape-star')));
    await tester.tap(find.byKey(const ValueKey('basic-shape-filled')));
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(20, 20));
    await tester.pumpAndSettle();

    final r = tester.getRect(find.byType(PaintCanvas));
    await tester.dragFrom(r.center, const Offset(120, 120));
    await tester.pumpAndSettle();
    final shapes = st.debugItems.whereType<ShapeItem>().toList();
    expect(shapes, hasLength(1));
    expect((shapes.single.kind, shapes.single.filled), (ShapeKind.star, true));
  });

  testWidgets('the corner swipes away to a tab, and comes back', (tester) async {
    await _open(tester, corner: const ColoredBox(key: ValueKey('beastie'), color: Color(0xFF884422)));
    final sheet = tester.getRect(find.byType(PaintCanvas));
    final shown = tester.getRect(find.byKey(const ValueKey('beastie')));
    expect(shown.right, closeTo(sheet.right, 1));

    await tester.fling(find.byKey(const ValueKey('corner-figure')), const Offset(200, 0), 1000);
    await tester.pumpAndSettle();
    expect(tester.getRect(find.byKey(const ValueKey('beastie'))).left, greaterThanOrEqualTo(sheet.right));

    await tester.tap(find.byKey(const ValueKey('corner-tab')));
    await tester.pumpAndSettle();
    expect(tester.getRect(find.byKey(const ValueKey('beastie'))).right, closeTo(sheet.right, 1));
  });
}
