import 'package:flutter/material.dart';

/// The icons Inner Lands' Meditate grid can show, by the name a meditation
/// gives in the index ("icon", written by tool/gen_explore_meditations.py).
/// One per meditation, chosen for its meaning.
const meditationIcons = <String, IconData>{
  'accessibility_new': Icons.accessibility_new,
  'self_improvement': Icons.self_improvement,
  'auto_awesome': Icons.auto_awesome,
  'touch_app': Icons.touch_app_outlined,
  'landscape': Icons.landscape_outlined,
  'spa': Icons.spa_outlined,
  'person_pin_circle': Icons.person_pin_circle_outlined,
  'air': Icons.air,
  'volunteer_activism': Icons.volunteer_activism_outlined,
  'hearing': Icons.hearing,
  'favorite': Icons.favorite_border,
  'palette': Icons.palette_outlined,
  'compress': Icons.compress,
  'bubble_chart': Icons.bubble_chart_outlined,
  'cloud': Icons.cloud_outlined,
  'grass': Icons.grass,
  'nightlight': Icons.nightlight_outlined,
  'route': Icons.route,
  'park': Icons.park_outlined,
  'donut_large': Icons.donut_large,
  'gesture': Icons.gesture,
  'theater_comedy': Icons.theater_comedy_outlined,
  'flag': Icons.flag_outlined,
  'wb_twilight': Icons.wb_twilight,
  'directions_walk': Icons.directions_walk,
  'mail': Icons.mail_outline,
  'eco': Icons.eco_outlined,
  // with the glasses
  'south': Icons.south,
  'healing': Icons.healing_outlined,
  'terrain': Icons.terrain_outlined,
  'monitor_heart': Icons.monitor_heart_outlined,
  'waves': Icons.waves,
  'multiline_chart': Icons.multiline_chart,
  'emoji_objects': Icons.emoji_objects_outlined,
  'history': Icons.history,
};

/// [name]'s icon, or a calm default.
IconData meditationIcon(String? name) => meditationIcons[name] ?? Icons.spa_outlined;
