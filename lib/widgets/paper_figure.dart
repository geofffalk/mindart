import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import '../models/body_model.dart' show Projected, Vec3;
import 'breath_flow.dart';
import 'geodesic.dart';
import 'watercolour_release.dart';
import '../models/look.dart';
import '../services/meditation_service.dart';
import 'glass_figure.dart' show GlassMark;
import 'path_animation.dart';

/// Inner Lands' Paper look: Mind Art's dotted figure on the paper, with a
/// watercolour wash where the Space look has the glass figure's mist
/// (shaders/watercolour.frag). Takes the same inputs as [GlassFigure], so a
/// meditation's steps drive either: a wash travelling feet to crown, a
/// region soaked, the chosen place pooled (press and hold: it swells and
/// shrinks; move the finger for its colour), feelings' marks, the horizon as
/// a pen line across at the feet.
///
/// The figure is flat (front only): no turning. Places are points in the
/// 580 x 756 body frame, handed over as [Vec3] (x, y, 0) so the player keeps
/// one record of the chosen place for both looks; radii are in metres, as
/// the glass figure's are (about 420 frame units a metre).
class PaperFigure extends StatefulWidget {
  final String who;
  final Color washA, washB;
  final double fill;
  final (double, double)? band;
  /// The named area soaked (areas.json's names): its own soft mask on the
  /// flat figure (Mind Art's outlines for Body Scan's), in place of [band].
  final String? area;
  final bool fadeIn;
  final double? Function()? progressOf;
  final (Color, Color, double)? Function()? mistOf;

  final OrbLook orb;
  final bool placeSphere;
  final bool cyclesColour;
  final bool keepsSphere;
  final List<Color>? sphereColours;
  final void Function(Vec3 at, double radius, double frame, Color? colour)? onSphere;
  final Vec3? sphere;
  final double? sphereRadius;
  final List<GlassMark> marks;
  final ValueNotifier<double?>? sphereLevel;
  /// The chosen place's wash (0 = gone: Balloon's worry, once let go, fades).
  final double sphereVisible;

  final bool ground;
  /// Where the horizon is, as a fraction of the frame's height.
  final double groundLevel;

  /// Colour Breathing: the breath flowing in to the chosen [sphere] (laid
  /// out as on the glass figure, seen from the front), painted wet.
  final BreathFlow? breath;

  /// Roots: grown so far (0..1), from the soles down into the ground; null =
  /// none. Drawn as brush-and-ink roots below the horizon.
  final double? Function()? rootsOf;
  final List<Color> rootsColours;
  /// Pale watercolour seeping in from the far ends of the ground line to the
  /// roots' tips (null: none).
  final List<Color>? tendrilColours;
  /// Room below the feet (a fraction of the figure's height), for the roots.
  final double roomBelow;

  /// Body Scan: a finished drawing going back into its area: it shrinks
  /// into the area's middle ([drawingAtHeight], a fraction of the body's
  /// height) and soaks in there as a watercolour wash of its own colours
  /// (see WatercolourRelease). [drawingSecondsOf]: seconds since it began
  /// (its own pace, which may run on past the step).
  final ui.Image? drawing;
  final double? drawingAtHeight;
  /// Its area (named): it goes into the middle of the area's own outline.
  final String? drawingArea;
  final double Function()? drawingSecondsOf;

  /// How long the soak takes: shrinking in, then the release.
  static const soakShrink = 2.5;
  static double get soakSeconds => soakShrink + WatercolourRelease.seconds;

  /// Orbs placed in or round the body (Moons, Tree of Life's fruit...): each
  /// with where it is now (x, y metres, height a fraction of the body's),
  /// its radius (metres) and colours. Moons are round watercolour washes on
  /// faint pencil orbits; the rest small wet blooms.
  final List<(PlacedOrb, (double, double, double), double, List<Color>)> Function()? orbsOf;

  const PaperFigure({
    super.key,
    required this.who,
    this.washA = const Color(0xFF4F86C6),
    this.washB = const Color(0xFF2F5DA8),
    this.fill = 0,
    this.band,
    this.area,
    this.fadeIn = false,
    this.progressOf,
    this.mistOf,
    this.orb = const OrbLook(),
    this.placeSphere = false,
    this.cyclesColour = true,
    this.keepsSphere = true,
    this.sphereColours,
    this.onSphere,
    this.sphere,
    this.sphereRadius,
    this.marks = const [],
    this.sphereLevel,
    this.sphereVisible = 1,
    this.ground = false,
    this.groundLevel = 0.915,
    this.breath,
    this.rootsOf,
    this.rootsColours = const [Color(0xFFFFB45A), Color(0xFFC8783A)],
    this.tendrilColours,
    this.roomBelow = 0,
    this.orbsOf,
    this.drawing,
    this.drawingAtHeight,
    this.drawingArea,
    this.drawingSecondsOf,
  });

  static const frame = Size(580, 756);
  static const unitsPerMetre = 420.0;

