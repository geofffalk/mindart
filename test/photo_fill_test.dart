// The fill tool can fill an area with a photo: scaled to cover the area,
// at the fill's opacity, and saved like any fill.
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:mindart_flutter/models/brush_settings.dart';
import 'package:mindart_flutter/screens/paint_screen.dart';
import 'package:mindart_flutter/widgets/paint_canvas.dart';
import 'package:mindart_flutter/models/canvas_items.dart';

Future<ui.Image> twoColourPhoto() async {
  final rec = ui.PictureRecorder();
  final c = Canvas(rec);
  c.drawRect(const Rect.fromLTWH(0, 0, 50, 100), Paint()..color = const Color(0xFFFF0000));
  c.drawRect(const Rect.fromLTWH(50, 0, 50, 100), Paint()..color = const Color(0xFF0000FF));
  return rec.endRecording().toImage(100, 100);
}

void main() {
  for (final opacity in [1.0, 0.5]) {
    testWidgets('a photo fill covers the area (opacity $opacity)', (tester) async {
      SharedPreferences.setMockInitialValues({});
      tester.view.physicalSize = const Size(1080, 2220);
      tester.view.devicePixelRatio = 2.75;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(const MaterialApp(
        home: PaintScreen(meditationId: 1, meditationTitle: 't', sessionTime: 1, drawingIndex: 0),
      ));
      await tester.pumpAndSettle();
      final st = tester.state<PaintCanvasState>(find.byType(PaintCanvas));
      final r = tester.getRect(find.byType(PaintCanvas));
      final photo = (await tester.runAsync(twoColourPhoto))!;
      st.brushSettings = BrushSettings.forStyle(BrushStyle.fill).copyWith(opacity: opacity);
      st.fillPhoto = photo;
      await tester.pump();
      await tester.runAsync(() async {
        await tester.tapAt(r.center);
        await Future<void>.delayed(const Duration(milliseconds: 800));
      });
      await tester.pumpAndSettle();
      final png = await tester.runAsync(() => st.export());
      final codec = await tester.runAsync(() => ui.instantiateImageCodec(png!));
      final img = (await tester.runAsync(() => codec!.getNextFrame()))!.image;
      final d = (await tester.runAsync(() => img.toByteData(format: ui.ImageByteFormat.rawStraightRgba)))!;
      List<int> px(double fx, double fy) {
        final i = ((img.height * fy).round() * img.width + (img.width * fx).round()) * 4;
        return [for (var k = 0; k < 4; k++) d.getUint8(i + k)];
      }
      final left = px(0.2, 0.5), right = px(0.8, 0.5);
      expect(left[0], greaterThan(200), reason: 'left is red: $left');
      expect(left[2], lessThan(40));
      expect(right[2], greaterThan(200), reason: 'right is blue: $right');
      expect(right[0], lessThan(40));
      expect(left[3], closeTo(255 * opacity, 6));
    });
  }

  Future<(PaintCanvasState, Rect)> openCanvas(WidgetTester tester) async {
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

  Future<void> fillAt(WidgetTester tester, PaintCanvasState st, Offset at, {ui.Image? photo, Color colour = Colors.green}) async {
    st.brushSettings = BrushSettings.forStyle(BrushStyle.fill).copyWith(color: colour);
    st.fillPhoto = photo;
    await tester.pump();
    await tester.runAsync(() async {
      await tester.tapAt(at);
      await Future<void>.delayed(const Duration(milliseconds: 700));
    });
    await tester.pumpAndSettle();
  }

  testWidgets('an area filled with a photo refills whole, not in fragments', (tester) async {
    final (st, r) = await openCanvas(tester);
    // a closed square of pen strokes
    final c = r.center;
    for (final (from, by) in [
      (c + const Offset(-100, -100), const Offset(200, 0)),
      (c + const Offset(100, -100), const Offset(0, 200)),
      (c + const Offset(100, 100), const Offset(-200, 0)),
      (c + const Offset(-100, 100), const Offset(0, -200)),
    ]) {
      await tester.dragFrom(from, by);
      await tester.pump(const Duration(milliseconds: 700));
    }
    final photo = (await tester.runAsync(twoColourPhoto))!;
    await fillAt(tester, st, c, photo: photo);
    await fillAt(tester, st, c + const Offset(30, 30), photo: photo); // again, elsewhere inside
    final png = await tester.runAsync(() => st.export());
    expect(png, isNotNull);
    // both fills cover the same area: the second is not a fragment
    final snap = st.snapshot()!;
    expect(snap.fills, hasLength(2));
    final a = snap.fills[0].rect, b = snap.fills[1].rect;
    expect((a.width - b.width).abs(), lessThan(3));
    expect((a.height - b.height).abs(), lessThan(3));
  });

  testWidgets('a solid shape filled with a photo stays solid, with no outline', (tester) async {
    final (st, r) = await openCanvas(tester);
    st.shapeSettings = const ShapeToolSettings(kind: ShapeKind.rectangle, filled: true, strokeWidth: 40);
    st.brushSettings = BrushSettings.forStyle(BrushStyle.shape);
    await tester.pump();
    await tester.dragFrom(r.center - const Offset(100, 60), const Offset(200, 120));
    await tester.pumpAndSettle();
    final photo = (await tester.runAsync(twoColourPhoto))!;
    await fillAt(tester, st, r.center, photo: photo);
    final shape = st.debugItems.whereType<ShapeItem>().single;
    expect(shape.filled, isTrue);
    expect(shape.fillPhoto, isNotNull);
    expect(st.snapshot()!.fills, isEmpty, reason: 'the photo belongs to the shape');
  });

  testWidgets('the shape tool draws photo-filled shapes when Photo is chosen', (tester) async {
    final (st, r) = await openCanvas(tester);
    final photo = (await tester.runAsync(twoColourPhoto))!;
    st.shapeSettings = const ShapeToolSettings(kind: ShapeKind.heart, filled: true).withPhoto(photo, null);
    st.brushSettings = BrushSettings.forStyle(BrushStyle.shape);
    await tester.pump();
    await tester.dragFrom(r.center - const Offset(80, 80), const Offset(160, 160));
    await tester.pumpAndSettle();
    final shape = st.debugItems.whereType<ShapeItem>().single;
    expect(shape.fillPhoto, same(photo));
    expect(shape.filled, isTrue);
  });
}
