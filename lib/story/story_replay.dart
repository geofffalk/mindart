import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../widgets/paint_canvas.dart';

/// A drawing being made, for story videos: its strokes, fills, text and
/// shapes in the order they were made, round by round; each time it was
/// enhanced the AI image condenses out of mist and the drawing carries on
/// over it. Ends holding the finished drawing.
class Replay {
  final List<CanvasSnapshot> rounds;
  late final List<_Step> _steps;
  late final double _total;
  /// The part of the drawing that has anything on it (drawing coordinates).
  late final Rect area;

  /// The last part of the clip holds the finished drawing.
  static const hold = 0.22;

  Replay(this.rounds) {
    final steps = <_Step>[];
    for (var r = 0; r < rounds.length; r++) {
      final snap = rounds[r];
      if (r > 0 && snap.base != null) steps.add(_Step(r, -1, 0)); // the AI image appears
      var path = 0;
      for (var k = 0; k < snap.history.length; k++) {
        final op = snap.history[k];
        var units = 4.0;
        if (op == 'path' && path < snap.paths.length) {
          units = (snap.paths[path].points.length / 6).clamp(1.0, 18.0);
          path++;
        }
        steps.add(_Step(r, k, units));
      }
    }
    // the AI images take a fair share of the time, whatever was drawn
    final drawn = steps.fold<double>(0, (a, s) => a + s.units);
    for (var i = 0; i < steps.length; i++) {
      if (steps[i].op < 0) steps[i] = _Step(steps[i].round, -1, math.max(10.0, drawn * 0.14));
    }
    _steps = steps;
    _total = steps.fold<double>(0, (a, s) => a + s.units);
    area = _areaOf(rounds);
  }

  bool get isEmpty => _steps.isEmpty;

  static Rect _areaOf(List<CanvasSnapshot> rounds) {
    Rect? box;
    void add(Rect r) => box = box == null ? r : box!.expandToInclude(r);
    for (final s in rounds) {
      for (final p in s.paths) {
        if (p.isEmpty || p.mask) continue;
        var b = Rect.fromPoints(p.points.first, p.points.first);
        for (final q in p.points) {
          b = b.expandToInclude(Rect.fromPoints(q, q));
        }
        add(b.inflate(p.settings.size));
      }
      for (final f in s.fills) {
        if (!f.isEmpty && !f.mask) add(f.rect);
      }
      for (final i in s.items) {
        if (i != null && !i.mask) add(i.bounds);
      }
      if (s.base != null) add(s.base!.rect);
    }
    final world = Offset.zero & rounds.last.worldSize;
    final crop = rounds.last.crop;
    final b = box ?? world;
    final out = (crop ?? b).inflate(math.max(b.width, b.height) * 0.04);
    return out.width < 1 || out.height < 1 ? world : out;
  }

  /// Paints the replay at [progress] (0..1 of its clip) into [box].
  void paint(Canvas canvas, Rect box, double progress, {Color? sheet}) {
    if (rounds.isEmpty) return;
    final fit = math.min(box.width / area.width, box.height / area.height);
    final size = Size(area.width * fit, area.height * fit);
    final at = Offset(box.center.dx - size.width / 2, box.center.dy - size.height / 2);
    canvas.save();
    canvas.translate(at.dx, at.dy);
    canvas.clipRRect(RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(size.shortestSide * 0.03)));
    final offset = -area.topLeft * fit;
    if (sheet != null) canvas.drawRect(Offset.zero & size, Paint()..color = sheet);

    void draw(CanvasSnapshot s, int ops, {DrawnPath? current}) {
      PaintCanvasPainter(
        paths: s.paths,
        fills: s.fills,
        operationHistory: s.history.sublist(0, ops.clamp(0, s.history.length)),
        currentPath: current,
        items: s.items,
        layers: s.layers,
        base: s.base,
        ground: s.ground,
        scale: fit,
        offset: offset,
      ).paint(canvas, size);
    }

    final u = (progress / (1 - hold)).clamp(0.0, 1.0) * _total;
    if (u >= _total || _steps.isEmpty) {
      draw(rounds.last, rounds.last.history.length);
      canvas.restore();
      return;
    }
    var acc = 0.0;
    for (final step in _steps) {
      if (acc + step.units <= u) {
        acc += step.units;
        continue;
      }
      final f = step.units <= 0 ? 1.0 : (u - acc) / step.units;
      final snap = rounds[step.round];
      if (step.op < 0) {
        // the drawing so far dissolves into mist, and the AI image
        // condenses out of it
        final prev = rounds[step.round - 1];
        final e = f * f * (3 - 2 * f);
        canvas.saveLayer(Offset.zero & size, Paint()..color = Colors.white.withValues(alpha: 1 - e * 0.85));
        draw(prev, prev.history.length);
        canvas.restore();
        final blur = size.width * 0.03 * (1 - e);
        final layer = Paint()..color = Colors.white.withValues(alpha: e);
        if (blur > 0.3) layer.imageFilter = ui.ImageFilter.blur(sigmaX: blur, sigmaY: blur);
        canvas.saveLayer(Offset.zero & size, layer);
        draw(snap, 0);
        canvas.restore();
      } else {
        // everything before this op, and this one partly made
        DrawnPath? current;
        if (snap.history[step.op] == 'path') {
          final index = snap.history.sublist(0, step.op).where((o) => o == 'path').length;
          if (index < snap.paths.length) {
            final p = snap.paths[index];
            final n = math.max(1, (p.points.length * f).ceil());
            current = DrawnPath(
              points: p.points.sublist(0, n),
              settings: p.settings,
              times: p.times.length >= n ? p.times.sublist(0, n) : null,
              pressures: p.pressures != null && p.pressures!.length >= n ? p.pressures!.sublist(0, n) : null,
              symmetry: p.symmetry,
              centre: p.centre,
              layer: p.layer,
              mask: p.mask,
            );
          }
          draw(snap, step.op, current: current);
        } else {
          // a fill, text or shape: fades in
          draw(snap, step.op);
          canvas.saveLayer(Offset.zero & size, Paint()..color = Colors.white.withValues(alpha: f));
          // only this op over the rest: drawn again with it, clipped by alpha
          draw(snap, step.op + 1);
          canvas.restore();
        }
      }
      break;
    }
    canvas.restore();
  }
}

class _Step {
  /// Which round, and which op of its history (-1: the round's AI image
  /// appearing).
  final int round;
  final int op;
  final double units;
  const _Step(this.round, this.op, this.units);
}
