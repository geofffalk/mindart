import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../models/saved_session.dart';
import '../screens/paint_screen.dart';
import '../services/drawing_store.dart';
import 'canvas_art.dart';

/// Breath Art's last stage: what the breath drew, opened in the drawing tools
/// to be completed, and kept in the Journal like any drawing of one's own.
Future<bool> completeDrawing(BuildContext context, ui.Image drawn, String title) async {
  final png = await drawn.toByteData(format: ui.ImageByteFormat.png);
  if (png == null || !context.mounted) return false;
  final id = DateTime.now().millisecondsSinceEpoch;
  final result = await Navigator.of(context).push<PaintResult>(MaterialPageRoute(
    builder: (_) => PaintScreen(
      meditationId: SavedSession.freeDrawingId,
      meditationTitle: title,
      sessionTime: id,
      drawingIndex: 1,
      drawingName: title,
      startFromImage: Uint8List.sublistView(png),
      asksTitle: true,
    ),
  ));
  if (result == null || !result.saved) return false;
  if (result.canvas != null) {
    await DrawingStore().save(DrawingStore.nameFor(result.savedAs ?? id), result.canvas!,
        voiceNotes: result.voiceNotes, preview: result.display);
  }
  return true;
}

/// A box's colour: by the length of its sides, as Breath Canvas's marks are
/// by the breath out; the squarer, the clearer.
Color boxColour(int square, double side, {required bool paper}) => breathColour(1.5 + (side - 3) / 3 * 6.5, paper: paper)
    .withValues(alpha: 0.45 + 0.55 * square / 100);

double easeOut(double t) => 1 - math.pow(1 - t.clamp(0.0, 1.0), 3).toDouble();
