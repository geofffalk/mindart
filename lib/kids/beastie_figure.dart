import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import 'beastie.dart';
import 'beastie_arms.dart';

/// A felt-tip scribble on the beastie: its colour and points (in the
/// beastie's own image coordinates).
class Scribble {
  final Color colour;
  final List<Offset> points;
  Scribble(this.colour) : points = [];

  /// Kept with a page in My book: its colour, then its points as whole
  /// numbers, leaving out those too close to matter.
  List<int> toJson() {
    final out = [colour.toARGB32()];
    Offset? last;
    for (final (i, p) in points.indexed) {
      if (last != null && i < points.length - 1 && (p - last).distance < 6) continue;
      out.addAll([p.dx.round(), p.dy.round()]);
      last = p;
    }
    return out;
  }

  factory Scribble.fromJson(List<dynamic> j) {
    final s = Scribble(Color(j.first as int));
    for (var i = 1; i + 1 < j.length; i += 2) {
      s.points.add(Offset((j[i] as num).toDouble(), (j[i + 1] as num).toDouble()));
    }
    return s;
  }
}

/// A beastie: its body in its colour, its face for [feeling] (cross-fading
/// when it changes), the face's opacity [face] (0 = an empty silhouette),
/// and the child's felt-tip [scribbles], kept inside the outline and gently
/// "boiling" (re-jittered a few times a second, like a cartoon line), so
/// nothing ever sits still as a stain. With [pen] set, dragging scribbles.
class BeastieFigure extends StatefulWidget {
  final Beastie beastie;
  final Feeling? feeling;
  final double face;
  final List<Scribble> scribbles;
  final Color? pen;
  final VoidCallback? onScribble;
  /// How much the body swells (1 = as drawn): the breath.
  final double swell;
  /// The payoff: the child's drawing, appearing large then flying into the
  /// place they scribbled (or the middle of the body) and settling there on
  /// its own paper, as [drawingT] goes 0 to 1.
  final ui.Image? drawing;
  final double drawingT;
  /// Felt-tips mix where they overlap (multiplied, like real ink).
  final bool mix;
  /// Mouth wide open (being fed a drawing), over whatever feeling it has.
  final bool gape;
  /// After a drawing is fed in: a glow of [glowColour] travelling from the
  /// mouth to where the child scribbled (else filling the body), pulsing
  /// and fading as [glowT] goes 0 to 1.
  final Color? glowColour;
  final double glowT;
  /// How full the tummy is (0 = as drawn, 1 = a full balloon): only the
  /// tummy bulges, the rest stays put.
  final double belly;

  const BeastieFigure({
    super.key,
    required this.beastie,
    this.feeling,
    this.face = 1,
    this.scribbles = const [],
    this.pen,
    this.onScribble,
    this.swell = 1,
    this.drawing,
    this.drawingT = 0,
    this.mix = false,
    this.belly = 0,
    this.gape = false,
    this.glowColour,
    this.glowT = 0,
    this.mouthOpen = 0,
    this.touch,
    this.touchSpread = 0,
    this.touchLight = 0,
    this.touchColour,
    this.arms,
    this.idle = true,
    this.still = false,
    this.pose,
    this.holding,
  });

  /// Something held up in both hands: where it is (image pixels).
  final Rect? holding;

  /// The feeling its arms show, when not [feeling]: scribbles on an arm need
  /// it held as it was when they were made.
  final Feeling? pose;

  /// Quite still (many on one page, in My book): nothing ticks.
  final bool still;

  /// How far its mouth is open (0..1), drawn by the app over the feeling's
  /// eyes (feeding): the eyes keep the child's feeling.
  final double mouthOpen;
  /// A finger resting here (image pixels): a warm light spreads from it
  /// through the body ([touchSpread] 0..1), as bright as [touchLight].
  final Offset? touch;
  final double touchSpread, touchLight;
  /// The light's colour (Tree feet: the calm the child chose), else the
  /// beastie's own.
  final Color? touchColour;
  /// The arms held exactly so, followed frame by frame (the menu's beasties
  /// acting out their exercises); else as [pose] or the feeling holds them.
  final ArmsPose? arms;
  /// A gentle breathing while nothing else moves it.
  final bool idle;

  @override
  State<BeastieFigure> createState() => _BeastieFigureState();
}

