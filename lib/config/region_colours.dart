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

  // (Each area's window on the glass figure's route maps, and its middle,
  // are in assets/meditations/areas.json: see BodyAreas.)

  /// The colours for [region] (a Body Scan fill id such as 'heart').
  static RegionColours of(String region) =>
      byRegion[region] ?? const RegionColours(Color(0xFFFF4FA3), Color(0xFFA66BFF));
}
