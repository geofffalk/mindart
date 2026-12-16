import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

/// Inner Lands' breathing form: an abstract orb of swirling blue mist
/// (shaders/mist_orb.frag) whose edge drifts and wavers. [size] is its
/// diameter; the wisps reach a little beyond it.
class MistOrb extends StatefulWidget {
  final double size;
  final Color colorA, colorB, core;
  /// How it's laid over what's beneath ([BlendMode.screen]: glowing into it).
  final BlendMode blendMode;

  const MistOrb({
    super.key,
    this.size = 100,
    this.blendMode = BlendMode.srcOver,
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
    canvas.drawRect(Offset.zero & size, Paint()
      ..shader = s
      ..blendMode = orb.blendMode);
  }

  @override
  bool shouldRepaint(_MistOrbPainter old) => true;
}

/// The breathing orb (Inner Lands): a clear glass sphere of [size] radius
/// filled with a small nebula, so its swelling and shrinking with the
/// breath reads clearly: two layers of mist (its colours, and a
/// neighbouring hue at another scale) glowing through each other on a deep
/// tint, with faint stars; a bright rim, a soft glow round it, highlights.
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

  /// [c] turned round the colour wheel by [degrees].
  static Color _turn(Color c, double degrees) {
    final h = HSVColor.fromColor(c);
    return h.withHue((h.hue + degrees) % 360).toColor();
  }

  @override
  Widget build(BuildContext context) {
    final side = size * 2.6;
    final d = size * 2;
    // (the mist's shader fills about half the radius it's given: given
    // twice the sphere's, it fills the glass)
    return SizedBox(
      width: side,
      height: side,
      child: Stack(alignment: Alignment.center, children: [
        // the glow round it
        CustomPaint(size: Size(side, side), painter: _GlowPainter(size, colorB)),
        // the nebula, kept inside the glass
        ClipOval(
          child: SizedBox(
            width: d,
            height: d,
            child: Stack(alignment: Alignment.center, children: [
              Container(color: Color.lerp(const Color(0xFF070B1C), colorA, 0.12)!.withValues(alpha: 0.55)),
              OverflowBox(
                maxWidth: size * 4.6,
                maxHeight: size * 4.6,
                child: MistOrb(size: size * 2.1, colorA: colorA, colorB: colorB, core: core),
              ),
              OverflowBox(
                maxWidth: size * 3.5,
                maxHeight: size * 3.5,
                child: MistOrb(
                  size: size * 1.6,
                  colorA: _turn(colorA, 55),
                  colorB: _turn(colorB, -40),
                  core: core,
                  blendMode: BlendMode.screen,
                ),
              ),
              CustomPaint(size: Size(d, d), painter: _StarsPainter(size)),
            ]),
          ),
        ),
        // the glass: brighter towards the rim, a highlight up on the left
        CustomPaint(size: Size(side, side), painter: _GlassPainter(size, colorB)),
      ]),
    );
  }
}

/// Faint stars inside the breathing nebula (the same ones every time).
class _StarsPainter extends CustomPainter {
  final double r;
  _StarsPainter(this.r);
  @override
  void paint(Canvas canvas, Size size) {
    final rnd = math.Random(7);
    final c = size.center(Offset.zero);
    for (var i = 0; i < 16; i++) {
      final a = rnd.nextDouble() * math.pi * 2;
      final d = math.sqrt(rnd.nextDouble()) * r * 0.9;
      final p = c + Offset(math.cos(a), math.sin(a)) * d;
      final big = rnd.nextDouble();
      canvas.drawCircle(
          p,
          (0.6 + big * 1.1) * (r / 60).clamp(0.5, 1.6),
          Paint()
            ..color = Colors.white.withValues(alpha: 0.35 + 0.5 * big)
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 0.6));
    }
  }

  @override
  bool shouldRepaint(covariant _StarsPainter o) => o.r != r;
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