class _BeastieFigureState extends State<BeastieFigure> with TickerProviderStateMixin {
  ui.Image? _body;
  /// The face images by name: each feeling's, 'neutral' and 'open'; and
  /// the same with eyes only (`<name>_eyes`).
  final _faces = <String, ui.Image>{};
  late final AnimationController _faceSwap = AnimationController(vsync: this, duration: const Duration(milliseconds: 220))
    ..value = 1;
  /// The arms moving, with a little spring, to how the feeling holds them.
  late final AnimationController _armSwing =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 520))..value = 1;
  late ArmsPose _armsFrom = _armsTo;
  late ArmsPose _armsTo = _poseOf(widget);
  static ArmsPose _poseOf(BeastieFigure w) => w.arms ?? (w.holding != null
      ? ArmsPose.holding(w.beastie.arms, w.holding!.centerLeft / 2, w.holding!.centerRight / 2)
      : ArmsPose.held(w.beastie, w.pose ?? w.feeling));
  ArmsPose get _armsNow => ArmsPose.lerp(_armsFrom, _armsTo, Curves.easeOutBack.transform(_armSwing.value));
  Duration _now = Duration.zero;
  String? _from, _to;
  static String _faceOf(BeastieFigure w) => w.gape ? 'open' : (w.feeling?.name ?? 'neutral');
  int _boil = 0;
  late final Ticker _ticker;
  Duration _last = Duration.zero;

  @override
  void initState() {
    super.initState();
    _to = _faceOf(widget);
    // already loaded (most times): shown from the first frame, no blank flash
    _fromCache();
    if (_body == null || _faces.length < _faceAssets.length) _load();
    // the boil: a new wobble about 8 times a second; the breathing between
    _ticker = createTicker((t) {
      if (!mounted) return;
      _now = t;
      if (t - _last >= const Duration(milliseconds: 125)) {
        _last = t;
        setState(() => _boil++);
      } else if (widget.idle) {
        setState(() {});
      }
    });
    if (!widget.still) _ticker.start();
  }

  List<(String, String)> get _faceAssets {
    final b = widget.beastie;
    return [
      for (final f in Feeling.values) ...[(f.name, b.faceAsset(f)), ('${f.name}_eyes', b.eyesAsset(f.name))],
      ('neutral', b.neutralAsset),
      ('neutral_eyes', b.eyesAsset('neutral')),
      ('open', b.openAsset),
    ];
  }

  (double, double, double)? _feet;

  /// Its body waits for its face (user: never a beastie without a mouth).
  bool _faceTried = false;

  void _fromCache() {
    _body = BeastieImages.get(widget.beastie.bodyAsset);
    _feet = BeastieImages.feetNow(widget.beastie.bodyAsset);
    for (final (name, asset) in _faceAssets) {
      final img = BeastieImages.get(asset);
      if (img != null) _faces[name] = img;
    }
    _faceTried = _faces.containsKey(_faceOf(widget));
  }

  Future<void> _load() async {
    final of = widget.beastie.bodyAsset;
    bool gone() => !mounted || widget.beastie.bodyAsset != of;
    final assets = _faceAssets;
    // the face it's wearing first, with its body; then the rest
    final now = assets.firstWhere((a) => a.$1 == _faceOf(widget));
    final body = await BeastieImages.load(of);
    final face = await BeastieImages.load(now.$2);
    if (gone()) return;
    setState(() {
      _body = body;
      if (face != null) _faces[now.$1] = face;
      _faceTried = true;
    });
    final feet = await BeastieImages.feet(of);
    if (gone()) return;
    setState(() => _feet = feet);
    for (final (name, asset) in assets) {
      final img = await BeastieImages.load(asset);
      if (gone()) return;
      if (img != null) _faces[name] = img;
    }
    setState(() {});
  }

  @override
  void didUpdateWidget(BeastieFigure old) {
    super.didUpdateWidget(old);
    if (old.beastie.bodyAsset != widget.beastie.bodyAsset) {
      _faces.clear();
      _fromCache();
      _load();
      _armsFrom = _armsTo = _poseOf(widget);
    } else if (widget.arms != null) {
      // (moved by the caller, every frame: no spring)
      _armsFrom = _armsTo = widget.arms!;
      _armSwing.value = 1;
    } else if (old.holding != widget.holding ||
        (widget.holding == null && (old.pose ?? old.feeling) != (widget.pose ?? widget.feeling))) {
      _armsFrom = _armsNow;
      _armsTo = _poseOf(widget);
      _armSwing.forward(from: 0);
    }
    if (_faceOf(old) != _faceOf(widget)) {
      _from = _faceOf(old);
      _to = _faceOf(widget);
      _faceSwap.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _ticker.dispose();
    _faceSwap.dispose();
    _armSwing.dispose();
    super.dispose();
  }

  Rect _fit(Size box) {
    final s = widget.beastie.size;
    final k = math.min(box.width / s.width, box.height / s.height);
    return Rect.fromCenter(center: box.center(Offset.zero), width: s.width * k, height: s.height * k);
  }

  Offset _toImage(Offset local, Size box) {
    final r = _fit(box);
    return Offset((local.dx - r.left) / r.width * widget.beastie.size.width, (local.dy - r.top) / r.height * widget.beastie.size.height);
  }

  Scribble? _current;
  void _start(Offset local, Size box) {
    final pen = widget.pen;
    if (pen == null) return;
    _current = Scribble(pen)..points.add(_toImage(local, box));
    widget.scribbles.add(_current!);
    widget.onScribble?.call();
    setState(() {});
  }

  void _move(Offset local, Size box) {
    final c = _current;
    if (c == null) return;
    final p = _toImage(local, box);
    if ((p - c.points.last).distance > 3) setState(() => c.points.add(p));
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, box) {
      final size = box.biggest;
      return Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: (e) => _start(e.localPosition, size),
        onPointerMove: (e) => _move(e.localPosition, size),
        onPointerUp: (_) => _current = null,
        onPointerCancel: (_) => _current = null,
        child: AnimatedBuilder(
          animation: Listenable.merge([_faceSwap, _armSwing]),
          builder: (context, _) => CustomPaint(
            size: size,
            painter: _BeastiePainter(
              body: _faceTried ? _body : null,
              arms: widget.beastie.arms,
              bobbles: widget.beastie.bobbles,
              pose: _armsNow,
              colour: widget.beastie.colour,
              imageSize: widget.beastie.size,
              faceFrom: _from == null ? null : _faces[_from],
              faceTo: _faces[_to],
              eyesTo: _faces['${_to}_eyes'],
              mouthOpen: widget.mouthOpen,
              touch: widget.touch,
              touchSpread: widget.touchSpread,
              touchLight: widget.touchLight,
              touchColour: widget.touchColour,
              feet: _feet,
              mouthSize: widget.beastie.mouthSize,
              // breathing: a slow, slight rise and fall (and a little hop as
              // the face changes)
              breath: widget.idle ? 1 + 0.012 * math.sin(_now.inMilliseconds / 3200 * 2 * math.pi) : 1,
              // (excited, it can't keep still; it does for a pen)
              hop: _faceSwap.isAnimating
                  ? math.sin(math.pi * _faceSwap.value)
                  : widget.feeling == Feeling.excited && widget.idle && !widget.still && widget.pen == null
                      ? 0.8 * math.sin(_now.inMilliseconds / 640 * 2 * math.pi).abs()
                      : 0,
              swap: _faceSwap.value,
              face: widget.face,
              scribbles: widget.scribbles,
              boil: _boil,
              swell: widget.swell,
              fit: _fit(size),
              drawing: widget.drawing,
              drawingT: widget.drawingT,
              mix: widget.mix,
              belly: widget.belly,
              mouth: widget.beastie.mouth,
              glowColour: widget.glowColour,
              glowT: widget.glowT,
            ),
          ),
        ),
      );
    });
  }
}

