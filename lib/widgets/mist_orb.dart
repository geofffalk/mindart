import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

/// Inner Lands' breathing form: an abstract orb of swirling blue mist
/// (shaders/mist_orb.frag) whose edge drifts and wavers. [size] is its
/// diameter; the wisps reach a little beyond it.
class MistOrb extends StatefulWidget {
  final double size;
  final Color colorA, colorB, core;

  const MistOrb({
    super.key,
    this.size = 100,
    this.colorA = const Color(0xFF3D7BFF), // blue
    this.colorB = const Color(0xFF38D6F5), // cyan
    this.core = const Color(0xFFE4F3FF), // pale glow
  });

  @override
  State<MistOrb> createState() => _MistOrbState();
}

class _MistOrbState extends State<MistOrb> with SingleTickerProviderStateMixin {
  late final Ticker _ticker;
  double _time = 0;
  ui.FragmentShader? _shader;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker((e) => setState(() => _time = e.inMicroseconds / 1e6))..start();
    ui.FragmentProgram.fromAsset('shaders/mist_orb.frag').then((p) {
      if (mounted) setState(() => _shader = p.fragmentShader());
    });
  }

  @override
  void dispose() {
    _ticker.dispose();
    _shader?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final side = widget.size * 2.2; // room for the wavering edge and wisps
    return SizedBox(
      width: side,
      height: side,
      child: CustomPaint(painter: _MistOrbPainter(_shader, _time, widget)),
    );
  }
}

class _MistOrbPainter extends CustomPainter {
  final ui.FragmentShader? shader;
  final double time;
  final MistOrb orb;
  _MistOrbPainter(this.shader, this.time, this.orb);

  @override
  void paint(Canvas canvas, Size size) {
    final s = shader;
    if (s == null) return;
    var i = 0;
    void f(double v) => s.setFloat(i++, v);
    f(size.width);
    f(size.height);
    f(size.width / 2.2 / 2);
    f(time);
    for (final c in [orb.colorA, orb.colorB, orb.core]) {
      f(c.r);
      f(c.g);
      f(c.b);
    }
    f(0); // loose
    canvas.drawRect(Offset.zero & size, Paint()..shader = s);
  }

  @override
  bool shouldRepaint(_MistOrbPainter old) => true;
}

/// The breathing orb (Inner Lands): a clear glass sphere of [size] radius
/// with mist swirling inside it, so its swelling and shrinking with the
/// breath reads clearly: a bright rim, a soft glow round it, highlights.
class BreathingSphere extends StatelessWidget {
  final double size;
  final Color colorA, colorB, core;
  const BreathingSphere({
    super.key,
    required this.size,
    this.colorA = const Color(0xFF3D7BFF),
    this.colorB = const Color(0xFF38D6F5),
    this.core = const Color(0xFFE4F3FF),
  });

  @override
  Widget build(BuildContext context) {
    final side = size * 2.6;
    return SizedBox(
      width: side,
      height: side,
      child: Stack(alignment: Alignment.center, children: [
        // the glow round it
        CustomPaint(size: Size(side, side), painter: _GlowPainter(size, colorB)),
        // the mist, kept inside the glass
        ClipOval(
          child: SizedBox(
            width: size * 2,
            height: size * 2,
            child: OverflowBox(
              maxWidth: size * 2.2,
              maxHeight: size * 2.2,
              child: MistOrb(size: size * 0.92, colorA: colorA, colorB: colorB, core: core),
            ),
          ),
        ),
        // the glass: brighter towards the rim, a highlight up on the left
        CustomPaint(size: Size(side, side), painter: _GlassPainter(size, colorB)),
      ]),
    );
  }
}

class _GlowPainter extends CustomPainter {
  final double r;
  final Color c;
  _GlowPainter(this.r, this.c);
  @override
  void paint(Canvas canvas, Size size) {
    final centre = size.center(Offset.zero);
    canvas.drawCircle(
      centre,
      r * 1.3,
      Paint()
        ..shader = RadialGradient(colors: [c.withValues(alpha: 0.22), c.withValues(alpha: 0)], stops: const [0.7, 1])
            .createShader(Rect.fromCircle(center: centre, radius: r * 1.3)),
    );
  }

  @override
  bool shouldRepaint(covariant _GlowPainter o) => o.r != r || o.c != c;
}

class _GlassPainter extends CustomPainter {
  final double r;
  final Color c;
  _GlassPainter(this.r, this.c);
  @override
  void paint(Canvas canvas, Size size) {
    final centre = size.center(Offset.zero);
    final circle = Rect.fromCircle(center: centre, radius: r);
    canvas.drawCircle(
      centre,
      r,
      Paint()
        ..shader = RadialGradient(colors: [
          const Color(0x00FFFFFF),
          const Color(0x00FFFFFF),
          Color.lerp(c, Colors.white, 0.5)!.withValues(alpha: 0.18),
          Colors.white.withValues(alpha: 0.5),
        ], stops: const [0, 0.66, 0.9, 1]).createShader(circle),
    );
    canvas.drawCircle(
      centre,
      r,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = (r * 0.02).clamp(1.0, 2.5)
        ..color = Colors.white.withValues(alpha: 0.55),
    );
    canvas.save();
    canvas.translate(centre.dx - r * 0.4, centre.dy - r * 0.48);
    canvas.rotate(-0.6);
    final hl = Rect.fromCenter(center: Offset.zero, width: r * 0.62, height: r * 0.28);
    canvas.drawOval(
      hl,
      Paint()
        ..shader = RadialGradient(colors: [Colors.white.withValues(alpha: 0.6), Colors.white.withValues(alpha: 0)])
            .createShader(hl),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _GlassPainter o) => o.r != r || o.c != c;
}
