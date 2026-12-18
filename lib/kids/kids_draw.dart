import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../models/drawing_level.dart';
import '../screens/paint_screen.dart';

/// Opens the drawing screen (Basic, with Shapes) for an exercise, with
/// [corner] (the beastie, in a Hero tagged [heroTag]) flying into the
/// paper's corner. [onArrived] runs once the drawing screen is up (the
/// exercise then switches its own hero off, so nothing flies back: user).
/// The drawing is kept in My book under [exerciseId]; returns it, or null
/// when nothing was kept.
Future<ui.Image?> drawForExercise(
  BuildContext context, {
  required int exerciseId,
  required String exerciseTitle,
  required int session,
  required String drawingName,
  Widget? corner,
  VoidCallback? onArrived,
}) async {
  final route = MaterialPageRoute<PaintResult>(
    builder: (_) => PaintScreen(
      meditationId: exerciseId,
      meditationTitle: exerciseTitle,
      sessionTime: session,
      drawingIndex: 1,
      drawingName: drawingName,
      level: DrawingLevel.basic,
      corner: corner,
    ),
  );
  final pushed = Navigator.of(context).push(route);
  void arrived(AnimationStatus s) {
    if (s != AnimationStatus.completed) return;
    route.animation?.removeStatusListener(arrived);
    onArrived?.call();
  }

  route.animation?.addStatusListener(arrived);
  final result = await pushed;
  final png = result != null && result.saved ? result.display : null;
  if (png == null) return null;
  final codec = await ui.instantiateImageCodec(png);
  return (await codec.getNextFrame()).image;
}

/// An exercise's beastie as a Hero while [active] (the "Draw it" step), so
/// it flies into the drawing screen's corner. Not back ([flyBack] false once
/// the drawing screen is up: user). Afterwards it's no Hero at all: a hero
/// whose flight back never happens would stay hidden as a placeholder.
class BeastieHero extends StatelessWidget {
  final String tag;
  final bool active, flyBack;
  final Widget child;
  const BeastieHero({super.key, required this.tag, required this.active, required this.flyBack, required this.child});

  @override
  Widget build(BuildContext context) =>
      active ? HeroMode(enabled: flyBack, child: Hero(tag: tag, child: child)) : KeyedSubtree(child: child);
}
