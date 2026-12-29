import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../config/flavor.dart';
import '../config/theme.dart';
import '../games/breath_way.dart';
import '../games/high_scores.dart';
import 'breath_art.dart';
import 'breathe_page.dart';
import 'rose.dart';

/// Rose Window: a stained glass window lit pane by pane, by breathing its
/// patterns well.
class RoseScreen extends StatefulWidget {
  const RoseScreen({super.key});

  @override
  State<RoseScreen> createState() => _RoseScreenState();
}

class _RoseScreenState extends State<RoseScreen> with SingleTickerProviderStateMixin, BreathLed {
  @override
  double get holdSensitivity => 0.5;

  // (the flights' own switch: whoever leaves holds out there does here)
  static const _holdsKey = 'flights_holds';
  int _level = 1;
  bool _holds = true;
  late RoseWindow _w = RoseWindow(JourneyLevel.of(1));
  double _time = 0;
  int? _best;
  int? _part;
  bool _kept = false;

  @override
  void initState() {
    super.initState();
    SharedPreferences.getInstance().then((p) {
      if (mounted && !(p.getBool(_holdsKey) ?? true)) _set(holds: false);
    });
    _readBest();
  }

  String get _id => 'rose_${_w.level.id}';
  Future<void> _readBest() async {
    final id = _id, all = await HighScores.of(id);
    if (mounted && id == _id) setState(() => _best = all.isEmpty ? null : all.first.score);
  }

  void _set({int? level, bool? holds}) {
    setState(() {
      _level = level ?? _level;
      _holds = holds ?? _holds;
      _w = RoseWindow(JourneyLevel.of(_level, holds: _holds));
      _best = null;
      _kept = false;
    });
    _readBest();
  }

  Future<void> _change({int? level, bool? holds}) async {
    // (a window under way isn't given up unasked)
    if (_w.lit > 2 && !_kept) {
      paused = true;
      final sure = await startNew(context);
      paused = false;
      if (!sure || !mounted) return;
    }
    if (holds != null) (await SharedPreferences.getInstance()).setBool(_holdsKey, holds);
    if (mounted) _set(level: level, holds: holds);
  }

  @override
  void onBreath(double dt, bool? breathingIn) {
    _time += dt;
    final done = _w.tick(dt, breathingIn, held: breath.held, since: breath.since, fine: breath.fine);
    if (done != null) {
      _w.lights[done]! >= RoseWindow.right ? HapticFeedback.heavyImpact() : HapticFeedback.lightImpact();
      if (_w.finished) _finish();
    } else if (_w.part != _part && _w.part != null) {
      HapticFeedback.selectionClick();
    }
    _part = _w.part;
  }

  Future<void> _finish() async {
    _kept = true; // (its score is; the picture may be too)
    await HighScores.add(_id, HighScore(_w.score, RoseWindow.total, DateTime.now()));
    await _readBest();
  }

  Future<void> _complete() async {
    paused = true;
    const side = 1200.0;
    final rec = ui.PictureRecorder();
    RosePainter(_w, time: 0, paper: Look.paper, art: true).paint(Canvas(rec), const Size(side, side));
    final pic = rec.endRecording();
    final img = await pic.toImage(side.round(), side.round());
    pic.dispose();
    if (!mounted) return img.dispose();
    final kept = await completeDrawing(context, img, 'Rose Window');
    img.dispose();
    if (!mounted) return;
    kept ? Navigator.of(context).pop() : setState(() => paused = false);
  }

  String get _words {
    if (_w.finished) return '${_w.score}% of the light';
    final last = _w.last;
    if (last != null && _w.since < 3.5) {
      final l = _w.lights[last]!;
      return l >= 0.95 ? 'Perfect!' : l >= RoseWindow.right ? 'It shines' : l >= RoseWindow.pale ? 'Nearly' : _w.lastAgain ? 'No light through' : 'No light through. It will come round again';
    }
    final name = _w.nameOf(_w.pane!);
    return _w.again ? '$name. ${_w.toGo} dull ${_w.toGo == 1 ? 'pane' : 'panes'} to light again' : '$name. ${_w.toGo} panes to go';
  }

  @override
  Widget build(BuildContext context) {
    final ink = pageInk, next = _w.finished ? _w.level.next : null;
    return BreathePage(
      title: 'Rose Window',
      trailing: _best == null ? null : Text('Best $_best%', style: TextStyle(color: ink.withValues(alpha: 0.7))),
      child: PictureAndControls(
        picture: Padding(
          padding: const EdgeInsets.all(6),
          child: CustomPaint(size: Size.infinite, painter: RosePainter(_w, time: _time, paper: Look.paper)),
        ),
        controls: [
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 16),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text(!sensed && !_w.finished ? 'Waiting for your breath' : _w.cue,
                  textAlign: TextAlign.center, style: TextStyle(color: ink, fontSize: 24, fontWeight: FontWeight.w600)),
              const SizedBox(height: 4),
              Text(_words, textAlign: TextAlign.center, style: TextStyle(color: ink.withValues(alpha: 0.75), fontSize: 15)),
            ]),
          ),
          Wrap(alignment: WrapAlignment.center, crossAxisAlignment: WrapCrossAlignment.center, children: [
            IconButton(
                key: const ValueKey('rose-easier'),
                tooltip: 'An easier window',
                onPressed: _level > 1 ? () => _change(level: _level - 1) : null,
                icon: Icon(Icons.remove, color: ink.withValues(alpha: _level > 1 ? 1 : 0.3))),
            SizedBox(
                width: 72,
                child: Text('Level $_level', textAlign: TextAlign.center, style: TextStyle(color: ink, fontSize: 15, fontWeight: FontWeight.w600))),
            IconButton(
                key: const ValueKey('rose-harder'),
                tooltip: 'A longer window',
                onPressed: _level < JourneyLevel.levels ? () => _change(level: _level + 1) : null,
                icon: Icon(Icons.add, color: ink.withValues(alpha: _level < JourneyLevel.levels ? 1 : 0.3))),
            const SizedBox(width: 6),
            ChoiceChip(
              key: const ValueKey('rose-holds'),
              label: const Text('Holds'),
              selected: _holds,
              onSelected: (v) => _change(holds: v),
              labelStyle: TextStyle(color: _holds ? onAccent : ink),
              selectedColor: AppTheme.primary,
              backgroundColor: ink.withValues(alpha: 0.08),
              side: BorderSide.none,
            ),
          ]),
          const SizedBox(height: 6),
          Wrap(alignment: WrapAlignment.center, spacing: 10, runSpacing: 8, children: [
            if (next != null)
              FilledButton(
                key: const ValueKey('rose-next'),
                style: FilledButton.styleFrom(backgroundColor: AppTheme.primary, foregroundColor: onAccent),
                onPressed: () => _set(level: next.number),
                child: Text('Level ${next.number}'),
              ),
            if (_w.finished)
              TextButton(onPressed: () => _set(), child: Text('Light it again', style: TextStyle(color: ink))),
            completeButton(_w.lit < 4 || paused ? null : _complete),
          ]),
          const SizedBox(height: 12),
        ],
      ),
    );
  }
}
