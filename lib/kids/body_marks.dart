import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import 'child_body.dart';

/// What a child marks on their own body for "where do you feel it?"
/// (review, 23 Dec 2026: colouring in, as the body-map studies do: extent,
/// shape, several places, everywhere or nowhere; never a dropped token):
/// a felt-tip line, a STAIN where the finger rests (holding still makes it
/// bigger and stronger: intensity without drawing skill), the whole body
/// washed ("Everywhere"), or a mark off to the side ("Not in my body").
enum MarkKind { line, stain, everywhere, outside }

class BodyMark {
  final MarkKind kind;
  final Color colour;
  /// In body pixels (ChildBody.size); a stain: its centre.
  final List<Offset> points;
  /// A stain's radius (body pixels).
  double radius;
  BodyMark(this.kind, this.colour, [List<Offset>? points, this.radius = 0]) : points = points ?? [];

  static const stainFrom = 16.0, stainTo = 80.0;

  /// Where "Not in my body" goes: beside the body, at its middle.
  static const outsideAt = Offset(560, 470);

  /// Kept with a page: [kind index, colour, radius, x, y, x, y ...].
  List<num> toJson() {
    final out = <num>[kind.index, colour.toARGB32(), radius.round()];
    Offset? last;
    for (final (i, p) in points.indexed) {
      if (last != null && i < points.length - 1 && (p - last).distance < 5) continue;
      out.addAll([p.dx.round(), p.dy.round()]);
      last = p;
    }
    return out;
  }

  factory BodyMark.fromJson(List<dynamic> j) {
    final m = BodyMark(MarkKind.values[(j[0] as num).toInt()], Color((j[1] as num).toInt()), null, (j[2] as num).toDouble());
    for (var i = 3; i + 1 < j.length; i += 2) {
      m.points.add(Offset((j[i] as num).toDouble(), (j[i + 1] as num).toDouble()));
    }
    return m;
  }
}

/// Paints [marks] on the body ([body] = its outline in body pixels): lines
/// and stains kept inside it, "everywhere" a wash over all of it, "not in my
/// body" a soft blot beside it. In body pixels (the caller scales).
/// [least] is the smallest a line or stain may be drawn (body pixels): a
/// thumbnail (My book's page corner) draws them big enough to read.
void paintBodyMarks(Canvas canvas, Path body, List<BodyMark> marks, {double least = 0}) {
  if (marks.isEmpty) return;
  for (final (i, m) in marks.where((m) => m.kind == MarkKind.outside).indexed) {
    // (several: one under another)
    final c = BodyMark.outsideAt + Offset(0, 84.0 * i);
    canvas.drawCircle(
        c,
        34,
        Paint()
          ..shader = RadialGradient(colors: [m.colour.withValues(alpha: 0.85), m.colour.withValues(alpha: 0)], stops: const [0.55, 1])
              .createShader(Rect.fromCircle(center: c, radius: 34)));
  }
  canvas.save();
  canvas.clipPath(body);
  for (final m in marks) {
    switch (m.kind) {
      case MarkKind.everywhere:
        canvas.drawPath(body, Paint()..color = m.colour.withValues(alpha: 0.42));
      case MarkKind.stain:
        if (m.points.isEmpty) continue;
        final c = m.points.first;
        // (a thumbnail: as strong as the strongest, or it reads as nothing)
        final strength = least > 0
            ? 1.0
            : ((m.radius - BodyMark.stainFrom) / (BodyMark.stainTo - BodyMark.stainFrom)).clamp(0.0, 1.0);
        final radius = math.max(m.radius, least * 1.4);
        canvas.drawCircle(
            c,
            radius,
            Paint()
              ..shader = RadialGradient(colors: [
                m.colour.withValues(alpha: 0.55 + 0.4 * strength),
                m.colour.withValues(alpha: 0.35 + 0.3 * strength),
                m.colour.withValues(alpha: 0),
              ], stops: const [0, 0.6, 1])
                  .createShader(Rect.fromCircle(center: c, radius: radius)));
      case MarkKind.line:
        if (m.points.isEmpty) continue;
        final pen = Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = math.max(16, least)
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round
          ..color = m.colour;
        if (m.points.length == 1) {
          canvas.drawCircle(m.points.first, math.max(8, least / 2), Paint()..color = m.colour);
          continue;
        }
        final path = Path()..moveTo(m.points.first.dx, m.points.first.dy);
        for (final p in m.points.skip(1)) {
          path.lineTo(p.dx, p.dy);
        }
        canvas.drawPath(path, pen);
      case MarkKind.outside:
        break;
    }
  }
  canvas.restore();
}

