import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../config/flavor.dart';
import '../models/drawing_level.dart';
import '../models/saved_session.dart';
import '../screens/paint_screen.dart';
import '../services/drawing_store.dart';
import '../config/theme.dart';
import 'breathe_page.dart';
import 'canvas_art.dart';

/// Pictures from the breathing games in Inner Beasties' My book (its
/// exercises are 1001 to 1011).
const kidsPictureId = 1012;

/// Breath Art's last stage: what the breath drew, opened in the drawing tools
/// to be completed, and kept in the Journal like any drawing of one's own.
Future<bool> completeDrawing(BuildContext context, ui.Image drawn, String title) async {
  final png = await drawn.toByteData(format: ui.ImageByteFormat.png);
  if (png == null || !context.mounted) return false;
  final id = DateTime.now().millisecondsSinceEpoch;
  // Inner Beasties: its own simple drawing screen, and kept in My book
  if (Flavor.isKids) {
    final kept = await Navigator.of(context).push<PaintResult>(MaterialPageRoute(
      builder: (_) => PaintScreen(
        meditationId: kidsPictureId,
        meditationTitle: title,
        sessionTime: id,
        drawingIndex: 1,
        drawingName: title,
        level: DrawingLevel.basic,
        startFromImage: Uint8List.sublistView(png),
      ),
    ));
    return kept?.saved ?? false;
  }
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

/// Asks before a picture under way is given up.
Future<bool> startNew(BuildContext context) async =>
    await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        backgroundColor: AppTheme.surface,
        title: Text('Start a new picture?', style: TextStyle(color: AppTheme.inkText)),
        content: Text('This one has not been kept.', style: TextStyle(color: AppTheme.inkTextSoft)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: Text('Stay', style: TextStyle(color: AppTheme.inkText))),
          TextButton(onPressed: () => Navigator.pop(c, true), child: Text('Start new', style: TextStyle(color: AppTheme.primary))),
        ],
      ),
    ) ??
    false;

Widget completeButton(VoidCallback? tap) => FilledButton.icon(
      key: const ValueKey('complete-drawing'),
      style: FilledButton.styleFrom(backgroundColor: AppTheme.primary, foregroundColor: onAccent),
      onPressed: tap,
      icon: const Icon(Icons.brush_outlined, size: 18),
      label: const Text('Complete the drawing'),
    );

/// The colours a breath out can be, short to long.
Widget breathColourKey({required bool paper, List<double>? at}) {
  final style = TextStyle(color: pageInk.withValues(alpha: 0.65), fontSize: 12);
  return Padding(
    padding: const EdgeInsets.symmetric(horizontal: 20),
    child: Row(children: [
      Flexible(child: Text('short', overflow: TextOverflow.ellipsis, style: style)),
      const SizedBox(width: 8),
      Expanded(
        flex: 3,
        child: Container(
          height: 8,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(4),
            gradient: LinearGradient(colors: [
              if (at != null) for (final s in at) breathColour(s, paper: paper, at: at) else for (final s in const [1.5, 2.5, 3.5, 4.5, 6.0, 8.0]) breathColour(s, paper: paper),
            ]),
          ),
        ),
      ),
      const SizedBox(width: 8),
      Flexible(child: Text('long', overflow: TextOverflow.ellipsis, style: style)),
    ]),
  );
}