class _BeastiePainter extends CustomPainter {
  final ui.Image? body, faceFrom, faceTo;
  final List<BeastieArm> arms;
  final List<(Offset, double)> bobbles;
  final ArmsPose pose;
  final Color colour;
  final Size imageSize;
  final double swap, face, swell;
  final List<Scribble> scribbles;
  final int boil;
  final Rect fit;
  final ui.Image? drawing;
  final double drawingT;
  final bool mix;
  final double belly;
  final Offset mouth;
  final Color? glowColour;
  final double glowT;
  final ui.Image? eyesTo;
  final (double, double, double)? feet;
  final double mouthOpen, breath, hop;
  final Offset? touch;
  final double touchSpread, touchLight;
  final Color? touchColour;
  final Size mouthSize;

  _BeastiePainter({
    required this.body,
    this.arms = const [],
    this.bobbles = const [],
    this.pose = ArmsPose.ease,
    required this.colour,
    required this.imageSize,
    required this.faceFrom,
    required this.faceTo,
    required this.swap,
    required this.face,
    required this.scribbles,
    required this.boil,
    required this.swell,
    required this.fit,
    this.drawing,
    this.drawingT = 0,
    this.mix = false,
    this.belly = 0,
    this.mouth = Offset.zero,
    this.glowColour,
    this.glowT = 0,
    this.eyesTo,
    this.feet,
    this.mouthOpen = 0,
    this.touch,
    this.touchSpread = 0,
    this.touchLight = 0,
    this.touchColour,
    this.mouthSize = Size.zero,
    this.breath = 1,
    this.hop = 0,
  });

