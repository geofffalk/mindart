// The Basic drawing screen's Shapes tool (both apps); Inner Beasties: the beastie in
// the corner can be swiped off to the side and brought back.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:mindart_flutter/config/flavor.dart';
import 'package:mindart_flutter/models/brush_settings.dart';
import 'package:mindart_flutter/models/canvas_items.dart';
import 'package:mindart_flutter/models/drawing_level.dart';
import 'package:mindart_flutter/screens/paint_screen.dart';
import 'package:mindart_flutter/widgets/paint_canvas.dart';

import 'support/fonts.dart';
import 'support/player_harness.dart' show serveProjectAssets;

Future<void> _open(WidgetTester tester, {Widget? corner}) async {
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
        corner: corner),
  ));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('Inner Beasties: the drawing screen has Shapes (stickers are gone)', (tester) async {
    Flavor.debugOverride = AppFlavor.kids;
    addTearDown(() => Flavor.debugOverride = null);
    serveProjectAssets(tester);
    await _open(tester);
    final st = tester.state<PaintCanvasState>(find.byType(PaintCanvas));
    await tester.tap(find.byKey(const ValueKey('basic-shapes')));
    await tester.pumpAndSettle();
    expect(st.brushSettings.style, BrushStyle.shape);
    await tester.tap(find.byKey(const ValueKey('basic-shapes')));
    await tester.pumpAndSettle();
    expect(find.text('Shapes'), findsWidgets);
    expect(find.textContaining('Sticker'), findsNothing);
    // (its words are in Outfit, which finishes loading in the background)
    await tester.pumpWidget(const SizedBox());
    await settleFonts(tester);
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
    // Basic: no menu above the shape (forward, back, duplicate, delete)
    expect(find.bySemanticsLabel('Bring forward'), findsNothing);
    expect(find.bySemanticsLabel('Duplicate'), findsNothing);
  });

  testWidgets('the corner picture is small and never in the way: drawing under it draws', (tester) async {
    await _open(tester, corner: const ColoredBox(key: ValueKey('beastie'), color: Color(0xFF884422)));
    final sheet = tester.getRect(find.byType(PaintCanvas));
    final shown = tester.getRect(find.byKey(const ValueKey('beastie')));
    expect(shown.right, closeTo(sheet.right, 1));
    expect(shown.width, lessThanOrEqualTo(sheet.width * 0.21), reason: 'small');
    // a stroke begun right on top of it draws on the paper
    final canvas = tester.state<PaintCanvasState>(find.byType(PaintCanvas));
    final before = canvas.debugHistory.length;
    await tester.dragFrom(shown.center, const Offset(-120, 80));
    await tester.pumpAndSettle();
    expect(canvas.debugHistory.length, greaterThan(before), reason: 'drawn under the picture');
    // and it can't be swiped away (there's nothing to bring back)
    expect(find.byKey(const ValueKey('corner-tab')), findsNothing);
  });

  testWidgets('opens with the pen they scribbled with, not the last one drawn with', (tester) async {
    for (final (start, expected) in const [(Color(0xFFB45CFF), Color(0xFFB45CFF)), (null, Color(0xFF123456))]) {
      SharedPreferences.setMockInitialValues({'basic_color': 0xFF123456});
      await tester.pumpWidget(MaterialApp(
        home: PaintScreen(
            key: UniqueKey(), meditationId: 1001, meditationTitle: 't', sessionTime: 1, drawingIndex: 1,
            level: DrawingLevel.basic, startColour: start),
      ));
      await tester.pumpAndSettle();
      expect(tester.state<PaintCanvasState>(find.byType(PaintCanvas)).brushSettings.color, expected);
    }
  });
}