  @override
  State<PaperFigure> createState() => _PaperFigureState();
}

class _PaperFigureState extends State<PaperFigure> with TickerProviderStateMixin {
  static const _ink = Color(0xFF243B58);

  List<Offset> _outline = const [];
  ui.Image? _map;
  /// The body, for spreading a pool through it (see [GeodesicField]).
  GeodesicField? _field;
  /// Each pool's distances through the body from where it was put.
  final _fields = <Offset, ui.Image>{};
  final _computing = <Offset>{};
  /// The named areas' masks and middles (frame), loaded as wanted.
  final _areas = <String, (ui.Image, Offset)>{};
  final _loadingAreas = <String>{};

  (ui.Image, Offset)? _area(String? name) {
    if (name == null) return null;
    final done = _areas['${widget.who}_$name'];
    if (done != null) return done;
    final key = '${widget.who}_$name';
    if (_loadingAreas.add(key)) {
      rootBundle.load('assets/innerlands/paper/areas/$key.png').then((d) async {
        final img = (await (await ui.instantiateImageCodec(d.buffer.asUint8List())).getNextFrame()).image;
        final px = await img.toByteData(format: ui.ImageByteFormat.rawRgba);
        // its middle: the centre of its weight
        var sx = 0.0, sy = 0.0, sw = 0.0;
        if (px != null) {
          for (var y = 0; y < img.height; y++) {
            for (var x = 0; x < img.width; x++) {
              final v = px.getUint8((y * img.width + x) * 4) / 255;
              sx += x * v;
              sy += y * v;
              sw += v;
            }
          }
        }
        final mid = sw > 0
            ? Offset(sx / sw / img.width * PaperFigure.frame.width, sy / sw / img.height * PaperFigure.frame.height)
            : const Offset(290, 378);
        if (mounted) setState(() => _areas[key] = (img, mid));
      }).catchError((Object _) {});
    }
    return null;
  }