  /// A small, repeatable wobble for point i at this boil step.
  static Offset _jitter(int i, int step, double amount) {
    final a = math.sin(i * 12.9898 + step * 78.233) * 43758.5453;
    final b = math.sin(i * 39.3468 + step * 11.135) * 24634.6345;
    return Offset((a - a.floorToDouble()) - 0.5, (b - b.floorToDouble()) - 0.5) * amount;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final b = body;
    if (b == null) return;
    // a soft shadow on the paper under its feet (it stays on the ground
    // when it hops)
    final f = feet;
    if (f != null) {
      final (y, l, r) = f;
      final c = Offset(fit.left + fit.width * (l + r) / 2, fit.top + fit.height * y);
      final w = fit.width * (r - l) * 1.25 * swell;
      // a circle's soft fade, flattened to lie on the ground
      canvas.save();
      canvas.translate(c.dx, c.dy);
      canvas.scale(1, 0.16);
      final sh = Rect.fromCircle(center: Offset.zero, radius: w / 2);
      canvas.drawOval(
          sh,
          Paint()
            ..shader = const RadialGradient(
              colors: [Color(0x3D473A2E), Color(0x26473A2E), Color(0x00473A2E)],
              stops: [0, 0.55, 1],
            ).createShader(sh));
      canvas.restore();
    }
    canvas.save();
    // the breath: swelling from the feet up (and the idle breathing, and a
    // little hop when the face changes)
    if (hop > 0) canvas.translate(0, -fit.height * 0.02 * hop);
    final grow = swell * breath;
    if (grow != 1) {
      final base = Offset(fit.center.dx, fit.bottom - fit.height * 0.08);
      canvas.translate(base.dx, base.dy);
      canvas.scale(grow * (1 + 0.004 * (breath - 1) / 0.012), grow);
      canvas.translate(-base.dx, -base.dy);
    }
    final src = Offset.zero & Size(b.width.toDouble(), b.height.toDouble());
    // the body, in its colour (the tummy bulging when breathing in)
    _silhouette(canvas, b, src, colour);
    // bobbles in its hair: bright, round, shining
    for (final (at, r) in bobbles) {
      final k = fit.width / imageSize.width * 2;
      final ball = Rect.fromCircle(center: fit.topLeft + at * k, radius: r * k * 1.08);
      canvas.drawOval(
          ball,
          Paint()
            ..shader = const RadialGradient(
              center: Alignment(-0.4, -0.5),
              radius: 1.05,
              colors: [Color(0xFFFFF0B0), Color(0xFFFFCB3D), Color(0xFFD98E1B)],
              stops: [0, 0.45, 1],
            ).createShader(ball));
    }
    // the felt-tip, kept inside the outline
    if (scribbles.isNotEmpty) {
      canvas.saveLayer(fit.inflate(4), Paint());
      final k = fit.width / imageSize.width;
      for (final s in scribbles) {
        if (s.points.isEmpty) continue;
        final path = Path();
        for (var i = 0; i < s.points.length; i++) {
          final p = fit.topLeft + s.points[i] * k + _jitter(i, boil, 2.2 * k * 3);
          i == 0 ? path.moveTo(p.dx, p.dy) : path.lineTo(p.dx, p.dy);
        }
        final pen = Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 16 * k * 2
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round
          // solid: a new scribble covers what it goes over (user)
          ..color = s.colour
          // (in the scribbles' own layer: only scribbles mix, not the body)
          ..blendMode = mix ? BlendMode.multiply : BlendMode.srcOver;
        if (s.points.length == 1) {
          canvas.drawCircle(path.getBounds().center, pen.strokeWidth / 2, Paint()
            ..color = pen.color
            ..blendMode = pen.blendMode);
        } else {
          canvas.drawPath(path, pen);
        }
      }
      _keepInside(canvas, b, src);
      canvas.restore();
    }
    _paintGlow(canvas, b, src);
    _paintTouch(canvas, b, src);
    // the face. Changing feeling: the new face is drawn whole and the old
    // one fades away over it, so the mouth never vanishes part way (user)
    final faceAlpha = face.clamp(0.0, 1.0);
    if (faceAlpha > 0) {
      final from = faceFrom, to = faceTo;
      final open = mouthOpen.clamp(0.0, 1.0);
      final eyes = eyesTo;
      if (to != null) {
        // opening: the feeling's own mouth gives way to the open one (the
        // eyes stay the same)
        final own = eyes == null ? 1.0 : 1 - (open * 5).clamp(0.0, 1.0);
        if (eyes != null && own < 1) {
          canvas.drawImageRect(eyes, src, fit, Paint()
            ..color = Colors.white.withValues(alpha: faceAlpha)
            ..filterQuality = FilterQuality.medium);
        }
        if (own > 0) {
          canvas.drawImageRect(to, src, fit, Paint()
            ..color = Colors.white.withValues(alpha: faceAlpha * own)
            ..filterQuality = FilterQuality.medium);
        }
      }
      if (from != null && swap < 1) {
        canvas.drawImageRect(from, src, fit, Paint()
          ..color = Colors.white.withValues(alpha: faceAlpha * (1 - swap))
          ..filterQuality = FilterQuality.medium);
      }
      if (open > 0.02) _paintMouth(canvas, b, src, open);
    }
    _paintDrawing(canvas);
    canvas.restore();
  }

