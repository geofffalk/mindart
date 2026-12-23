import 'package:flutter/material.dart';

import '../models/body_model.dart' show Vec3;
import '../models/look.dart';
import 'breath_flow.dart';
import 'glass_figure.dart' show GlassMark;

/// What a step shows on Inner Lands' body, whichever way the body is drawn
/// (the glass figure in Space and Deep Blue, the dotted figure on Paper):
/// built once by the player and handed to either. How each draws it stays
/// its own (GlassFigure.scene, PaperFigure.scene take the rest).
class FigureScene {
  /// The meditation's two mist (or wash) colours.
  final (Color, Color) mist;
  final OrbLook orb;
  /// The area filling with mist: its window on the route through the body.
  final (double, double)? band;
  /// The area thickens in while it's traced.
  final bool fadeIn;
  /// Mist travelling or rising through the body (0..1), or null.
  final double? Function()? progressOf;
  /// A step's own mist (colours and strength) over time, or null.
  final (Color, Color, double)? Function()? mistOf;

  /// The place being chosen: a press and hold grows it.
  final bool placeSphere;
  final void Function(Vec3 centre, double radius, double frame, Color? colour)? onSphere;
  /// The chosen place's (or the feeling's) colours.
  final List<Color>? sphereColours;
  /// Held on past full size, the place's colour moves through the spectrum.
  final bool cyclesColour;
  /// The place stays once chosen (not for feelings: they're marks).
  final bool keepsSphere;
  final Vec3? sphere;
  final double? sphereRadius;
  /// The chosen place's size this frame, as a multiple (see GlassFigure).
  final double Function()? sphereScaleOf;
  /// How visible the chosen place is (Balloon: gone once let go).
  final double sphereVisible;
  /// The chosen place's height on the figure, for drawings beside it.
  final ValueNotifier<double?>? sphereLevel;
  /// Feelings placed in the body.
  final List<GlassMark> marks;

  /// Colour Breathing's breath, or null.
  final BreathFlow? breath;
  /// Roots from the soles growing (0..1), or null.
  final double? Function()? rootsOf;
  final (double, int, int)? Function()? treeOf;
  final bool faceFront;
  final List<Color> rootsColours;
  final List<Color>? tendrilColours;

  const FigureScene({
    required this.mist,
    this.orb = const OrbLook(),
    this.band,
    this.fadeIn = false,
    this.progressOf,
    this.mistOf,
    this.placeSphere = false,
    this.onSphere,
    this.sphereColours,
    this.cyclesColour = true,
    this.keepsSphere = true,
    this.sphere,
    this.sphereRadius,
    this.sphereScaleOf,
    this.sphereVisible = 1,
    this.sphereLevel,
    this.marks = const [],
    this.breath,
    this.rootsOf,
    this.treeOf,
    this.faceFront = false,
    this.rootsColours = const [Color(0xFFFFB45A), Color(0xFFC8783A)],
    this.tendrilColours,
  });
}