  /// The drawing's colours, softened for its wash (made once per drawing).
  ui.Image? _soft, _softOf;
  ui.FragmentProgram? _program, _bloom;
  late final Ticker _ticker;
  final _time = ValueNotifier<double>(0);
  late final AnimationController _fill =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 2400), value: widget.fadeIn ? 0 : widget.fill);
  // the horizon: drawn out from the middle when it first appears
  late final AnimationController _line =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1800), value: widget.ground ? 1 : 0);

  // press and hold (as on the glass figure): it swells to its largest and
  // shrinks back, round and round; moving the finger sets its colour
  Offset? _downAt; // frame coordinates
  Timer? _holdTimer;
  bool _growing = false;
  double _sizePhase = 0;
  double _hueShift = 0, _valueShift = 0;
  double _lastMoved = -1;
  Offset? _held; // the place being chosen
  Duration _lastTick = Duration.zero;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_tick)..start();
    ui.FragmentProgram.fromAsset('shaders/watercolour.frag').then((p) {
      if (mounted) setState(() => _program = p);
    });
    ui.FragmentProgram.fromAsset('shaders/watercolour_bloom.frag').then((p) {
      if (mounted) setState(() => _bloom = p);
    });
    _load();
    if (widget.fadeIn && widget.fill > 0) _fill.animateTo(widget.fill, curve: Curves.easeInOut);
  }

  @override
  void didUpdateWidget(PaperFigure old) {
    super.didUpdateWidget(old);
    if (old.who != widget.who) _load();
    if (old.fill != widget.fill) {
      widget.fadeIn ? _fill.animateTo(widget.fill, curve: Curves.easeInOut) : _fill.value = widget.fill;
    }
    if (widget.ground && !old.ground) _line.forward(from: 0);
    if (!widget.ground) _line.value = 0;
  }

  Future<void> _load() async {
    Future<ui.Image> image(String name) async {
      final d = await rootBundle.load('assets/innerlands/paper/$name.png');
      return (await (await ui.instantiateImageCodec(d.buffer.asUint8List())).getNextFrame()).image;
    }

    final who = widget.who;
    final outline = await MeditationService().loadBodyPath('body_outer', who, PaperFigure.frame);
    final map = await image('route_$who');
    final px = await map.toByteData(format: ui.ImageByteFormat.rawRgba);
    if (!mounted || px == null) return;
    setState(() {
      _outline = outline;
      _map = map;
      _field = GeodesicField.fromRgba(px, map.width, map.height);
      _fields.clear();
    });
  }

  @override
  void dispose() {
    _holdTimer?.cancel();
    _ticker.dispose();
    _time.dispose();
    _fill.dispose();
    _line.dispose();
    super.dispose();
  }

  void _tick(Duration e) {
    final dt = (e - _lastTick).inMicroseconds / 1e6;
    _lastTick = e;
    final now = e.inMicroseconds / 1e6;
    if (_growing) {
      if (_lastMoved < 0 || now - _lastMoved > 0.35) _sizePhase += dt / (2 * widget.orb.growSeconds);
      setState(() {}); // the pool swells (and changes colour) as it's held
    }
    _time.value = now;
    _reportLevel();
  }

  /// Grid point of the field for frame point [p].
  Offset _grid(Offset p) {
    final f = _field!;
    return Offset(p.dx / PaperFigure.frame.width * f.width, p.dy / PaperFigure.frame.height * f.height);
  }

  /// On the body at [p] (frame)?
  bool _onBody(Offset p) {
    final f = _field;
    if (f == null) return false;
    final g = _grid(p);
    return f.contains(g.dx, g.dy);
  }

  /// The distances through the body from [p], once worked out (null till then).
  ui.Image? _distancesFrom(Offset p) {
    final done = _fields[p];
    if (done != null) return done;
    final f = _field;
    if (f != null && _computing.add(p)) {
      final g = _grid(p);
      f.from(g.dx, g.dy).then((img) {
        _computing.remove(p);
        if (!mounted) return;
        // keep a few (the held place, the chosen one, the feelings)
        if (_fields.length > 12) _fields.remove(_fields.keys.first);
        setState(() => _fields[p] = img);
      });
    }
    return null;
  }

  double get _radius {
    final k = 0.5 - 0.5 * math.cos(2 * math.pi * _sizePhase);
    return 0.02 + (widget.orb.size - 0.02) * k;
  }

  Color get _heldColour {
    final base = HSVColor.fromColor((widget.sphereColours ?? widget.orb.colours).first);
    if (_hueShift == 0 && _valueShift == 0) return base.toColor();
    final v = (base.value + _valueShift).clamp(0.12, 1.0);
    final sat = _valueShift > 0 ? base.saturation * (1 - 0.6 * (_valueShift / 0.5).clamp(0.0, 1.0)) : base.saturation;
    return HSVColor.fromAHSV(1, (base.hue + _hueShift) % 360, sat.clamp(0.0, 1.0), v).toColor();
  }

  Offset _toFrame(Offset local) {
    final size = context.size ?? PaperFigure.frame;
    // the figure at the top of its box (with any room below it for roots)
    final fullH = PaperFigure.frame.height * (1 + widget.roomBelow);
    final k = math.min(size.width / PaperFigure.frame.width, size.height / fullH);
    final dx = (size.width - PaperFigure.frame.width * k) / 2, dy = (size.height - fullH * k) / 2;
    return Offset((local.dx - dx) / k, (local.dy - dy) / k);
  }

  void _down(PointerDownEvent e) {
    _downAt = _toFrame(e.localPosition);
    _holdTimer?.cancel();
    if (!widget.placeSphere) return;
    _holdTimer = Timer(const Duration(milliseconds: 180), () {
      final at = _downAt;
      if (!mounted || at == null) return;
      if (!_onBody(at)) return; // off the body
      setState(() {
        _held = at;
        _growing = true;
        _sizePhase = 0;
        _hueShift = 0;
        _valueShift = 0;
        _lastMoved = -1;
      });
    });
  }

  void _move(PointerMoveEvent e) {
    if (!_growing) {
      if (_downAt != null && (_toFrame(e.localPosition) - _downAt!).distance > 10) _holdTimer?.cancel();
      return;
    }
    if (widget.cyclesColour && widget.orb.holdCycles && e.delta.distance > 0.3) {
      _hueShift += e.delta.dy * 0.5;
      _valueShift = (_valueShift + e.delta.dx / 320).clamp(-0.7, 0.5);
      _lastMoved = _time.value;
    }
  }

  void _up(PointerEvent e) {
    _holdTimer?.cancel();
    _downAt = null;
    final at = _held;
    if (_growing && at != null) {
      widget.onSphere?.call(Vec3(at.dx, at.dy, 0), _radius, 0,
          widget.cyclesColour && widget.orb.holdCycles ? _heldColour : widget.orb.colours.first);
    }
    setState(() {
      _growing = false;
      if (!widget.keepsSphere) _held = null;
    });
  }

  /// The chosen place's height (0 top .. 1 bottom of the frame), for the
  /// drawings beside the body.
  void _reportLevel() {
    final level = widget.sphereLevel;
    if (level == null) return;
    final s = _growing ? _held : (widget.sphere == null ? null : Offset(widget.sphere!.x, widget.sphere!.y));
    final v = s == null ? null : s.dy / PaperFigure.frame.height;
    if (level.value != v) level.value = v;
  }

  @override
  Widget build(BuildContext context) {
    final d = widget.drawing;
    if (d != null && _softOf != d) {
      _softOf = d;
      _soft = null;
      WatercolourRelease.load();
      WatercolourRelease.soften(d).then((img) {
        if (mounted && _softOf == d) setState(() => _soft = img);
      });
    }
    final ready = _program != null && _map != null && _field != null;
    // the pools: the place being held (live), the chosen one, the feelings;
    // each spreading through the body from where it was put
    final pools = <(Offset, double, Color, ui.Image)>[];
    void pool(Offset p, double radius, Color c) {
      final d = ready ? _distancesFrom(p) : null;
      if (d != null) pools.add((p, radius, c, d));
    }

    for (final m in widget.marks) {
      pool(Offset(m.at.x, m.at.y), m.radius, m.colour);
    }
    if (_growing && _held != null) {
      pool(_held!, _radius, _heldColour);
    } else if (widget.sphere != null && widget.sphereVisible > 0) {
      pool(Offset(widget.sphere!.x, widget.sphere!.y), widget.sphereRadius ?? 0.1,
          (widget.sphereColours ?? widget.orb.colours).first);
    }
    return Listener(
      onPointerDown: _down,
      onPointerMove: _move,
      onPointerUp: _up,
      onPointerCancel: _up,
      child: Center(
        child: AspectRatio(
          aspectRatio: PaperFigure.frame.width / (PaperFigure.frame.height * (1 + widget.roomBelow)),
          child: LayoutBuilder(builder: (context, box) => Stack(children: [
            // the roots, under the ground (behind the horizon line)
            if (widget.rootsOf != null)
              Positioned.fill(
                child: CustomPaint(
                  painter: _RootsPainter(_time, widget.rootsOf!, widget.rootsColours, widget.tendrilColours,
                      widget.groundLevel, widget.who),
                ),
              ),
            Positioned(
              left: 0,
              right: 0,
              top: 0,
              height: box.maxWidth * PaperFigure.frame.height / PaperFigure.frame.width,
              child: _figure(ready, pools),
            ),
          ])),
        ),
      ),
    );
  }

  /// The figure, its wash and the horizon, in the 580 x 756 frame.
  Widget _figure(bool ready, List<(Offset, double, Color, ui.Image)> pools) {
    return Stack(
            fit: StackFit.expand,
            children: [
              // the horizon first: the figure's paper-white body covers it
              // (never across the feet, only between them)
              AnimatedBuilder(
                animation: _line,
                builder: (context, _) => CustomPaint(
                  painter: _HorizonPainter(_line.value, widget.groundLevel, _outline),
                ),
              ),
              if (_outline.isNotEmpty)
                PathAnimation(
                  pathPoints: _outline,
                  progress: 1,
                  useAbsoluteCoords: true,
                  stroke: PencilStroke.figure,
                  strokeColor: _ink,
                  strokeWidth: 2.6,
                  dotted: true,
                  pencil: true,
                ),
              if (ready)
                CustomPaint(
                  painter: _WashPainter(
                    program: _program!,
                    map: _map!,
                    time: _time,
                    fill: _fill,
                    widget: widget,
                    pools: pools,
                    flat: FlatBody.of(widget.who, _outline),
                    bloom: _bloom,
                    areaMask: _area(widget.area)?.$1,
                  ),
                ),
              if (widget.drawing != null && _soft != null && (widget.drawingArea != null || widget.drawingAtHeight != null))
                CustomPaint(
                  painter: _SoakPainter(widget.drawing!, _soft!, _time, widget.drawingSecondsOf ?? () => 1e9,
                      // the middle of its area's own outline, else its height
                      _area(widget.drawingArea)?.$2 ??
                          Offset(FlatBody.cx, FlatBody.of(widget.who, _outline).yOf(widget.drawingAtHeight ?? 0.5)),
                      FlatBody.of(widget.who, _outline)),
                ),
            ],
    );
  }
}