  /// The whole beastie in one colour: its body (the tummy bulging) and its
  /// arms, held as they are now.
  void _silhouette(Canvas canvas, ui.Image b, Rect src, Color c, {bool mask = false}) {
    final paint = Paint()
      // (the picture is shaded grey: its colour multiplied in, a little
      // lifted so the lit side is brighter than the colour itself)
      ..colorFilter = ColorFilter.mode(mask ? c : BeastieArms.lit(c), BlendMode.modulate)
      ..filterQuality = FilterQuality.medium;
    // the arms come from behind the body, in its shade
    _drawArms(canvas, c, mask);
    if (belly > 0) {
      _paintBelly(canvas, b, paint);
    } else {
      canvas.drawImageRect(b, src, fit, paint);
    }
    // its hands on its head, or its arms round itself
    if (pose.front case final from?) _drawArms(canvas, c, mask, from: from);
  }

  void _drawArms(Canvas canvas, Color c, bool mask, {double from = 0}) {
    if (arms.isEmpty) return;
    // (the frame is half the picture's pixels)
    final k = fit.width / imageSize.width * 2;
    canvas.save();
    canvas.translate(fit.left, fit.top);
    canvas.scale(k);
    BeastieArms.paint(canvas, arms, pose, Paint()..color = c, shaded: !mask, from: from,
        warp: belly > 0 ? (p) => (_bulge(fit.topLeft + p * k) - fit.topLeft) / k : null);
    canvas.restore();
  }

  /// What's been drawn on this layer, kept only where the beastie is.
  void _keepInside(Canvas canvas, ui.Image b, Rect src) {
    canvas.saveLayer(null, Paint()..blendMode = BlendMode.dstIn);
    _silhouette(canvas, b, src, Colors.white, mask: true);
    canvas.restore();
  }

  /// Where a point goes as the tummy fills: pushed out most near the tummy,
  /// mostly sideways (user: about twice the volume, exaggerated).
  Offset _bulge(Offset p) {
    final c = Offset(fit.center.dx, fit.top + fit.height * 0.6);
    final rx = fit.width * 0.34, ry = fit.height * 0.22;
    final d = p - c;
    final push = belly * 0.62 * math.exp(-((d.dx / rx) * (d.dx / rx) + (d.dy / ry) * (d.dy / ry)));
    return c + Offset(d.dx * (1 + push), d.dy * (1 + push * 0.5));
  }

