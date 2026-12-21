import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'beastie.dart';
import 'beastie_figure.dart';

/// The reward after a drawing: "keep it safe". The beastie opens its mouth
/// wide; the child drags their drawing into it (or taps Feed it, which calls
/// [FeedBeastieState.feed]). It gulps, and the drawing's colour glows down
/// inside it to the place they scribbled, then [onFed]. Feeding means
/// keeping (it's kept in My book), never getting rid of the feeling.
class FeedBeastie extends StatefulWidget {
  final Beastie beastie;
  final Feeling? feeling;
  /// See [BeastieFigure.pose].
  final Feeling? pose;
  final List<Scribble> scribbles;
  final bool mix;
  final ui.Image drawing;
  final VoidCallback onFed;
  /// It's on its way in (dropped in the mouth, or Feed it tapped).
  final VoidCallback? onFeeding;

  const FeedBeastie({
    super.key,
    required this.beastie,
    required this.drawing,
    required this.onFed,
    this.onFeeding,
    this.feeling,
    this.pose,
    this.scribbles = const [],
    this.mix = false,
  });

  @override
  State<FeedBeastie> createState() => FeedBeastieState();
}

class FeedBeastieState extends State<FeedBeastie> with TickerProviderStateMixin {
  /// Where the card is (its centre) while dragged; null: at rest.
  Offset? _at;
  Offset? _dragFrom;
  /// The eating, 0..1: in it goes, two chomps, a gulp.
  late final AnimationController _eat = AnimationController(vsync: this, duration: const Duration(milliseconds: 1500));
  late final AnimationController _glow = AnimationController(vsync: this, duration: const Duration(milliseconds: 2400));
  late final AnimationController _back = AnimationController(vsync: this, duration: const Duration(milliseconds: 320));
  /// The idle: the card bobbing, the mouth waiting a little open.
  late final AnimationController _idle = AnimationController(vsync: this, duration: const Duration(seconds: 3))..repeat();
  Offset? _backFrom;
  bool _fed = false;
  int _chomps = 0;
  Color _colour = const Color(0xFFFFD36B);
  Size _box = Size.zero;

  // the mouth through the eating (fraction of the eating, how open)
  static final _mouthTrack = TweenSequence<double>([
    TweenSequenceItem(tween: ConstantTween(1.0), weight: 22), // in it goes
    TweenSequenceItem(tween: Tween(begin: 1.0, end: 0.15).chain(CurveTween(curve: Curves.easeIn)), weight: 9),
    TweenSequenceItem(tween: Tween(begin: 0.15, end: 0.75).chain(CurveTween(curve: Curves.easeOut)), weight: 9),
    TweenSequenceItem(tween: Tween(begin: 0.75, end: 0.1).chain(CurveTween(curve: Curves.easeIn)), weight: 9),
    TweenSequenceItem(tween: Tween(begin: 0.1, end: 0.45).chain(CurveTween(curve: Curves.easeOut)), weight: 9),
    TweenSequenceItem(tween: Tween(begin: 0.45, end: 0.0).chain(CurveTween(curve: Curves.easeInOut)), weight: 12),
    TweenSequenceItem(tween: ConstantTween(0.0), weight: 30), // the gulp
  ]);

  @override
  void initState() {
    super.initState();
    _colourOf(widget.drawing).then((c) {
      if (c != null && mounted) setState(() => _colour = c);
    });
    _eat.addListener(() {
      // a soft bump on each chomp
      final t = _eat.value;
      final chomps = (t >= 0.31 ? 1 : 0) + (t >= 0.49 ? 1 : 0);
      if (chomps > _chomps) {
        _chomps = chomps;
        HapticFeedback.mediumImpact();
      }
    });
    _eat.addStatusListener((s) {
      if (s == AnimationStatus.completed) _glow.forward(from: 0);
    });
    _glow.addStatusListener((s) {
      if (s == AnimationStatus.completed && mounted) widget.onFed();
    });
  }

  @override
  void dispose() {
    _eat.dispose();
    _glow.dispose();
    _back.dispose();
    _idle.dispose();
    super.dispose();
  }

  /// The drawing's own colour: the average of its coloured marks, made a
  /// little brighter (null: nothing but black, white or grey).
  static Future<Color?> _colourOf(ui.Image img) async {
    final data = await img.toByteData(format: ui.ImageByteFormat.rawStraightRgba);
    if (data == null) return null;
    var r = 0.0, g = 0.0, b = 0.0, n = 0.0;
    final px = data.buffer.asUint8List();
    final step = math.max(1, px.length ~/ 4 ~/ 40000) * 4;
    for (var i = 0; i + 3 < px.length; i += step) {
      if (px[i + 3] < 128) continue;
      final pr = px[i], pg = px[i + 1], pb = px[i + 2];
      final hi = math.max(pr, math.max(pg, pb)), lo = math.min(pr, math.min(pg, pb));
      final w = (hi - lo) / 255.0; // how colourful (greys count little)
      if (w < 0.12) continue;
      r += pr * w;
      g += pg * w;
      b += pb * w;
      n += w;
    }
    if (n == 0) return null;
    final hsl = HSLColor.fromColor(Color.fromARGB(255, (r / n).round(), (g / n).round(), (b / n).round()));
    return hsl.withLightness(hsl.lightness.clamp(0.5, 0.7)).withSaturation(math.max(hsl.saturation, 0.6)).toColor();
  }

