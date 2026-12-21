import 'dart:math' as math;

import 'package:flutter/painting.dart';

import 'canvas_items.dart';

/// Inner Beasties' stickers (user: the shapes, face parts and a few things,
/// in place of the Shapes tool): each drawn in the chosen colour, as lines
/// and solid parts in its box. Those with one closed outline can be filled
/// like any shape; the rest fill where their lines close, as drawings do.
class StickerParts {
  /// Drawn as lines, at the item's line width.
  final List<Path> lines;
  /// Drawn solid (pupils, a note's head).
  final List<Path> solids;
  /// Its one closed outline, if it has one: fillable as a shape.
  final Path? outline;
  const StickerParts(this.lines, [this.solids = const [], this.outline]);
}

/// The groups the stickers are offered in, in order.
const stickerGroups = <(String, List<ShapeKind>)>[
  ('Shapes', [ShapeKind.circle, ShapeKind.square, ShapeKind.triangle, ShapeKind.star, ShapeKind.heart, ShapeKind.pill]),
  ('Eyes', [ShapeKind.eyesRound, ShapeKind.eyesWide, ShapeKind.eyeOne, ShapeKind.eyesHappy, ShapeKind.eyesSleepy, ShapeKind.eyesCross]),
  ('Eyebrows', [ShapeKind.browsUp, ShapeKind.browsCross, ShapeKind.browsSad]),
  ('Mouths', [ShapeKind.mouthSmile, ShapeKind.mouthGrin, ShapeKind.mouthTongue, ShapeKind.mouthFrown, ShapeKind.mouthOpen, ShapeKind.mouthWobbly]),
  ('Things', [ShapeKind.sun, ShapeKind.cloud, ShapeKind.drop, ShapeKind.lightning, ShapeKind.flower, ShapeKind.moon,
    ShapeKind.sparkle, ShapeKind.speech, ShapeKind.thought, ShapeKind.music]),
];