  /// The light spreading from the finger, inside the body (its belly's
  /// swelling included).
  void _paintTouch(Canvas canvas, ui.Image b, Rect src) {
    final at = touch;
    if (at == null || touchLight <= 0 || touchSpread <= 0) return;
    final c = fit.topLeft + at * (fit.width / imageSize.width);
    final r = fit.height * (0.12 + 0.8 * touchSpread);
    // its own colour, lit up (a plain white light only greyed it)
    final hsl = HSLColor.fromColor(touchColour ?? colour);
    final lit = hsl.withLightness(0.76).withSaturation(math.max(hsl.saturation, 0.85)).toColor();
    final core = Color.lerp(lit, const Color(0xFFFFFBEA), 0.75)!;
    double a(double v) => (v * touchLight).clamp(0.0, 1.0);
    canvas.saveLayer(null, Paint());
    canvas.drawCircle(
        c,
        r,
        Paint()
          ..shader = RadialGradient(colors: [
            core.withValues(alpha: a(0.9)),
            lit.withValues(alpha: a(0.8)),
            lit.withValues(alpha: a(0.6)),
            lit.withValues(alpha: 0),
          ], stops: const [0, 0.35, 0.7, 1]).createShader(Rect.fromCircle(center: c, radius: r)));
    _keepInside(canvas, b, src);
    canvas.restore();
  }

  /// The open mouth, drawn rather than swapped in, so it can open, chomp and
  /// close: a dark oval at the mouth, white fangs at the top and a
  /// tongue, kept inside the body.
  void _paintMouth(Canvas canvas, ui.Image b, Rect src, double open) {
    final k = fit.width / imageSize.width;
    final w = mouthSize.width * k * (0.7 + 0.3 * open);
    final h = math.max(3.0, mouthSize.height * k * open);
    // it opens downwards from where the mouth is
    final c = fit.topLeft + mouth * k + Offset(0, -mouthSize.height * k * 0.2 + h * 0.3);
    final r = Rect.fromCenter(center: c, width: w, height: h);
    canvas.saveLayer(fit.inflate(4), Paint());
    canvas.drawOval(r, Paint()..color = const Color(0xFF4A122C));
    canvas.save();
    canvas.clipPath(Path()..addOval(r));
    // the tongue
    canvas.drawOval(
        Rect.fromCenter(center: Offset(c.dx, r.bottom - h * 0.12), width: w * 0.55, height: h * 0.5),
        Paint()..color = const Color(0xFFF06276));
    // fangs
    final fang = Paint()..color = Colors.white;
    for (final x in [-0.3, 0.3]) {
      final fx = c.dx + x * w;
      final fw = w * 0.11, fh = math.min(h * 0.38, w * 0.2);
      canvas.drawPath(
          Path()
            ..moveTo(fx - fw, r.top - 2)
            ..lineTo(fx + fw, r.top - 2)
            ..lineTo(fx, r.top + fh)
            ..close(),
          fang);
    }
    canvas.restore();
    canvas.drawImageRect(b, src, fit, Paint()..blendMode = BlendMode.dstIn);
    canvas.restore();
  }

  /// The body on a mesh pushed outwards round the tummy (a little below the
  /// middle), fading to nothing by the head and feet.
  void _paintBelly(Canvas canvas, ui.Image b, Paint paint) {
    const nx = 28, ny = 36;
    final kx = b.width / fit.width, ky = b.height / fit.height;
    final pos = <Offset>[], tex = <Offset>[];
    for (var j = 0; j <= ny; j++) {
      for (var i = 0; i <= nx; i++) {
        final p = Offset(fit.left + fit.width * i / nx, fit.top + fit.height * j / ny);
        pos.add(_bulge(p));
        tex.add(Offset((p.dx - fit.left) * kx, (p.dy - fit.top) * ky));
      }
    }
    final idx = <int>[];
    for (var j = 0; j < ny; j++) {
      for (var i = 0; i < nx; i++) {
        final a = j * (nx + 1) + i;
        idx.addAll([a, a + 1, a + nx + 1, a + 1, a + nx + 2, a + nx + 1]);
      }
    }
    // the colour on a layer round it (Impeller ignores a colour filter on
    // vertices)
    canvas.saveLayer(fit.inflate(fit.width * 0.2), Paint()..colorFilter = paint.colorFilter);
    canvas.drawVertices(ui.Vertices(VertexMode.triangles, pos, textureCoordinates: tex, indices: idx), BlendMode.modulate,
        Paint()
          ..shader = ImageShader(b, TileMode.decal, TileMode.decal, Matrix4.identity().storage, filterQuality: FilterQuality.medium));
    canvas.restore();
  }

