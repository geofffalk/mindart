import 'dart:ui' as ui;
// Drags anywhere on the drawing sheet should produce strokes (nothing may
// block the canvas, e.g. the paper-texture overlay).
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:mindart_flutter/screens/paint_screen.dart';
import 'package:mindart_flutter/widgets/paint_canvas.dart';
import 'package:mindart_flutter/widgets/hsl_color_picker.dart';
import 'package:mindart_flutter/models/brush_settings.dart';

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

  Future<(PaintCanvasState, Rect)> openCanvas(WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(1080, 2220);
    tester.view.devicePixelRatio = 2.75;
    await tester.pumpWidget(const MaterialApp(
      home: PaintScreen(meditationId: 1, meditationTitle: 't', sessionTime: 1, drawingIndex: 0),
    ));
    await tester.pumpAndSettle();
    final canvas = find.byType(PaintCanvas);
    return (tester.state<PaintCanvasState>(canvas), tester.getRect(canvas));
  }

  testWidgets('a tap draws a dot', (tester) async {
    final (st, r) = await openCanvas(tester);
    await tester.tapAt(r.center);
    await tester.pump(const Duration(milliseconds: 700)); // past the double-tap window
    expect(st.debugHistoryLength, 1);
  });

  testWidgets('a double-tap leaves no dots, and keeps earlier strokes', (tester) async {
    final (st, r) = await openCanvas(tester);
    await tester.dragFrom(r.center, const Offset(60, 40));
    await tester.pump(const Duration(milliseconds: 700));
    expect(st.debugHistoryLength, 1);
    await tester.tapAt(r.center + const Offset(0, 200));
    await tester.pump(const Duration(milliseconds: 80));
    await tester.tapAt(r.center + const Offset(0, 200));
    await tester.pump(const Duration(milliseconds: 700));
    expect(st.debugHistoryLength, 1);
  });

  testWidgets('a stroke starts exactly where the finger lands', (tester) async {
    final (st, r) = await openCanvas(tester);
    final start = r.center;
    final g = await tester.startGesture(start);
    await g.moveBy(const Offset(4, 0)); // well inside the old 18 px slop
    await g.moveBy(const Offset(4, 0));
    await g.up();
    await tester.pump(const Duration(milliseconds: 700));
    expect(st.debugHistoryLength, 1);
  });

  testWidgets('rotating rescales the drawing to fit, and back restores it', (tester) async {
    final (st, r) = await openCanvas(tester);
    final g = await tester.startGesture(r.center + const Offset(-80, -200));
    for (var i = 0; i < 20; i++) {
      await g.moveBy(const Offset(8, 20));
    }
    await g.up();
    await tester.pump(const Duration(milliseconds: 700));
    final portrait = st.debugScreenBounds!;

    for (var round = 0; round < 2; round++) {
      tester.view.physicalSize = const Size(2220, 1080); // landscape
      await tester.pumpAndSettle();
      final land = st.debugScreenBounds!;
      final canvas = Offset.zero & st.debugCanvasSize!;
      expect(canvas.width > canvas.height, isTrue);
      // the whole drawing is visible, shrunk to fit the shorter canvas
      expect(canvas.inflate(1).contains(land.topLeft) && canvas.inflate(1).contains(land.bottomRight), isTrue);
      expect(land.height, lessThan(portrait.height));

      tester.view.physicalSize = const Size(1080, 2220); // portrait again
      await tester.pumpAndSettle();
      final back = st.debugScreenBounds!;
      expect((back.left - portrait.left).abs(), lessThan(0.5));
      expect((back.top - portrait.top).abs(), lessThan(0.5));
      expect((back.width - portrait.width).abs(), lessThan(0.5));
      expect((back.height - portrait.height).abs(), lessThan(0.5));
    }
    expect(st.debugHistoryLength, 1);
  });

  testWidgets('clearing after a rotation starts afresh at full size', (tester) async {
    final (st, r) = await openCanvas(tester);
    await tester.dragFrom(r.center, const Offset(60, 120));
    await tester.pump(const Duration(milliseconds: 700));
    tester.view.physicalSize = const Size(2220, 1080);
    await tester.pumpAndSettle();
    expect(st.debugScale, lessThan(1.0)); // the portrait drawing is shrunk to fit
    st.clear();
    await tester.pump();
    expect(st.debugScale, 1.0);
    // and undoing back to nothing does the same
    final c = Offset.zero & st.debugCanvasSize!;
    await tester.dragFrom(tester.getRect(find.byType(PaintCanvas)).center, const Offset(80, 40));
    await tester.pump(const Duration(milliseconds: 700));
    tester.view.physicalSize = const Size(1080, 2220);
    await tester.pumpAndSettle();
    expect(st.debugScale, lessThan(1.0));
    st.undo();
    await tester.pump();
    expect(st.debugScale, 1.0);
    expect(c.isEmpty, isFalse);
  });

  testWidgets('tap a tool again for its own panel: pen has thickness, fill does not', (tester) async {
    await openCanvas(tester);
    final pen = find.byTooltip('Pen');
    final fill = find.byTooltip('Fill');
    expect(pen, findsOneWidget);
    expect(fill, findsOneWidget);
    expect(find.byIcon(Icons.palette), findsNothing); // no separate palette button

    await tester.tap(pen); // already selected: opens the pen panel
    await tester.pumpAndSettle();
    // the pen's panel starts with its nib choice
    expect(find.descendant(of: find.byType(HSLColorPicker), matching: find.text('Pencil')), findsOneWidget);
    expect(find.descendant(of: find.byType(HSLColorPicker), matching: find.text('Brush')), findsOneWidget);
    expect(find.descendant(of: find.byType(HSLColorPicker), matching: find.text('Thickness')), findsOneWidget);
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();

    await tester.tap(fill); // first tap only selects
    await tester.pumpAndSettle();
    expect(find.text('Fill'), findsNothing);
    await tester.tap(fill); // second tap opens the fill panel
    await tester.pumpAndSettle();
    expect(find.text('Fill'), findsOneWidget);
    expect(find.descendant(of: find.byType(HSLColorPicker), matching: find.text('Thickness')), findsNothing);
    expect(find.descendant(of: find.byType(HSLColorPicker), matching: find.text('Brush')), findsNothing);
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();

    // the swatch half opens the panel straight away, even for an unselected tool
    await tester.tap(find.byTooltip('Pen colour'));
    await tester.pumpAndSettle();
    expect(find.text('Pen'), findsOneWidget);
  });

  testWidgets('rotating and filling repeatedly does not shrink the drawing', (tester) async {
    final (st, r) = await openCanvas(tester);
    await tester.dragFrom(r.center, const Offset(60, 120));
    await tester.pump(const Duration(milliseconds: 700));
    // fill tool, then fill the background (edge to edge) in each orientation
    final fill = find.byTooltip('Fill');
    await tester.tap(fill);
    await tester.pump(const Duration(milliseconds: 400));
    final scales = <double>[];
    for (var round = 0; round < 6; round++) {
      tester.view.physicalSize = const Size(2220, 1080);
      await tester.pumpAndSettle();
      final c1 = tester.getRect(find.byType(PaintCanvas));
      await tester.runAsync(() async {
        await tester.tapAt(c1.topLeft + const Offset(12, 12));
        await Future<void>.delayed(const Duration(milliseconds: 300));
      });
      await tester.pumpAndSettle();
      tester.view.physicalSize = const Size(1080, 2220);
      await tester.pumpAndSettle();
      final c2 = tester.getRect(find.byType(PaintCanvas));
      await tester.runAsync(() async {
        await tester.tapAt(c2.topLeft + const Offset(12, 12));
        await Future<void>.delayed(const Duration(milliseconds: 300));
      });
      await tester.pumpAndSettle();
      scales.add(st.debugScale);
    }
    // back in portrait, where it was started, the drawing is full size each time
    for (final sc in scales) {
      expect(sc, closeTo(1.0, 1e-6));
    }
  });

  testWidgets('pinch zooms out for more paper; strokes there are kept; double-tap refits', (tester) async {
    final (st, r) = await openCanvas(tester);
    // pinch in: two fingers moving together
    final a = await tester.startGesture(r.center + const Offset(-120, 0));
    final b = await tester.startGesture(r.center + const Offset(120, 0));
    for (var i = 0; i < 10; i++) {
      await a.moveBy(const Offset(9, 0));
      await b.moveBy(const Offset(-9, 0));
      await tester.pump();
    }
    await a.up();
    await b.up();
    await tester.pump(const Duration(milliseconds: 300));
    expect(st.debugScale, lessThan(0.5));
    expect(st.debugHistoryLength, 0); // a pinch draws nothing

    // draw near the screen edge: now well outside the original sheet
    await tester.dragFrom(r.topLeft + const Offset(10, 10), const Offset(30, 30));
    await tester.pump(const Duration(milliseconds: 700));
    expect(st.debugHistoryLength, 1);

    // double-tap: refits so everything drawn is in view
    final c = tester.getRect(find.byType(PaintCanvas)).center;
    await tester.tapAt(c);
    await tester.pump(const Duration(milliseconds: 80));
    await tester.tapAt(c);
    await tester.pump(const Duration(milliseconds: 700));
    final shown = st.debugScreenBounds!;
    final canvas = Offset.zero & st.debugCanvasSize!;
    expect(canvas.inflate(1).contains(shown.topLeft) && canvas.inflate(1).contains(shown.bottomRight), isTrue);
  });

  testWidgets('saving includes parts of the drawing that are off screen', (tester) async {
    final (st, r) = await openCanvas(tester);
    await tester.dragFrom(r.topLeft + const Offset(20, 70), const Offset(40, 40)); // top left
    await tester.pump(const Duration(milliseconds: 700));
    await tester.dragFrom(r.bottomRight - const Offset(60, 60), const Offset(40, 40)); // bottom right
    await tester.pump(const Duration(milliseconds: 700));
    // zoom in on the middle: both strokes now off screen
    final a = await tester.startGesture(r.center + const Offset(-20, 0));
    final b = await tester.startGesture(r.center + const Offset(20, 0));
    for (var i = 0; i < 10; i++) {
      await a.moveBy(const Offset(-15, 0));
      await b.moveBy(const Offset(15, 0));
      await tester.pump();
    }
    await a.up();
    await b.up();
    await tester.pump(const Duration(milliseconds: 300));
    expect(st.debugScale, greaterThan(3));
    final png = await tester.runAsync(() => st.export());
    expect(png, isNotNull);
    final codec = await tester.runAsync(() => ui.instantiateImageCodec(png!));
    final frame = await tester.runAsync(() => codec!.getNextFrame());
    // the image spans both strokes, i.e. most of the original sheet
    expect(frame!.image.width, greaterThan(r.width * 1.5));
    expect(frame.image.height, greaterThan(r.height * 1.5));
  });

  testWidgets('draw, zoom in, fill, zoom out: strokes off screen during the fill are kept', (tester) async {
    final (st, r) = await openCanvas(tester);
    await tester.dragFrom(r.topLeft + const Offset(20, 70), const Offset(40, 40)); // top left
    await tester.pump(const Duration(milliseconds: 700));
    await tester.dragFrom(r.bottomRight - const Offset(60, 60), const Offset(40, 40)); // bottom right
    await tester.pump(const Duration(milliseconds: 700));
    // zoom in on the middle: both strokes now off screen
    final a = await tester.startGesture(r.center + const Offset(-20, 0));
    final b = await tester.startGesture(r.center + const Offset(20, 0));
    for (var i = 0; i < 10; i++) {
      await a.moveBy(const Offset(-15, 0));
      await b.moveBy(const Offset(15, 0));
      await tester.pump();
    }
    await a.up();
    await b.up();
    await tester.pump(const Duration(milliseconds: 300));
    expect(st.debugScale, greaterThan(3));
    // fill the (empty) middle while zoomed in
    await tester.tap(find.byTooltip('Fill'));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.runAsync(() async {
      await tester.tapAt(tester.getRect(find.byType(PaintCanvas)).center);
      await Future<void>.delayed(const Duration(milliseconds: 500));
    });
    await tester.pumpAndSettle();
    // zoom back out (double-tap refits), then save
    final c = tester.getRect(find.byType(PaintCanvas)).center;
    await tester.tapAt(c);
    await tester.pump(const Duration(milliseconds: 80));
    await tester.tapAt(c);
    await tester.pump(const Duration(milliseconds: 700));
    final png = await tester.runAsync(() => st.export());
    final codec = await tester.runAsync(() => ui.instantiateImageCodec(png!));
    final img = (await tester.runAsync(() => codec!.getNextFrame()))!.image;
    final data = (await tester.runAsync(() => img.toByteData(format: ui.ImageByteFormat.rawRgba)))!;
    bool inked(double fx0, double fy0, double fx1, double fy1) {
      for (var y = (img.height * fy0).floor(); y < img.height * fy1; y++) {
        for (var x = (img.width * fx0).floor(); x < img.width * fx1; x++) {
          if (data.getUint8((y * img.width + x) * 4 + 3) > 0) return true;
        }
      }
      return false;
    }
    // both corner strokes are still in the drawing
    expect(inked(0, 0, 0.15, 0.15), isTrue, reason: 'top-left stroke lost');
    expect(inked(0.85, 0.85, 1, 1), isTrue, reason: 'bottom-right stroke lost');
  });

  testWidgets('a fill made while zoomed in covers the whole sheet, not just the screen', (tester) async {
    final (st, r) = await openCanvas(tester);
    await tester.dragFrom(r.topLeft + const Offset(20, 70), const Offset(40, 0)); // something drawn
    await tester.pump(const Duration(milliseconds: 700));
    final a = await tester.startGesture(r.center + const Offset(-20, 0));
    final b = await tester.startGesture(r.center + const Offset(20, 0));
    for (var i = 0; i < 10; i++) {
      await a.moveBy(const Offset(-15, 0));
      await b.moveBy(const Offset(15, 0));
      await tester.pump();
    }
    await a.up();
    await b.up();
    await tester.pump(const Duration(milliseconds: 300));
    expect(st.debugScale, greaterThan(3));
    await tester.tap(find.byTooltip('Fill'));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.runAsync(() async {
      await tester.tapAt(tester.getRect(find.byType(PaintCanvas)).center);
      await Future<void>.delayed(const Duration(milliseconds: 2000)); // (slower under a full test run)
    });
    await tester.pumpAndSettle();
    // zoom back out (double-tap refits): the sheet's far corners are filled
    final c = tester.getRect(find.byType(PaintCanvas)).center;
    await tester.tapAt(c);
    await tester.pump(const Duration(milliseconds: 80));
    await tester.tapAt(c);
    await tester.pump(const Duration(milliseconds: 700));
    final size = tester.getSize(find.byType(PaintCanvas));
    for (final p in [Offset(size.width - 6, size.height - 6), Offset(6, size.height - 6), Offset(size.width - 6, 6)]) {
      expect(await tester.runAsync(() => st.debugColourAt(p)), isNotNull, reason: 'not filled at $p');
    }
  });

  testWidgets('zoomed in, a fill still stops at lines that are off screen', (tester) async {
    final (st, r) = await openCanvas(tester);
    // a closed box in the bottom-left corner: off screen once zoomed in
    final box = Offset(r.left + 30, r.bottom - 160);
    final g = await tester.startGesture(box);
    for (final step in const [Offset(120, 0), Offset(0, 120), Offset(-120, 0), Offset(0, -124)]) {
      for (var i = 0; i < 6; i++) {
        await g.moveBy(step / 6);
        await tester.pump(const Duration(milliseconds: 16));
      }
    }
    await g.up();
    await tester.pump(const Duration(milliseconds: 700));
    final a = await tester.startGesture(r.center + const Offset(-20, 0));
    final b = await tester.startGesture(r.center + const Offset(20, 0));
    for (var i = 0; i < 10; i++) {
      await a.moveBy(const Offset(-15, 0));
      await b.moveBy(const Offset(15, 0));
      await tester.pump();
    }
    await a.up();
    await b.up();
    await tester.pump(const Duration(milliseconds: 300));
    expect(st.debugScale, greaterThan(3));
    await tester.tap(find.byTooltip('Fill'));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.runAsync(() async {
      await tester.tapAt(tester.getRect(find.byType(PaintCanvas)).center);
      await Future<void>.delayed(const Duration(milliseconds: 2000)); // (slower under a full test run)
    });
    await tester.pumpAndSettle();
    final c = tester.getRect(find.byType(PaintCanvas)).center;
    await tester.tapAt(c);
    await tester.pump(const Duration(milliseconds: 80));
    await tester.tapAt(c);
    await tester.pump(const Duration(milliseconds: 700));
    final size = tester.getSize(find.byType(PaintCanvas));
    // around the box: filled; inside it: not (the box was off screen)
    expect(await tester.runAsync(() => st.debugColourAt(Offset(size.width / 2, 20))), isNotNull);
    expect(await tester.runAsync(() => st.debugColourAt(Offset(size.width - 20, size.height - 20))), isNotNull);
    final inside = st.debugToScreen(box - r.topLeft + const Offset(60, 60)) - tester.getRect(find.byType(PaintCanvas)).topLeft;
    expect(await tester.runAsync(() => st.debugColourAt(inside)), isNull, reason: 'the fill went inside the box');
  });

  testWidgets('a see-through fill saves in the colour it shows (premultiplied pixels)', (tester) async {
    final (st, r) = await openCanvas(tester);
    st.brushSettings = BrushSettings.forStyle(BrushStyle.fill)
        .copyWith(color: const Color.fromARGB(255, 200, 100, 50), opacity: 0.5);
    await tester.pump();
    await tester.runAsync(() async {
      await tester.tapAt(r.center);
      await Future<void>.delayed(const Duration(milliseconds: 500));
    });
    await tester.pumpAndSettle();
    final png = await tester.runAsync(() => st.export());
    final codec = await tester.runAsync(() => ui.instantiateImageCodec(png!));
    final img = (await tester.runAsync(() => codec!.getNextFrame()))!.image;
    final data = (await tester.runAsync(() => img.toByteData(format: ui.ImageByteFormat.rawStraightRgba)))!;
    final i = ((img.height ~/ 2) * img.width + img.width ~/ 2) * 4;
    final rgba = [for (var k = 0; k < 4; k++) data.getUint8(i + k)];
    expect(rgba[0], closeTo(200, 4));
    expect(rgba[1], closeTo(100, 4));
    expect(rgba[2], closeTo(50, 4));
    expect(rgba[3], closeTo(128, 3));
  });

  testWidgets('a drawing reopens with its strokes for editing', (tester) async {
    final (st, r) = await openCanvas(tester);
    await tester.dragFrom(r.center, const Offset(60, 40));
    await tester.pump(const Duration(milliseconds: 700));
    final snap = st.snapshot();
    expect(snap, isNotNull);
    await tester.pumpWidget(MaterialApp(
      home: PaintScreen(
          meditationId: 1, meditationTitle: 't', sessionTime: 1, drawingIndex: 0, initialCanvas: snap),
    ));
    await tester.pumpAndSettle();
    final st2 = tester.state<PaintCanvasState>(find.byType(PaintCanvas));
    expect(st2.debugHistoryLength, 1);
    expect(st2.debugScreenBounds, isNotNull);
  });
}