/// Roots on paper: brush-and-ink roots branching down and out from each
/// sole into the ground, generation by generation as they grow, tapering,
/// the ink bleeding softly into the paper; pale watercolour seeping in from
/// the far ends of the ground line to meet the outermost tips.
class _RootsPainter extends CustomPainter {
  final ValueNotifier<double> time;
  final double? Function() progressOf;
  final List<Color> colours;
  final List<Color>? tendrils;
  final double groundLevel;
  final String who;
  _RootsPainter(this.time, this.progressOf, this.colours, this.tendrils, this.groundLevel, this.who) : super(repaint: time);

  static const _generations = 4;
  static final _trees = <String, List<List<(Offset, Offset, int)>>>{};

  /// (from, to, side) per generation, in the frame (fixed: every time alike).
  static List<List<(Offset, Offset, int)>> _tree(String who) => _trees.putIfAbsent(who, () {
        final rnd = math.Random(5);
        final gens = <List<(Offset, Offset, int)>>[for (var i = 0; i < _generations; i++) []];
        void grow(Offset from, double angle, double length, int g, int side) {
          final to = from + Offset(math.cos(angle), math.sin(angle)) * length;
          gens[g].add((from, to, side));
          if (g == _generations - 1) return;
          for (var i = 0; i < 2; i++) {
            final turn = (i == 0 ? -1 : 1) * (0.25 + 0.35 * rnd.nextDouble());
            // keep growing down and outwards, never back up
            final a = (angle + turn).clamp(0.12, math.pi - 0.12);
            grow(to, a, length * (0.62 + 0.14 * rnd.nextDouble()), g + 1, side);
          }
        }

        final soles = who == 'man' ? [(242.0, -1), (338.0, 1)] : [(250.0, -1), (330.0, 1)];
        for (final (x, side) in soles) {
          final from = Offset(x, 744);
          // spread wide, favouring the outer side; one going straight down
          for (final deg in [100.0, 122.0, 146.0, 168.0]) {
            final d = side < 0 ? deg : 180 - deg;
            grow(from, d * math.pi / 180, 70 + 22 * rnd.nextDouble(), 0, side);
          }
        }
        return gens;
      });