  /// A drawing fed in: its colour glows from the mouth down inside the body
  /// to the place the child scribbled (or spreads through the whole body
  /// when there's none), pulses there, and fades.
  void _paintGlow(Canvas canvas, ui.Image b, Rect src) {
    final c = glowColour;
    final t = glowT.clamp(0.0, 1.0);
    if (c == null || t <= 0 || t >= 1) return;
    final k = fit.width / imageSize.width;
    final from = fit.topLeft + mouth * k;
    final hasPlace = scribbles.any((s) => s.points.isNotEmpty);
    final place = hasPlace ? _target() : fit;
    final travel = Curves.easeInOut.transform((t / 0.45).clamp(0.0, 1.0));
    final centre = Offset.lerp(from, place.center, travel)!;
    final endR = hasPlace ? place.longestSide * 0.75 : fit.height * 0.6;
    final pulse = math.sin(math.pi * ((t - 0.45) / 0.3).clamp(0.0, 1.0));
    final r = ui.lerpDouble(fit.width * 0.08, endR, travel)! * (1 + 0.15 * pulse);
    final alpha = (t < 0.75 ? 1.0 : 1 - (t - 0.75) / 0.25) * 0.85;
    canvas.saveLayer(fit.inflate(fit.width * 0.2), Paint());
    canvas.drawCircle(centre, r, Paint()
      ..shader = RadialGradient(colors: [
        c.withValues(alpha: alpha),
        c.withValues(alpha: alpha * 0.5),
        c.withValues(alpha: 0),
      ], stops: const [0, 0.5, 1]).createShader(Rect.fromCircle(center: centre, radius: r)));
    _keepInside(canvas, b, src);
    canvas.restore();
  }

  /// Where the drawing lands: around everything scribbled, else the middle
  /// of the body (in the screen's coordinates).
  Rect _target() {
    final k = fit.width / imageSize.width;
    final pts = [for (final s in scribbles) ...s.points];
    if (pts.isEmpty) return Rect.fromCenter(center: fit.center, width: fit.width * 0.34, height: fit.width * 0.34);
    var r = Rect.fromPoints(pts.first, pts.first);
    for (final p in pts) {
      r = r.expandToInclude(Rect.fromCenter(center: p, width: 1, height: 1));
    }
    r = Rect.fromLTRB(fit.left + r.left * k, fit.top + r.top * k, fit.left + r.right * k, fit.top + r.bottom * k).inflate(14 * k);
    // never tiny
    final side = math.max(r.longestSide, fit.width * 0.22);
    return Rect.fromCenter(center: r.center, width: math.max(r.width, side * 0.8), height: math.max(r.height, side * 0.8));
  }

  void _paintDrawing(Canvas canvas) {
    final d = drawing;
    if (d == null) return;
    final t = drawingT.clamp(0.0, 1.0);
    // appears large (0 to 0.25), holds a moment, then flies in (0.4 to 0.85)
    final appear = Curves.easeOut.transform((t / 0.25).clamp(0.0, 1.0));
    final fly = Curves.easeInOutCubic.transform(((t - 0.4) / 0.45).clamp(0.0, 1.0));
    final settle = ((t - 0.85) / 0.15).clamp(0.0, 1.0);
    final big = Rect.fromCenter(center: fit.center, width: fit.width * 0.9, height: fit.height * 0.7);
    final box = Rect.lerp(big, _target(), fly)!;
    // the drawing fitted inside the box
    final aspect = d.width / d.height;
    final w = math.min(box.width, box.height * aspect), h = w / aspect;
    final pop = 1 + 0.08 * math.sin(math.pi * settle);   // a little bounce on landing
    final dst = Rect.fromCenter(center: box.center, width: w * pop * (0.6 + 0.4 * appear), height: h * pop * (0.6 + 0.4 * appear));
    final src = Offset.zero & Size(d.width.toDouble(), d.height.toDouble());
    // it stays on its white paper the whole way (user): landed, the paper
    // just turns a little see-through over the feeling's place
    final paperAlpha = appear * (1 - 0.18 * settle);
    canvas.saveLayer(dst.inflate(12), Paint()..color = Colors.white.withValues(alpha: paperAlpha));
    canvas.drawRRect(RRect.fromRectAndRadius(dst.inflate(10), const Radius.circular(16)), Paint()..color = Colors.white);
    canvas.drawImageRect(d, src, dst, Paint()..filterQuality = FilterQuality.medium);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_BeastiePainter old) => true;
}

