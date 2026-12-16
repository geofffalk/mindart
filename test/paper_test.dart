// Paper and grounds: chosen per drawing from the Paper button; the paper's
// colour is under the drawing (and in what's saved), its grain over the
// paint; kept with the drawing.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:mindart_flutter/config/flavor.dart';
import 'package:mindart_flutter/models/brush_settings.dart';
import 'package:mindart_flutter/models/paper.dart';
import 'package:mindart_flutter/screens/paint_screen.dart';
import 'package:mindart_flutter/services/drawing_store.dart';
import 'package:mindart_flutter/widgets/paint_canvas.dart';

Future<(PaintCanvasState, Rect)> _open(WidgetTester tester) async {
  SharedPreferences.setMockInitialValues({});
  tester.view.physicalSize = const Size(1080, 2220);
  tester.view.devicePixelRatio = 2.75;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(const MaterialApp(
    home: PaintScreen(meditationId: 1, meditationTitle: 't', sessionTime: 1, drawingIndex: 0),
  ));
  await tester.runAsync(PaperGround.ensureTiles);
  await tester.pumpAndSettle();
  return (tester.state<PaintCanvasState>(find.byType(PaintCanvas)), tester.getRect(find.byType(PaintCanvas)));
}

Future<(int, int, List<int>)> _exported(WidgetTester tester, PaintCanvasState st) async {
  final png = (await tester.runAsync(() => st.export()))!;
  final codec = (await tester.runAsync(() => ui.instantiateImageCodec(png)))!;
  final img = (await tester.runAsync(() => codec.getNextFrame()))!.image;
  final d = (await tester.runAsync(() => img.toByteData(format: ui.ImageByteFormat.rawRgba)))!;
  return (img.width, img.height, d.buffer.asUint8List().toList());
}

void main() {
  testWidgets('the Paper button offers the papers; the choice goes under the drawing and is saved', (tester) async {
    final (st, r) = await _open(tester);
    await tester.dragFrom(r.center - const Offset(80, 0), const Offset(160, 0));
    await tester.pump(const Duration(milliseconds: 700));
    expect(st.ground, PaperGround.plain);

    await tester.tap(find.byTooltip('Paper'));
    await tester.pumpAndSettle();
    for (final g in PaperGround.values) {
      expect(find.text(g.displayName), findsOneWidget);
    }
    await tester.tap(find.text('Kraft'));
    await tester.pumpAndSettle();
    expect(st.ground, PaperGround.kraft);
    expect(st.snapshot()!.ground, PaperGround.kraft);

    // the saved picture has the paper under it (a corner, away from the line)
    final (w, _, px) = await _exported(tester, st);
    final kraft = PaperGround.kraft.colour!;
    expect(px[3], 255, reason: 'opaque paper');
    expect((px[0] - (kraft.r * 255)).abs(), lessThan(40));
    expect(w, greaterThan(0));

    // kept with the drawing
    final tmp = (await tester.runAsync(() => Directory.systemTemp.createTemp('paper')))!;
    addTearDown(() => tmp.deleteSync(recursive: true));
    final store = DrawingStore(base: () async => tmp);
    await tester.runAsync(() => store.save('d', st.snapshot()!));
    expect((await tester.runAsync(() => store.load('d')))!.ground, PaperGround.kraft);
  });

  testWidgets('plain paper saves no paper (as before)', (tester) async {
    final (st, r) = await _open(tester);
    await tester.dragFrom(r.center - const Offset(80, 0), const Offset(160, 0));
    await tester.pump(const Duration(milliseconds: 700));
    final (_, _, px) = await _exported(tester, st);
    expect(px[3], 0, reason: 'the corner is see-through');
  });

  testWidgets("a textured paper's grain shows in the paint", (tester) async {
    final (st, r) = await _open(tester);
    st.brushSettings = BrushSettings.forStyle(BrushStyle.pen).copyWith(size: 40, color: const Color(0xFF3060E0));
    await tester.pump();
    await tester.dragFrom(r.center - const Offset(120, 0), const Offset(240, 0));
    await tester.pump(const Duration(milliseconds: 700));
    st.ground = PaperGround.watercolour;
    await tester.pump();
    // along the middle of the stroke: not one flat colour any more
    final seen = <int>{};
    for (var x = -60.0; x <= 60; x += 6) {
      final c = await tester.runAsync(() => st.debugColourAt(Offset(r.width / 2 + x, r.height / 2)));
      if (c != null) seen.add((c.b * 255).round());
    }
    expect(seen.length, greaterThan(2));
  });

  testWidgets('Inner Lands, Standard: the paper in the top bar, no Eyes closed', (tester) async {
    Flavor.debugOverride = AppFlavor.innerlands;
    addTearDown(() => Flavor.debugOverride = null);
    await _open(tester);
    expect(find.byKey(const ValueKey('paper-top')), findsOneWidget);
    expect(find.descendant(of: find.byType(AppBar), matching: find.byKey(const ValueKey('paper-top'))), findsOneWidget);
    expect(find.text('Eyes closed'), findsNothing);
    await tester.tap(find.byKey(const ValueKey('paper-top')));
    await tester.pumpAndSettle();
    expect(find.text('Watercolour paper'), findsOneWidget);
  });
}