  @override
  void paint(Canvas canvas, Size size) {
    final progress = (progressOf() ?? 0).clamp(0.0, 1.0);
    if (progress <= 0) return;
    final k = size.width / PaperFigure.frame.width;
    final tree = _tree(who);
    final ink = Color.lerp(colours.last, const Color(0xFF3A2A1E), 0.6)!;
    final reach = progress * _generations;
    // the outermost tips (for the tendrils to meet)
    final tips = <int, Offset>{};
    for (var g = 0; g < tree.length; g++) {
      final t = (reach - g).clamp(0.0, 1.0);
      if (t <= 0) break;
      final w = 6.5 * math.pow(0.6, g) * k;
      final bleed = Path(), core = Path();
      for (final (from, to, side) in tree[g]) {
        final end = Offset.lerp(from, to, t)!;
        // a little wander, like a brush
        final mid = Offset.lerp(from, end, 0.5)! + Offset(math.sin(from.dx * 0.07) * 3, math.cos(from.dy * 0.05) * 2);
        for (final p in [bleed, core]) {
          p.moveTo(from.dx * k, from.dy * k);
          p.quadraticBezierTo(mid.dx * k, mid.dy * k, end.dx * k, end.dy * k);
        }
        if (g == tree.length - 1 || t < 1) {
          final best = tips[side];
          if (best == null || (end.dx - 290).abs() > (best.dx - 290).abs()) tips[side] = end;
        }
      }
      // the ink bleeding into the paper, then the stroke itself
      canvas.drawPath(bleed, Paint()
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeWidth = w * 2.6
        ..color = ink.withValues(alpha: 0.18)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, w * 1.2)
        ..blendMode = BlendMode.multiply);
      canvas.drawPath(core, Paint()
        ..style = PaintingStyle.stroke
        ..strokeCap = StrokeCap.round
        ..strokeWidth = w
        ..color = ink.withValues(alpha: 0.85)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, math.max(0.4, w * 0.15))
        ..blendMode = BlendMode.multiply);
    }
    // pale watercolour seeping in from the far ends of the ground to the tips
    final tc = tendrils;
    if (tc != null) {
      final ground = groundLevel * PaperFigure.frame.height;
      final c = tc.first;
      for (final side in [-1, 1]) {
        final tip = tips[side];
        if (tip == null) continue;
        final start = Offset(side < 0 ? 0 : PaperFigure.frame.width, ground + 6);
        final end = Offset.lerp(start, tip, _ease(progress))!;
        final ctrl = Offset((start.dx + end.dx) / 2, math.max(start.dy, end.dy) + 18);
        final path = Path()
          ..moveTo(start.dx * k, start.dy * k)
          ..quadraticBezierTo(ctrl.dx * k, ctrl.dy * k, end.dx * k, end.dy * k);
        canvas.drawPath(path, Paint()
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round
          ..strokeWidth = 22 * k
          ..color = c.withValues(alpha: 0.28)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, 9 * k)
          ..blendMode = BlendMode.multiply);
        // where they meet, the tip takes the colour
        if (progress > 0.85) {
          canvas.drawCircle(end * k, 9 * k, Paint()
            ..color = c.withValues(alpha: 0.4 * ((progress - 0.85) / 0.15))
            ..maskFilter = MaskFilter.blur(BlurStyle.normal, 6 * k)
            ..blendMode = BlendMode.multiply);
        }
      }
    }
  }

  static double _ease(double t) => 1 - math.pow(1 - t, 2).toDouble();

  @override
  bool shouldRepaint(_RootsPainter old) => true;
}

class _WashPainter extends CustomPainter {
  final ui.FragmentProgram program;
  final ui.Image map;
  final ValueNotifier<double> time;
  final Animation<double> fill;
  final PaperFigure widget;
  final List<(Offset, double, Color, ui.Image)> pools;
  final FlatBody flat;
  final ui.FragmentProgram? bloom;
  final ui.Image? areaMask;

  _WashPainter({
    required this.program,
    required this.map,
    required this.time,
    required this.fill,
    required this.widget,
    required this.pools,
    required this.flat,
    this.bloom,
    this.areaMask,
  }) : super(repaint: Listenable.merge([time, fill]));

  /// A colour as pigment: a touch deeper, so pale and bright colours still
  /// read on the paper.
  static Color _pigment(Color c) {
    final h = HSVColor.fromColor(c);
    return h.withValue((h.value * 0.85).clamp(0.0, 1.0)).withSaturation((h.saturation * 0.9).clamp(0.0, 1.0)).toColor();
  }

