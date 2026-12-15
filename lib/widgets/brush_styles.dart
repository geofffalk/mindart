import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:perfect_freehand/perfect_freehand.dart';

import '../models/brush_settings.dart';
import 'paint_canvas.dart' show DrawnPath, strokePressures;

/// The expressive brushes: spray can, marker, charcoal, watercolour and
/// oils. Each is drawn from the stroke's points, with randomness seeded by
/// the stroke itself (so a drawing looks the same every time it is drawn);
/// a finished stroke's shapes are worked out once and kept.

/// How far a stroke's marks reach beyond its points (for its bounds).
double nibReach(BrushSettings s) => switch (s.nib) {
      BrushNib.spray => _sprayRadius(s) + 2,
      BrushNib.marker => _markerWidth(s) / 2 + 2,
      BrushNib.charcoal => _charcoalWidth(s) / 2 + 2,
      BrushNib.watercolour => _watercolourSize(s) / 2 + 6,
      BrushNib.oil => _oilWidth(s) / 2 + 2,
      _ => s.size + 2,
    };

/// Draws [p] with its expressive nib; false if the nib isn't one of these.
bool drawExpressive(Canvas canvas, DrawnPath p, {ui.Image? grain}) {
  switch (p.settings.nib) {
    case BrushNib.spray:
      _spray(canvas, p);
    case BrushNib.marker:
      _marker(canvas, p);
    case BrushNib.charcoal:
      _charcoal(canvas, p, grain);
    case BrushNib.watercolour:
      _watercolour(canvas, p);
    case BrushNib.oil:
      _oil(canvas, p);
    default:
      return false;
  }
  return true;
}

// ------------------------------------------------------------------ shared

/// A small, fast, seeded random source.
class _Rng {
  int _s;
  _Rng(int seed) : _s = (seed & 0x7fffffff) | 1;
  double next() {
    _s ^= (_s << 13) & 0x7fffffff;
    _s ^= _s >> 17;
    _s ^= (_s << 5) & 0x7fffffff;
    return (_s & 0xffffff) / 0x1000000;
  }
}

int _seedOf(DrawnPath p) {
  final a = p.points.first;
  return (a.dx * 73856093).round() ^ (a.dy * 19349663).round() ^ p.settings.color.toARGB32();
}

/// The stroke resampled every [spacing] units: point, direction, and how
/// long the finger took over that stretch (ms; 0 if unknown).
List<(Offset, Offset, double)> _samples(DrawnPath p, double spacing) {
  final pts = p.points, times = p.times;
  final out = <(Offset, Offset, double)>[];
  if (pts.length == 1) return [(pts.first, const Offset(1, 0), 0)];
  var carry = 0.0;
  for (var i = 1; i < pts.length; i++) {
    final a = pts[i - 1], b = pts[i];
    final seg = (b - a).distance;
    if (seg < 0.0001) continue;
    final dir = (b - a) / seg;
    final dt = i < times.length ? (times[i] - times[i - 1]).abs().toDouble() : 0.0;
    var d = spacing - carry;
    while (d <= seg) {
      out.add((a + dir * d, dir, dt * spacing / seg));
      d += spacing;
    }
    carry = seg - (d - spacing);
  }
  if (out.isEmpty) out.add((pts.first, const Offset(1, 0), 0));
  return out;
}

/// Directions smoothed over a few samples (so normals don't flicker).
List<Offset> _smoothDirs(List<(Offset, Offset, double)> s) {
  return [
    for (var i = 0; i < s.length; i++)
      () {
        var d = Offset.zero;
        for (var k = math.max(0, i - 3); k <= math.min(s.length - 1, i + 3); k++) {
          d += s[k].$2;
        }
        return d.distance < 0.001 ? s[i].$2 : d / d.distance;
      }(),
  ];
}

/// The polyline offset sideways by [off] (with [jitter] wander), along
/// samples [s] and their directions [dirs].
Path _offsetLine(List<(Offset, Offset, double)> s, List<Offset> dirs, double Function(int i) off) {
  final path = Path();
  for (var i = 0; i < s.length; i++) {
    final n = Offset(-dirs[i].dy, dirs[i].dx);
    final q = s[i].$1 + n * off(i);
    i == 0 ? path.moveTo(q.dx, q.dy) : path.lineTo(q.dx, q.dy);
  }
  if (s.length == 1) path.lineTo(s.first.$1.dx + 0.01, s.first.$1.dy);
  return path;
}

