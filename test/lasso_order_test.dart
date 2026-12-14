// Advanced lasso: bring forward / send back the whole selection, and
// duplicate it; each one undo step.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:mindart_flutter/models/brush_settings.dart';
import 'package:mindart_flutter/models/drawing_level.dart';
import 'package:mindart_flutter/screens/paint_screen.dart';
import 'package:mindart_flutter/widgets/paint_canvas.dart';

Future<(PaintCanvasState, Rect)> _open(WidgetTester tester) async {
  SharedPreferences.setMockInitialValues({});
  tester.view.physicalSize = const Size(1080, 2220);
  tester.view.devicePixelRatio = 2.75;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(const MaterialApp(
    home: PaintScreen(meditationId: 1, meditationTitle: 't', sessionTime: 1, drawingIndex: 0, level: DrawingLevel.advanced),
  ));
  await tester.pumpAndSettle();
  return (tester.state<PaintCanvasState>(find.byType(PaintCanvas)), tester.getRect(find.byType(PaintCanvas)));
}

Future<void> _stroke(WidgetTester tester, PaintCanvasState st, Offset from, Offset by, Color colour) async {
  st.brushSettings = BrushSettings.forStyle(BrushStyle.pen).copyWith(size: 20, color: colour);
  await tester.pump();
  await tester.dragFrom(from, by);
  await tester.pump(const Duration(milliseconds: 700));
}

/// A lasso loop round the horizontal red stroke (most of it; only a little
/// of the blue one crossing it).
Future<void> _lassoRed(WidgetTester tester, PaintCanvasState st, Rect r) async {
  st.brushSettings = BrushSettings.forStyle(BrushStyle.select);
  await tester.pump();
  final g = await tester.startGesture(r.center + const Offset(-130, -30));
  for (final d in const [Offset(260, 0), Offset(0, 60), Offset(-260, 0), Offset(0, -60)]) {
    for (var i = 0; i < 6; i++) {
      await g.moveBy(d / 6);
      await tester.pump();
    }
  }
  await g.up();
  await tester.pump();
}

void main() {
  testWidgets('bring forward and send back the lassoed selection; undo and redo', (tester) async {
    final (st, r) = await _open(tester);
    await _stroke(tester, st, r.center - const Offset(110, 0), const Offset(220, 0), const Color(0xFFFF0000)); // red, first
    await _stroke(tester, st, r.center - const Offset(0, 150), const Offset(0, 300), const Color(0xFF0000FF)); // blue, on top
    final cross = Offset(r.width / 2, r.height / 2);
    Future<bool> redOnTop() async => ((await tester.runAsync(() => st.debugColourAt(cross)))!.r > 0.5);
    expect(await redOnTop(), isFalse);
    await _lassoRed(tester, st, r);
    expect(st.debugSelection.paths, 1);

    await tester.tapAt(st.debugLassoAction(LassoAction.forward)!);
    await tester.pump();
    expect(await redOnTop(), isTrue, reason: 'brought forward');
    expect(st.debugSelection.paths, 1, reason: 'still selected');
    await tester.tapAt(st.debugLassoAction(LassoAction.back)!);
    await tester.pump();
    expect(await redOnTop(), isFalse, reason: 'sent back');

    st.undo(); // the send back
    await tester.pump();
    expect(await redOnTop(), isTrue);
    st.undo(); // the bring forward
    await tester.pump();
    expect(await redOnTop(), isFalse);
    st.redo();
    await tester.pump();
    expect(await redOnTop(), isTrue);
    // the strokes themselves are untouched; undoing on removes them in turn
    st.undo();
    st.undo();
    await tester.pump();
    expect(st.snapshot()!.paths, hasLength(1));
  });

  testWidgets('duplicate the lassoed selection: the copy is selected, one undo removes it', (tester) async {
    final (st, r) = await _open(tester);
    await _stroke(tester, st, r.center - const Offset(110, 0), const Offset(220, 0), const Color(0xFFFF0000));
    await _stroke(tester, st, r.center - const Offset(0, 150), const Offset(0, 300), const Color(0xFF0000FF));
    await _lassoRed(tester, st, r);
    final original = st.snapshot()!.paths[0].points.first;
    await tester.tapAt(st.debugLassoAction(LassoAction.duplicate)!);
    await tester.pump();
    final paths = st.snapshot()!.paths;
    expect(paths, hasLength(3));
    expect(paths[2].points.first - original, isNot(Offset.zero)); // set a little apart
    expect(paths[2].settings.color, paths[0].settings.color);
    expect(st.debugSelection.paths, 1);
    // dragging moves the copy, not the original
    final box = st.debugSelectionBox!;
    await tester.dragFrom(st.debugToScreen(box.center), const Offset(0, 120));
    await tester.pumpAndSettle();
    expect(st.snapshot()!.paths[0].points.first, original);
    expect(st.snapshot()!.paths[2].points.first.dy, greaterThan(original.dy + 60));
    st.undo(); // the move
    st.undo(); // the duplicate
    await tester.pump();
    expect(st.snapshot()!.paths, hasLength(2));
  });
}
