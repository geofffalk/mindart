import 'package:flutter/material.dart';

/// InnerLands: the mist colour of each Body Scan region. The main colours
/// are Mind Art's own original region colours (used until the pencil-only
/// redesign, Nov 2026), lifted a little so they glow on deep space; the
/// second shade is a neighbouring tone so the mist swirls between the two.
class RegionColours {
  final Color main;
  final Color second;
  const RegionColours(this.main, this.second);

  static const byRegion = <String, RegionColours>{
    'feet': RegionColours(Color(0xFFFFFFFF), Color(0xFFCFE6FF)),        // white (orig. white) → silver-blue
    'base': RegionColours(Color(0xFFC0703A), Color(0xFF8B4513)),        // warm brown (orig. #8B4513) → deep brown
    'sacral': RegionColours(Color(0xFFFF4500), Color(0xFFFF7A3D)),      // orange-red (orig.) → soft coral orange
    'solarplexus': RegionColours(Color(0xFFFFA500), Color(0xFFFFC34D)), // orange (orig.) → light amber
    'heart': RegionColours(Color(0xFFFFD700), Color(0xFFFFEE88)),       // gold (orig.) → pale gold
    'throat': RegionColours(Color(0xFF00CED1), Color(0xFF5CF2F0)),      // cyan (orig.) → light aqua
    'head': RegionColours(Color(0xFF5A82FF), Color(0xFF4169E1)),        // royal blue (orig. #4169E1), lifted → royal blue
    'crown': RegionColours(Color(0xFFB04CE8), Color(0xFF9932CC)),       // purple (orig. #9932CC), lifted → purple
  };

  /// Quick Scan's route through the body (see render_glass_figure.py's
  /// path_values): where each region sits along it, 0 = soles .. 1 = crown.
  /// Legs and torso run 0..0.55 by height, the arms 0.55..0.8 (heart
  /// colour, they leave from the shoulders), neck to crown 0.8..1.
  static const route = <(double, String)>[
    (0.00, 'feet'),
    (0.04, 'feet'),
    (0.08, 'base'),
    (0.29, 'base'),
    (0.33, 'sacral'),
    (0.37, 'solarplexus'),
    (0.42, 'solarplexus'),
    (0.47, 'heart'),
    (0.80, 'heart'),
    (0.84, 'throat'),
    (0.88, 'head'),
    (0.95, 'head'),
    (1.00, 'crown'),
  ];

  /// The colour at [v] along [route] ([second] = the swirl's other shade).
  static Color alongRoute(double v, {bool second = false}) {
    Color c(String r) => second ? of(r).second : of(r).main;
    for (var i = 1; i < route.length; i++) {
      final (b, rb) = route[i];
      if (v <= b) {
        final (a, ra) = route[i - 1];
        final t = b > a ? ((v - a) / (b - a)).clamp(0.0, 1.0) : 1.0;
        return Color.lerp(c(ra), c(rb), t)!;
      }
    }
    return c(route.last.$2);
  }

  /// The colours for [region] (a Body Scan fill id such as 'heart').
  static RegionColours of(String region) =>
      byRegion[region] ?? const RegionColours(Color(0xFFFF4FA3), Color(0xFFA66BFF));
}
