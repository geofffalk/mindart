// A pool spreads through the body, never across a gap: distances are
// measured travelling inside the body only.
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:mindart_flutter/widgets/geodesic.dart';

void main() {
  testWidgets('round the gap between two legs, not across it', (tester) async {
    // an upside-down U: two legs joined at the top (a hip), a gap between
    const w = 60, h = 60;
    final inside = Uint8List(w * h);
    for (var y = 0; y < h; y++) {
      for (var x = 0; x < w; x++) {
        final leg = (x >= 10 && x < 25) || (x >= 35 && x < 50);
        final hip = y < 12 && x >= 10 && x < 50;
        if (leg || hip) inside[y * w + x] = 1;
      }
    }
    final field = GeodesicField(inside, w, h);
    await tester.runAsync(() async {
      final img = await field.from(17, 55); // the bottom of the left leg
      final px = (await img.toByteData(format: ui.ImageByteFormat.rawRgba))!;
      double at(int x, int y) => px.getUint8((y * w + x) * 4) / 255 * GeodesicField.maxDistance;
      // up its own leg: about as far as it looks
      expect(at(17, 25), closeTo(30, 2));
      // the other leg's foot, only 25 across: reached by going up and round (~110)
      expect(at(42, 55), greaterThan(95));
      // the gap itself: never reached
      expect(at(30, 40), GeodesicField.maxDistance);
    });
  });
}
