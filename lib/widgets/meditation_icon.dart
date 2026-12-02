import 'package:flutter/material.dart';

/// Draws a meditation's icon at a size and colour (home tiles, choice screen).
typedef MeditationIcon = Widget Function(double size, Color color);

/// A plain Material icon.
MeditationIcon iconOf(IconData data) => (size, color) => Icon(data, size: size, color: color);

/// Quick Scan: Body Scan's figure with a small stopwatch in the empty corner
/// beside the legs, a quicker body scan.
Widget quickScanIcon(double size, Color color) => SizedBox(
      width: size,
      height: size,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Icon(Icons.accessibility_new_outlined, size: size, color: color),
          Positioned(
            right: -size * 0.12,
            bottom: -size * 0.04,
            child: Icon(Icons.timer_outlined, size: size * 0.44, color: color),
          ),
        ],
      ),
    );
