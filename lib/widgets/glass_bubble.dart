import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../config/flavor.dart';
import 'package:flutter/scheduler.dart';

/// Balloon (Inner Lands): the worry's drawing held in a glass bubble. It
/// grows out of the place in the body where the worry was felt (its height
/// from [level]) to float in front of the body, bobbing gently. Swiped
/// upwards (or [released] by the meditation), it rises, sways and shrinks
/// until it is one of the stars, and fades.
class GlassBubble extends StatefulWidget {
  final ui.Image image;
  /// The worry's place: its height as a fraction of the figure's box.
  final ValueListenable<double?> level;
  /// The figure's box aspect (width / height), centred in this area.
  final double figureAspect;
  /// Let go (it rises away).
  final bool released;
  /// The user swiped it upwards.
  final VoidCallback onRelease;
  /// Its size (radius, a fraction of the width) and how long it takes to
  /// rise away.
  final double size;
  final double riseSeconds;

  const GlassBubble({
    super.key,
    required this.image,
    required this.level,
    required this.figureAspect,
    required this.released,
    required this.onRelease,
    this.size = 0.15,
    this.riseSeconds = 9,
  });

  @override
  State<GlassBubble> createState() => _GlassBubbleState();
}

class _GlassBubbleState extends State<GlassBubble> with TickerProviderStateMixin {
  late final AnimationController _appear =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 2600))..forward();
  late final AnimationController _rise =
      AnimationController(
          vsync: this,
          duration: Duration(milliseconds: (widget.riseSeconds * 1000).round()),
          value: widget.released ? 1 : 0);
  late final Ticker _ticker;
  double _time = 0;
  double _drag = 0; // pulled upwards by the finger (px, <= 0)

  @override
  void initState() {
    super.initState();
    _ticker = createTicker((e) => setState(() => _time = e.inMicroseconds / 1e6))..start();
  }

  @override
  void didUpdateWidget(GlassBubble old) {
    super.didUpdateWidget(old);
    if (widget.released && !old.released) _rise.forward();
    if (!widget.released && old.released) {
      _rise.value = 0;
      _appear.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _ticker.dispose();
    _appear.dispose();
    _rise.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, c) {
      final w = c.maxWidth, h = c.maxHeight;
      final boxH = h < w / widget.figureAspect ? h : w / widget.figureAspect;
      final placeY = (h - boxH) / 2 + (widget.level.value ?? 0.45) * boxH;
      final full = math.min(w * widget.size, h * widget.size * 2 / 3);
      final a = Curves.easeOutCubic.transform(_appear.value);
      final r = _rise.value;
      final up = Curves.easeInOutSine.transform(r);
      // growing out of the place, to float a little above the middle
      var centre = Offset(w / 2, placeY + (h * 0.4 - placeY) * a);
      var radius = 10 + (full - 10) * a;
      // bobbing; rising away, swaying, shrinking to a star
      final bob = math.sin(_time * 1.3) * 5 * (1 - up);
      final sway = math.sin(_time * 0.9 + 1) * w * 0.05 * up * (1 - up) * 2;
      // up and away to one side, clear of the head, into the stars
      final start = Offset(centre.dx, centre.dy + bob + _drag);
      final end = Offset(w * 0.74, h * 0.1);
      final path = Offset.lerp(start, end, up)!;
      centre = Offset(path.dx + sway, path.dy - math.sin(up * math.pi) * h * 0.04);
      radius = radius * (1 - 0.97 * Curves.easeInCubic.transform(r));
      final starness = ((r - 0.75) / 0.25).clamp(0.0, 1.0);
      // the bubble fades as the star takes its place; the star stays, one
      // of the stars
      const fade = 1.0;
      return Stack(children: [
        Positioned.fill(
          child: IgnorePointer(
            child: CustomPaint(
              painter: _BubblePainter(widget.image, centre, radius, starness, fade, _time),
            ),
          ),
        ),
        if (!widget.released)
          Positioned.fromRect(
            rect: Rect.fromCircle(center: centre, radius: radius * 1.3),
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onVerticalDragUpdate: (d) => setState(() => _drag = math.min(0, _drag + d.delta.dy)),
              onVerticalDragEnd: (d) {
                final flung = (d.primaryVelocity ?? 0) < -150 || _drag < -40;
                if (flung) {
                  widget.onRelease();
                } else {
                  setState(() => _drag = 0);
                }
              },
            ),
          ),
      ]);
    });
  }
}

