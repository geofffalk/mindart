import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:mindart_flutter/models/brush_settings.dart';
import 'package:mindart_flutter/screens/paint_screen.dart';
import 'package:mindart_flutter/widgets/hsl_color_picker.dart';
import 'package:mindart_flutter/widgets/paint_canvas.dart';

/// A left-to-right stroke along y = 50: slow for its first half (2 px per
/// 16 ms), then a fast flick (30 px per 16 ms).
DrawnPath slowThenFlick(BrushNib nib, {List<double>? pressures}) {
  final pts = <Offset>[], times = <int>[];
  var x = 20.0, t = 0;
  while (x < 120) {
    pts.add(Offset(x, 50));
    times.add(t);
    x += 2;
    t += 16;
  }
  while (x < 420) {
    pts.add(Offset(x, 50));
    times.add(t);
    x += 30;
    t += 16;
  }
  return DrawnPath(
    points: pts,
    times: times,
    pressures: pressures,
    settings: BrushSettings(style: BrushStyle.pen, color: Colors.black, size: 16, opacity: 1, nib: nib),
  ).finished();
}

/// Total ink (alpha) in the column at x, and the stroke's width there.
Future<(double, int)> inkAt(ui.Image img, int x) async {
  final data = (await img.toByteData(format: ui.ImageByteFormat.rawRgba))!;
  var ink = 0.0;
  var width = 0;
  for (var y = 0; y < img.height; y++) {
    final a = data.getUint8((y * img.width + x) * 4 + 3);
    ink += a / 255;
    if (a > 40) width++;
  }
  return (ink, width);
}

Future<ui.Image> render(DrawnPath p) async {
  final rec = ui.PictureRecorder();
  PaintCanvasPainter(paths: [p], fills: const [], operationHistory: const ['path'])
      .paint(Canvas(rec), const Size(460, 100));
  return rec.endRecording().toImage(460, 100);
}

void main() {
  test('speed sets the pressure: slow is full, a flick is light', () {
    final p = strokePressures(slowThenFlick(BrushNib.brush));
    expect(p[20], greaterThan(0.85)); // slow part
    expect(p.last, lessThan(0.25)); // end of the flick
  });

  test('uneven touch timing does not make the width jump about', () {
    // the same steady speed, but touches arriving 1 ms and 23 ms apart in turn
    final pts = <Offset>[], times = <int>[];
    var t = 0;
    for (var i = 0; i < 80; i++) {
      pts.add(Offset(20.0 + i * 12, 50));
      times.add(t);
      t += i.isEven ? 1 : 23;
    }
    final p = strokePressures(DrawnPath(
      points: pts, times: times,
      settings: const BrushSettings(style: BrushStyle.pen, color: Colors.black, size: 16, opacity: 1, nib: BrushNib.brush),
    ));
    for (var i = 10; i < p.length; i++) {
      expect((p[i] - p[i - 1]).abs(), lessThan(0.035), reason: 'point $i');
    }
  });

  test("a stylus's own pressure is used where it reports one", () {
    final n = slowThenFlick(BrushNib.brush).points.length;
    final p = strokePressures(slowThenFlick(BrushNib.brush, pressures: List.filled(n, 0.6)));
    expect(p.last, closeTo(0.6, 1e-9));
  });

  testWidgets('the brush is thick and dark when slow, thin and faint when flicked', (tester) async {
    final img = (await tester.runAsync(() => render(slowThenFlick(BrushNib.brush))))!;
    final slow = (await tester.runAsync(() => inkAt(img, 70)))!;
    final fast = (await tester.runAsync(() => inkAt(img, 330)))!;
    expect(slow.$2, greaterThan(fast.$2 * 2)); // wider
    expect(slow.$1 / slow.$2, greaterThan(fast.$1 / fast.$2.clamp(1, 999) + 0.2)); // more opaque
  });

  testWidgets('the plain pen keeps an even width', (tester) async {
    final img = (await tester.runAsync(() => render(slowThenFlick(BrushNib.pen))))!;
    final slow = (await tester.runAsync(() => inkAt(img, 70)))!;
    final fast = (await tester.runAsync(() => inkAt(img, 330)))!;
    expect((slow.$2 - fast.$2).abs(), lessThanOrEqualTo(1));
  });

  testWidgets('choosing Brush in the pen palette makes the pen a brush, and it is remembered', (tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(1080, 2220);
    tester.view.devicePixelRatio = 2.75;
    await tester.pumpWidget(const MaterialApp(
      home: PaintScreen(meditationId: 1, meditationTitle: 't', sessionTime: 1, drawingIndex: 0),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Pen'));
    await tester.pumpAndSettle();
    await tester.tap(find.descendant(of: find.byType(HSLColorPicker), matching: find.text('Brush')));
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Brush'), findsOneWidget); // the toolbar shows the chosen nib
    expect(find.byIcon(Icons.brush), findsOneWidget);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('pen_nib'), 'brush');
  });
}
