// The expressive brushes: each one marks the sheet; spray dots are the same
// every time the drawing is drawn; marker ink is see-through; the brush
// grid shows all of them.
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:mindart_flutter/models/brush_settings.dart';
import 'package:mindart_flutter/screens/paint_screen.dart';
import 'package:mindart_flutter/widgets/paint_canvas.dart';

Future<(PaintCanvasState, Rect)> _open(WidgetTester tester) async {
  SharedPreferences.setMockInitialValues({});
  tester.view.physicalSize = const Size(1080, 2220);
  tester.view.devicePixelRatio = 2.75;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(const MaterialApp(
    home: PaintScreen(meditationId: 1, meditationTitle: 't', sessionTime: 1, drawingIndex: 0),
  ));
  await tester.pumpAndSettle();
  return (tester.state<PaintCanvasState>(find.byType(PaintCanvas)), tester.getRect(find.byType(PaintCanvas)));
}

Future<Uint8List> _pixels(WidgetTester tester, PaintCanvasState st) async {
  final png = (await tester.runAsync(() => st.export()))!;
  final codec = (await tester.runAsync(() => ui.instantiateImageCodec(png)))!;
  final img = (await tester.runAsync(() => codec.getNextFrame()))!.image;
  return (await tester.runAsync(() => img.toByteData(format: ui.ImageByteFormat.rawRgba)))!.buffer.asUint8List();
}

void main() {
  const expressive = [BrushNib.marker, BrushNib.spray, BrushNib.charcoal, BrushNib.watercolour, BrushNib.oil];

  for (final nib in expressive) {
    testWidgets('${nib.displayName} marks the sheet where it is drawn', (tester) async {
      final (st, r) = await _open(tester);
      st.brushSettings = BrushSettings.forStyle(BrushStyle.pen)
          .copyWith(nib: nib, size: 12, color: const Color(0xFF2050C0));
      await tester.pump();
      await tester.dragFrom(r.center - const Offset(100, 0), const Offset(200, 0));
      await tester.pump(const Duration(milliseconds: 700));
      expect(st.snapshot()!.paths.single.settings.nib, nib);
      // (a spray is dots: look a little around the line's middle)
      Color? c;
      for (var dx = -6.0; dx <= 6 && c == null; dx += 2) {
        for (var dy = -6.0; dy <= 6 && c == null; dy += 2) {
          c = await tester.runAsync<Color?>(() => st.debugColourAt(Offset(r.width / 2 + dx, r.height / 2 + dy)));
        }
      }
      expect(c, isNotNull, reason: 'something drawn on the line');
      expect(c!.b, greaterThan(c.r), reason: 'in its colour');
      expect(await tester.runAsync(() => st.debugColourAt(Offset(r.width / 2, r.height / 2 - 120))), isNull,
          reason: 'nothing far off the line');
    });
  }

  testWidgets('spray dots come out the same every time it is drawn', (tester) async {
    final (st, r) = await _open(tester);
    st.brushSettings = BrushSettings.forStyle(BrushStyle.pen).copyWith(nib: BrushNib.spray, size: 14);
    await tester.pump();
    await tester.dragFrom(r.center - const Offset(80, 0), const Offset(160, 30));
    await tester.pump(const Duration(milliseconds: 700));
    expect(await _pixels(tester, st), await _pixels(tester, st));
  });

  testWidgets('marker ink is see-through', (tester) async {
    final (st, r) = await _open(tester);
    st.brushSettings = BrushSettings.forStyle(BrushStyle.pen).copyWith(nib: BrushNib.marker, size: 12);
    await tester.pump();
    await tester.dragFrom(r.center - const Offset(100, 0), const Offset(200, 0));
    await tester.pump(const Duration(milliseconds: 700));
    // the strongest the ink gets anywhere (the exported picture keeps alpha)
    final px = await _pixels(tester, st);
    var most = 0;
    for (var i = 3; i < px.length; i += 4) {
      if (px[i] > most) most = px[i];
    }
    expect(most, lessThan(0.8 * 255));
    expect(most, greaterThan(0.3 * 255));
  });

  testWidgets('the pen panel offers every brush', (tester) async {
    await _open(tester);
    await tester.tap(find.byTooltip('Pen colour'));
    await tester.pumpAndSettle();
    for (final nib in BrushNib.values) {
      expect(find.text(nib.displayName), findsWidgets, reason: nib.displayName);
    }
    await tester.ensureVisible(find.text('Watercolour'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Watercolour'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    final st = tester.state<PaintCanvasState>(find.byType(PaintCanvas));
    expect(st.brushSettings.nib, BrushNib.watercolour);
  });
}
