// Advanced: a layer's blend mode changes how it combines with what's beneath
// it, and is kept with the drawing.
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

void main() {
  testWidgets('a Multiply layer darkens what it crosses; Screen lightens; kept when saved', (tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(1080, 2220);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const MaterialApp(
      home: PaintScreen(
          meditationId: 1, meditationTitle: 't', sessionTime: 1, drawingIndex: 0, level: DrawingLevel.advanced),
    ));
    await tester.pumpAndSettle();
    final st = tester.state<PaintCanvasState>(find.byType(PaintCanvas));
    final r = tester.getRect(find.byType(PaintCanvas));
    Future<void> stroke(Offset from, Offset by, Color c) async {
      st.brushSettings = BrushSettings.forStyle(BrushStyle.pen).copyWith(size: 30, color: c);
      await tester.pump();
      await tester.dragFrom(from, by);
      await tester.pump(const Duration(milliseconds: 700));
    }

    await stroke(r.center - const Offset(100, 0), const Offset(200, 0), const Color(0xFFFFD000)); // yellow, below
    st.addLayer();
    await tester.pump();
    await stroke(r.center - const Offset(0, 100), const Offset(0, 200), const Color(0xFF00A0FF)); // blue, above
    final cross = Offset(r.width / 2, r.height / 2);
    final normal = (await tester.runAsync(() => st.debugColourAt(cross)))!;
    expect(normal.b, greaterThan(0.9), reason: 'normally the blue lies over the yellow');

    st.updateLayer(st.activeLayer, blend: LayerBlend.multiply);
    await tester.pump();
    final multiplied = (await tester.runAsync(() => st.debugColourAt(cross)))!;
    // yellow x blue: green-ish and darker than either
    expect(multiplied.b, lessThan(0.2));
    expect(multiplied.g, greaterThan(0.4));

    st.updateLayer(st.activeLayer, blend: LayerBlend.screen);
    await tester.pump();
    final screened = (await tester.runAsync(() => st.debugColourAt(cross)))!;
    expect(screened.r + screened.g + screened.b, greaterThan(normal.r + normal.g + normal.b));

    final tmp = (await tester.runAsync(() => Directory.systemTemp.createTemp('blend')))!;
    addTearDown(() => tmp.deleteSync(recursive: true));
    final store = DrawingStore(base: () async => tmp);
    await tester.runAsync(() => store.save('d', st.snapshot()!));
    final back = (await tester.runAsync(() => store.load('d')))!;
    expect(back.layers!.last.blend, LayerBlend.screen);
    expect(back.layers!.first.blend, LayerBlend.normal);
  });
}
