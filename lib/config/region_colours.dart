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
  /// at 0.835 H, arms 0.55..0.8, neck to crown 0.8..1). Set from the glass
  /// body's own landmarks (Mind Art's 2D heights put every area too high):
  /// feet to the ankle, base to the top of the pelvis, sacral the lower
  /// belly, solar plexus navel to sternum, heart the chest, shoulders and
  /// arms, throat the neck to the chin, head chin up. The shader's soft
  /// edges reach ~0.03 past each end. Neck and up are shifted on by the
  /// shader's kBand (0.16), as in route mode, clear of the fingertips (0.8).
  static const bands = <String, (double, double)>{
    'feet': (0.0, 0.036),
    'base': (0.04, 0.319),
    'sacral': (0.321, 0.372),
    'solarplexus': (0.394, 0.451),
    'heart': (0.466, 0.8),
    'throat': (0.965, 1.012),
    'head': (1.02, 1.16),
    'crown': (1.135, 1.16),
  };

  /// Parts narrower than a Body Scan region, for Tension and Release (user:
  /// the arms step shows only the arms and hands, the shoulders step only
  /// the shoulders): windows on the same route maps. The arms run 0.55
  /// (shoulder joint) to 0.8 (fingertips); the top of the torso, at the
  /// shoulders, is just below 0.55.
  static const partBands = <String, (double, double)>{
    'arms': (0.6, 0.84),
    'shoulders': (0.53, 0.6),
  };

  /// The middle of each Body Scan region, as a fraction of the body's height
  /// (where a finished drawing goes into the body).
  static const centres = <String, double>{
    'feet': 0.04,
    'base': 0.45,
    'sacral': 0.53,
    'solarplexus': 0.65,
    'heart': 0.76,
    'throat': 0.855,
    'head': 0.94,
    'crown': 0.99,
  };

  /// The colours for [region] (a Body Scan fill id such as 'heart').
  static RegionColours of(String region) =>
      byRegion[region] ?? const RegionColours(Color(0xFFFF4FA3), Color(0xFFA66BFF));
}
