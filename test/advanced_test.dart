// Advanced drawing (stage 1): canvas rotation, eyedropper, symmetry and
// smoothing.
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:mindart_flutter/models/brush_settings.dart';
import 'package:mindart_flutter/models/canvas_items.dart';
import 'package:mindart_flutter/models/drawing_level.dart';
import 'package:mindart_flutter/screens/paint_screen.dart';
import 'package:mindart_flutter/widgets/paint_canvas.dart';

Future<(PaintCanvasState, Rect)> open(WidgetTester tester, {DrawingLevel level = DrawingLevel.advanced}) async {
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

/// Two fingers turning by [degrees] about [centre].
Future<void> twist(WidgetTester tester, Offset centre, double degrees) async {
  const r = 100.0;
  final a = await tester.startGesture(centre - const Offset(r, 0));
  final b = await tester.startGesture(centre + const Offset(r, 0));
  const steps = 12;
  var prevA = centre - const Offset(r, 0), prevB = centre + const Offset(r, 0);
  for (var i = 1; i <= steps; i++) {
    final t = degrees * math.pi / 180 * i / steps;
    final nextB = centre + Offset(math.cos(t), math.sin(t)) * r;
    final nextA = centre - Offset(math.cos(t), math.sin(t)) * r;
    await a.moveBy(nextA - prevA);
    await b.moveBy(nextB - prevB);
    prevA = nextA;
    prevB = nextB;
    await tester.pump();
  }
  await a.up();
  await b.up();
  await tester.pump(const Duration(milliseconds: 300));
}

double deg(double radians) => radians * 180 / math.pi;

void main() {
  testWidgets('Advanced: two fingers turn the paper; near-straight snaps; double-tap straightens', (tester) async {
    final (st, r) = await open(tester);
    await twist(tester, r.center, 30);
    expect(deg(st.debugRotation), closeTo(30, 2));
    await twist(tester, r.center, -28); // back to about 2 degrees: snaps straight
    expect(st.debugRotation, 0);
    await twist(tester, r.center, 45);
    final c = r.center;
    await tester.tapAt(c);
    await tester.pump(const Duration(milliseconds: 80));
    await tester.tapAt(c);
    await tester.pump(const Duration(milliseconds: 700));
    expect(st.debugRotation, 0);
  });

  testWidgets('Standard: a twist does not turn the paper', (tester) async {
    final (st, r) = await open(tester, level: DrawingLevel.standard);
    await twist(tester, r.center, 30);
    expect(st.debugRotation, 0);
  });

  testWidgets('drawing on a turned paper lands under the finger', (tester) async {
    final (st, r) = await open(tester);
    await twist(tester, r.center, 40);
    final start = r.center + const Offset(-60, 120);
    await tester.dragFrom(start, const Offset(80, 0));
    await tester.pump(const Duration(milliseconds: 700));
    final shown = st.debugScreenBounds!.translate(r.left, r.top).inflate(2);
    expect(shown.contains(start), isTrue);
    expect(shown.contains(start + const Offset(80, 0)), isTrue);
  });

  testWidgets('filling inside a closed shape on a turned paper fills just that shape', (tester) async {
    final (st, r) = await open(tester);
    await twist(tester, r.center, 30);
    // a closed square of pen strokes (in screen terms)
    final c = r.center;
    for (final (from, by) in [
      (c + const Offset(-90, -90), const Offset(180, 0)),
      (c + const Offset(90, -90), const Offset(0, 180)),
      (c + const Offset(90, 90), const Offset(-180, 0)),
      (c + const Offset(-90, 90), const Offset(0, -180)),
    ]) {
      await tester.dragFrom(from, by);
      await tester.pump(const Duration(milliseconds: 700));
    }
    st.brushSettings = BrushSettings.forStyle(BrushStyle.fill).copyWith(color: Colors.orange);
    await tester.pump();
    await tester.runAsync(() async {
      await tester.tapAt(c);
      await Future<void>.delayed(const Duration(milliseconds: 600));
    });
    await tester.pumpAndSettle();
    final fill = st.snapshot()!.fills.single.rect;
    // the square is 180 screen points a side, turned: its box in the drawing
    // is about 180..250 across (not the whole screen)
    expect(fill.width / st.debugScale, inInclusiveRange(150, 260));
    expect(fill.height / st.debugScale, inInclusiveRange(150, 260));
  });

  testWidgets('the eyedropper picks the colour under the tap', (tester) async {
    final (st, r) = await open(tester);
    st.brushSettings = BrushSettings.forStyle(BrushStyle.pen).copyWith(color: const Color(0xFFCC2244), size: 20);
    await tester.pump();
    await tester.dragFrom(r.center - const Offset(100, 0), const Offset(200, 0));
    await tester.pump(const Duration(milliseconds: 700));
    Color? picked;
    st.pickColour().then((c) => picked = c);
    await tester.pump();
    expect(find.text('Tap your drawing to pick a colour'), findsOneWidget);
    // bare paper first: still picking, and it says so
    await tester.runAsync(() async {
      await tester.tapAt(r.topLeft + const Offset(30, 30));
      await Future<void>.delayed(const Duration(milliseconds: 400));
    });
    await tester.pumpAndSettle();
    expect(picked, isNull);
    expect(find.text('Nothing there. Tap a colour in your drawing'), findsOneWidget);
    await tester.runAsync(() async {
      await tester.tapAt(r.center);
      await Future<void>.delayed(const Duration(milliseconds: 400));
    });
    await tester.pumpAndSettle();
    expect(picked, isNotNull);
    expect((picked!.r * 255).round(), closeTo(0xCC, 8));
    expect((picked!.g * 255).round(), closeTo(0x22, 8));
    expect((picked!.b * 255).round(), closeTo(0x44, 8));
    expect(st.debugHistoryLength, 1, reason: 'the pick tap drew nothing');
  });

  testWidgets('mirror symmetry draws the stroke on both sides of the centre', (tester) async {
    final (st, r) = await open(tester);
    st.symmetry = SymmetryMode.mirror;
    await tester.pump();
    await tester.dragFrom(r.center - const Offset(150, 0), const Offset(60, 40));
    await tester.pump(const Duration(milliseconds: 700));
    final b = st.debugScreenBounds!;
    final mid = r.width / 2;
    expect(b.left, lessThan(mid - 80));
    expect(b.right, greaterThan(mid + 80)); // its mirror image
    expect(st.debugHistoryLength, 1, reason: 'one stroke, drawn twice');
  });

  testWidgets('smoothing steadies a wobbly line', (tester) async {
    Future<double> wobble(double smoothing) async {
      final (st, r) = await open(tester);
      st.clear(); // the same canvas each time
      await tester.pump();
      st.smoothing = smoothing;
      final g = await tester.startGesture(r.center - const Offset(150, 0));
      for (var i = 0; i < 30; i++) {
        await g.moveBy(Offset(10, i.isEven ? 12 : -12));
        await tester.pump(const Duration(milliseconds: 16));
      }
      await g.up();
      await tester.pump(const Duration(milliseconds: 700));
      final pts = st.snapshot()!.paths.single.points;
      final ys = pts.map((p) => p.dy).toList();
      final mean = ys.reduce((a, b) => a + b) / ys.length;
      return ys.map((y) => (y - mean).abs()).reduce((a, b) => a + b) / ys.length;
    }

    final rough = await wobble(0);
    final smooth = await wobble(1);
    expect(smooth, lessThan(rough * 0.6));
  });
}
