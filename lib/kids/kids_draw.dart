import 'dart:convert';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/drawing_level.dart';
import '../screens/paint_screen.dart';
import 'beastie.dart';
import 'beastie_figure.dart';
import 'body_marks.dart';
import 'feeling_beastie.dart';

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
  /// The pen they scribbled with, still in hand (user).
  Color? pen,
  VoidCallback? onArrived,
  /// Kept with the page in My book: whose drawing, and the first feeling
  /// the child gave it (shown in the page's corner).
  Beastie? beastie,
  Feeling? feeling,
  /// Where the child felt it, kept with the page too: on the beastie (old
  /// pages) or on their own body (now).
  List<Scribble> scribbles = const [],
  List<BodyMark> bodyMarks = const [],
  /// Which drawing of the session (Before and after: 1 and 2).
  int drawingIndex = 1,
}) async {
  final route = MaterialPageRoute<PaintResult>(
    builder: (_) => PaintScreen(
      meditationId: exerciseId,
      meditationTitle: exerciseTitle,
      sessionTime: session,
      drawingIndex: drawingIndex,
      drawingName: drawingName,
      level: DrawingLevel.basic,
      corner: corner,
      startColour: pen,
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
  if (beastie != null) await KidsPageNote.save(session, KidsPageNote(beastie.id, feeling, scribbles, bodyMarks));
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

/// What My book keeps beside a page: the beastie it was drawn with, the
/// first feeling the child gave it (none for a worry), and their scribbles
/// where they felt it.
class KidsPageNote {
  final String beastieId;
  final Feeling? feeling;
  final List<Scribble> scribbles;
  /// Where it was felt on the child's own body (pages from 23 Dec 2026 on;
  /// older pages have [scribbles] on the beastie instead).
  final List<BodyMark> body;
  const KidsPageNote(this.beastieId, this.feeling, [this.scribbles = const [], this.body = const []]);

  static const _key = 'kids_page_notes';

  static Future<Map<String, dynamic>> _all() async {
    final raw = (await SharedPreferences.getInstance()).getString(_key);
    if (raw == null) return {};
    try {
      return jsonDecode(raw) as Map<String, dynamic>;
    } catch (_) {
      return {};
    }
  }

  static Future<void> save(int session, KidsPageNote note) async {
    final all = await _all();
    all['$session'] = {'beastie': note.beastieId, if (note.feeling != null) 'feeling': note.feeling!.name,
      if (note.scribbles.isNotEmpty) 'scribbles': [for (final s in note.scribbles) s.toJson()],
      if (note.body.isNotEmpty) 'body': [for (final m in note.body) m.toJson()],
    };
    await (await SharedPreferences.getInstance()).setString(_key, jsonEncode(all));
  }

  /// Every page's note, by session.
  static Future<Map<int, KidsPageNote>> load() async => {
        for (final MapEntry(:key, :value) in (await _all()).entries)
          if (int.tryParse(key) case final int session)
            session: KidsPageNote(
              (value as Map)['beastie'] as String,
              Feeling.values.asNameMap()[value['feeling']],
              [for (final s in (value['scribbles'] as List?) ?? const []) Scribble.fromJson(s as List)],
              [for (final m in (value['body'] as List?) ?? const []) BodyMark.fromJson(m as List)],
            ),
      };
}

/// A page's corner in My book: the beastie that played its feeling with the
/// child's body and the marks they made (new pages), or the beastie with its
/// scribbles (older pages).
class NoteCorner extends StatelessWidget {
  final Beastie beastie;
  final KidsPageNote note;
  final bool still;
  const NoteCorner({super.key, required this.beastie, required this.note, this.still = false});

  @override
  Widget build(BuildContext context) => note.body.isEmpty
      ? CornerBeastie(beastie: beastie, feeling: note.feeling, scribbles: note.scribbles, still: still)
      : BodyCorner(marks: note.body, feelings: [if (note.feeling != null) (beastie, note.feeling!)]);
}
