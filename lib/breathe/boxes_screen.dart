import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import '../config/flavor.dart';
import '../config/theme.dart';
import '../games/high_scores.dart';
import 'boxes.dart';
import 'breath_art.dart';
import 'breath_cue.dart';
import 'breathe_page.dart';

/// Breath Boxes: box breathing as drawing. Each breath draws one box; they
/// build a lattice across the page or a tunnel into it; then the person
/// completes the picture with the drawing tools.
class BoxesScreen extends StatefulWidget {
  const BoxesScreen({super.key});

  @override
  State<BoxesScreen> createState() => _BoxesScreenState();
}

class _BoxesScreenState extends State<BoxesScreen> with SingleTickerProviderStateMixin, BreathLed {
  BoxDrawing _boxes = BoxDrawing();
  @override
  double get holdSensitivity => 0.5;
  double _since = 9; // since the last box closed
  int? _said;
  int? _part;
  List<HighScore> _best = const [];
  bool _saved = false;

  @override
  void initState() {
    super.initState();
    HighScores.of('boxes').then((b) => mounted ? setState(() => _best = b) : null);
  }

  @override
  void onBreath(double dt, bool? breathingIn) {
    _since += dt;
    final box = _boxes.tick(dt, breathingIn, air: breath.fine ? breath.flow : null, heldFor: breath.heldFor, since: breath.since);
    if (box != null) {
      _since = 0;
      _said = box.square;
      box.square >= 85 ? HapticFeedback.heavyImpact() : HapticFeedback.lightImpact();
    }
    if (_boxes.part != _part) {
      _part = _boxes.part;
      if (_part != null) HapticFeedback.selectionClick();
    }
  }

  Future<void> _keepScore() async {
    if (_saved || _boxes.done.isEmpty) return;
    _saved = true;
    await HighScores.add('boxes', HighScore(_boxes.score, _boxes.done.length, DateTime.now()));
  }

  @override
  void dispose() {
    _keepScore();
    super.dispose();
  }

  Future<void> _complete() async {
    paused = true;
    await _keepScore();
    const side = 1000.0;
    final rec = ui.PictureRecorder();
    BoxesPainter(_boxes, 9, paper: Look.light, art: true).paint(Canvas(rec), const Size(side, side));
    final pic = rec.endRecording();
    final img = await pic.toImage(side.round(), side.round());
    pic.dispose();
    if (!mounted) return img.dispose();
    final kept = await completeDrawing(context, img, 'Breath Boxes');
    img.dispose();
    if (!mounted) return;
    if (kept) {
      Navigator.of(context).pop();
    } else {
      setState(() => paused = false);
    }
  }

  static const _words = ['Inhale', 'Hold', 'Exhale', 'Hold'];

  BreathCue get _cue {
    if (!sensed) return const BreathCue(BreathCue.waiting, id: 'box');
    final p = _boxes.part, side = _boxes.sideNow.ceil();
    if (p == null) return BreathCue(_words[0], id: 'box', count: side, next: _words[1]);
    // (this side is done: on to the next, which is what the panel now says)
    if (_boxes.left <= 0) return BreathCue(_words[(p + 1) % 4], id: 'box', count: side, change: true, next: _words[(p + 2) % 4]);
    return BreathCue(_words[p], id: 'box', count: _boxes.left.ceil(), next: _words[(p + 1) % 4]);
  }

