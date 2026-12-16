import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../models/visual_theme.dart';
import '../config/theme.dart';
import '../utils/body_path_geometry.dart';

/// Neon Glow line colours: a cyan-to-magenta gradient across the drawing.
const Color _neonCyan = Color(0xFF5CE8F7);
const Color _neonViolet = Color(0xFF9F8DFF);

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

  /// An open brush stroke that swells and tapers (artful line drawings).
  brush,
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

  /// Draw the line as a dotted guide (the template before it is drawn over).
  final bool dotted;

  /// The pencil (Paper) look whatever the app's style (Inner Lands' Paper
  /// look while the app is otherwise Neon).
  final bool pencil;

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
    this.dotted = false,
    this.pencil = false,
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
          dotted: dotted,
          pencil: pencil,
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
  final bool dotted;
  final bool pencil;

  _PencilPathPainter({
    required this.pathPoints,
    required this.progress,
    required this.color,
    required this.width,
    required this.fill,
    required this.useAbsoluteCoords,
    required this.stroke,
    required this.viewport,
    this.dotted = false,
    this.pencil = false,
  });

  // Neon Glow: lines carry a gradient and a soft halo.
  bool _neon = false;
  Rect _bounds = Rect.zero;

  @override
  void paint(Canvas canvas, Size size) {
    if (pathPoints.isEmpty) return;
    _neon = AppTheme.isNeon && !pencil;
    _bounds = Offset.zero & size;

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
      if (fill != null) _paintWash(canvas, fillPath, fill!);
    }

    if (width <= 0 || color.a == 0) return;

    if (dotted) {
      var c = color;
      if (stroke == PencilStroke.detail) {
        // fine details (toenails) only appear as the view zooms in
        final fade = ((zoom - 1.8) / 1.6).clamp(0.0, 1.0);
        if (fade <= 0) return;
        c = color.withValues(alpha: color.a * fade);
      }
      _paintDots(canvas, subpaths, c, width * weight);
      return;
    }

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

    if (stroke == PencilStroke.brush) {
      for (var i = 0; i < visible.length; i++) {
        _paintBrush(canvas, subpaths[i], visible[i], color, width * weight);
      }
      return;
    }

    switch (stroke) {
      case PencilStroke.brush:
        break;
      case PencilStroke.detail:
        // Fine details (toenails) only appear as the view zooms in.
        final fade = ((zoom - 1.8) / 1.6).clamp(0.0, 1.0);
        if (fade > 0) {
          canvas.drawPath(main, _line(color.withValues(alpha: color.a * 0.92 * fade), w * 0.85));
        }
        break;
      case PencilStroke.figure:
      case PencilStroke.region:
      case PencilStroke.trace:
        // graphite halo, confident main line, light sketchy overdraw
        canvas.drawPath(
          main,
          _neon
              ? (_line(color.withValues(alpha: color.a * 0.55), w * 3.4)
                ..maskFilter = MaskFilter.blur(BlurStyle.normal, 5 * weight))
              : (_line(color.withValues(alpha: color.a * 0.14), w * 2.2)
                ..maskFilter = MaskFilter.blur(BlurStyle.normal, 1.2 * weight)),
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
      if (_neon) {
        canvas.drawCircle(tip, w * 3.2, Paint()
          ..color = _neonCyan.withValues(alpha: 0.5)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, w * 2));
      }
      canvas.drawCircle(tip, w * 1.05, _ink(Paint()..color = color));
      canvas.drawCircle(tip, w * 0.45, Paint()..color = Colors.white.withValues(alpha: 0.85));
    }
  }

  /// Variable-width stroke: thin at both ends of the full stroke, fuller in
  /// the middle. Tapers are measured on the whole stroke, so a stroke being
  /// traced grows naturally.
  void _paintBrush(Canvas canvas, List<Offset> full, List<Offset> vis, Color c, double w) {
    if (vis.length < 2) return;
    final fullLen = smoothPath(full, closed: false)
        .computeMetrics()
        .fold<double>(0, (a, m) => a + m.length);
    if (fullLen <= 0) return;
    for (final metric in smoothPath(vis, closed: false).computeMetrics()) {
      final left = <Offset>[];
      final right = <Offset>[];
      for (double d = 0; d <= metric.length; d += 1.2) {
        final t = metric.getTangentForOffset(d);
        if (t == null) continue;
        // broad-nib calligraphy: the nib is held at 45 degrees, so the line
        // is thick across that angle and thin along it; tapered at both ends
        final s = (d / fullLen).clamp(0.0, 1.0);
        final ends = math.min(1.0, math.min(s, 1 - s) / 0.05);
        final taper = math.sin(ends * math.pi / 2);
        final dir = math.atan2(t.vector.dy, t.vector.dx);
        final nib = 0.22 + 0.78 * math.sin(dir - math.pi / 4).abs();
        final half = w * (0.15 + 0.85 * taper) * nib / 2;
        final n = Offset(-t.vector.dy, t.vector.dx);
        left.add(t.position + n * half);
        right.add(t.position - n * half);
      }
      if (left.length < 2) continue;
      final poly = Path()..addPolygon([...left, ...right.reversed], true);
      if (_neon) {
        canvas.drawPath(poly, _ink(Paint()
          ..color = c.withValues(alpha: 0.6)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6)));
      }
      canvas.drawPath(poly, _ink(Paint()..color = c.withValues(alpha: c.a * 0.95)));
    }
  }

  /// Evenly spaced round dots along the whole path: a template to draw over.
  void _paintDots(Canvas canvas, List<List<Offset>> subpaths, Color c, double w) {
    final paint = _ink(Paint()..color = c.withValues(alpha: c.a * (_neon ? 0.75 : 0.6)));
    final r = math.max(0.75, w * 0.22);   // fine dots
    final gap = r * 4.2;
    for (final sp in subpaths) {
      for (final metric in smoothPath(sp).computeMetrics()) {
        final n = math.max(1, (metric.length / gap).round());
        final step = metric.length / n;
        for (var i = 0; i < n + (metric.isClosed ? 0 : 1); i++) {
          final t = metric.getTangentForOffset(i * step);
          if (t != null) canvas.drawCircle(t.position, r, paint);
        }
      }
    }
  }

  Paint _line(Color c, double w) => _ink(Paint()
    ..color = c
    ..style = PaintingStyle.stroke
    ..strokeWidth = w
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round
    ..isAntiAlias = true);

  /// In Neon Glow, replace a paint's colour with the neon gradient (keeping
  /// its opacity).
  Paint _ink(Paint p) {
    if (!_neon || _bounds.isEmpty) return p;
    final a = p.color.a;
    return p
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [_neonCyan.withValues(alpha: a), _neonCyan.withValues(alpha: a), _neonViolet.withValues(alpha: a)],
        stops: const [0, 0.45, 1],
      ).createShader(_bounds);
  }

  /// Pencil shading: a soft graphite tone plus fine diagonal hatching.
  void _paintWash(Canvas canvas, Path region, Color c) {
    final b = region.getBounds();
    if (b.isEmpty) return;
    final base = c.withValues(alpha: 1);
    if (_neon) {
      canvas.drawPath(
        region,
        Paint()
          ..shader = const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0x405CE8F7), Color(0x349F8DFF)],
          ).createShader(b)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3),
      );
      return;
    }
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
      old.dotted != dotted ||
      !identical(old.pathPoints, pathPoints);
}