  void _pass(Canvas canvas, Size size,
      {required Color a,
      required Color b,
      double progress = -1,
      double fill = 0,
      (double, double)? band,
      Offset? poolAt,
      double poolRadius = 0,
      ui.Image? distances,
      ui.Image? area}) {
    final shader = program.fragmentShader();
    var i = 0;
    void f(double v) => shader.setFloat(i++, v);
    void colour(Color c) {
      f(c.r);
      f(c.g);
      f(c.b);
    }

    final k = size.width / PaperFigure.frame.width;
    f(size.width);
    f(size.height);
    f(time.value);
    colour(_pigment(a));
    colour(_pigment(b));
    f(0);
    f(0);
    f(size.width);
    f(size.height);
    f(progress);
    f(fill);
    f((poolAt?.dx ?? 0) * k);
    f((poolAt?.dy ?? 0) * k);
    // the pool at the orb's size
    f(poolAt == null ? 0 : poolRadius * PaperFigure.unitsPerMetre * k);
    f(1); // strength
    f(band?.$1 ?? -1);
    f(band?.$2 ?? -1);
    f(1); // live: wet and always moving
    // the distance map's red to canvas pixels (its grid is the route map's)
    f(GeodesicField.maxDistance * size.width / map.width);
    f(area != null ? 1 : 0);
    shader.setImageSampler(0, map, filterQuality: FilterQuality.medium);
    shader.setImageSampler(1, area ?? map, filterQuality: FilterQuality.medium);
    shader.setImageSampler(2, distances ?? map, filterQuality: FilterQuality.medium);
    canvas.drawRect(Offset.zero & size, Paint()
      ..shader = shader
      ..blendMode = BlendMode.multiply);
  }

  @override
  void paint(Canvas canvas, Size size) {
    var a = widget.washA, b = widget.washB;
    var amount = 1.0;
    final step = widget.mistOf?.call();
    if (step != null) {
      a = step.$1;
      b = step.$2;
      amount = step.$3;
    }
    final progress = widget.progressOf?.call();
    final f = fill.value * amount;
    if (progress != null || f > 0) {
      _pass(canvas, size, a: a, b: b, progress: progress ?? -1, fill: f, band: widget.band, area: areaMask);
    }
    for (final (at, radius, colour, distances) in pools) {
      _pass(canvas, size, a: colour, b: Color.lerp(colour, Colors.black, 0.25)!, poolAt: at, poolRadius: radius, distances: distances);
    }
    final flow = widget.breath, place = widget.sphere;
    if (flow != null && place != null) _paintBreath(canvas, size, flow, Offset(place.x, place.y));
    final orbs = widget.orbsOf?.call();
    if (orbs != null && orbs.isNotEmpty) _paintOrbs(canvas, size, orbs);
  }

  /// Orbs on paper. Moons: round washes with a tide-line rim on faint
  /// pencil orbits (seen a little from above), hidden by the body and paler
  /// when they pass behind it. Other orbs: small wet blooms where they are.
  void _paintOrbs(Canvas canvas, Size size, List<(PlacedOrb, (double, double, double), double, List<Color>)> orbs) {
    final k = size.width / PaperFigure.frame.width;
    const u = PaperFigure.unitsPerMetre;
    const tilt = 0.22; // the orbits seen a little from above
    Offset at((double, double, double) p) =>
        Offset(FlatBody.cx + p.$1 * u, flat.yOf(p.$3) - p.$2 * u * tilt) * k;
    // the orbits, faint pencil, drawn once each
    final drawn = <String>{};
    for (final (o, pos, _, _) in orbs) {
      final orbit = o.orbit;
      if (o.style != 'moon' || orbit == null) continue;
      final r = math.sqrt(pos.$1 * pos.$1 + pos.$2 * pos.$2);
      final key = '${(r * 100).round()}:${(pos.$3 * 100).round()}';
      if (!drawn.add(key)) continue;
      final c = Offset(FlatBody.cx, flat.yOf(pos.$3)) * k;
      canvas.drawOval(
          Rect.fromCenter(center: c, width: 2 * r * u * k, height: 2 * r * u * tilt * k),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.1
            ..color = const Color(0xFF243B58).withValues(alpha: 0.22));
    }
    final body = flat.outline.isEmpty ? null : (Path()..addPolygon([for (final p in flat.outline) p * k], true));
    for (final (o, pos, radius, colours) in orbs) {
      final c = at(pos);
      final r = radius * u * k;
      if (r < 0.5) continue;
      final behind = pos.$2 > 0;
      final moon = o.style == 'moon';
      canvas.save();
      if (behind && body != null) {
        // behind the body: hidden where the body is
        canvas.clipPath(Path.combine(PathOperation.difference, Path()..addRect(Offset.zero & size), body));
      }
      final program = bloom;
      if (program != null) {
        final side = r * 2.6;
        final sh = program.fragmentShader();
        var i = 0;
        void f(double v) => sh.setFloat(i++, v);
        f(side);
        f(side);
        f(time.value + c.dx * 0.01);
        f(r);
        final a = colours.first, b = colours.length > 1 ? colours[1] : colours.first;
        for (final col in [_pigment(moon ? b : a), _pigment(moon ? colours.last : b)]) {
          f(col.r);
          f(col.g);
          f(col.b);
        }
        // a moon keeps its tide-line rim; a bloom has none
        f(moon ? r * 1.15 : 0);
        f(moon ? (behind ? 0.5 : 0.9) : 0);
        canvas.translate(c.dx - side / 2, c.dy - side / 2);
        canvas.saveLayer(Offset.zero & Size(side, side), Paint()
          ..color = Colors.white.withValues(alpha: behind ? 0.55 : 1)
          ..blendMode = BlendMode.multiply);
        canvas.drawRect(Offset.zero & Size(side, side), Paint()..shader = sh);
        canvas.restore();
      }
      canvas.restore();
    }
  }