/// The stroke's outline (perfect_freehand), [size] across.
Path _outline(DrawnPath p, double size, {double thinning = 0.3}) {
  final pressure = strokePressures(p);
  final input = [
    for (var i = 0; i < p.points.length; i++) PointVector(p.points[i].dx, p.points[i].dy, pressure[i]),
  ];
  final options = StrokeOptions(
    size: size,
    thinning: thinning,
    smoothing: 0.65,
    streamline: 0.35,
    simulatePressure: false,
    isComplete: p.complete,
  );
  return Path()..addPolygon(getStroke(input, options: options), true);
}

Color _shade(Color c, double dl) {
  final h = HSLColor.fromColor(c);
  return h.withLightness((h.lightness + dl).clamp(0.0, 1.0)).toColor();
}

T _cached<T>(DrawnPath p, T Function() build) {
  if (p.complete && p.renderCache is T) return p.renderCache as T;
  final v = build();
  if (p.complete) p.renderCache = v;
  return v;
}

// ------------------------------------------------------------------ spray can

double _sprayRadius(BrushSettings s) => s.size * 1.6 + 6;

/// A soft cloud of fine dots that builds up where the can lingers: moving
/// fast gives a light dusting, holding still a dense patch with overspray.
void _spray(Canvas canvas, DrawnPath p) {
  final r = _sprayRadius(p.settings);
  final dots = _cached<Float32List>(p, () {
    final rng = _Rng(_seedOf(p));
    final list = <double>[];
    final samples = _samples(p, math.max(1.5, r * 0.22));
    for (final (c, _, dt) in samples) {
      // lingering (more time over the same stretch) lays down more paint
      final base = p.points.length == 1 ? 70.0 : 5 + dt * 0.45;
      final count = (base * (r / 14)).clamp(3, 90).round();
      for (var k = 0; k < count; k++) {
        final a = rng.next() * math.pi * 2;
        // gaussian-ish: most near the middle, a little overspray
        final u = math.max(rng.next(), 1e-4);
        final d = r * math.min(1.25, math.sqrt(-2 * math.log(u)) * 0.42);
        list
          ..add(c.dx + math.cos(a) * d)
          ..add(c.dy + math.sin(a) * d);
      }
    }
    return Float32List.fromList(list);
  });
  canvas.drawRawPoints(
    ui.PointMode.points,
    dots,
    Paint()
      ..color = p.settings.color.withValues(alpha: p.settings.opacity * 0.6)
      ..strokeWidth = math.max(1.2, r / 16)
      ..strokeCap = StrokeCap.round,
  );
}

// ------------------------------------------------------------------ marker

double _markerWidth(BrushSettings s) => s.size * 1.8 + 4;

/// Flat, slightly see-through ink with a chisel end, darker where strokes
/// cross (one stroke never darkens itself).
void _marker(Canvas canvas, DrawnPath p) {
  final path = Path()..moveTo(p.points.first.dx, p.points.first.dy);
  for (final q in p.points.skip(1)) {
    path.lineTo(q.dx, q.dy);
  }
  if (p.points.length == 1) path.lineTo(p.points.first.dx + 0.01, p.points.first.dy);
  canvas.drawPath(
    path,
    Paint()
      ..style = PaintingStyle.stroke
      ..color = p.settings.color.withValues(alpha: p.settings.opacity * 0.6)
      ..strokeWidth = _markerWidth(p.settings)
      ..strokeCap = StrokeCap.square
      ..strokeJoin = StrokeJoin.round
      ..isAntiAlias = true,
  );
}

// ------------------------------------------------------------------ charcoal

double _charcoalWidth(BrushSettings s) => s.size * 2.2 + 6;

