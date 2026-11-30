// Drags anywhere on the drawing sheet should produce strokes (nothing may
// block the canvas, e.g. the paper-texture overlay).
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:mindart_flutter/screens/paint_screen.dart';
import 'package:mindart_flutter/widgets/paint_canvas.dart';

void main() {
  testWidgets('drags draw across the sheet', (tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(1080, 2220);
    tester.view.devicePixelRatio = 2.75;
    await tester.pumpWidget(const MaterialApp(
      home: PaintScreen(meditationId: 1, meditationTitle: 't', sessionTime: 1, drawingIndex: 0),
    ));
    await tester.pumpAndSettle();
    final canvas = find.byType(PaintCanvas);
    final r = tester.getRect(canvas);
    final st = tester.state<PaintCanvasState>(canvas);
    for (final fy in [0.1, 0.3, 0.5, 0.7, 0.9]) {
      for (final fx in [0.2, 0.5, 0.8]) {
        final start = Offset(r.left + r.width * fx, r.top + r.height * fy);
        await tester.dragFrom(start, const Offset(40, 25));
        await tester.pump(const Duration(milliseconds: 300));
      }
    }
    expect(st.debugHistoryLength, 15);
  });
}
