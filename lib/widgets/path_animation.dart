import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../models/visual_theme.dart';
import '../utils/body_path_geometry.dart';

/// How a path is drawn in the pencil style.
enum PencilStroke {
  /// The figure outline: confident ink line over a soft paper-white body.
  figure,

  /// Interior detail lines (collarbones, toes...): fine and light.
  detail,

  /// A body-scan region outline in its own colour.
  region,

  /// The outline currently being traced (region colour + pencil tip).
  trace,
}

/// Traces a (possibly multi-part) path progressively in the pencil style.
///
/// Points are in the 580 x 756 body frame when [useAbsoluteCoords] is true,
/// otherwise normalised 0-1. [viewport] (body-frame coordinates) is fitted to
/// the canvas, which is how the player zooms in on a region; line weights stay
/// in screen pixels so they remain crisp when zoomed.
class PathAnimation extends StatelessWidget {
  final List<Offset> pathPoints;
  final double progress;
  final Color strokeColor;
  final double strokeWidth;

  /// Kept for API compatibility; the pencil style draws no neon glow.
  final Color? glowColor;
  final double glowRadius;

  final bool showFillOnComplete;
  final Color? fillColor;
  final Size? size;
  final bool useAbsoluteCoords;
  final AppVisualTheme visualTheme;
  final int animationStyle;
  final PencilStroke stroke;
  final Rect? viewport;

  const PathAnimation({
    super.key,
    required this.pathPoints,
    required this.progress,
    this.strokeColor = const Color(0xFF2B3340),
    this.strokeWidth = 3.0,
    this.glowColor,
    this.glowRadius = 8.0,
    this.showFillOnComplete = false,
    this.fillColor,
    this.size,
    this.useAbsoluteCoords = false,
    this.animationStyle = 1,
    this.visualTheme = AppVisualTheme.pencil,
    this.stroke = PencilStroke.region,
    this.viewport,
  });

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: CustomPaint(
        size: size ?? Size.infinite,
        painter: _PencilPathPainter(
          pathPoints: pathPoints,
          progress: progress.clamp(0.0, 1.0),
          color: strokeColor,
          width: strokeWidth,
          fill: showFillOnComplete && progress >= 1.0 ? fillColor : null,
          useAbsoluteCoords: useAbsoluteCoords,
          stroke: stroke,
          viewport: viewport ?? kBodyFrameRect,
        ),
      ),
    );
  }
}

class _PencilPathPainter extends CustomPainter {
  final List<Offset> pathPoints;
  final double progress;
  final Color color;
  final double width;
  final Color? fill;
  final bool useAbsoluteCoords;
  final PencilStroke stroke;
  final Rect viewport;