/// Soft, wide and grainy: a body of colour broken up by the paper's grain,
/// with a few finer streaks through it and ragged edges.
void _charcoal(Canvas canvas, DrawnPath p, ui.Image? grain) {
  final w = _charcoalWidth(p.settings);
  final (body, streaks) = _cached<(Path, List<Path>)>(p, () {
    final s = _samples(p, 2);
    final dirs = _smoothDirs(s);
    final rng = _Rng(_seedOf(p));
    const n = 5;
    return (
      _outline(p, w, thinning: 0.2),
      [
        for (var k = 0; k < n; k++)
          () {
            final base = (k / (n - 1) - 0.5) * w * 0.9;
            final f = 0.05 + rng.next() * 0.1, ph = rng.next() * 6.28;
            return _offsetLine(s, dirs, (i) => base + math.sin(i * f + ph) * w * 0.06);
          }(),
      ],
    );
  });
  Paint grainy(double alpha, double scale) {
    final colour = p.settings.color.withValues(alpha: p.settings.opacity * alpha);
    final paint = Paint()..isAntiAlias = true;
    if (grain == null) return paint..color = colour;
    return paint
      ..shader = ImageShader(grain, TileMode.repeated, TileMode.repeated,
          (Matrix4.identity()..scaleByDouble(1 / scale, 1 / scale, 1, 1)).storage)
      ..colorFilter = ColorFilter.mode(colour, BlendMode.srcIn);
  }

  // the body: coarse grain, soft at the edges
  canvas.drawPath(body, grainy(0.55, 2.4)..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.2));
  // finer streaks dragged through it
  final streak = grainy(0.35, 1.5)
    ..style = PaintingStyle.stroke
    ..strokeWidth = w / 10
    ..strokeCap = StrokeCap.round;
  for (final line in streaks) {
    canvas.drawPath(line, streak);
  }
}

// ------------------------------------------------------------------ watercolour

double _watercolourSize(BrushSettings s) => s.size * 2.4 + 8;

/// A see-through wash with soft, bleeding edges and a darker rim where the
/// paint pools; washes laid over each other darken.
void _watercolour(Canvas canvas, DrawnPath p) {
  final size = _watercolourSize(p.settings);
  // one shape (the outline of a curving stroke overlaps itself; drawn as is,
  // its rim showed circles inside the wash)
  final outline = _cached<Path>(p, () {
    final o = _outline(p, size, thinning: 0.35);
    return Path.combine(PathOperation.union, o, Path()..addRect(Rect.fromCircle(center: p.points.first, radius: 0.01)));
  });
  final c = p.settings.color, o = p.settings.opacity;
  // the wash, bleeding a little at its edge
  canvas.drawPath(
      outline,
      Paint()
        ..color = c.withValues(alpha: 0.22 * o)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2.2));
  // a second, slightly shifted wash: uneven, as real paint dries
  canvas.save();
  canvas.translate(size * 0.04, size * 0.03);
  canvas.drawPath(outline, Paint()..color = c.withValues(alpha: 0.1 * o));
  canvas.restore();
  // the darker rim where the paint pooled as it dried
  canvas.drawPath(
      outline,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.max(1.2, size * 0.05)
        ..color = _shade(c, -0.12).withValues(alpha: 0.32 * o)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 0.8));
}

// ------------------------------------------------------------------ oils

double _oilWidth(BrushSettings s) => s.size * 1.8 + 6;

/// Thick, opaque paint with the brush's bristles showing as streaks of
/// lighter and darker colour, and a highlight along one edge, as if raised.
void _oil(Canvas canvas, DrawnPath p) {
  final w = _oilWidth(p.settings);
  final (outline, bristles) = _cached<(Path, List<(Path, double)>)>(p, () {
    final s = _samples(p, 2);
    final dirs = _smoothDirs(s);
    final rng = _Rng(_seedOf(p));
    const n = 9;
    final streaks = <(Path, double)>[
      for (var k = 0; k < n; k++)
        () {
          final base = (k / (n - 1) - 0.5) * w * 0.8;
          final shade = (rng.next() - 0.5) * 0.36;
          final wobble = rng.next() * 6.28;
          return (_offsetLine(s, dirs, (i) => base + math.sin(i * 0.15 + wobble) * w * 0.03), shade);
        }(),
    ];
    return (_outline(p, w, thinning: 0.15), streaks);
  });
  final c = p.settings.color, o = p.settings.opacity;
  canvas.drawPath(outline, Paint()..color = c.withValues(alpha: o));
  canvas.save();
  canvas.clipPath(outline);
  final streak = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = w / 9
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;
  for (final (line, shade) in bristles) {
    canvas.drawPath(line, streak..color = _shade(c, shade).withValues(alpha: 0.6 * o));
  }
  // the raised paint catching the light along its upper edge
  if (bristles.isNotEmpty) {
    canvas.drawPath(
        bristles.first.$1,
        streak
          ..strokeWidth = w / 12
          ..color = _shade(c, 0.25).withValues(alpha: 0.35 * o));
  }
  canvas.restore();
}
