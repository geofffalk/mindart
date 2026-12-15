import 'package:flutter/painting.dart';

/// Colours chosen by feeling rather than by hue: each mood's six, for the
/// colour panel's mood chips.
class FeelingPalette {
  final String name;
  final List<Color> colours;
  const FeelingPalette(this.name, this.colours);

  static const all = [
    FeelingPalette('Calm', [
      Color(0xFF9EC9E2), Color(0xFF6FA8C8), Color(0xFFA8D5BA),
      Color(0xFF7FB7A4), Color(0xFFC9DDF0), Color(0xFF4F7FA6),
    ]),
    FeelingPalette('Joy', [
      Color(0xFFFFD447), Color(0xFFFFA62B), Color(0xFFFF7EB6),
      Color(0xFF7ED957), Color(0xFF4CC9F0), Color(0xFFFFF3B0),
    ]),
    FeelingPalette('Anger', [
      Color(0xFFD7263D), Color(0xFF8B0000), Color(0xFFFF4B1F),
      Color(0xFF3A0A0A), Color(0xFFFF8C42), Color(0xFF5C0A2E),
    ]),
    FeelingPalette('Sadness', [
      Color(0xFF2E4057), Color(0xFF5B7DB1), Color(0xFF8E9AAF),
      Color(0xFF4A4E69), Color(0xFFA3B1C6), Color(0xFF1D2D44),
    ]),
    FeelingPalette('Fear', [
      Color(0xFF3D2C3E), Color(0xFF5E4B56), Color(0xFF7A7D7D),
      Color(0xFF2B2D42), Color(0xFF8D99AE), Color(0xFFB5B682),
    ]),
    FeelingPalette('Love', [
      Color(0xFFE84A5F), Color(0xFFFF847C), Color(0xFFFECEAB),
      Color(0xFFC06C84), Color(0xFFF67280), Color(0xFF6C5B7B),
    ]),
    FeelingPalette('Energy', [
      Color(0xFFFF006E), Color(0xFFFB5607), Color(0xFFFFBE0B),
      Color(0xFF8338EC), Color(0xFF3A86FF), Color(0xFF06D6A0),
    ]),
    FeelingPalette('Grief', [
      Color(0xFF22223B), Color(0xFF4A4E69), Color(0xFF6B705C),
      Color(0xFF9A8C98), Color(0xFF3D405B), Color(0xFF5E548E),
    ]),
  ];
}