  _PencilPathPainter({
    required this.pathPoints,
    required this.progress,
    required this.color,
    required this.width,
    required this.fill,
    required this.useAbsoluteCoords,
    required this.stroke,
    required this.viewport,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (pathPoints.isEmpty) return;

    // ---- map to canvas
    final mapping = FrameMapping.fit(size, viewport);
    final fullScale = FrameMapping.fit(size, kBodyFrameRect).scale;
    final zoom = mapping.scale / fullScale;
    final weight = (1 + 0.15 * (zoom - 1)).clamp(1.0, 1.3);

    Offset map(Offset p) {
      if (isPathBreak(p)) return p;
      if (useAbsoluteCoords) return mapping.map(p);
      return Offset(p.dx * size.width, p.dy * size.height);
    }

    final subpaths = splitSubpaths(pathPoints.map(map).toList());
    if (subpaths.isEmpty) return;

    // ---- fills (region wash, or the paper body under the figure)
    if (fill != null || stroke == PencilStroke.figure) {
      final fillPath = Path()..fillType = PathFillType.nonZero;
      for (final sp in subpaths) {
        if (sp.length > 2) smoothPath(sp, closed: true, into: fillPath);
      }
      if (stroke == PencilStroke.figure && progress >= 1.0) {
        _paintPaperBody(canvas, fillPath);
      }
      if (fill != null) _paintWash(canvas, fillPath, fill!);
    }

    if (width <= 0 || color.a == 0) return;

    // ---- visible portion
    final total = subpaths.fold<int>(0, (n, sp) => n + sp.length);
    var remaining = (total * progress).ceil();
    if (remaining <= 0) return;
    final visible = <List<Offset>>[];
    var partial = false;
    for (final sp in subpaths) {
      if (remaining <= 0) break;
      if (remaining >= sp.length) {
        visible.add(sp);
        remaining -= sp.length;
      } else {
        visible.add(sp.sublist(0, math.max(2, remaining)));
        remaining = 0;
        partial = true;
      }
    }

    final w = width * weight;
    final main = Path();
    final over = Path();
    for (var i = 0; i < visible.length; i++) {
      final sp = visible[i];
      final closed = !(partial && i == visible.length - 1) && isClosedLoop(sp);
      smoothPath(sp, closed: closed, into: main);
      if (stroke != PencilStroke.detail && sp.length > 4) {
        smoothPath(_wobble(sp, 0.55 * weight, i), closed: closed, into: over);
      }
    }

    switch (stroke) {
      case PencilStroke.detail:
        canvas.drawPath(main, _line(color.withValues(alpha: color.a * 0.85), w * 0.6));
        break;
      case PencilStroke.figure:
      case PencilStroke.region:
      case PencilStroke.trace:
        // graphite halo, confident main line, light sketchy overdraw
        canvas.drawPath(
          main,
          _line(color.withValues(alpha: color.a * 0.14), w * 2.2)
            ..maskFilter = MaskFilter.blur(BlurStyle.normal, 1.2 * weight),
        );
        canvas.drawPath(main, _line(color.withValues(alpha: color.a * 0.92), w));
        canvas.drawPath(over, _line(color.withValues(alpha: color.a * 0.35), w * 0.4));
        break;
    }

    // ---- pencil tip while tracing
    if (stroke == PencilStroke.trace && progress < 1.0 && visible.isNotEmpty) {
      final tip = visible.last.last;
      canvas.drawCircle(tip, w * 2.6,
          Paint()..color = color.withValues(alpha: 0.18)..maskFilter = MaskFilter.blur(BlurStyle.normal, w));
      canvas.drawCircle(tip, w * 1.05, Paint()..color = color);
      canvas.drawCircle(tip, w * 0.45, Paint()..color = Colors.white.withValues(alpha: 0.85));
    }
  }

  Paint _line(Color c, double w) => Paint()
    ..color = c
    ..style = PaintingStyle.stroke
    ..strokeWidth = w
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round
    ..isAntiAlias = true;

  void _paintPaperBody(Canvas canvas, Path body) {
    canvas.drawPath(
      body.shift(const Offset(0, 3)),
      Paint()
        ..color = const Color(0xFF3B3326).withValues(alpha: 0.07)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8),
    );
    canvas.drawPath(body, Paint()..color = const Color(0xFFFFFEFB).withValues(alpha: 0.92));
  }

  /// Pencil shading: a soft graphite tone plus fine diagonal hatching.
  void _paintWash(Canvas canvas, Path region, Color c) {
    final b = region.getBounds();
    if (b.isEmpty) return;
    final base = c.withValues(alpha: 1);
    canvas.drawPath(
      region,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [base.withValues(alpha: 0.13), base.withValues(alpha: 0.07)],
        ).createShader(b),
    );
    canvas.save();
    canvas.clipPath(region);
    final hatch = Paint()
      ..color = base.withValues(alpha: 0.30)
      ..strokeWidth = 0.8
      ..strokeCap = StrokeCap.round;
    const gap = 5.0;
    for (var x = b.left - b.height; x < b.right; x += gap) {
      canvas.drawLine(Offset(x, b.bottom), Offset(x + b.height, b.top), hatch);
    }
    canvas.restore();
  }

  /// Copy of [pts] nudged along their normals by a slow, smooth wobble.
  List<Offset> _wobble(List<Offset> pts, double amp, int seed) {
    final out = <Offset>[];
    final phase = seed * 1.7;
    for (var i = 0; i < pts.length; i++) {
      final a = pts[math.max(0, i - 1)];
      final b = pts[math.min(pts.length - 1, i + 1)];
      final t = b - a;
      final len = t.distance;
      final n = len == 0 ? Offset.zero : Offset(-t.dy / len, t.dx / len);
      final k = amp * (0.6 + 0.4 * math.sin(i * 0.21 + phase)) * math.sin(i * 0.083 + phase);
      out.add(pts[i] + n * (k + amp * 0.6));
    }
    return out;
  }

  @override
  bool shouldRepaint(covariant _PencilPathPainter old) =>
      old.progress != progress ||
      old.color != color ||
      old.width != width ||
      old.fill != fill ||
      old.stroke != stroke ||
      old.viewport != viewport ||
      !identical(old.pathPoints, pathPoints);
}
