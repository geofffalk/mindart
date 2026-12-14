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
    'feet': RegionColours(Color(0xFF7CC4FF), Color(0xFF5B95EE)),         // silver-blue (orig. white; white was lost on the pale glass)
    'base': RegionColours(Color(0xFFC0703A), Color(0xFF8B4513)),        // warm brown (orig. #8B4513) → deep brown
    'sacral': RegionColours(Color(0xFFFF4500), Color(0xFFFF7A3D)),      // orange-red (orig.) → soft coral orange
    'solarplexus': RegionColours(Color(0xFFFFA500), Color(0xFFFFC34D)), // orange (orig.) → light amber
    'heart': RegionColours(Color(0xFFFFD700), Color(0xFFFFEE88)),       // gold (orig.) → pale gold
    'throat': RegionColours(Color(0xFF00CED1), Color(0xFF5CF2F0)),      // cyan (orig.) → light aqua
    'head': RegionColours(Color(0xFF5A82FF), Color(0xFF4169E1)),        // royal blue (orig. #4169E1), lifted → royal blue
    'crown': RegionColours(Color(0xFFB04CE8), Color(0xFF9932CC)),       // purple (orig. #9932CC), lifted → purple
  };

  /// Each Body Scan region as a window on Quick Scan's route through the
  /// glass figure (route maps: legs and torso 0..0.55 by height to the neck
  /// at 0.835 H, arms 0.55..0.8, neck to crown 0.8..1), from the heights of
  /// Mind Art's own regions. Mind Art's heart region takes in the arms.
  static const bands = <String, (double, double)>{
    'feet': (0.0, 0.066),
    'base': (0.066, 0.31), // fades out by ~0.34 = top of the pelvis (glass body ~0.52 H; 0.35 reached the lower back)
    'sacral': (0.316, 0.389),
    'solarplexus': (0.382, 0.461),
    'heart': (0.461, 0.8),
    'throat': (0.8, 0.91),
    'head': (0.905, 1.0),
    'crown': (0.975, 1.0),
  };

  /// The middle of each Body Scan region, as a fraction of the body's height
  /// (where a finished drawing goes into the body).
  static const centres = <String, double>{
    'feet': 0.04,
    'base': 0.45,
    'sacral': 0.55,
    'solarplexus': 0.65,
    'heart': 0.72,
    'throat': 0.87,
    'head': 0.94,
    'crown': 0.99,
  };

  /// The colours for [region] (a Body Scan fill id such as 'heart').
  static RegionColours of(String region) =>
      byRegion[region] ?? const RegionColours(Color(0xFFFF4FA3), Color(0xFFA66BFF));
}
