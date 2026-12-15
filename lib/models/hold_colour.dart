import 'package:flutter/painting.dart';

/// Locating a place in the body by press and hold (not a feeling's place in
/// the Body Map, which has its own colour): the place grows for [growFor] to
/// its full size; holding on, its colour then moves gradually through the
/// whole spectrum, grey included, and round again. The colour at release is
/// the place's colour.
class HoldColour {
  HoldColour._();

  /// How long the place grows before its colour starts to change.
  static const growFor = Duration(milliseconds: 2500);

  /// One full turn through the colours, in seconds.
  static const cycleSeconds = 18.0;

  static const _saturation = 0.72;
  static const _value = 0.92;
  static const _greyValue = 0.66;

  /// The colour after holding for [heldSeconds], starting from [start].
  static Color at(Color start, double heldSeconds, {double? growSeconds, double cycle = cycleSeconds}) {
    final t = heldSeconds - (growSeconds ?? growFor.inMicroseconds / 1e6);
    if (t <= 0) return start;
    final p = (t / cycle) % 1.0;
    final s = HSVColor.fromColor(start);
    final vivid = HSVColor.fromAHSV(1, s.hue, _saturation, _value);
    HSVColor c;
    if (p < 0.05) {
      // from the starting colour into the spectrum
      c = HSVColor.lerp(s, vivid, p / 0.05)!;
    } else if (p < 0.8) {
      // round the colour wheel, almost back to the start
      final hue = (s.hue + 330 * (p - 0.05) / 0.75) % 360;
      c = vivid.withHue(hue);
    } else if (p < 0.9) {
      // draining to grey
      final k = (p - 0.8) / 0.1;
      final hue = (s.hue + 330) % 360;
      c = HSVColor.fromAHSV(1, hue, _saturation * (1 - k), _value + (_greyValue - _value) * k);
    } else {
      // and from grey back to the starting colour
      final k = (p - 0.9) / 0.1;
      final grey = HSVColor.fromAHSV(1, s.hue, 0, _greyValue);
      c = HSVColor.lerp(grey, s, k)!;
    }
    return c.toColor().withValues(alpha: start.a);
  }
}
