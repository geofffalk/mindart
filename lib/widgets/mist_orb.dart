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