  @override
  Widget build(BuildContext context) {
    final ink = pageInk;
    return BreathePage(
      title: 'Breath Boxes',
      trailing: _best.isEmpty ? null : Text('Best ${_best.first.score}', style: TextStyle(color: ink.withValues(alpha: 0.7))),
      child: PictureAndControls(
        picture: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Center(
            child: AspectRatio(
              aspectRatio: 1,
              child: CustomPaint(painter: BoxesPainter(_boxes, _since, paper: Look.light)),
            ),
          ),
        ),
        controls: [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 16),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            _cue,
            const SizedBox(height: 4),
            Text(
              _said != null && _since < 4 ? (_said! >= 95 ? 'Perfect. $_said% square' : _said! >= 85 ? 'Beautiful. $_said% square' : '$_said% square') : (_boxes.done.isEmpty ? 'A good box fills with colour' : '${_boxes.done.length} drawn · ${_boxes.score}'),
              style: TextStyle(color: ink.withValues(alpha: 0.7), fontSize: 15),
            ),
          ]),
        ),
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          IconButton(
              key: const ValueKey('box-smaller'),
              tooltip: 'Smaller next box',
              onPressed: () => setState(_boxes.smaller),
              icon: Icon(Icons.remove, color: ink)),
          SizedBox(
            width: 150,
            child: Text('Next box: ${_boxes.side.toStringAsFixed(_boxes.side % 1 == 0 ? 0 : 1)} s a side',
                textAlign: TextAlign.center, style: TextStyle(color: ink, fontSize: 14)),
          ),
          IconButton(
              key: const ValueKey('box-bigger'),
              tooltip: 'Bigger next box',
              onPressed: () => setState(_boxes.bigger),
              icon: Icon(Icons.add, color: ink)),
        ]),
        const SizedBox(height: 6),
        Wrap(alignment: WrapAlignment.center, spacing: 10, runSpacing: 8, children: [
          for (final (l, name) in const [(BoxLayout.lattice, 'Lattice'), (BoxLayout.tunnel, 'Tunnel')])
            ChoiceChip(
              label: Text(name),
              selected: _boxes.layout == l,
              onSelected: (_) => setState(() => _boxes.layout = l),
              labelStyle: TextStyle(color: _boxes.layout == l ? onAccent : ink),
              selectedColor: AppTheme.primary,
              backgroundColor: ink.withValues(alpha: 0.08),
              side: BorderSide.none,
              showCheckmark: false,
            ),
          FilledButton.icon(
            key: const ValueKey('complete-drawing'),
            style: FilledButton.styleFrom(backgroundColor: AppTheme.primary, foregroundColor: onAccent),
            onPressed: _boxes.done.isEmpty ? null : _complete,
            icon: const Icon(Icons.brush_outlined, size: 18),
            label: const Text('Complete the drawing'),
          ),
        ]),
        const SizedBox(height: 14),
      ]),
    );
  }
}

/// The boxes made so far and the one under the pen. A box's size on the page
/// follows the length of its sides; how square it is shows in its shape.
class BoxesPainter extends CustomPainter {
  final BoxDrawing d;
  final double since;
  final bool paper;
  /// For the drawing: only the finished boxes, no guide.
  final bool art;
  BoxesPainter(this.d, this.since, {required this.paper, this.art = false});

  double _scale(double side) => side / BoxDrawing.largest;

  /// Where box [i] sits: its middle and the width of a perfect box there.
  (Offset, double) _place(int i, double side, int count, Size s) {
    final w = s.shortestSide;
    if (d.layout == BoxLayout.tunnel) {
      // the newest nearest; older ones going away down the tunnel, turning
      // slightly aside
      final depth = (count - 1 - i) - (art ? 0 : (1 - easeOut(since / 1.2)));
      // (the one just closed steps well back, clear inside the box being drawn;
      // each before it a little further. User, 29 Dec 2026: the two were nearly
      // the same size)
      final k = art ? math.pow(0.8, depth).toDouble() : tunnelSize(depth + 1);
      final away = Offset(math.sin(i * 0.5) * 0.05, math.cos(i * 0.37) * 0.04) * w * (1 - k);
      return (s.center(Offset.zero) + away, w * 0.92 * _scale(side) * k);
    }
    // woven: each overlaps its neighbours, so their sides make a lattice
    final across = math.max(2, math.sqrt(math.max(count, 4)).ceil());
    final cell = w / (across + 0.45);
    final row = i ~/ across, col = row.isEven ? i % across : across - 1 - i % across;
    return (Offset(cell * (col + 0.7), w - cell * (row + 0.7)), cell * 1.4 * _scale(side));
  }

  /// How large a finished box is drawn in the tunnel, [back] steps behind the
  /// one being drawn (0: as large as it).
  static double tunnelSize(double back) => back <= 1 ? 1 - 0.4 * math.max(0, back) : 0.6 * math.pow(0.8, back - 1).toDouble();

  /// [w], or as much less as it takes to keep sides drawn long on the page.
  double _fit(Iterable<Offset> pts, Offset c, double w, Size s) {
    for (final p in pts) {
      final x = p.dx - 0.5, y = 0.5 - p.dy;
      for (final (off, room) in [(x, s.width - c.dx), (-x, c.dx), (y, s.height - c.dy), (-y, c.dy)]) {
        if (off > 0.5) w = math.min(w, room / off);
      }
    }
    return w;
  }

  /// How richly a box is filled: not at all below 70% square, wholly at 95%.
  static double _fills(BreathBox b) => b.square < 70 ? 0 : 0.35 + 0.65 * ((b.square - 70) / 25).clamp(0.0, 1.0);

  /// Its colour: each a step on from the last, so a run of good ones makes a
  /// patchwork.
  static Color paintOf(int i, BreathBox b, {required bool paper}) {
    final h = (200 + i * 47 + (b.side - 4) * 25) % 360.0;
    return paper ? HSLColor.fromAHSL(1, h, 0.5, 0.52).toColor() : HSLColor.fromAHSL(1, h, 0.7, 0.62).toColor();
  }

