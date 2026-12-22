import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../config/flavor.dart';
import 'mist_orb.dart';
import 'watercolour_bloom.dart';

/// A feeling placed on the mandala: where (relative to the circle's centre,
/// in circle radii), how much of you it takes up (radius, in circle radii),
/// and its colour.
typedef MandalaFeeling = (Offset at, double size, Color colour);

/// Feelings Mandala (Inner Lands): a faint circle of rings and petals in
/// place of the body. On a feeling's step, pressing and holding inside it
/// grows that feeling's orb of mist (the longer, the more of you it takes
/// up); letting go places it. Placed feelings stay, each in its colour.
class FeelingsMandala extends StatefulWidget {
  final List<MandalaFeeling> feelings;
  /// The colour of the feeling being placed now; null = nothing to place.
  final Color? placing;
  final void Function(Offset at, double size) onPlaced;
  /// How long a hold takes to reach the largest size.
  final double growSeconds;

  const FeelingsMandala({
    super.key,
    required this.feelings,
    required this.placing,
    required this.onPlaced,
    this.growSeconds = 4,
  });

  @override
  State<FeelingsMandala> createState() => _FeelingsMandalaState();
}

class _FeelingsMandalaState extends State<FeelingsMandala> with SingleTickerProviderStateMixin {
  late final AnimationController _grow = AnimationController(
    vsync: this,
    duration: Duration(milliseconds: (widget.growSeconds * 1000).round()),
  )..addListener(() => setState(() {}));
  Offset? _at; // circle radii from the centre

  static const _smallest = 0.06, _largest = 0.55;
  double get _size => _smallest + (_largest - _smallest) * Curves.easeOut.transform(_grow.value);

  @override
  void dispose() {
    _grow.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, c) {
      final centre = Offset(c.maxWidth / 2, c.maxHeight / 2);
      final r = math.min(c.maxWidth, c.maxHeight) * 0.42;
      Offset toUnit(Offset p) {
        var u = (p - centre) / r;
        if (u.distance > 0.9) u = u / u.distance * 0.9; // kept inside
        return u;
      }

      Widget orb(Offset at, double size, Color colour) {
        final px = size * r;
        final side = px * 2.2;
        final p = centre + at * r;
        return Positioned(
          // the same key while growing and once placed: it carries on
          // moving as it was (no restart when let go). With its colour:
          // two feelings may be placed on the same spot (each feeling has
          // its own colour)
          key: ValueKey((at, colour)),
          left: p.dx - side / 2,
          top: p.dy - side / 2,
          width: side,
          height: side,
          child: IgnorePointer(
            // Paper: a pool of watercolour (each its own currents)
            child: Look.paper
                ? WatercolourBloom(
                    radius: px * 0.95,
                    colourA: colour,
                    colourB: Color.lerp(colour, const Color(0xFF1A2A4A), 0.3)!,
                    seed: at.dx * 3 + at.dy * 7,
                  )
                : MistOrb(
                    size: px,
                    colorA: colour,
                    colorB: Color.lerp(colour, Colors.white, 0.35)!,
                    core: Color.lerp(colour, Colors.white, 0.85)!,
                  ),
          ),
        );
      }

      final placing = widget.placing;
      return Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: placing == null
            ? null
            : (e) {
                setState(() => _at = toUnit(e.localPosition));
                _grow.forward(from: 0);
              },
        onPointerUp: placing == null ? null : (_) => _release(),
        onPointerCancel: placing == null ? null : (_) => _release(),
        child: Stack(children: [
          Positioned.fill(child: IgnorePointer(child: CustomPaint(painter: Look.paper ? _PencilMandalaPainter(centre, r) : _MandalaPainter(centre, r)))),
          for (final (at, size, colour) in widget.feelings) orb(at, size, colour),
          if (_at != null && placing != null) orb(_at!, _size, placing),
        ]),
      );
    });
  }

  void _release() {
    final at = _at;
    if (at == null) return;
    _grow.stop();
    final size = _size;
    setState(() => _at = null);
    widget.onPlaced(at, size);
  }
}

class _MandalaPainter extends CustomPainter {
  final Offset c;
  final double r;
  _MandalaPainter(this.c, this.r);