/// A beastie fitted snugly in its box, tucked right into its top right
/// corner (or [alignment]): the beastie itself touches the edge, not its
/// picture's empty margins.
class CornerBeastie extends StatefulWidget {
  final Beastie beastie;
  final Feeling? feeling;
  final List<Scribble> scribbles;
  final bool still;
  final Alignment alignment;
  /// How full its tummy is (see [BeastieFigure.belly]).
  final double belly;
  /// See [BeastieFigure.pose].
  final Feeling? pose;
  /// See [BeastieFigure.touch].
  final Offset? touch;
  final double touchSpread, touchLight;
  /// See [BeastieFigure.holding] (its size stays as it was).
  final Rect? holding;
  /// See [BeastieFigure.arms] (fitted as if at rest).
  final ArmsPose? arms;
  const CornerBeastie(
      {super.key,
      required this.beastie,
      this.feeling,
      this.scribbles = const [],
      this.still = false,
      this.alignment = Alignment.topRight,
      this.belly = 0,
      this.pose,
      this.holding,
      this.arms,
      this.touch,
      this.touchSpread = 0,
      this.touchLight = 0});

  /// Where the whole picture goes so the beastie itself, its arms held for
  /// [feeling], fits [box] (null: not measured yet).
  static Rect? place(Beastie beastie, Feeling? feeling, Size box, Alignment alignment) {
    var b = BeastieImages.boundsNow(beastie.bodyAsset);
    if (b == null) return null;
    final s = beastie.size;
    // its arms too, as they're held
    final arms = BeastieArms.bounds(beastie.arms, ArmsPose.held(beastie, feeling));
    if (arms != null) {
      b = b.expandToInclude(Rect.fromLTRB(
          arms.left * 2 / s.width, arms.top * 2 / s.height, arms.right * 2 / s.width, arms.bottom * 2 / s.height));
    }
    // (never much taller than it's wide: long ears would tower)
    final tall = math.min(box.height, box.width * 1.25);
    final k = math.min(box.width / (b.width * s.width), tall / (b.height * s.height));
    final at = alignment.alongOffset(Offset(box.width - b.width * s.width * k, box.height - b.height * s.height * k));
    return Rect.fromLTWH(at.dx - b.left * s.width * k, at.dy - b.top * s.height * k, s.width * k, s.height * k);
  }

  @override
  State<CornerBeastie> createState() => _CornerBeastieState();
}

class _CornerBeastieState extends State<CornerBeastie> {
  @override
  void initState() {
    super.initState();
    _measure();
  }

  @override
  void didUpdateWidget(CornerBeastie old) {
    super.didUpdateWidget(old);
    if (old.beastie.bodyAsset != widget.beastie.bodyAsset) _measure();
  }

  void _measure() {
    if (BeastieImages.boundsNow(widget.beastie.bodyAsset) == null) {
      BeastieImages.bounds(widget.beastie.bodyAsset).then((_) {
        if (mounted) setState(() {});
      });
    }
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, c) {
        final r = CornerBeastie.place(widget.beastie, widget.pose ?? widget.feeling, c.biggest, widget.alignment);
        if (r == null) return const SizedBox.shrink();
        return Stack(clipBehavior: Clip.none, children: [
          Positioned.fromRect(
            rect: r,
            child: BeastieFigure(
                beastie: widget.beastie,
                feeling: widget.feeling,
                pose: widget.pose,
                arms: widget.arms,
                scribbles: widget.scribbles,
                belly: widget.belly,
                holding: widget.holding,
                touch: widget.touch,
                touchSpread: widget.touchSpread,
                touchLight: widget.touchLight,
                still: widget.still, idle: !widget.still),
          ),
        ]);
      });
}