class _BubblePainter extends CustomPainter {
  final ui.Image image;
  final Offset c;
  final double r, starness, fade, time;
  _BubblePainter(this.image, this.c, this.r, this.starness, this.fade, this.time);

  @override
  void paint(Canvas canvas, Size size) {
    if (fade <= 0) return;
    final glass = (1 - starness) * fade;
    if (Look.paper) {
      // on paper: a painted bubble, becoming a tiny pencil star
      if (glass > 0.01 && r > 1) paintPaperBubble(canvas, image, c, r, glass);
      if (starness > 0) _pencilStar(canvas, c, starness);
      return;
    }
    if (glass > 0.01 && r > 1) paintGlassBubble(canvas, image, c, r, glass);
    // becoming a star
    if (starness > 0) {
      // bright as it arrives, settling to a star like the others
      final a = starness * (1 - 0.45 * starness) * (0.85 + 0.15 * math.sin(time * 3));
      canvas.drawCircle(
        c,
        10,
        Paint()
          ..shader = RadialGradient(colors: [
            Colors.white.withValues(alpha: a),
            const Color(0xFF9FD8FF).withValues(alpha: 0.4 * a),
            const Color(0xFF9FD8FF).withValues(alpha: 0),
          ], stops: const [0, 0.25, 1]).createShader(Rect.fromCircle(center: c, radius: 10)),
      );
      final spike = Paint()
        ..color = Colors.white.withValues(alpha: 0.6 * a)
        ..strokeWidth = 1;
      canvas.drawLine(c - const Offset(8, 0), c + const Offset(8, 0), spike);
      canvas.drawLine(c - const Offset(0, 8), c + const Offset(0, 8), spike);
    }
  }

  /// A tiny star drawn in pencil: four strokes crossing, fading in.
  void _pencilStar(Canvas canvas, Offset c, double a) {
    final pen = Paint()
      ..color = const Color(0xFF243B58).withValues(alpha: 0.75 * a)
      ..strokeWidth = 1.3
      ..strokeCap = StrokeCap.round;
    const r = 7.0;
    for (var i = 0; i < 4; i++) {
      final ang = i * math.pi / 4 + 0.1;
      final d = Offset(math.cos(ang), math.sin(ang)) * (i.isEven ? r : r * 0.6);
      canvas.drawLine(c - d, c + d, pen);
    }
  }

  @override
  bool shouldRepaint(covariant _BubblePainter o) => true;
}

/// A drawing held in a painted bubble on paper (Inner Lands' Paper look):
/// the drawing, a pale violet-blue wash round its rim, a thin pencil circle,
/// and a highlight left unpainted at the top left.
void paintPaperBubble(Canvas canvas, ui.Image image, Offset c, double r, [double a = 1]) {
  final circle = Rect.fromCircle(center: c, radius: r);
  // the drawing inside
  canvas.save();
  canvas.clipPath(Path()..addOval(circle));
  final iw = image.width.toDouble(), ih = image.height.toDouble();
  final fit = math.min(r * 1.5 / iw, r * 1.5 / ih);
  canvas.drawImageRect(image, Rect.fromLTWH(0, 0, iw, ih), Rect.fromCenter(center: c, width: iw * fit, height: ih * fit),
      Paint()
        ..filterQuality = FilterQuality.medium
        ..color = Color.fromRGBO(255, 255, 255, a));
  canvas.restore();
  // the rim wash, soft inside the edge
  canvas.save();
  canvas.clipPath(Path()..addOval(circle));
  canvas.drawCircle(
      c,
      r,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = r * 0.28
        ..color = const Color(0xFF8F94D6).withValues(alpha: 0.32 * a)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, r * 0.1)
        ..blendMode = BlendMode.multiply);
  // the highlight, left unpainted: the paper showing through
  canvas.drawArc(
      circle.deflate(r * 0.12),
      math.pi * 1.08,
      math.pi * 0.42,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeWidth = r * 0.12
        ..color = const Color(0xFFF4EEDD).withValues(alpha: 0.95 * a)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, r * 0.03));
  canvas.restore();
  // the pencil line round it, drawn twice, not quite meeting itself
  final pen = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.2
    ..color = const Color(0xFF243B58).withValues(alpha: 0.6 * a);
  canvas.drawArc(circle, 0.15, math.pi * 1.95, false, pen);
  canvas.drawArc(circle.inflate(0.8), 0.9, math.pi * 1.5, false, pen..color = pen.color.withValues(alpha: 0.25 * a));
}

