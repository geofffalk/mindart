import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import '../config/flavor.dart';
import '../config/theme.dart';
import 'breath_art.dart';
import 'breathe_page.dart';
import 'canvas_art.dart';
import 'flame.dart';

/// Breath Fractal: a figure of endless detail that is always moving with the
/// breath. It goes on for as long as one likes; any moment of it can be kept.
class FlameScreen extends StatefulWidget {
  const FlameScreen({super.key});

  @override
  State<FlameScreen> createState() => _FlameScreenState();
}

class _FlameScreenState extends State<FlameScreen> with SingleTickerProviderStateMixin, BreathLed {
  final _flame = BreathFlame(paper: Look.paper);
  // (the breath's marks, by the same rules as Breath Canvas; never full)
  final _c = BreathCanvas();
  ui.Image? _image;
  bool _making = false;
  double _since = 0, _turn = 0, _way = 0, _swell = 0;
  int _breaths = 0;
  static const _budget = Duration(microseconds: 5500);

  @override
  void onBreath(double dt, bool? breathingIn) {
    if (_c.marks.length > 8) _c.marks.removeRange(0, 4);
    final done = _c.tick(dt, breathingIn, pace: breath.pace);
    if (done) {
      _flame.add(_c.marks.last);
      _breaths++;
      HapticFeedback.selectionClick();
    } else if (_c.now case (final i, final o)) {
      _flame.live(i, o, long: breath.fine ? math.max(1.2, _c.long) : null);
    }
    // it turns one way on the breath in and back on the breath out, at once
    // (with fine control, as fast as the air, and still when it is)
    final fine = breath.fine;
    final way = fine ? breath.flow.clamp(-2.0, 2.0) * 1.5 : (breathingIn == null ? 0.0 : (breathingIn ? 1.0 : -0.8));
    _way += (way - _way) * (1 - math.exp(-dt / (fine ? 0.08 : 0.35)));
    _turn += _way * dt * 0.16;
    _swell += (breath.fullness - _swell) * (1 - math.exp(-dt / (fine ? 0.05 : 0.15)));

    // as many points as this phone can place in its share of a frame
    final clock = Stopwatch()..start();
    _flame.run(dt, 5000);
    while (clock.elapsed < _budget) {
      _flame.run(0, 5000);
    }
    _since += dt;
    if (_since > 0.05 && !_making) {
      _since = 0;
      _making = true;
      ui.decodeImageFromPixels(_flame.pixels(), _flame.side, _flame.side, ui.PixelFormat.rgba8888, (img) {
        _making = false;
        if (!mounted) return img.dispose();
        _image?.dispose();
        _image = img;
      });
    }
  }

  @override
  void dispose() {
    _image?.dispose();
    super.dispose();
  }

  Future<void> _complete() async {
    setState(() => paused = true);
    const side = 1200;
    final px = await compute(BreathFlame.large, (_flame.recipe, _flame.turns, Look.paper, side));
    final made = Completer<ui.Image>();
    ui.decodeImageFromPixels(px, side, side, ui.PixelFormat.rgba8888, made.complete);
    final img = await made.future;
    if (!mounted) return img.dispose();
    await completeDrawing(context, img, 'Breath Fractal');
    img.dispose();
    // (kept or not, the figure is still there to go on with)
    if (mounted) setState(() => paused = false);
  }

  @override
  Widget build(BuildContext context) {
    final ink = pageInk;
    final now = _c.now;
    final out = now != null && now.$2 > 0;
    return BreathePage(
      title: 'Breath Fractal',
      child: PictureAndControls(
        picture: Padding(
          padding: const EdgeInsets.all(10),
          child: CustomPaint(
            size: Size.infinite,
            painter: _FlamePainter(_image, _turn, _swell, now, paper: Look.paper),
          ),
        ),
        controls: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
            child: Text(
              paused
                  ? 'One moment'
                  : !sensed
                      ? 'Waiting for your breath'
                      : now == null
                          ? 'Breathe in to begin'
                          : _breaths > 5
                              ? '$_breaths breaths'
                              : out
                                  ? 'Breathing out bends and colours it'
                                  : 'Breathing in unfolds it',
              textAlign: TextAlign.center,
              style: TextStyle(color: ink, fontSize: 17),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: Text('Your last five breaths are in it. Even ones make it more regular',
                textAlign: TextAlign.center, style: TextStyle(color: ink.withValues(alpha: 0.65), fontSize: 13)),
          ),
          const SizedBox(height: 14),
          FilledButton.icon(
            key: const ValueKey('complete-drawing'),
            style: FilledButton.styleFrom(backgroundColor: AppTheme.primary, foregroundColor: onAccent),
            onPressed: _breaths < 2 || paused ? null : _complete,
            icon: const Icon(Icons.brush_outlined, size: 18),
            label: const Text('Complete the drawing'),
          ),
          const SizedBox(height: 18),
        ],
      ),
    );
  }
}

class _FlamePainter extends CustomPainter {
  final ui.Image? image;
  final double turn, swell;
  final (double, double)? now;
  final bool paper;
  _FlamePainter(this.image, this.turn, this.swell, this.now, {required this.paper});

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.shortestSide, c = size.center(Offset.zero);
    final img = image;
    if (img != null) {
      canvas.save();
      canvas.translate(c.dx, c.dy);
      canvas.rotate(turn);
      final k = s * (0.8 + 0.17 * swell);
      final to = Rect.fromCenter(center: Offset.zero, width: k, height: k);
      final from = Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble());
      canvas.drawImageRect(img, from, to, Paint()
        ..filterQuality = FilterQuality.medium
        ..blendMode = paper ? BlendMode.multiply : BlendMode.srcOver);
      if (!paper) {
        // a soft light round what is bright
        canvas.drawImageRect(img, from, to, Paint()
          ..blendMode = BlendMode.plus
          ..color = Color.fromRGBO(255, 255, 255, 0.08 + 0.1 * swell)
          ..imageFilter = ui.ImageFilter.blur(sigmaX: s * 0.012, sigmaY: s * 0.012));
      }
      canvas.restore();
    }
    // the breath under way, as an arc round it: in one way, then out over it
    // in the colour it is making
    final b = now;
    if (b == null) return;
    final ring = Rect.fromCircle(center: c, radius: s * 0.49);
    Paint line(Color colour, double w) => Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = w
      ..strokeCap = StrokeCap.round
      ..color = colour;
    final ink = paper ? const Color(0xFF243B58) : Colors.white;
    double sweep(double secs) => 2 * math.pi * (secs / 10).clamp(0.0, 1.0);
    canvas.drawArc(ring, -math.pi / 2, sweep(b.$1), false, line(ink.withValues(alpha: 0.45), 2.5));
    if (b.$2 > 0) canvas.drawArc(ring, -math.pi / 2, -sweep(b.$2), false, line(breathColour(b.$2, paper: paper), 4));
  }

  @override
  bool shouldRepaint(_FlamePainter old) => true;
}
