import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../config/flavor.dart';
import '../utils/body_path_geometry.dart';

/// Inner Lands: the seated figure as a constellation. Stars spaced along the
/// figure's line fade up gradually, each in its own place, staggered (broadly
/// in the order the line used to be drawn, loosely shuffled), so the figure
/// emerges like a constellation; then they twinkle gently. Stars only, no
/// joining lines, no movement. [progress] 0..1 plays like the old stroke.
class ConstellationFigure extends StatefulWidget {
  /// The figure's line, in body-frame coordinates (as the brush stroke).
  final List<Offset> points;
  final Rect viewport;
  final double progress;
  final Color starColour;
  /// The colour of each star's soft halo.
  final Color lineColour;

  const ConstellationFigure({
    super.key,
    required this.points,
    required this.viewport,
    this.progress = 1.0,
    this.starColour = const Color(0xFFEFF6FF),
    this.lineColour = const Color(0xFF8FD8FF),
  });

  @override
  State<ConstellationFigure> createState() => _ConstellationFigureState();
}

class _Star {
  final Offset at; // body-frame target
  final double depth; // 0 far .. 1 near
  final double size;
  final double brightness;
  final double order; // 0..1 when it starts to fade up
  final double phase; // twinkle
  const _Star(this.at, this.depth, this.size, this.brightness, this.order, this.phase);
}

class _ConstellationFigureState extends State<ConstellationFigure> with SingleTickerProviderStateMixin {
  late List<_Star> _stars = _place(widget.points);
  late final Ticker _ticker;
  double _time = 0;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker((e) => setState(() => _time = e.inMicroseconds / 1e6))..start();
  }

  @override
  void didUpdateWidget(ConstellationFigure old) {
    super.didUpdateWidget(old);
    if (!identical(old.points, widget.points)) _stars = _place(widget.points);
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }

  /// Stars every ~[spacing] along the line (path breaks skipped), with a
  /// little jitter so it reads as a constellation, not a dotted line.
  static List<_Star> _place(List<Offset> pts, {double spacing = 28}) {
    final rnd = math.Random(42);
    final segs = <(Offset, Offset)>[];
    for (var i = 1; i < pts.length; i++) {
      if (isPathBreak(pts[i]) || isPathBreak(pts[i - 1])) continue;
      segs.add((pts[i - 1], pts[i]));
    }
    final total = segs.fold<double>(0, (s, e) => s + (e.$2 - e.$1).distance);
    if (total == 0) return const [];
    final stars = <_Star>[];
    var walked = 0.0;
    var next = spacing * 0.5;
    for (final (a, b) in segs) {
      final len = (b - a).distance;
      while (next <= walked + len) {
        final p = Offset.lerp(a, b, (next - walked) / len)!;
        // scattered well off the line, so the figure is only just made out
        final jitter = Offset((rnd.nextDouble() - 0.5) * 11.0, (rnd.nextDouble() - 0.5) * 11.0);
        final anchor = rnd.nextDouble() < 0.18; // a few brighter stars
        stars.add(_Star(
          p + jitter,
          rnd.nextDouble(),
          anchor ? 1.6 + rnd.nextDouble() * 0.8 : 0.7 + rnd.nextDouble() * 0.7,
          anchor ? 1.0 : 0.45 + rnd.nextDouble() * 0.45,
          // broadly along the line, loosely shuffled: a staggered emergence
          (0.6 * (next / total) + 0.4 * rnd.nextDouble()).clamp(0.0, 1.0),
          rnd.nextDouble() * math.pi * 2,
        ));
        next += spacing * (0.55 + rnd.nextDouble() * 0.9); // uneven gaps
      }
      walked += len;
    }
    return stars;
  }

  @override
  Widget build(BuildContext context) => CustomPaint(
        painter: _ConstellationPainter(
          stars: _stars,
          viewport: widget.viewport,
          progress: widget.progress,
          time: _time,
          starColour: widget.starColour,
          lineColour: widget.lineColour,
        ),
      );
}

class _ConstellationPainter extends CustomPainter {
  final List<_Star> stars;
  final Rect viewport;
  final double progress, time;
  final Color starColour, lineColour;

  _ConstellationPainter({
    required this.stars,
    required this.viewport,
    required this.progress,
    required this.time,
    required this.starColour,
    required this.lineColour,
  });

  /// How far each star has faded up: each starts at its turn and takes a
  /// share of the whole to reach full brightness.
  double _arrival(_Star s) {
    const window = 0.3;
    final start = s.order * (1 - window);
    return ((progress - start) / window).clamp(0.0, 1.0);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final map = FrameMapping.fit(size, viewport);
    final positions = [for (final s in stars) map.map(s.at)];
    final arrived = [for (final s in stars) Curves.easeInOut.transform(_arrival(s))];

    // the stars: a wide soft glow, a tighter glow, a tiny bright core, and
    // faint cross spikes on the brighter ones (stars, not dots); twinkling
    final wide = Paint()..maskFilter = const MaskFilter.blur(BlurStyle.normal, 9);
    final halo = Paint()..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3);
    final core = Paint();
    final spike = Paint()
      ..strokeCap = StrokeCap.round
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.2);
    // Deep Blue: points of living light in the water (like plankton): a
    // sea-green glow, slowly pulsing, each drifting a little about its
    // place; no spikes
    final water = Look.water;
    final starColour = water ? const Color(0xFFE6FFF9) : this.starColour;
    final lineColour = water ? const Color(0xFF4FE8D0) : this.lineColour;
    for (var i = 0; i < stars.length; i++) {
      final s = stars[i];
      final t = arrived[i];
      if (t <= 0) continue;
      final twinkle = t >= 1
          ? (water
              ? 0.7 + 0.3 * math.sin(time * (0.35 + 0.3 * s.depth) + s.phase)
              : 0.8 + 0.2 * math.sin(time * (0.8 + s.depth) + s.phase))
          : 1.0;
      final o = (t * s.brightness * twinkle).clamp(0.0, 1.0);
      final r = s.size * (0.85 + 0.15 * t);
      var p = positions[i];
      if (water) {
        p += Offset(math.sin(time * 0.4 + s.phase * 3), math.cos(time * 0.33 + s.phase * 5)) * (1.5 + 1.5 * s.depth);
      }
      wide.color = lineColour.withValues(alpha: 0.28 * o);
      canvas.drawCircle(p, r * 6, wide);
      halo.color = lineColour.withValues(alpha: 0.55 * o);
      canvas.drawCircle(p, r * 2.4, halo);
      core.color = starColour.withValues(alpha: o);
      canvas.drawCircle(p, r * 0.8, core);
      if (s.size > 1.5 && !water) {
        final len = r * 7;
        spike
          ..color = starColour.withValues(alpha: 0.45 * o)
          ..strokeWidth = r * 0.45;
        canvas.drawLine(p - Offset(len, 0), p + Offset(len, 0), spike);
        canvas.drawLine(p - Offset(0, len), p + Offset(0, len), spike);
      }
    }
  }

  @override
  bool shouldRepaint(_ConstellationPainter old) => true;
}
