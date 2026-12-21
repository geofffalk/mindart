import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Inner Beasties' world (user chose paper over space, then a pale sky: the
/// first, cream, came forward and felt closed in): pale blue paper, fading
/// to white,
/// with a fine grain (assets/kids/paper/fine.png, the drawing paper's) and
/// a few big soft washes of colour, as if painted on, behind everything.
/// The same on every page (see [KidsPaperTransitionsBuilder]), so moving
/// between pages never jumps.
class KidsPaper extends StatefulWidget {
  final Widget child;
  const KidsPaper({super.key, required this.child});

  static const top = Color(0xFFE3F0FB);
  static const bottom = Color(0xFFFBFCFE);

  static ui.Image? _grain;
  static Future<void>? _loading;

  static Future<void> load() => _loading ??= () async {
        try {
          final data = await rootBundle.load('assets/kids/paper/fine.png');
          final codec = await ui.instantiateImageCodec(data.buffer.asUint8List());
          _grain = (await codec.getNextFrame()).image;
        } catch (_) {
          // kids-only asset: missing in tests
        }
      }();

  /// The soft washes: where (a share of the page), how big (a share of its
  /// width), colour.
  static const _washes = <(Offset, double, Color)>[
    (Offset(0.5, 0.12), 0.9, Color(0xFFF6FBFF)), // light, high up
    (Offset(0.95, 0.72), 0.7, Color(0xFFEDEBFA)), // a breath of lilac
    (Offset(0.3, 1.02), 0.85, Color(0xFFFFF1E4)), // warmth, low down
  ];

  static void paintPage(Canvas canvas, Size size, double dpr) {
    final rect = Offset.zero & size;
    canvas.drawRect(
        rect,
        Paint()
          ..shader = const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [top, bottom],
          ).createShader(rect));
    for (final (at, r, colour) in _washes) {
      final c = Offset(at.dx * size.width, at.dy * size.height);
      final radius = r * size.width;
      canvas.drawCircle(
          c,
          radius,
          Paint()
            ..shader = RadialGradient(colors: [colour.withValues(alpha: 0.75), colour.withValues(alpha: 0)])
                .createShader(Rect.fromCircle(center: c, radius: radius)));
    }
    final g = _grain;
    if (g != null) {
      // the grain at the screen's own pixels (fine, as the drawing paper)
      canvas.save();
      canvas.scale(1 / dpr);
      canvas.drawRect(
          Offset.zero & (size * dpr),
          Paint()
            ..shader = ImageShader(g, TileMode.repeated, TileMode.repeated, Matrix4.identity().storage)
            ..color = const Color(0x80FFFFFF));
      canvas.restore();
    }
  }

  @override
  State<KidsPaper> createState() => _KidsPaperState();
}

class _KidsPaperState extends State<KidsPaper> {
  @override
  void initState() {
    super.initState();
    KidsPaper.load().then((_) {
      if (mounted) setState(() {});
    });
  }

  @override
  Widget build(BuildContext context) => Stack(fit: StackFit.expand, children: [
        RepaintBoundary(
          child: CustomPaint(painter: _PagePainter(MediaQuery.devicePixelRatioOf(context), KidsPaper._grain != null)),
        ),
        widget.child,
      ]);
}

class _PagePainter extends CustomPainter {
  final double dpr;
  final bool grain;
  _PagePainter(this.dpr, this.grain);

  @override
  void paint(Canvas canvas, Size size) => KidsPaper.paintPage(canvas, size, dpr);

  @override
  bool shouldRepaint(_PagePainter old) => old.dpr != dpr || old.grain != grain;
}

/// Gives every Inner Beasties page its own [KidsPaper] (pages are
/// transparent), inside a gentle fade-and-rise page transition.
class KidsPaperTransitionsBuilder extends PageTransitionsBuilder {
  const KidsPaperTransitionsBuilder();

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    final a = CurvedAnimation(parent: animation, curve: Curves.easeOutCubic, reverseCurve: Curves.easeInCubic);
    return FadeTransition(
      opacity: a,
      child: SlideTransition(
        position: Tween(begin: const Offset(0, 0.03), end: Offset.zero).animate(a),
        child: KidsPaper(child: child),
      ),
    );
  }
}
