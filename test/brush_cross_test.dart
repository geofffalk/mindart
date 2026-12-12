// The paintbrush draws in its own colour, lighter where flicked, and never
// fades what is already drawn (crossings are no paler than the strokes).
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mindart_flutter/models/brush_settings.dart';
import 'package:mindart_flutter/widgets/paint_canvas.dart';

const purple = Color(0xFFB0209A);

DrawnPath stroke(Offset a, Offset b, {required int msPerStep}) {
  final pts = <Offset>[], times = <int>[];
  for (var i = 0; i <= 60; i++) {
    pts.add(Offset.lerp(a, b, i / 60)!);
    times.add(i * msPerStep);
  }
  return DrawnPath(
    points: pts,
    times: times,
    complete: true,
    settings: const BrushSettings(style: BrushStyle.pen, color: purple, size: 12, opacity: 1, nib: BrushNib.brush),
  );
}

Future<List<int> Function(int, int)> render(List<DrawnPath> paths) async {
  final rec = ui.PictureRecorder();
  PaintCanvasPainter(paths: paths, fills: const [], operationHistory: [for (final _ in paths) 'path'])
      .paint(Canvas(rec), const Size(200, 200));
  final img = await rec.endRecording().toImage(200, 200);
  final d = (await img.toByteData(format: ui.ImageByteFormat.rawStraightRgba))!;
  return (x, y) => [for (var k = 0; k < 4; k++) d.getUint8((y * 200 + x) * 4 + k)];
}

void main() {
  test('a slow brush stroke is its colour, nearly solid', () async {
    final px = await render([stroke(const Offset(20, 100), const Offset(180, 100), msPerStep: 40)]);
    final p = px(100, 100);
    expect(p[0], closeTo(0xB0, 6));
    expect(p[1], closeTo(0x20, 6));
    expect(p[2], closeTo(0x9A, 6));
    expect(p[3], greaterThan(200));
  });

  test('a flicked brush stroke is lighter', () async {
    final slow = (await render([stroke(const Offset(20, 100), const Offset(180, 100), msPerStep: 40)]))(100, 100);
    final fast = (await render([stroke(const Offset(20, 100), const Offset(180, 100), msPerStep: 1)]))(100, 100);
    expect(fast[3], lessThan(slow[3]));
  });

  test('where brush strokes cross, it is no paler than either', () async {
    final h = stroke(const Offset(20, 100), const Offset(180, 100), msPerStep: 3);
    final v = stroke(const Offset(100, 20), const Offset(100, 180), msPerStep: 3);
    final px = await render([h, v]);
    final crossing = px(100, 100)[3], along = px(50, 100)[3], down = px(100, 50)[3];
    expect(crossing, greaterThanOrEqualTo(along - 2));
    expect(crossing, greaterThanOrEqualTo(down - 2));
  });
}