  @override
  void paint(Canvas canvas, Size size) {
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2
      ..color = const Color(0xFFBFE6FF).withValues(alpha: 0.28);
    final glow = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 6
      ..color = const Color(0xFF7FB8FF).withValues(alpha: 0.10)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6);
    // the outer circle, glowing, and rings within it
    canvas.drawCircle(c, r, glow);
    canvas.drawCircle(c, r, line..strokeWidth = 1.6);
    line.strokeWidth = 1;
    for (final k in [0.72, 0.45, 0.2]) {
      canvas.drawCircle(c, r * k, line..color = const Color(0xFFBFE6FF).withValues(alpha: 0.14));
    }
    // eight petals between the middle ring and the edge
    final petal = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..color = const Color(0xFFBFE6FF).withValues(alpha: 0.12);
    for (var i = 0; i < 8; i++) {
      final a = i * math.pi / 4;
      final tip = c + Offset(math.cos(a), math.sin(a)) * r * 0.98;
      final base = r * 0.45;
      final left = c + Offset(math.cos(a - 0.4), math.sin(a - 0.4)) * base;
      final right = c + Offset(math.cos(a + 0.4), math.sin(a + 0.4)) * base;
      final mid = c + Offset(math.cos(a), math.sin(a)) * r * 0.72;
      canvas.drawPath(
        Path()
          ..moveTo(left.dx, left.dy)
          ..quadraticBezierTo(mid.dx + (left.dx - c.dx) * 0.15, mid.dy + (left.dy - c.dy) * 0.15, tip.dx, tip.dy)
          ..quadraticBezierTo(mid.dx + (right.dx - c.dx) * 0.15, mid.dy + (right.dy - c.dy) * 0.15, right.dx, right.dy),
        petal,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _MandalaPainter old) => old.c != c || old.r != r;
}

/// Paper: the same circle, rings and petals in pencil, the lines a little
/// uneven, as if drawn by hand.
class _PencilMandalaPainter extends CustomPainter {
  final Offset c;
  final double r;
  _PencilMandalaPainter(this.c, this.r);

  static const _ink = Color(0xFF243B58);

  /// A circle drawn by hand: its radius wandering a little, the ends
  /// overlapping slightly where the pencil came round.
  Path _circle(double radius, double phase) {
    final path = Path();
    const n = 120;
    for (var i = 0; i <= n + 4; i++) {
      final a = i / n * 2 * math.pi + phase;
      final k = 1 + 0.006 * math.sin(a * 3 + phase * 5) + 0.004 * math.sin(a * 7 + phase);
      final p = c + Offset(math.cos(a), math.sin(a)) * radius * k;
      i == 0 ? path.moveTo(p.dx, p.dy) : path.lineTo(p.dx, p.dy);
    }
    return path;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    // the outer circle: two light passes, like a pencil gone round twice
    canvas.drawPath(_circle(r, 0.3), line..strokeWidth = 1.3..color = _ink.withValues(alpha: 0.5));
    canvas.drawPath(_circle(r * 1.004, 2.1), line..strokeWidth = 0.8..color = _ink.withValues(alpha: 0.25));
    for (final (i, k) in [0.72, 0.45, 0.2].indexed) {
      canvas.drawPath(_circle(r * k, 1.0 + i), line..strokeWidth = 0.9..color = _ink.withValues(alpha: 0.2));
    }
    line
      ..strokeWidth = 0.9
      ..color = _ink.withValues(alpha: 0.18);
    for (var i = 0; i < 8; i++) {
      final a = i * math.pi / 4;
      final tip = c + Offset(math.cos(a), math.sin(a)) * r * 0.98;
      final base = r * 0.45;
      final left = c + Offset(math.cos(a - 0.4), math.sin(a - 0.4)) * base;
      final right = c + Offset(math.cos(a + 0.4), math.sin(a + 0.4)) * base;
      final mid = c + Offset(math.cos(a), math.sin(a)) * r * 0.72;
      canvas.drawPath(
        Path()
          ..moveTo(left.dx, left.dy)
          ..quadraticBezierTo(mid.dx + (left.dx - c.dx) * 0.15, mid.dy + (left.dy - c.dy) * 0.15, tip.dx, tip.dy)
          ..quadraticBezierTo(mid.dx + (right.dx - c.dx) * 0.15, mid.dy + (right.dy - c.dy) * 0.15, right.dx, right.dy),
        line,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _PencilMandalaPainter old) => old.c != c || old.r != r;
}
