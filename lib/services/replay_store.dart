import 'dart:io';

import 'package:path_provider/path_provider.dart';

import '../widgets/paint_canvas.dart';
import 'drawing_store.dart';

/// How each drawing was made, for the replay in story videos: its strokes
/// round by round (each time it was enhanced, the drawing until then; the
/// next round is painted over the AI image), then the finished drawing.
/// Stored per drawing as documents/replays/<sessionTime>_<drawing>/round_N,
/// each in [DrawingStore]'s format.
class ReplayStore {
  final Future<Directory> Function() _base;
  ReplayStore({Future<Directory> Function()? base})
      : _base = base ?? (() async => Directory('${(await getApplicationDocumentsDirectory()).path}/replays'));

  static String _name(int sessionTime, int drawingIndex) => '${sessionTime}_$drawingIndex';

  DrawingStore _store() => DrawingStore(base: _base);

  Future<int> _count(String name) async {
    var n = 0;
    while (await _store().exists('$name/round_$n')) {
      n++;
    }
    return n;
  }

  /// Saves the rounds of drawing [drawingIndex] (1-based). [carriesOn]:
  /// it was reopened already painted over an AI image, so the rounds saved
  /// before are its beginning (the last of them, the drawing as it was then,
  /// is replaced by these).
  Future<void> save(int sessionTime, int drawingIndex, List<CanvasSnapshot> rounds, {bool carriesOn = false}) async {
    if (rounds.isEmpty) return;
    final name = _name(sessionTime, drawingIndex);
    final store = _store();
    var start = 0;
    if (carriesOn) {
      // keep everything up to the last enhancement; replace the drawing after it
      start = await _count(name);
      if (start > 0) start--;
    } else {
      await store.delete(name);
    }
    for (var i = 0; i < rounds.length; i++) {
      await store.save('$name/round_${start + i}', rounds[i]);
    }
    // nothing left over from a longer replay saved before
    for (var i = start + rounds.length; await store.exists('$name/round_$i'); i++) {
      await store.delete('$name/round_$i');
    }
  }

  /// The rounds of a drawing, oldest first (empty if none were saved).
  Future<List<CanvasSnapshot>> load(int sessionTime, int drawingIndex) async {
    final name = _name(sessionTime, drawingIndex);
    final store = _store();
    final rounds = <CanvasSnapshot>[];
    for (var i = 0; await store.exists('$name/round_$i'); i++) {
      final snap = await store.load('$name/round_$i');
      if (snap == null) break;
      rounds.add(snap);
    }
    return rounds;
  }

  /// Removes every drawing's replay of an entry.
  Future<void> deleteSession(int sessionTime) async {
    try {
      final dir = await _base();
      if (!await dir.exists()) return;
      await for (final e in dir.list()) {
        if (e is Directory && e.path.split('/').last.startsWith('${sessionTime}_')) await e.delete(recursive: true);
      }
    } catch (_) {
      // nothing kept (or no documents folder): nothing to delete
    }
  }
}