  /// Colour Breathing on paper: the same breath as on the glass figure,
  /// painted wet: what stays in the body and this breath spreading through
  /// it as the living wash; the airways as wet strokes, the lungs and drops
  /// as blooms; what leaves the nose drifting off the page.
  void _paintBreath(Canvas canvas, Size size, BreathFlow flow, Offset place) {
    final f = flow.frameOn(top: FlatBody.top, project: flat.project, place: flat.toBody(place));
    final light = Color.lerp(f.colour, Colors.white, 0.3)!;
    if (f.residual > 0.01) _pass(canvas, size, a: f.colour, b: light, fill: f.residual * 2.2);
    final d = f.diffuse;
    if (d != null && d.$3 > 0.01) _pass(canvas, size, a: f.colour, b: light, fill: d.$3 * 2, band: (d.$1, d.$2));
    final k = size.width / PaperFigure.frame.width;
    void stroke(Path path, double width, Color c, double alpha) {
      for (final (wide, blur, a) in [(2.4, 0.9, 0.45), (0.9, 0.35, 0.4)]) {
        canvas.drawPath(
            path,
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeCap = StrokeCap.round
              ..strokeJoin = StrokeJoin.round
              ..strokeWidth = width * wide
              ..color = _pigment(c).withValues(alpha: a * alpha)
              ..maskFilter = MaskFilter.blur(BlurStyle.normal, math.max(0.5, width * blur))
              ..blendMode = BlendMode.multiply);
      }
    }

    Path line(List<Projected> pts) {
      final path = Path()..moveTo(pts.first.at.dx * k, pts.first.at.dy * k);
      for (final q in pts.skip(1)) {
        path.lineTo(q.at.dx * k, q.at.dy * k);
      }
      return path;
    }

    void shapes(List<BreathShape> list) {
      for (final s in list) {
        switch (s) {
          case BreathTree(:final lines, :final width, :final colour, :final alpha):
            if (alpha <= 0.01) continue;
            final path = Path();
            for (final l in lines) {
              if (l.length >= 2) path.addPath(line(l), Offset.zero);
            }
            stroke(path, width * PaperFigure.unitsPerMetre * k, colour, alpha);
          case BreathThread(:final points, :final width, :final colour, :final alpha):
            if (points.length < 2 || alpha <= 0.01) continue;
            stroke(line(points), width * PaperFigure.unitsPerMetre * k, colour, alpha);
          case BreathOrb(:final at, :final radius, :final colour, :final alpha):
            if (alpha <= 0.01) continue;
            final c = at.at * k;
            final r = radius * PaperFigure.unitsPerMetre * k * 1.3;
            canvas.drawCircle(
                c,
                r,
                Paint()
                  ..shader = RadialGradient(colors: [
                    _pigment(colour).withValues(alpha: 0.55 * alpha),
                    _pigment(colour).withValues(alpha: 0.3 * alpha),
                    _pigment(colour).withValues(alpha: 0),
                  ], stops: const [0, 0.6, 1]).createShader(Rect.fromCircle(center: c, radius: r))
                  ..blendMode = BlendMode.multiply);
        }
      }
    }

    // inside the body, kept within its outline
    canvas.save();
    if (flat.outline.isNotEmpty) canvas.clipPath(Path()..addPolygon([for (final p in flat.outline) p * k], true));
    shapes(f.inside);
    canvas.restore();
    shapes(f.outside);
  }

  @override
  bool shouldRepaint(_WashPainter old) => true;
}

/// The horizon on paper: a pen line across the page just above the heels,
/// drawn out from the middle to both sides (Mind Art's).
class _HorizonPainter extends CustomPainter {
  final double t;
  final double level;
  /// The body's outline (frame coordinates): the line never crosses it.
  final List<Offset> outline;
  _HorizonPainter(this.t, this.level, this.outline);