StickerParts stickerParts(ShapeKind kind, Rect r) {
  Offset u(double x, double y) => Offset(r.left + x * r.width, r.top + y * r.height);
  Rect box(double x, double y, double w, double h) => Rect.fromCenter(center: u(x, y), width: w * r.width, height: h * r.height);
  Path oval(double x, double y, double w, double h) => Path()..addOval(box(x, y, w, h));
  Path poly(List<(double, double)> pts, {bool close = true}) {
    final p = Path();
    for (final (i, (x, y)) in pts.indexed) {
      final q = u(x, y);
      i == 0 ? p.moveTo(q.dx, q.dy) : p.lineTo(q.dx, q.dy);
    }
    return close ? (p..close()) : p;
  }

  Path curve(List<(double, double)> pts) {
    // a smooth line through the points
    final p = Path(), q = [for (final (x, y) in pts) u(x, y)];
    p.moveTo(q.first.dx, q.first.dy);
    for (var i = 0; i < q.length - 1; i++) {
      final a = i == 0 ? q[i] : q[i - 1], b = q[i], c = q[i + 1], d = i + 2 < q.length ? q[i + 2] : q[i + 1];
      final c1 = b + (c - a) / 6, c2 = c - (d - b) / 6;
      p.cubicTo(c1.dx, c1.dy, c2.dx, c2.dy, c.dx, c.dy);
    }
    return p;
  }

  Path arc(double x, double y, double w, double h, double from, double sweep) =>
      Path()..addArc(box(x, y, w, h), from, sweep);
  Path union(Iterable<Path> ps) => ps.reduce((a, b) => Path.combine(PathOperation.union, a, b));

  switch (kind) {
    // ---- eyes (two in a wide box)
    case ShapeKind.eyesRound:
      return StickerParts([oval(0.25, 0.5, 0.44, 0.9), oval(0.75, 0.5, 0.44, 0.9)],
          [oval(0.29, 0.55, 0.18, 0.36), oval(0.71, 0.55, 0.18, 0.36)]);
    case ShapeKind.eyesWide:
      return StickerParts([oval(0.25, 0.5, 0.4, 0.96), oval(0.75, 0.5, 0.4, 0.96)],
          [oval(0.25, 0.5, 0.1, 0.2), oval(0.75, 0.5, 0.1, 0.2)]);
    case ShapeKind.eyeOne:
      return StickerParts([oval(0.5, 0.5, 0.96, 0.96)], [oval(0.54, 0.56, 0.4, 0.4)], oval(0.5, 0.5, 0.96, 0.96));
    case ShapeKind.eyesHappy:
      return StickerParts([arc(0.25, 0.8, 0.42, 1.2, math.pi, math.pi), arc(0.75, 0.8, 0.42, 1.2, math.pi, math.pi)]);
    case ShapeKind.eyesSleepy:
      return StickerParts([
        for (final x in [0.25, 0.75]) ...[
          arc(x, 0.38, 0.42, 1.1, 0, math.pi),
          poly([(x - 0.21, 0.38), (x + 0.21, 0.38)], close: false),
        ]
      ], [oval(0.25, 0.62, 0.14, 0.26), oval(0.75, 0.62, 0.14, 0.26)]);
    case ShapeKind.eyesCross:
      return StickerParts([
        oval(0.25, 0.56, 0.42, 0.84),
        oval(0.75, 0.56, 0.42, 0.84),
        poly([(0.02, 0.1), (0.46, 0.4)], close: false),
        poly([(0.98, 0.1), (0.54, 0.4)], close: false),
      ], [oval(0.3, 0.64, 0.14, 0.28), oval(0.7, 0.64, 0.14, 0.28)]);
    // ---- eyebrows
    case ShapeKind.browsUp:
      return StickerParts([curve([(0.02, 0.8), (0.2, 0.2), (0.42, 0.55)]), curve([(0.58, 0.55), (0.8, 0.2), (0.98, 0.8)])]);
    case ShapeKind.browsCross:
      return StickerParts([poly([(0.02, 0.15), (0.44, 0.85)], close: false), poly([(0.98, 0.15), (0.56, 0.85)], close: false)]);
    case ShapeKind.browsSad:
      return StickerParts([poly([(0.02, 0.85), (0.44, 0.15)], close: false), poly([(0.98, 0.85), (0.56, 0.15)], close: false)]);
    // ---- mouths (a wide box)
    case ShapeKind.mouthSmile:
      return StickerParts([curve([(0.02, 0.15), (0.25, 0.75), (0.5, 0.92), (0.75, 0.75), (0.98, 0.15)])]);
    case ShapeKind.mouthFrown:
      return StickerParts([curve([(0.02, 0.88), (0.25, 0.3), (0.5, 0.1), (0.75, 0.3), (0.98, 0.88)])]);
    case ShapeKind.mouthGrin:
      final d = Path()
        ..moveTo(u(0.02, 0.06).dx, u(0.02, 0.06).dy)
        ..lineTo(u(0.98, 0.06).dx, u(0.98, 0.06).dy)
        ..cubicTo(u(0.98, 0.7).dx, u(0.98, 0.7).dy, u(0.7, 0.96).dx, u(0.7, 0.96).dy, u(0.5, 0.96).dx, u(0.5, 0.96).dy)
        ..cubicTo(u(0.3, 0.96).dx, u(0.3, 0.96).dy, u(0.02, 0.7).dx, u(0.02, 0.7).dy, u(0.02, 0.06).dx, u(0.02, 0.06).dy)
        ..close();
      return StickerParts([
        d,
        poly([(0.04, 0.36), (0.96, 0.36)], close: false),
        for (final x in [0.27, 0.5, 0.73]) poly([(x, 0.06), (x, 0.36)], close: false),
      ]);
    case ShapeKind.mouthTongue:
      return StickerParts([
        curve([(0.02, 0.1), (0.25, 0.5), (0.5, 0.62), (0.75, 0.5), (0.98, 0.1)]),
        curve([(0.32, 0.55), (0.34, 0.86), (0.5, 0.98), (0.66, 0.86), (0.68, 0.55)]),
        poly([(0.5, 0.62), (0.5, 0.8)], close: false),
      ]);
    case ShapeKind.mouthOpen:
      return StickerParts([oval(0.5, 0.5, 0.96, 0.96)], const [], oval(0.5, 0.5, 0.96, 0.96));
    case ShapeKind.mouthWobbly:
      return StickerParts([
        curve([for (var i = 0; i <= 8; i++) (0.02 + i * 0.12, i.isEven ? 0.62 : 0.32)])
      ]);
    // ---- things
    case ShapeKind.sun:
      return StickerParts([
        oval(0.5, 0.5, 0.52, 0.52),
        for (var i = 0; i < 8; i++)
          poly([
            (0.5 + 0.34 * math.cos(i * math.pi / 4), 0.5 + 0.34 * math.sin(i * math.pi / 4)),
            (0.5 + 0.49 * math.cos(i * math.pi / 4), 0.5 + 0.49 * math.sin(i * math.pi / 4)),
          ], close: false),
      ], const [], oval(0.5, 0.5, 0.52, 0.52));
    case ShapeKind.cloud:
      final c = union([
        oval(0.3, 0.6, 0.42, 0.56), oval(0.52, 0.42, 0.5, 0.66), oval(0.74, 0.6, 0.42, 0.52),
        Path()..addRRect(RRect.fromRectAndRadius(Rect.fromPoints(u(0.1, 0.55), u(0.92, 0.9)), Radius.circular(r.height * 0.18))),
      ]);
      return StickerParts([c], const [], c);
    case ShapeKind.drop:
      final d = Path()
        ..moveTo(u(0.5, 0.02).dx, u(0.5, 0.02).dy)
        ..cubicTo(u(0.62, 0.3).dx, u(0.62, 0.3).dy, u(0.88, 0.5).dx, u(0.88, 0.5).dy, u(0.88, 0.7).dx, u(0.88, 0.7).dy)
        ..cubicTo(u(0.88, 0.9).dx, u(0.88, 0.9).dy, u(0.7, 0.98).dx, u(0.7, 0.98).dy, u(0.5, 0.98).dx, u(0.5, 0.98).dy)
        ..cubicTo(u(0.3, 0.98).dx, u(0.3, 0.98).dy, u(0.12, 0.9).dx, u(0.12, 0.9).dy, u(0.12, 0.7).dx, u(0.12, 0.7).dy)
        ..cubicTo(u(0.12, 0.5).dx, u(0.12, 0.5).dy, u(0.38, 0.3).dx, u(0.38, 0.3).dy, u(0.5, 0.02).dx, u(0.5, 0.02).dy)
        ..close();
      return StickerParts([d], const [], d);
    case ShapeKind.lightning:
      final z = poly([(0.6, 0.02), (0.18, 0.56), (0.48, 0.56), (0.36, 0.98), (0.84, 0.4), (0.54, 0.4), (0.7, 0.02)]);
      return StickerParts([z], const [], z);
    case ShapeKind.flower:
      // one outline round its petals (fillable), and its middle
      final petals = union([
        for (var i = 0; i < 6; i++)
          oval(0.5 + 0.3 * math.cos(i * math.pi / 3 - math.pi / 2), 0.5 + 0.3 * math.sin(i * math.pi / 3 - math.pi / 2), 0.36, 0.36),
        oval(0.5, 0.5, 0.4, 0.4),
      ]);
      return StickerParts([petals, oval(0.5, 0.5, 0.26, 0.26)], const [], petals);
    case ShapeKind.moon:
      final m = Path.combine(PathOperation.difference, oval(0.5, 0.5, 0.9, 0.9), oval(0.72, 0.38, 0.8, 0.8));
      return StickerParts([m], const [], m);
    case ShapeKind.sparkle:
      final s = Path()..moveTo(u(0.5, 0.0).dx, u(0.5, 0.0).dy);
      for (final (x, y) in [(1.0, 0.5), (0.5, 1.0), (0.0, 0.5), (0.5, 0.0)]) {
        s.quadraticBezierTo(u(0.5, 0.5).dx, u(0.5, 0.5).dy, u(x, y).dx, u(x, y).dy);
      }
      s.close();
      return StickerParts([s], const [], s);
    case ShapeKind.speech:
      final b = union([
        Path()..addRRect(RRect.fromRectAndRadius(Rect.fromPoints(u(0.02, 0.02), u(0.98, 0.74)), Radius.circular(r.shortestSide * 0.22))),
        poly([(0.22, 0.6), (0.44, 0.6), (0.16, 0.98)]),
      ]);
      return StickerParts([b], const [], b);
    case ShapeKind.thought:
      final t = union([oval(0.36, 0.36, 0.5, 0.56), oval(0.62, 0.32, 0.6, 0.6), oval(0.52, 0.5, 0.84, 0.5)]);
      return StickerParts([t, oval(0.22, 0.8, 0.16, 0.14), oval(0.1, 0.94, 0.08, 0.08)], const [], t);
    case ShapeKind.music:
      return StickerParts([
        poly([(0.4, 0.82), (0.4, 0.06), (0.8, 0.22)], close: false),
      ], [oval(0.27, 0.84, 0.32, 0.22)]);
    default:
      // the plain shapes
      final o = shapePath(kind, r);
      return StickerParts([o], const [], o);
  }
}
