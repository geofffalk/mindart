import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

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

  int _level = 1;
  late RoseWindow _w = RoseWindow(JourneyLevel.of(1));
  double _time = 0;
  int? _best;
  int? _part;
  bool _kept = false;

  @override
  void initState() {
    super.initState();
    _readBest();
  }

  String get _id => 'rose_${_w.level.id}';
  Future<void> _readBest() async {
    final id = _id, all = await HighScores.of(id);
    if (mounted && id == _id) setState(() => _best = all.isEmpty ? null : all.first.score);
  }

  void _set({int? level}) {
    setState(() {
      _level = level ?? _level;
      _w = RoseWindow(JourneyLevel.of(_level));
      _best = null;
      _kept = false;
    });
    _readBest();
  }

  Future<void> _change({required int level}) async {
    // (a window under way isn't given up unasked)
    if (_w.lit > 2 && !_kept) {
      paused = true;
      final sure = await startNew(context);
      paused = false;
      if (!sure || !mounted) return;
    }
    if (mounted) _set(level: level);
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
    RosePainter(_w, time: 0, paper: Look.light, art: true).paint(Canvas(rec), const Size(side, side));
    final pic = rec.endRecording();
    final img = await pic.toImage(side.round(), side.round());
    pic.dispose();
    if (!mounted) return img.dispose();
    final kept = await completeDrawing(context, img, 'Rose Window');
    img.dispose();
    if (!mounted) return;
    kept ? Navigator.of(context).pop() : setState(() => paused = false);
  }

  static String _said(String word) => !Flavor.isKids
      ? word
      : switch (word) { 'Inhale' => 'Breathe in', 'Exhale' => 'Breathe out', _ => word };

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

  /// What to do, and how much longer, each in a panel of its own: read at a
  /// glance (user, 29 Dec 2026). Lit when it is time to change.
  Widget _cue(Color ink) {
    final cue = _w.cue, on = sensed && (cue?.change ?? false);
    Widget panel(String key, String text, double size) => AnimatedContainer(
          key: ValueKey(key),
          duration: const Duration(milliseconds: 150),
          height: 64,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: on ? AppTheme.primary : ink.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(16),
          ),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(text, style: TextStyle(color: on ? onAccent : ink, fontSize: size, fontWeight: FontWeight.w700)),
          ),
        );
    if (cue == null) return panel('rose-word', 'The sun is up', 28);
    if (!sensed) return panel('rose-word', 'Waiting for your breath', 22);
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 320),
      child: Row(children: [
        Expanded(child: panel('rose-word', _said(cue.word), 32)),
        const SizedBox(width: 10),
        SizedBox(width: 84, child: panel('rose-seconds', '${cue.seconds}', 38)),
      ]),
    );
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
          child: CustomPaint(size: Size.infinite, painter: RosePainter(_w, time: _time, paper: Look.light)),
        ),
        controls: [
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 16),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              _cue(ink),
              const SizedBox(height: 8),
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