/// A drawing held in a glass sphere at [c], radius [r]: a soft glow, the
/// drawing inside on a faint dark tint, the glass brighter towards its rim,
/// and highlights (Balloon's bubble; Envision's drawings).
void paintGlassBubble(Canvas canvas, ui.Image image, Offset c, double r, [double glass = 1]) {
    final circle = Rect.fromCircle(center: c, radius: r);
    // a soft glow round it
    canvas.drawCircle(
      c,
      r * 1.35,
      Paint()
        ..shader = RadialGradient(colors: [
          const Color(0xFF9FD8FF).withValues(alpha: 0.22 * glass),
          const Color(0xFF9FD8FF).withValues(alpha: 0),
        ], stops: const [0.6, 1]).createShader(Rect.fromCircle(center: c, radius: r * 1.35)),
    );
    // inside: a faint tint, and the drawing
    canvas.save();
    canvas.clipPath(Path()..addOval(circle));
    canvas.drawRect(circle, Paint()..color = const Color(0xFF0F1622).withValues(alpha: 0.72 * glass));
    final iw = image.width.toDouble(), ih = image.height.toDouble();
    final fit = math.min(r * 1.5 / iw, r * 1.5 / ih);
    final dst = Rect.fromCenter(center: c, width: iw * fit, height: ih * fit);
    canvas.drawImageRect(
      image,
      Rect.fromLTWH(0, 0, iw, ih),
      dst,
      Paint()
        ..filterQuality = FilterQuality.medium
        ..color = Color.fromRGBO(255, 255, 255, glass),
    );
    // the glass: clear in the middle, brighter towards the rim
    canvas.drawCircle(
      c,
      r,
      Paint()
        ..shader = RadialGradient(colors: [
          const Color(0x00FFFFFF),
          const Color(0x00FFFFFF),
          const Color(0xFFBFE6FF).withValues(alpha: 0.18 * glass),
          const Color(0xFFE8F6FF).withValues(alpha: 0.45 * glass),
        ], stops: const [0, 0.62, 0.88, 1]).createShader(circle),
    );
    canvas.restore();
    // the rim, and a highlight up on the left, a smaller one low right
    canvas.drawCircle(
      c,
      r,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.max(1, r * 0.012)
        ..color = Colors.white.withValues(alpha: 0.5 * glass),
    );
    void highlight(Offset at, double w, double h, double angle, double alpha) {
      canvas.save();
      canvas.translate(at.dx, at.dy);
      canvas.rotate(angle);
      final rect = Rect.fromCenter(center: Offset.zero, width: w, height: h);
      canvas.drawOval(
        rect,
        Paint()
          ..shader = RadialGradient(colors: [
            Colors.white.withValues(alpha: alpha * glass),
            Colors.white.withValues(alpha: 0),
          ]).createShader(rect),
      );
      canvas.restore();
    }

    highlight(c + Offset(-r * 0.42, -r * 0.5), r * 0.62, r * 0.3, -0.6, 0.7);
    highlight(c + Offset(r * 0.5, r * 0.55), r * 0.3, r * 0.12, -0.6, 0.35);
  }