  /// Where the beastie is drawn in the box (as BeastieFigure fits it).
  Rect _fit(Size box) {
    final s = widget.beastie.size;
    final k = math.min(box.width / s.width, box.height / s.height);
    return Rect.fromCenter(center: box.center(Offset.zero), width: s.width * k, height: s.height * k);
  }

  Offset _mouth(Size box) {
    final f = _fit(box);
    return f.topLeft + widget.beastie.mouth * (f.width / widget.beastie.size.width);
  }

  /// The card's resting place: low on the right, beside the feet.
  Offset _rest(Size box) => Offset(box.width * 0.8, box.height * 0.84);

  Size _cardSize(Size box) {
    final side = math.min(box.width, box.height) * 0.3;
    final a = widget.drawing.width / widget.drawing.height;
    return a >= 1 ? Size(side, side / a) : Size(side * a, side);
  }

  /// Feeds it in from wherever the card is now.
  void feed() {
    if (_fed) return;
    setState(() {
      _fed = true;
      _backFrom = _at ?? _rest(_box);
    });
    _eat.forward(from: 0);
    widget.onFeeding?.call();
  }

  void _dropped() {
    final at = _at;
    if (at == null) return;
    final card = _cardSize(_box);
    if ((at - _mouth(_box)).distance < math.max(80, card.shortestSide * 0.8)) {
      feed();
    } else {
      // not in the mouth: it slides back
      _backFrom = at;
      setState(() => _at = null);
      _back.forward(from: 0);
    }
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, c) {
      final box = c.biggest;
      _box = box;
      return AnimatedBuilder(
        animation: Listenable.merge([_eat, _glow, _back, _idle]),
        builder: (context, _) {
          final card = _cardSize(box);
          final mouth = _mouth(box);
          final bob = math.sin(_idle.value * 2 * math.pi);
          var centre = _at ?? _rest(box) + Offset(0, 4 * bob);
          var scale = 1.0;
          if (!_fed && _at == null && _back.isAnimating) {
            centre = Offset.lerp(_backFrom, _rest(box), Curves.easeOutBack.transform(_back.value))!;
          }
          double open;
          if (_fed) {
            // into the mouth, shrinking away
            final t = Curves.easeIn.transform((_eat.value / 0.22).clamp(0.0, 1.0));
            centre = Offset.lerp(_backFrom, mouth, t)!;
            scale = 1 - t;
            open = _mouthTrack.transform(_eat.value);
          } else {
            // waiting a little open; opening wider as the drawing comes near
            final near = _at == null ? 0.0 : (1 - (_at! - mouth).distance / (box.shortestSide * 0.6)).clamp(0.0, 1.0);
            open = math.max(0.28 + 0.06 * bob, Curves.easeOut.transform(near));
          }
          final gulped = _eat.value >= 0.22 || _eat.isCompleted;
          // the gulp: a squash down the body
          final g = ((_eat.value - 0.7) / 0.3).clamp(0.0, 1.0);
          final swell = 1 + 0.05 * math.sin(math.pi * g);
          return Stack(clipBehavior: Clip.none, children: [
            Positioned.fill(
              child: BeastieFigure(
                beastie: widget.beastie,
                feeling: widget.feeling,
                pose: widget.pose,
                scribbles: widget.scribbles,
                mix: widget.mix,
                mouthOpen: _glow.isAnimating || _glow.isCompleted ? 0 : open,
                swell: swell,
                glowColour: _colour,
                glowT: _glow.value,
              ),
            ),
            if (!gulped && scale > 0.02)
              Positioned(
                left: centre.dx - card.width / 2,
                top: centre.dy - card.height / 2,
                width: card.width,
                height: card.height,
                child: Transform.scale(
                  scale: scale,
                  child: Transform.rotate(
                    angle: _fed || _at != null ? 0 : -0.08 + 0.03 * bob,
                    child: GestureDetector(
                      key: const ValueKey('feed-card'),
                      onPanStart: _fed
                          ? null
                          : (d) {
                              _dragFrom = centre - d.globalPosition;
                              _back.stop();
                              HapticFeedback.selectionClick();
                            },
                      onPanUpdate: _fed ? null : (d) => setState(() => _at = (_dragFrom ?? Offset.zero) + d.globalPosition),
                      onPanEnd: _fed ? null : (_) => _dropped(),
                      child: CustomPaint(painter: _CardPainter(widget.drawing)),
                    ),
                  ),
                ),
              ),
          ]);
        },
      );
    });
  }
}

/// The drawing on its white paper, with a soft shadow.
class _CardPainter extends CustomPainter {
  final ui.Image image;
  _CardPainter(this.image);

  @override
  void paint(Canvas canvas, Size size) {
    final r =
        RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(12));
    canvas.drawRRect(
        r.shift(const Offset(0, 4)),
        Paint()
          ..color = const Color(0x33000000)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6));
    canvas.drawRRect(r, Paint()..color = Colors.white);
    canvas.drawImageRect(
        image,
        Offset.zero & Size(image.width.toDouble(), image.height.toDouble()),
        (Offset.zero & size).deflate(8),
        Paint()..filterQuality = FilterQuality.medium);
  }

  @override
  bool shouldRepaint(_CardPainter old) => old.image != image;
}
