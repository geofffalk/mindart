import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mindart_flutter/models/hold_colour.dart';

void main() {
  const blue = Color(0xFF3D7BFF);
  final grow = HoldColour.growFor.inMicroseconds / 1e6;

  test('keeps its colour while growing', () {
    expect(HoldColour.at(blue, 0), blue);
    expect(HoldColour.at(blue, grow), blue);
  });

  test('then moves gradually round the whole spectrum, grey included', () {
    final hues = <double>{};
    var sawGrey = false;
    Color? last;
    for (var t = grow; t < grow + HoldColour.cycleSeconds; t += 0.05) {
      final c = HoldColour.at(blue, t);
      final hsv = HSVColor.fromColor(c);
      if (hsv.saturation < 0.05) sawGrey = true;
      if (hsv.saturation > 0.5) hues.add((hsv.hue / 30).floorToDouble());
      if (last != null) {
        // gradual: no jumps between frames a twentieth of a second apart
        final d = (c.r - last.r).abs() + (c.g - last.g).abs() + (c.b - last.b).abs();
        expect(d, lessThan(0.12), reason: 'jump at ${t.toStringAsFixed(2)} s');
      }
      last = c;
    }
    expect(hues.length, 12, reason: 'every part of the colour wheel');
    expect(sawGrey, isTrue);
    // and round again
    expect(HoldColour.at(blue, grow + HoldColour.cycleSeconds), blue);
  });
}