  Path _path(List<Offset> pts, Offset middle, double size) {
    // (a perfect box is centred; a narrow or wide one keeps its left side)
    Offset at(Offset p) => middle + Offset(p.dx - 0.5, 0.5 - p.dy) * size;
    final path = Path()..moveTo(at(pts.first).dx, at(pts.first).dy);
    for (final p in pts.skip(1)) {
      path.lineTo(at(p).dx, at(p).dy);
    }
    return path;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final count = d.done.length + (d.layout == BoxLayout.lattice && !art ? 1 : 0);
    final thin = size.shortestSide / 170;
    for (final (i, b) in d.done.indexed) {
      final line = BoxDrawing.outline(b);
      final (c, wide) = _place(i, b.side, math.max(count, d.done.length), size);
      final w = _fit(line, c, wide, size);
      if (w < 3) continue;
      final colour = boxColour(b.square, b.side, paper: paper);
      final path = _path(line, c, w);
      final glow = _fills(b);
      if (glow > 0) {
        // the reward: a well-formed box fills with colour as it closes,
        // richer the squarer it is; the best shine (user, 28 Dec 2026)
        final up = art || i < d.done.length - 1 ? 1.0 : easeOut((since / 1.6).clamp(0.0, 1.0));
        final box = path.getBounds(), hue = paintOf(i, b, paper: paper);
        canvas.save();
        canvas.clipPath(path);
        final to = Rect.fromLTRB(box.left, box.bottom - box.height * up, box.right, box.bottom);
        canvas.drawRect(
            to,
            Paint()
              ..blendMode = paper ? BlendMode.multiply : BlendMode.srcOver
              ..shader = ui.Gradient.linear(box.bottomLeft, box.topRight, [
                hue.withValues(alpha: (paper ? 0.85 : 0.9) * glow),
                Color.lerp(hue, Colors.white, 0.35)!.withValues(alpha: (paper ? 0.6 : 0.65) * glow),
              ]));
        if (!art && i == d.done.length - 1 && since < 1.8) {
          // a sweep of light across it
          final at = Offset.lerp(box.topLeft, box.bottomRight, since / 1.2)!;
          canvas.drawCircle(at, box.width * 0.6,
              Paint()..shader = ui.Gradient.radial(at, box.width * 0.6, [Colors.white.withValues(alpha: 0.55 * glow * (1 - since / 1.8)), Colors.white.withValues(alpha: 0)]));
        }
        canvas.restore();
      }
      final fresh = !art && i == d.done.length - 1 ? 1 - (since / 1.5).clamp(0.0, 1.0) : 0.0;
      if (!paper) {
        canvas.drawPath(
            path,
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = thin * (4 + 6 * fresh)
              ..strokeJoin = StrokeJoin.round
              ..maskFilter = MaskFilter.blur(BlurStyle.normal, thin * 3)
              ..color = colour.withValues(alpha: 0.3 + 0.4 * fresh));
      }
      canvas.drawPath(
          path,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = thin * 1.7
            ..strokeCap = StrokeCap.round
            ..strokeJoin = StrokeJoin.round
            ..color = colour);
    }
    if (art) return;
    // the box to draw, faint, and the pen's line over it
    final ink = paper ? const Color(0xFF243B58) : Colors.white;
    final tunnel = d.layout == BoxLayout.tunnel;
    final (c, wide) = tunnel
        ? (size.center(Offset.zero), size.shortestSide * 0.92 * _scale(d.sideNow))
        : _place(d.done.length, d.sideNow, count, size);
    final w = _fit([...?d.pen?.$1, if (d.guide case final g?) g], c, wide, size);
    canvas.drawPath(
        _path(const [Offset.zero, Offset(0, 1), Offset(1, 1), Offset(1, 0), Offset.zero], c, w),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = thin
          ..color = ink.withValues(alpha: 0.28));
    final pen = d.pen;
    if (pen == null) return;
    final light = paper ? const Color(0xFF2B6FAE) : const Color(0xFFFFF0C8);
    canvas.drawPath(
        _path(pen.$1, c, w),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = thin * 2.2
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round
          ..color = light);
    if (d.guide case final g?) {
      // just ahead, the way the breath is going
      canvas.drawCircle(
          c + Offset(g.dx - 0.5, 0.5 - g.dy) * w,
          thin * 3.4,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = thin
            ..color = ink.withValues(alpha: 0.6));
    }
    final tip = c + Offset(pen.$2.dx - 0.5, 0.5 - pen.$2.dy) * w;
    final r = thin * 7;
    canvas.drawCircle(tip, r, Paint()..shader = ui.Gradient.radial(tip, r, [light.withValues(alpha: 0.8), light.withValues(alpha: 0)]));
    canvas.drawCircle(tip, thin * 2.2, Paint()..color = light);
  }

  @override
  bool shouldRepaint(BoxesPainter old) => true;
}
