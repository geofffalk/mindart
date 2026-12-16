import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

/// Inner Lands' Paper look: a watercolour bloom (shaders/watercolour_bloom.frag)
/// in place of the glass orb with mist inside. [radius] is its size now;
/// [mark] where it last reached, its faint rim fading with [markAlpha].
/// Always moving, like the wash in the body.
class WatercolourBloom extends StatefulWidget {
  final double radius;
  final double mark;
  final double markAlpha;
  final Color colourA, colourB;
  /// Sets one bloom's currents apart from another's (several side by side).
  final double seed;
  const WatercolourBloom({
    super.key,
    required this.radius,
    this.mark = 0,
    this.markAlpha = 0,
    this.colourA = const Color(0xFF4F86C6),
    this.colourB = const Color(0xFF2F5DA8),
    this.seed = 0,
  });

  @override
  State<WatercolourBloom> createState() => _WatercolourBloomState();
}

class _WatercolourBloomState extends State<WatercolourBloom> with SingleTickerProviderStateMixin {
  static ui.FragmentProgram? _program;
  final _time = ValueNotifier<double>(0);
  late final Ticker _ticker = createTicker((d) => _time.value = d.inMicroseconds / 1e6);

  @override
  void initState() {
    super.initState();
    if (_program == null) {
      ui.FragmentProgram.fromAsset('shaders/watercolour_bloom.frag').then((p) {
        _program = p;
        if (mounted) setState(() {});
      });
    }
    _ticker.start();
  }

  @override
  void dispose() {
    _ticker.dispose();
    _time.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = _program;
    if (p == null) return const SizedBox.expand();
    return CustomPaint(
      size: Size.infinite,
      painter: _BloomPainter(p, _time, widget),
    );
  }
}

class _BloomPainter extends CustomPainter {
  final ui.FragmentProgram program;
  final ValueNotifier<double> time;
  final WatercolourBloom w;
  _BloomPainter(this.program, this.time, this.w) : super(repaint: time);

  @override
  void paint(Canvas canvas, Size size) {
    final s = program.fragmentShader();
    var i = 0;
    void f(double v) => s.setFloat(i++, v);
    f(size.width);
    f(size.height);
    f(time.value + w.seed * 37);
    f(w.radius);
    for (final c in [w.colourA, w.colourB]) {
      f(c.r);
      f(c.g);
      f(c.b);
    }
    f(w.mark);
    f(w.markAlpha);
    canvas.drawRect(Offset.zero & size, Paint()
      ..shader = s
      ..blendMode = BlendMode.multiply);
  }

  @override
  bool shouldRepaint(_BloomPainter old) => true;
}