  @override
  void paint(Canvas canvas, Size size) {
    if (t <= 0) return;
    // behind the body: shown between the feet, not across them
    if (outline.length > 2) {
      final k = size.width / PaperFigure.frame.width;
      final body = Path()..addPolygon([for (final p in outline) p * k], true);
      canvas.save();
      canvas.clipPath(Path.combine(PathOperation.difference, Path()..addRect(Offset.zero & size), body));
    }
    final y = size.height * level;
    final e = Curves.easeOutCubic.transform(t);
    final half = size.width * 0.5 * e;
    final c = size.width / 2;
    final pen = Paint()
      ..color = const Color(0xFF243B58).withValues(alpha: 0.75)
      ..strokeWidth = 1.6
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;
    // a hand-drawn line: the slightest wander
    final path = Path()..moveTo(c - half, y + 0.6 * math.sin((c - half) / 37));
    for (var x = c - half; x <= c + half; x += 6) {
      path.lineTo(x, y + 0.6 * math.sin(x / 37) + 0.4 * math.sin(x / 11));
    }
    canvas.drawPath(path, pen);
    if (outline.length > 2) canvas.restore();
  }

  @override
  bool shouldRepaint(_HorizonPainter old) => old.t != t || old.level != level || old.outline != outline;
}

/// The flat figure seen as a body: the glass body's space (metres, z up)
/// laid onto the 580 x 756 frame from the front, its heights matched at the
/// crown, the neck, the crotch and the soles (the outline's proportions
/// differ a little from the 3D figure's).
class FlatBody {
  final double neckY, crotchY;
  final List<Offset> outline;
  FlatBody(this.neckY, this.crotchY, [this.outline = const []]);

  /// Landmarks on the outline (tool/gen_paper_route.py prints them).
  static final _cache = <String, FlatBody>{};
  static FlatBody of(String who, [List<Offset> outline = const []]) {
    final b = _cache[who];
    if (b != null && (outline.isEmpty || b.outline.isNotEmpty)) return b;
    return _cache[who] = who == 'man' ? FlatBody(124, 420, outline) : FlatBody(120, 396, outline);
  }

  static const crownY = 34.0, solesY = 750.0, cx = 290.0;
  static const top = (solesY - crownY) / PaperFigure.unitsPerMetre;
  // the same landmarks on the glass body (fractions of its height)
  static const neckH = 0.835, crotchH = 0.47;

  double yOf(double h) {
    if (h >= neckH) return neckY + (crownY - neckY) * (h - neckH) / (1 - neckH);
    if (h >= crotchH) return crotchY + (neckY - crotchY) * (h - crotchH) / (neckH - crotchH);
    return solesY + (crotchY - solesY) * h / crotchH;
  }

  double hOf(double y) {
    if (y <= neckY) return neckH + (1 - neckH) * (neckY - y) / (neckY - crownY);
    if (y <= crotchY) return crotchH + (neckH - crotchH) * (crotchY - y) / (crotchY - neckY);
    return crotchH * (solesY - y) / (solesY - crotchY);
  }

  Projected project(Vec3 v) => Projected(Offset(cx + v.x * PaperFigure.unitsPerMetre, yOf(v.z / top)), PaperFigure.unitsPerMetre, -1);

  Vec3 toBody(Offset f) => Vec3((f.dx - cx) / PaperFigure.unitsPerMetre, 0, hOf(f.dy) * top);
}

/// Body Scan on paper: the finished drawing shrinks from large over the
/// figure into the middle of its area, and soaks in there: its marks run
/// into a wash of their own colours, kept within the body, that glistens,
/// dries pale and fades.
class _SoakPainter extends CustomPainter {
  final ui.Image drawing, soft;
  final ValueNotifier<double> time;
  final double Function() secondsOf;
  /// The middle of its area (frame).
  final Offset at;
  final FlatBody flat;
  _SoakPainter(this.drawing, this.soft, this.time, this.secondsOf, this.at, this.flat) : super(repaint: time);

  @override
  void paint(Canvas canvas, Size size) {
    final secs = secondsOf();
    if (secs >= PaperFigure.soakSeconds) return;
    final k = size.width / PaperFigure.frame.width;
    // where its area is, and how big it ends up there
    final area = at * k;
    final big = Offset(size.width / 2, size.height * 0.42);
    final shrink = Curves.easeInOutCubic.transform((secs / PaperFigure.soakShrink).clamp(0.0, 1.0));
    final centre = Offset.lerp(big, area, shrink)!;
    final w = size.width * (0.62 + (0.26 - 0.62) * shrink);
    final h = w * drawing.height / drawing.width;
    final rect = Rect.fromCenter(center: centre, width: w, height: h);
    // then soaking in (its whole release in the rest of the step)
    final t = secs < PaperFigure.soakShrink ? -1.0 : secs - PaperFigure.soakShrink;
    canvas.save();
    if (t >= 0 && flat.outline.isNotEmpty) {
      // kept within the body as it spreads
      canvas.clipPath(Path()..addPolygon([for (final q in flat.outline) q * k], true));
    }
    WatercolourRelease.paint(canvas, size, drawing, soft, rect, t, time.value);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_SoakPainter old) => true;
}
