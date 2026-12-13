import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../utils/body_path_geometry.dart';

/// Inner Lands: the seated figure as a constellation. Stars spaced along the
/// figure's line drift in from the right (deeper stars further and faster:
/// parallax), fading in and settling into place in the order the line used
/// to be drawn; then the stars twinkle gently. Stars only, no joining lines. [progress] 0..1 plays like the old stroke.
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
  final double order; // 0..1 along the line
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
  static List<_Star> _place(List<Offset> pts, {double spacing = 9}) {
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
        final jitter = Offset((rnd.nextDouble() - 0.5) * 3.0, (rnd.nextDouble() - 0.5) * 3.0);
        final anchor = rnd.nextDouble() < 0.12; // a few brighter stars
        stars.add(_Star(
          p + jitter,
          rnd.nextDouble(),
          anchor ? 2.4 + rnd.nextDouble() : 1.1 + rnd.nextDouble() * 0.9,
          anchor ? 1.0 : 0.55 + rnd.nextDouble() * 0.4,
          next / total,
          rnd.nextDouble() * math.pi * 2,
        ));
        next += spacing * (0.8 + rnd.nextDouble() * 0.4);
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

  /// How far each star has come: stars along the line start in turn, each
  /// taking a share of the whole to drift in.
  double _arrival(_Star s) {
    const window = 0.35;
    final start = s.order * (1 - window);
    return ((progress - start) / window).clamp(0.0, 1.0);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final map = FrameMapping.fit(size, viewport);
    final positions = <Offset>[];
    final arrived = <double>[];
    for (final s in stars) {
      final t = Curves.easeOutCubic.transform(_arrival(s));
      final home = map.map(s.at);
      // drift in from the right: nearer (deeper z) stars travel further
      final travel = size.width * (0.25 + 0.75 * s.depth) * 0.6;
      positions.add(home + Offset(travel * (1 - t), 0));
      arrived.add(t);
    }

    // the stars: a soft halo and a bright core, twinkling once in place
    final halo = Paint()..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4);
    final core = Paint();
    for (var i = 0; i < stars.length; i++) {
      final s = stars[i];
      final t = arrived[i];
      if (t <= 0) continue;
      final twinkle = t >= 1 ? 0.8 + 0.2 * math.sin(time * (0.8 + s.depth) + s.phase) : 1.0;
      final o = (t * s.brightness * twinkle).clamp(0.0, 1.0);
      final r = s.size * (0.7 + 0.3 * t);
      halo.color = lineColour.withValues(alpha: 0.35 * o);
      canvas.drawCircle(positions[i], r * 2.6, halo);
      core.color = starColour.withValues(alpha: o);
      canvas.drawCircle(positions[i], r, core);
    }
  }

  @override
  bool shouldRepaint(_ConstellationPainter old) => true;
}
