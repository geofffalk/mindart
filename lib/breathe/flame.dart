import 'dart:typed_data';

import 'package:breath_activities/art.dart';

import 'canvas_art.dart' show breathColour;

/// The breath fractal in this app's colours. (The fractal itself is the shared package's: change it there, never here.)
class BreathFlame extends FlameEngine {
  BreathFlame({super.side, required super.paper, super.seed}) : super(ink: (s) => breathColour(s, paper: paper));

  static const rules = FlameEngine.rules, mostTurns = FlameEngine.mostTurns;

  static List<List<double>> recipeOf(List<BreathMark> breaths, {required bool paper}) =>
      FlameEngine.recipeOf(breaths, paper: paper, ink: (s) => breathColour(s, paper: paper));

  static Uint8List large((List<List<double>>, int, bool, int) made) => FlameEngine.large(made);
}