/// The child's body to colour on: with [pen] set, a moving finger draws a
/// felt-tip line and a resting one grows a stain. [marks] grows as they go
/// ([onMark] after each change).
class BodyMapCanvas extends StatefulWidget {
  final List<BodyMark> marks;
  final Color? pen;
  final VoidCallback? onMark;
  final Map<String, PartLight> lit;
  const BodyMapCanvas({super.key, required this.marks, this.pen, this.onMark, this.lit = const {}});

  @override
  State<BodyMapCanvas> createState() => _BodyMapCanvasState();
}

class _BodyMapCanvasState extends State<BodyMapCanvas> with SingleTickerProviderStateMixin {
  BodyMark? _line, _stain;
  Offset? _restAt;
  Duration _restFrom = Duration.zero, _now = Duration.zero;
  late final Ticker _ticker = createTicker(_tick);

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }

  Offset _toBody(Offset local, Size box) {
    final r = ChildBody.fit(box);
    final k = r.width / ChildBody.size.width;
    return (local - r.topLeft) / k;
  }

  // a finger resting still a moment: a stain grows under it
  void _tick(Duration t) {
    _now = t;
    final at = _restAt;
    if (at == null) return;
    final held = (t - _restFrom).inMilliseconds;
    if (held < 300) return;
    final grow = math.min(1.0, (held - 300) / 2600);
    final r = BodyMark.stainFrom + (BodyMark.stainTo - BodyMark.stainFrom) * Curves.easeOut.transform(grow);
    setState(() {
      if (_stain == null) {
        // (the dot the line began with becomes the stain)
        if (_line != null && _line!.points.length <= 2) widget.marks.remove(_line);
        _line = null;
        _stain = BodyMark(MarkKind.stain, widget.pen!, [at], r);
        widget.marks.add(_stain!);
        widget.onMark?.call();
      } else {
        _stain!.radius = r;
      }
    });
  }

  void _down(Offset local, Size box) {
    final pen = widget.pen;
    if (pen == null) return;
    final p = _toBody(local, box);
    _line = BodyMark(MarkKind.line, pen, [p]);
    widget.marks.add(_line!);
    _stain = null;
    _restAt = p;
    _restFrom = _now;
    if (!_ticker.isActive) _ticker.start();
    widget.onMark?.call();
    setState(() {});
  }

  void _move(Offset local, Size box) {
    final p = _toBody(local, box);
    final rest = _restAt;
    if (rest != null && (p - rest).distance > 8) {
      // moving: drawing a line again (a new one after a stain)
      _restAt = p;
      _restFrom = _now;
      if (_stain != null) {
        _stain = null;
        _line = BodyMark(MarkKind.line, widget.pen!, [p]);
        widget.marks.add(_line!);
      }
    }
    final l = _line;
    if (l != null && (p - l.points.last).distance > 3) setState(() => l.points.add(p));
  }

  void _up() {
    _restAt = null;
    _line = null;
    _stain = null;
    _ticker.stop();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
        final size = box.biggest;
        return Listener(
          behavior: HitTestBehavior.opaque,
          onPointerDown: (e) => _down(e.localPosition, size),
          onPointerMove: (e) => _move(e.localPosition, size),
          onPointerUp: (_) => _up(),
          onPointerCancel: (_) => _up(),
          child: ChildBodyFigure(key: const ValueKey('body-map'), marks: widget.marks, lit: widget.lit),
        );
      });
}
