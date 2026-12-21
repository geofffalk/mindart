import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Inner Beasties' surfaces: soft and gently rounded, lit from above like the
/// beasties, but quiet beside them (user: glossy, bright ones with the
/// title's chunky letters were far too poppy).
class Puffy extends StatelessWidget {
  final Color colour;
  final double radius;
  /// How thick it stands, and how far it's pressed in (0..1).
  final double depth, press;
  final Widget? child;
  const Puffy({super.key, required this.colour, this.radius = 24, this.depth = 5, this.press = 0, this.child});

  static Color lighter(Color c, double k) => Color.lerp(c, Colors.white, k)!;
  static Color darker(Color c, double k) => Color.from(
      alpha: c.a, red: c.r * (1 - 0.75 * k), green: c.g * (1 - k), blue: c.b * (1 - 0.92 * k));

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
        tween: Tween(end: press),
        duration: Duration(milliseconds: press > 0 ? 80 : 240),
        curve: press > 0 ? Curves.easeOut : Curves.easeOutBack,
        builder: (context, p, child) => Stack(fit: StackFit.passthrough, children: [
          Positioned.fill(child: RepaintBoundary(child: CustomPaint(painter: _PuffyPainter(colour, radius, depth, p)))),
          Transform.translate(
            offset: Offset(0, p * (depth - 1)),
            child: Padding(padding: EdgeInsets.only(bottom: depth), child: child),
          ),
        ]),
        child: child ?? const SizedBox.shrink(),
      );
}

class _PuffyPainter extends CustomPainter {
  final Color colour;
  final double radius, depth, press;
  _PuffyPainter(this.colour, this.radius, this.depth, this.press);

  @override
  void paint(Canvas canvas, Size size) {
    final down = press * (depth - 1);
    final h = size.height - depth;
    if (h <= 0 || size.width <= 0) return;
    final r = Radius.circular(math.min(radius, math.min(size.width, h) / 2));
    final face = RRect.fromRectAndRadius(Rect.fromLTWH(0, down, size.width, h), r);
    final base = RRect.fromRectAndRadius(Rect.fromLTWH(0, depth, size.width, h), r);
    final dark = Puffy.darker(colour, 0.16);
    // its shadow on the paper
    canvas.drawRRect(
        base.shift(const Offset(0, 3)),
        Paint()
          ..color = Puffy.darker(colour, 0.6).withValues(alpha: 0.16)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5));
    canvas.drawRRect(base, Paint()..color = dark);
    canvas.drawRRect(
        face,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Puffy.lighter(colour, 0.28), colour],
          ).createShader(face.outerRect));
    canvas.save();
    canvas.clipRRect(face);
    // rounded: turning away from the light at the foot, catching it at the top
    void rim(Offset shift, Color c, double blur) => canvas.drawPath(
        Path()
          ..fillType = PathFillType.evenOdd
          ..addRect(face.outerRect.inflate(30))
          ..addRRect(face.shift(shift)),
        Paint()
          ..color = c
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, blur));
    final soft = math.min(1.0, h / 60);
    rim(Offset(0, -6 * soft), Puffy.darker(colour, 0.4).withValues(alpha: 0.16), 5 * soft);
    rim(Offset(0, 4 * soft), Colors.white.withValues(alpha: 0.45), 2.5 * soft);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_PuffyPainter old) =>
      old.colour != colour || old.press != press || old.radius != radius || old.depth != depth;
}

/// A [Puffy] to press: it squashes down onto the page and springs back.
class PuffyButton extends StatefulWidget {
  final Color colour;
  final double radius, depth;
  final VoidCallback? onTap;
  final String? label;
  final bool selected;
  final Widget child;
  const PuffyButton(
      {super.key, required this.colour, required this.onTap, required this.child, this.radius = 24, this.depth = 5, this.label, this.selected = false});

  /// A round one with an icon.
  PuffyButton.icon(IconData icon, {super.key, required String this.label, required this.onTap, this.colour = Colors.white, double size = 42, Color ink = const Color(0xFF2A2433), this.selected = false})
      : radius = size,
        depth = 4,
        child = SizedBox(width: size, height: size, child: Icon(icon, size: size * 0.56, color: ink));

  @override
  State<PuffyButton> createState() => _PuffyButtonState();
}

class _PuffyButtonState extends State<PuffyButton> {
  bool _down = false;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        enabled: widget.onTap != null,
        selected: widget.selected,
        label: widget.label,
        excludeSemantics: widget.label != null,
        onTap: widget.label == null ? null : widget.onTap,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: widget.onTap == null ? null : (_) => setState(() => _down = true),
          onTapCancel: () => setState(() => _down = false),
          onTapUp: (_) => setState(() => _down = false),
          onTap: widget.onTap == null
              ? null
              : () {
                  HapticFeedback.lightImpact();
                  widget.onTap!();
                },
          child: AnimatedOpacity(
            opacity: widget.onTap == null ? 0.45 : 1,
            duration: const Duration(milliseconds: 180),
            child: Puffy(
                colour: widget.colour, radius: widget.radius, depth: widget.depth, press: _down ? 1 : 0, child: widget.child),
          ),
        ),
      );
}
