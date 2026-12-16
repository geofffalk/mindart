import 'dart:typed_data';
import 'dart:ui' as ui;
// Advanced: layers (visibility, opacity, separate erasing, masks) and the
// lasso (select, move, scale, recolour, delete, undo), saved and reopened.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:mindart_flutter/models/brush_settings.dart';
import 'package:mindart_flutter/models/drawing_level.dart';
import 'package:mindart_flutter/screens/paint_screen.dart';
import 'package:mindart_flutter/services/drawing_store.dart';
import 'package:mindart_flutter/widgets/paint_canvas.dart';
import 'package:mindart_flutter/widgets/basic_colour_sheet.dart';

Future<(PaintCanvasState, Rect)> open(WidgetTester tester, {CanvasSnapshot? initial, Size size = const Size(1080, 2220)}) async {
  SharedPreferences.setMockInitialValues({});
  tester.view.physicalSize = size;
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

Future<Color?> at(WidgetTester tester, PaintCanvasState st, Offset local) =>
    tester.runAsync(() => st.debugColourAt(local)).then((c) => c);

Future<void> stroke(WidgetTester tester, Offset from, Offset by, {double size = 16, Color colour = Colors.black}) async {
  final st = tester.state<PaintCanvasState>(find.byType(PaintCanvas));
  st.brushSettings = BrushSettings.forStyle(BrushStyle.pen).copyWith(size: size, color: colour);
  await tester.pump();
  await tester.dragFrom(from, by);
  await tester.pump(const Duration(milliseconds: 700));
}

void main() {
  testWidgets('layers: new strokes go on the current layer; hiding and fading a layer', (tester) async {
    final (st, r) = await open(tester);
    await stroke(tester, r.center - const Offset(100, 0), const Offset(200, 0));
    st.addLayer();
    await tester.pump();
    expect(st.layers, hasLength(2));
    await stroke(tester, r.center + const Offset(0, -100), const Offset(0, 200));
    final snap = st.snapshot()!;
    expect(snap.paths[0].layer, 0);
    expect(snap.paths[1].layer, st.activeLayer);
    final local = Offset(r.width / 2, r.height / 2 - 60); // on the second (vertical) stroke only
    expect(await at(tester, st, local), isNotNull);
    st.updateLayer(st.activeLayer, visible: false);
    await tester.pump();
    expect(await at(tester, st, local), isNull);
    st.updateLayer(st.activeLayer, visible: true, opacity: 0.5);
    await tester.pump();
    expect(await at(tester, st, local), isNotNull);
  });

  testWidgets('the eraser erases only the current layer', (tester) async {
    final (st, r) = await open(tester);
    await stroke(tester, r.center - const Offset(100, 0), const Offset(200, 0), size: 20);
    st.addLayer();
    st.brushSettings = BrushSettings.forStyle(BrushStyle.eraser).copyWith(size: 60);
    await tester.pump();
    await tester.dragFrom(r.center - const Offset(0, 80), const Offset(0, 160));
    await tester.pump(const Duration(milliseconds: 700));
    expect(await at(tester, st, Offset(r.width / 2, r.height / 2)), isNotNull, reason: 'layer 1 untouched');
  });

  testWidgets('a mask hides part of a layer, and the eraser brings it back', (tester) async {
    final (st, r) = await open(tester);
    await stroke(tester, r.center - const Offset(100, 0), const Offset(200, 0), size: 20);
    final mid = Offset(r.width / 2, r.height / 2);
    st.maskMode = true;
    await stroke(tester, r.center - const Offset(0, 60), const Offset(0, 120), size: 60);
    expect(await at(tester, st, mid), isNull, reason: 'hidden by the mask');
    expect(await at(tester, st, mid - const Offset(80, 0)), isNotNull, reason: 'the rest still shows');
    st.brushSettings = BrushSettings.forStyle(BrushStyle.eraser).copyWith(size: 80);
    await tester.pump();
    await tester.dragFrom(r.center - const Offset(0, 60), const Offset(0, 120));
    await tester.pump(const Duration(milliseconds: 700));
    expect(await at(tester, st, mid), isNotNull, reason: 'brought back');
    expect(st.snapshot()!.paths.where((p) => p.mask), hasLength(2));
  });

  testWidgets('lasso: select a stroke, move it, undo; recolour; delete, undo', (tester) async {
    final (st, r) = await open(tester);
    await stroke(tester, r.center + const Offset(-120, -150), const Offset(80, 0)); // A, top left
    await stroke(tester, r.center + const Offset(40, 150), const Offset(80, 0)); // B, bottom right
    st.brushSettings = BrushSettings.forStyle(BrushStyle.select);
    await tester.pump();
    // a loop around A
    final g = await tester.startGesture(r.center + const Offset(-150, -190));
    for (final d in const [Offset(150, 0), Offset(0, 80), Offset(-150, 0), Offset(0, -80)]) {
      for (var i = 0; i < 5; i++) {
        await g.moveBy(d / 5);
        await tester.pump();
      }
    }
    await g.up();
    await tester.pump();
    expect(st.debugSelection.paths, 1);
    final aBefore = st.snapshot()!.paths[0].points.first;
    // drag it down
    await tester.dragFrom(r.center + const Offset(-80, -150), const Offset(0, 100));
    await tester.pumpAndSettle();
    final aMoved = st.snapshot()!.paths[0].points.first;
    expect(aMoved.dy - aBefore.dy, greaterThan(40));
    st.undo();
    await tester.pump();
    expect(st.snapshot()!.paths[0].points.first, aBefore);
    // select again and recolour, then delete
    final g2 = await tester.startGesture(r.center + const Offset(-150, -190));
    for (final d in const [Offset(150, 0), Offset(0, 80), Offset(-150, 0), Offset(0, -80)]) {
      for (var i = 0; i < 5; i++) {
        await g2.moveBy(d / 5);
        await tester.pump();
      }
    }
    await g2.up();
    await tester.pump();
    // Recolour asks which colour: the grid's Red
    await tester.tapAt(st.debugLassoAction(LassoAction.recolour)!);
    await tester.pumpAndSettle();
    final red = kBasicColours[6].$1;
    await tester.tap(find.byWidgetPredicate((w) =>
        w is Container && w.decoration is BoxDecoration && (w.decoration as BoxDecoration).color == red).first);
    await tester.pumpAndSettle();
    expect(st.snapshot()!.paths[0].settings.color, kBasicColours[6].$1);
    expect(st.snapshot()!.paths[1].settings.color, Colors.black, reason: 'B not selected');
    await tester.tapAt(st.debugLassoAction(LassoAction.delete)!);
    await tester.pump();
    expect(st.snapshot()!.paths[0].isEmpty, isTrue);
    st.undo();
    await tester.pump();
    expect(st.snapshot()!.paths[0].isEmpty, isFalse);
  });

  testWidgets('layers and masks are saved and reopened', (tester) async {
    final tmp = (await tester.runAsync(() => Directory.systemTemp.createTemp('layers')))!;
    addTearDown(() => tmp.deleteSync(recursive: true));
    final store = DrawingStore(base: () async => tmp);
    var (st, r) = await open(tester);
    await stroke(tester, r.center - const Offset(100, 0), const Offset(200, 0));
    st.addLayer();
    st.updateLayer(st.activeLayer, name: 'Sky', opacity: 0.6);
    st.maskMode = true;
    await stroke(tester, r.center - const Offset(0, 60), const Offset(0, 120), size: 40);
    final snap = st.snapshot()!;
    await tester.runAsync(() => store.save('d', snap));
    final loaded = (await tester.runAsync(() => store.load('d')))!;
    expect(loaded.layers!.map((l) => l.name), ['Layer 1', 'Sky']);
    expect(loaded.layers!.last.opacity, closeTo(0.6, 0.001));
    expect(loaded.paths.last.mask, isTrue);
    expect(loaded.paths.last.layer, loaded.layers!.last.id);
    (st, r) = await open(tester, initial: loaded);
    expect(st.layers, hasLength(2));
  });

  testWidgets('Advanced: More opens Select, Layers, Paper and Eyes closed; the Layers panel fits a small phone',
      (tester) async {
    await open(tester, size: const Size(360 * 2.75, 640 * 2.75));
    expect(find.text('Select'), findsNothing, reason: 'folded away until More is tapped');
    await tester.tap(find.byTooltip('More'));
    await tester.pumpAndSettle();
    for (final item in ['Select', 'Layers', 'Paper', 'Eyes closed']) {
      expect(find.text(item), findsOneWidget, reason: item);
    }
    // a tap anywhere else closes it again
    final sheet = tester.getRect(find.byType(PaintCanvas));
    await tester.tapAt(sheet.bottomLeft + const Offset(40, -40));
    await tester.pumpAndSettle();
    expect(find.text('Layers'), findsNothing, reason: 'closed by a tap elsewhere');
    await tester.tap(find.byTooltip('More'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Layers'));
    await tester.pumpAndSettle();
    expect(find.text('New layer'), findsOneWidget);
    await tester.tap(find.text('New layer'));
    await tester.pumpAndSettle();
    expect(find.text('Layer 2'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Standard has no Select or Layers', (tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(1080, 2220);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const MaterialApp(
      home: PaintScreen(meditationId: 1, meditationTitle: 't', sessionTime: 1, drawingIndex: 0, level: DrawingLevel.standard),
    ));
    await tester.pumpAndSettle();
    expect(find.byTooltip('More'), findsNothing);
    expect(find.text('Select'), findsNothing);
    expect(find.text('Layers'), findsNothing);
  });

  testWidgets('a mask drawn with the brush nib hides completely', (tester) async {
    final (st, r) = await open(tester);
    await stroke(tester, r.center - const Offset(100, 0), const Offset(200, 0), size: 20);
    st.maskMode = true;
    st.brushSettings = BrushSettings.forStyle(BrushStyle.pen).copyWith(size: 60, nib: BrushNib.brush);
    await tester.pump();
    await tester.dragFrom(r.center - const Offset(0, 60), const Offset(0, 120));
    await tester.pump(const Duration(milliseconds: 700));
    expect(await at(tester, st, Offset(r.width / 2, r.height / 2)), isNull);
  });

  testWidgets('Layers panel: Add mask, the mask picture, Delete mask (undoable)', (tester) async {
    final (st, r) = await open(tester);
    await stroke(tester, r.center - const Offset(100, 0), const Offset(200, 0), size: 20);
    await tester.tap(find.byTooltip('More'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Layers'));
    await tester.pumpAndSettle();
    expect(find.text('Add mask'), findsOneWidget);
    expect(find.bySemanticsLabel('Layer 1 mask: edit it'), findsNothing);
    await tester.tap(find.text('Add mask'));
    await tester.pumpAndSettle();
    expect(st.maskMode, isTrue);
    expect(find.text('Editing its mask'), findsOneWidget);
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    // mask out the middle
    st.brushSettings = BrushSettings.forStyle(BrushStyle.pen).copyWith(size: 60);
    await tester.pump();
    await tester.dragFrom(r.center - const Offset(0, 60), const Offset(0, 120));
    await tester.pump(const Duration(milliseconds: 700));
    expect(find.text('Editing mask'), findsOneWidget); // the label on the canvas
    await tester.tap(find.byTooltip('More'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Layers'));
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('Layer 1 mask: edit it'), findsOneWidget);
    await tester.tap(find.text('Stop editing mask'));
    await tester.pumpAndSettle();
    expect(find.text('Has a mask'), findsOneWidget);
    await tester.tap(find.text('Delete mask'));
    await tester.pumpAndSettle();
    expect(st.hasMask(st.activeLayer), isFalse);
    expect(find.text('Add mask'), findsOneWidget);
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    expect(await at(tester, st, Offset(r.width / 2, r.height / 2)), isNotNull, reason: 'shows again');
    st.undo();
    await tester.pump();
    expect(st.hasMask(st.activeLayer), isTrue);
  });

  testWidgets('lasso Recolour repaints a fill too', (tester) async {
    final (st, r) = await open(tester);
    // a closed box in the middle, then fill inside it
    final box = await tester.startGesture(r.center + const Offset(-60, -60));
    for (final d in const [Offset(120, 0), Offset(0, 120), Offset(-120, 0), Offset(0, -124)]) {
      for (var i = 0; i < 6; i++) {
        await box.moveBy(d / 6);
        await tester.pump(const Duration(milliseconds: 16));
      }
    }
    await box.up();
    await tester.pump(const Duration(milliseconds: 700));
    st.brushSettings = BrushSettings.forStyle(BrushStyle.fill).copyWith(color: const Color(0xFF2050C0));
    await tester.pump();
    await tester.runAsync(() async {
      await tester.tapAt(r.center);
      await Future<void>.delayed(const Duration(milliseconds: 1500));
    });
    await tester.pumpAndSettle();
    expect((await at(tester, st, Offset(r.width / 2, r.height / 2)))!.b, greaterThan(0.5));
    // lasso round the middle (the fill's centre)
    st.brushSettings = BrushSettings.forStyle(BrushStyle.select);
    await tester.pump();
    final g = await tester.startGesture(r.center + const Offset(-100, -100));
    for (final d in const [Offset(200, 0), Offset(0, 200), Offset(-200, 0), Offset(0, -200)]) {
      for (var i = 0; i < 5; i++) {
        await g.moveBy(d / 5);
        await tester.pump();
      }
    }
    await g.up();
    await tester.pump();
    expect(st.debugSelection.fills, 1);
    expect(st.debugSelection.paths, 1); // the box
    await tester.tapAt(st.debugLassoAction(LassoAction.recolour)!);
    await tester.pumpAndSettle();
    final red = kBasicColours[6].$1;
    await tester.tap(find.byWidgetPredicate((w) =>
        w is Container && w.decoration is BoxDecoration && (w.decoration as BoxDecoration).color == red).first);
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
    await tester.pumpAndSettle();
    final c = (await at(tester, st, Offset(r.width / 2, r.height / 2)))!;
    expect(c.r, greaterThan(0.7));
    expect(c.b, lessThan(0.4));
  });

  testWidgets('Crop: chosen from More, kept, saved cropped, and removable', (tester) async {
    final (st, r) = await open(tester);
    await stroke(tester, r.center - const Offset(150, 100), const Offset(300, 200), size: 20);
    final before = await tester.runAsync(() => st.export());
    await tester.tap(find.byTooltip('More'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Crop'));
    await tester.pumpAndSettle();
    expect(st.cropping, isTrue);
    expect(find.text('Done'), findsOneWidget);
    // drag the frame's right edge well in
    final frameWidth = st.debugCropDraft!.width;
    final frame = Rect.fromPoints(st.debugToScreen(st.debugCropDraft!.topLeft), st.debugToScreen(st.debugCropDraft!.bottomRight));
    await tester.dragFrom(Offset(frame.right - 4, frame.center.dy), const Offset(-150, 0));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    expect(st.cropping, isFalse);
    expect(st.crop, isNotNull);
    expect(st.snapshot()!.crop, st.crop, reason: 'kept with the drawing');
    expect(st.crop!.width, lessThan(frameWidth - 40), reason: 'the edge dragged in');
    final after = await tester.runAsync(() => st.export());
    Future<Size> sizeOf(Uint8List png) async {
      final codec = await ui.instantiateImageCodec(png);
      final f = await codec.getNextFrame();
      return Size(f.image.width.toDouble(), f.image.height.toDouble());
    }
    final a = await tester.runAsync(() => sizeOf(after!));
    expect(a!.width / a.height, closeTo(st.crop!.width / st.crop!.height, 0.02), reason: 'saved as the crop');
    expect(before, isNotNull);
    // and removed again
    await tester.tap(find.byTooltip('More'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Crop'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Remove crop'));
    await tester.pumpAndSettle();
    expect(st.crop, isNull);
  });
}
