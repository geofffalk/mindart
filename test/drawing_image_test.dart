// Finished drawings keep their own colours when prepared for the meditation
// (user: they came out "deeply colourised").
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mindart_flutter/utils/drawing_image.dart';

Future<Uint8List> _png(void Function(Canvas c) paint, {int w = 40, int h = 40}) async {
  final rec = ui.PictureRecorder();
  paint(Canvas(rec));
  final img = await rec.endRecording().toImage(w, h);
  return (await img.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List();
}

Future<(int, int, int, int)> _middle(Uint8List png) async {
  final img = (await (await ui.instantiateImageCodec(png)).getNextFrame()).image;
  final d = (await img.toByteData(format: ui.ImageByteFormat.rawStraightRgba))!.buffer.asUint8List();
  final i = ((img.height ~/ 2) * img.width + img.width ~/ 2) * 4;
  return (d[i], d[i + 1], d[i + 2], d[i + 3]);
}

void main() {
  test('a see-through mark keeps its colour (not brightened)', () async {
    await TestWidgetsFlutterBinding.ensureInitialized().runAsync(() async {
      final png = await _png((c) => c.drawRect(const Rect.fromLTWH(10, 10, 20, 20),
          Paint()..color = const Color.fromRGBO(200, 60, 40, 0.5)));
      final (r, g, b, a) = await _middle(await extractDrawing(png));
      expect(a, closeTo(128, 3));
      expect(r, closeTo(200, 6));
      expect(g, closeTo(60, 6));
      expect(b, closeTo(40, 6));
    });
  });

  test('a drawing on a dark paper keeps the paper and its colours', () async {
    await TestWidgetsFlutterBinding.ensureInitialized().runAsync(() async {
      final png = await _png((c) {
        c.drawPaint(Paint()..color = const Color(0xFF14203A));
        c.drawRect(const Rect.fromLTWH(10, 10, 20, 20), Paint()..color = const Color(0xFFE05030));
      });
      final (r, g, b, a) = await _middle(await extractDrawing(png));
      expect((r, g, b, a), (0xE0, 0x50, 0x30, 255));
    });
  });
}
