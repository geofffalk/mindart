// The fill tool can fill an area with a photo: scaled to cover the area,
// at the fill's opacity, and saved like any fill.
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:mindart_flutter/models/brush_settings.dart';
import 'package:mindart_flutter/screens/paint_screen.dart';
import 'package:mindart_flutter/widgets/paint_canvas.dart';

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
}
