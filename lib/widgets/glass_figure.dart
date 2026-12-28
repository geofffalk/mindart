import 'mark_labels.dart';
import 'figure_scene.dart';
import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import 'breath_flow.dart';
import '../models/look.dart';
import '../models/body_model.dart';
import 'mist_travel.dart';

/// The part of the 600 x 1100 frames the body ever occupies (both figures,
/// all turns, with a little room): showing only this makes the body bigger.
const kGlassFigureCrop = Rect.fromLTRB(60, 125, 540, 985);

/// A feeling placed in the body (Explore's Body Map): an orb of mist in
/// its own colour, at [at] (body space, metres), [radius] across, that turns
/// with the body and stays.
class GlassMark {
  final Vec3 at;
  final double radius;
  final Color colour;
  /// Its feeling's word, shown beside it (Body Map's whole map); null: none.
  final String? label;
  const GlassMark(this.at, this.radius, this.colour, {this.label});

  /// The orb's three colours for a feeling's [c]: deep, lighter, near-white.
  static List<Color> orbColours(Color c) =>
      [c, Color.lerp(c, const Color(0xFFFFFFFF), 0.35)!, Color.lerp(c, const Color(0xFFFFFFFF), 0.85)!];
}

/// InnerLands' glass figure: pre-rendered turntable frames (Blender, see
/// tool/blender/render_glass_figure.py) that turn slowly, with swirling
/// mist (shaders/mist.frag) screen-blended over the glass so it glows
/// within it; each frame's map keeps the mist in place as the figure turns.
///
/// The mist either fills a body [region] (its maps <region>_###.png), or,
/// with [progress], travels along Quick Scan's route through the body
/// (maps path_###.png: feet, legs, torso, shoulders, arms, neck, head,
/// crown). With [placeSphere], pressing and holding on the body grows a
/// sphere inside it, at the tapped spot, which then turns with the body.
class GlassFigure extends StatefulWidget {
  /// Asset folder holding glass_000.webp..., the maps and body.json.
  final String folder;
  final int frames;

  /// The region the mist fills (its maps are <region>_###.png), or null.
  final String? region;

  /// 0 = no mist, 1 = filled; changes animate.
  final double fill;

  /// Body Scan: the region as a window on the route maps (lo, hi); the mist
  /// fills the body there (in place of [region]'s own maps).
  final (double, double)? band;

  /// The mist goes from one [band] to the next up (or down) through the body,
  /// rather than fading from one to the other.
  final bool travels;

  /// Start with no mist and let it thicken in (a region just being traced),
  /// rather than starting at [fill].
  final bool fadeIn;

  /// Route mode: how far along Quick Scan's route the mist has travelled
  /// (0..1). Null = off. Set by the caller every frame (not animated here).
  final double? progress;

  /// Or asked each frame (e.g. from a meditation's step clock); wins over
  /// [progress]. Returning null = no mist.
  final double? Function()? progressOf;

  final Duration turn;
  final Color mistA;
  final Color mistB;

  /// Press and hold on the body to grow a sphere inside it.
  final bool placeSphere;
  final Color sphereColor;
  /// The growing orb's colours (deep, lighter, near-white); blue if null.
  final List<Color>? sphereColours;
  /// False: once grown and handed to [onSphere], the orb isn't kept here
  /// (the caller turns it into one of [marks]).
  final bool keepsSphere;
  /// Feelings placed in the body, each its own coloured orb.
  final List<GlassMark> marks;

  /// The sphere's centre (body space, metres), radius, and the turn (in
  /// frames) the figure was held at, on release.
  /// [colour]: with [cyclesColour], the orb's colour at release.
  final void Function(Vec3 centre, double radius, double frame, Color? colour)? onSphere;
  /// Held on past full size, the growing orb's colour moves through the
  /// spectrum, grey included (HoldColour, if [orb] cycles); the colour at
  /// release is kept.
  final bool cyclesColour;

  /// The chosen place's orb: colours, growth, size, depth, colour cycling.
  final OrbLook orb;

  /// Turning by itself (eases to a stop when false; dragging still turns it).
  /// The first touch stops it for good (user): it stays where the person
  /// leaves it, until [turnAgain] asks.
  final bool turning;

  /// A step whose sense needs the body turning again (choosing a place on it):
  /// a new value (not null) sets it turning, until it is touched.
  final Object? turnAgain;

  /// Not null: it turns once all the way round and then on to stand a little
  /// aside, facing south-east, and stays so (user, 28 Dec 2026: it needn't go
  /// on for ever). One sitting is one value: a figure rebuilt between its steps
  /// is as it was.
  final Object? sitting;

  /// Turned by hand.
  final VoidCallback? onTurned;

  /// Come to rest, its turn done (once).
  final VoidCallback? onRest;

  /// Asked each frame: the mist's two colours and a strength (0..1, times
  /// [fill]), overriding [mistA]/[mistB] (Tension and Release's area going
  /// from tight red to soft blue). Null = the fixed colours.
  final (Color, Color, double)? Function()? mistOf;

  /// The chosen sphere's visibility: changes fade over 4 s (Balloon: the
  /// worry's place fading once it's let go).
  final double sphereVisible;

  /// Roots from the feet (asked each frame: how far grown, 0..1; null = none).
  final double? Function()? rootsOf;
  /// Tree of Life's tree of light: how far grown (0..1), its leaves and fruit.
  final (double, int, int)? Function()? treeOf;
  /// Turn to face the viewer and stay (Tree of Life: the tree is seen
  /// whole); dragging still turns it, and it comes back.
  final bool faceFront;
  final List<Color> rootsColours;
  final List<Color>? tendrilColours;

  /// Orbs placed in or around the body (asked each frame: each orb and its
  /// radius now).
  final List<((double, double, double), double, List<Color>, bool, String, bool)> Function()? orbsOf;

  /// Colour Breathing: the breath flowing in to the chosen [sphere] and
  /// the old colour leaving (see BreathFlow). Null = none.
  final BreathFlow? breath;

  /// A sphere already chosen (kept by the caller, so it survives the figure
  /// being rebuilt between steps). Overrides one grown here.
  final Vec3? sphere;
  final double? sphereRadius;
  /// The chosen sphere's size this frame, as a multiple (a step's words:
  /// "let it grow", "feel it rise and fall"; review G4). Null: as chosen.
  final double Function()? sphereScaleOf;

  /// The turn the user chose the sphere at (frames): the figure stays there.
  final double? sphereFrame;

  /// After choosing (Transformation): the figure keeps turning with
  /// [sphere] in place inside it, visible throughout. (No zoom: enlarging
  /// the frames blurred the body; the zoom code stays, unused.)
  final bool focus;

  /// Frame image size (all frames the same).
  final Size frameSize;

  /// A finished drawing (Inner Lands), on [drawingBackground]: it starts
  /// large in the middle and, as [drawingProgressOf] goes 0 -> 1, moves into
  /// the body: into the sphere (sitting in its middle and turning round with
  /// the body), or, with [drawingAtHeight] (Body Scan), into the middle of
  /// the body at that height, shrinking away to nothing.
  final ui.Image? drawing;
  final double? drawingAtHeight;
  final double Function()? drawingProgressOf;
  final double Function()? drawingOpacityOf;
  final Color drawingBackground;

  /// Body Scan: the feet grounded, a horizon of mist across the whole area
  /// at [groundLevel] (fraction of this widget's height), behind the body
  /// (cut away by its silhouette). Fades in and out with [ground].
  final bool ground;
  final double groundLevel;

  /// How strongly the horizon glows (1 = full; dimmer once attention has
  /// moved on from the feet). Changes fade.
  final double groundGlow;

  /// Kept up to date with the sphere's height on the figure, as a fraction
  /// of this widget's height (0 top .. 1 bottom), for things placed beside
  /// the body at that level.
  final ValueNotifier<double?>? sphereLevel;

  /// The part of each frame to show (frame pixels), cutting the empty
  /// margins so the body is bigger; null = the whole frame.
  final Rect? crop;

  /// The figure showing [s], what a step shows on the body (shared with
  /// the Paper figure); the rest is the glass figure's own.
  GlassFigure.scene(
    FigureScene s, {
    super.key,
    required this.folder,
    this.frames = 240,
    this.region,
    this.fill = 0,
    this.progress,
    this.turn = const Duration(seconds: 36),
    this.sphereColor = const Color(0xFF5AB4FF),
    this.turning = true,
    this.turnAgain,
    this.sitting,
    this.onTurned,
    this.onRest,
    this.travels = false,
    this.orbsOf,
    this.sphereFrame,
    this.focus = false,
    this.frameSize = const Size(600, 1100),
    this.crop,
    this.drawing,
    this.drawingAtHeight,
    this.drawingProgressOf,
    this.drawingOpacityOf,
    this.drawingBackground = const Color(0xFF0F1622),
    this.ground = false,
    this.groundLevel = 0.87,
    this.groundGlow = 1,
  })  : mistA = s.mist.$1,
        mistB = s.mist.$2,
        orb = s.orb,
        band = s.band,
        fadeIn = s.fadeIn,
        progressOf = s.progressOf,
        mistOf = s.mistOf,
        placeSphere = s.placeSphere,
        onSphere = s.onSphere,
        sphereColours = s.sphereColours,
        cyclesColour = s.cyclesColour,
        keepsSphere = s.keepsSphere,
        sphere = s.sphere,
        sphereRadius = s.sphereRadius,
        sphereScaleOf = s.sphereScaleOf,
        sphereVisible = s.sphereVisible,
        sphereLevel = s.sphereLevel,
        marks = s.marks,
        breath = s.breath,
        rootsOf = s.rootsOf,
        treeOf = s.treeOf,
        faceFront = s.faceFront,
        rootsColours = s.rootsColours,
        tendrilColours = s.tendrilColours;

  const GlassFigure({
    super.key,
    required this.folder,
    this.frames = 240,
    this.region,
    this.fill = 0,
    this.band,
    this.fadeIn = false,
    this.progress,
    this.progressOf,
    this.turn = const Duration(seconds: 36),
    this.mistA = const Color(0xFFFF4FA3), // rose / neon pink
    this.mistB = const Color(0xFFA66BFF), // violet
    this.placeSphere = false,
    this.sphereColor = const Color(0xFF5AB4FF),
    this.sphereColours,
    this.keepsSphere = true,
    this.cyclesColour = false,
    this.orb = const OrbLook(),
    this.turning = true,
    this.turnAgain,
    this.sitting,
    this.onTurned,
    this.onRest,
    this.travels = false,
    this.rootsOf,
    this.treeOf,
    this.faceFront = false,
    this.rootsColours = const [Color(0xFFFFB45A), Color(0xFFC8783A)],
    this.orbsOf,
    this.tendrilColours,
    this.breath,
    this.mistOf,
    this.sphereVisible = 1,
    this.marks = const [],
    this.onSphere,
    this.sphere,
    this.sphereRadius,
    this.sphereScaleOf,
    this.sphereFrame,
    this.focus = false,
    this.frameSize = const Size(600, 1100),
    this.crop,
    this.drawing,
    this.drawingAtHeight,
    this.drawingProgressOf,
    this.drawingOpacityOf,
    this.drawingBackground = const Color(0xFF0F1622),
    this.sphereLevel,
    this.ground = false,
    this.groundLevel = 0.87,
    this.groundGlow = 1,
  });

  @override
  State<GlassFigure> createState() => _GlassFigureState();
}

class _GlassFigureState extends State<GlassFigure> with TickerProviderStateMixin {
  late final Ticker _ticker;
  Duration _elapsed = Duration.zero;
  Duration _lastTick = Duration.zero;

  /// The turn, in frames: advanced each tick at [_speed] (0 = paused,
  /// 1 = a full turn per [GlassFigure.turn]), plus any dragging.
  late double _spin = widget.sitting == null
      ? _clock.elapsedMicroseconds / widget.turn.inMicroseconds * widget.frames
      : _kept.$1 == widget.sitting
          ? _kept.$2
          : 0;

  /// Where it comes to rest, in frames: once round and an eighth (its front
  /// moves right as it turns: south-east). Null: wherever it was left.
  late double? _rest = widget.sitting == null ? null : (_kept.$1 == widget.sitting ? _kept.$3 : widget.frames * 1.125);

  /// The last sitting's figure: which, its turn, and where it was going.
  static (Object?, double, double?) _kept = (null, 0, null);

  bool _rested = false;

  /// Turning freely, for a place to be chosen.
  late bool _free = widget.turnAgain != null;

  /// One clock for every glass figure, so a figure rebuilt between steps
  /// carries on turning from where it was.
  static final Stopwatch _clock = Stopwatch()..start();
  // (one built again in the same sitting begins still, and picks up)
  late double _speed = widget.sitting != null && _kept.$1 == widget.sitting ? 0 : 1;
  late final AnimationController _fill =
      AnimationController(vsync: this, duration: const Duration(seconds: 4), value: widget.fadeIn ? 0 : widget.fill);

  /// The last region band shown, kept while its mist fades out.
  late (double, double)? _band = widget.band;

  // moving from one area to another: the old area's mist fades out as the
  // new one fades in (no jump between steps)
  (double, double)? _prevBand;

  /// It is travelling from there, not fading; and where it has got to.
  bool _travelling = false;
  (double, double)? _onWay;
  @visibleForTesting
  (double, double)? get debugOnWay => _onWay;
  Color _prevA = const Color(0x00000000), _prevB = const Color(0x00000000);
  double _prevFill = 0;
  Color _lastA = const Color(0x00000000), _lastB = const Color(0x00000000);
  double _lastFill = 0;
  late final AnimationController _bandFade =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1400), value: 1);

  ui.FragmentShader? _shader;
  ui.FragmentShader? _orb; // the sphere: swirling blue mist (mist_orb.frag)
  ui.FragmentShader? _dissolve; // letting go: a drawing dissolving into mist (dissolve.frag)
  ui.FragmentShader? _line; // the ground horizon (mist_line.frag)
  late final AnimationController _groundGlow =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 2500), value: widget.groundGlow);
  late final AnimationController _groundFade =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 2200), value: widget.ground ? 1 : 0);
  final _images = <String, ui.Image>{};
  final _loading = <String>{};

  // the sphere
  BodyModel? _body;
  Vec3? _sphere;
  /// Runs for 10 minutes: its value x 600 = seconds held.
  late final AnimationController _grow =
      AnimationController(vsync: this, duration: const Duration(minutes: 10));
  Offset? _downAt;
  bool _touched = false;
  @visibleForTesting
  double get debugTurn => _spin;
  bool _pressing = false;
  bool _dragging = false;
  Timer? _holdTimer;

  // zooming in on the chosen sphere
  late final AnimationController _zoom =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1600));
  late final AnimationController _sphereShown =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1500), value: 1);

  /// While a new sphere grows it replaces the chosen one (redoing it).
  Vec3? get _chosen => _growing ? _sphere : (widget.sphere ?? _sphere);
  bool _growing = false;

  /// Mind Art's press-and-hold growth (16 -> 120 px on a ~1.7 m figure
  /// about 1400 px tall, eased) in body terms.
  // Pressing and holding (user): with the finger still, the mist swells out
  // to its largest and shrinks back to its smallest, round and round. Moving
  // the finger sets the colour, as far as it moves, so it can be nudged back
  // and forth: up and down along the spectrum, left and right darker and
  // lighter; the size holds while it moves, and the swelling carries on
  // once the finger rests (anywhere: going back to the spot would undo the
  // colour). Let go: that size and colour.
  double _sizePhase = 0; // 0 smallest, 0.5 largest, 1 smallest again...
  double _hueShift = 0; // degrees round the colour wheel
  double _valueShift = 0; // darker (-) or lighter (+)
  double _lastMoved = -1; // when the finger last moved (s), < 0 never
  static const _restFor = 0.35;
  /// The orb only swells and shrinks while the finger rests on the place it
  /// was put (within this many logical pixels); dragged away to change its
  /// colour, it keeps its size (user).
  static const _restRadius = 28.0;
  Offset? _fingerAt;
  bool get _onPlace => _fingerAt == null || _downAt == null || (_fingerAt! - _downAt!).distance <= _restRadius;

  double get _radius {
    final o = widget.orb;
    final k = 0.5 - 0.5 * math.cos(2 * math.pi * _sizePhase);
    return 0.02 + (o.size - 0.02) * k;
  }

  bool get _colourMoved => _hueShift != 0 || _valueShift != 0;

  /// The held orb's colour: its own, moved by the finger.
  Color get _heldColour {
    final base = HSVColor.fromColor(widget.orb.colours.first);
    if (!_colourMoved) return base.toColor();
    final v = (base.value + _valueShift).clamp(0.12, 1.0);
    // lighter: towards white as well as brighter
    final sat = _valueShift > 0 ? base.saturation * (1 - 0.6 * (_valueShift / 0.5).clamp(0.0, 1.0)) : base.saturation;
    return HSVColor.fromAHSV(1, (base.hue + _hueShift) % 360, sat.clamp(0.0, 1.0), v).toColor();
  }

  /// The held orb's three colours: its own until it starts changing.
  List<Color> get _heldColours {
    final base = widget.orb.colours;
    if (!_colourMoved) return base;
    return GlassMark.orbColours(_heldColour);
  }

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_tick)..start();
    ui.FragmentProgram.fromAsset('shaders/mist.frag').then((p) {
      if (mounted) setState(() => _shader = p.fragmentShader());
    });
    ui.FragmentProgram.fromAsset('shaders/mist_orb.frag').then((p) {
      if (mounted) setState(() => _orb = p.fragmentShader());
    });
    ui.FragmentProgram.fromAsset('shaders/mist_line.frag').then((p) {
      if (mounted) setState(() => _line = p.fragmentShader());
    });
    ui.FragmentProgram.fromAsset('shaders/dissolve.frag').then((p) {
      if (mounted) setState(() => _dissolve = p.fragmentShader());
    });
    // (read from the last figure before this one takes its place)
    _speed;
    _spin;
    _rest;
    if (_needsBody) _loadBody();
    if (widget.fadeIn && widget.fill > 0) _fill.animateTo(widget.fill, curve: Curves.easeInOut);
  }

  void _tick(Duration e) {
    final dt = (e - _lastTick).inMicroseconds / 1e6;
    _lastTick = e;
    // ease the turning to a stop while pressed, and gently back after
    var target = _pressing || _touched || !widget.turning || widget.faceFront ? 0.0 : 1.0;
    if (widget.sitting != null) {
      final rest = _rest;
      if (!_free && target > 0) {
        // (easing in over the last tenth of a turn)
        target = rest == null ? 0 : math.pow(((rest - _spin) / (widget.frames * 0.1)).clamp(0.0, 1.0), 0.6).toDouble();
      }
      _kept = (widget.sitting, _spin, rest);
      if (!_rested && !_free && rest != null && (rest - _spin).abs() < widget.frames * 0.006) {
        _rested = true;
        widget.onRest?.call();
      }
    }
    _speed += (target - _speed) * (1 - math.exp(-dt * (_pressing ? 12 : 1.5)));
    _spin += dt * _speed * widget.frames / (widget.turn.inMicroseconds / 1e6);
    if (widget.faceFront && !_pressing) {
      // (the nearest front-facing turn, eased to)
      final front = (_spin / widget.frames).roundToDouble() * widget.frames;
      _spin += (front - _spin) * (1 - math.exp(-dt * 1.2));
    }
    if (_growing) {
      final now = e.inMicroseconds / 1e6;
      // resting: largest after growSeconds, smallest again after twice that
      if (_onPlace && (_lastMoved < 0 || now - _lastMoved > _restFor)) _sizePhase += dt / (2 * widget.orb.growSeconds);
    }
    setState(() => _elapsed = e);
  }

  Future<void> _loadBody() async {
    try {
      final model = BodyModel.fromJson(await rootBundle.loadString('${widget.folder}/body.json'));
      if (mounted) setState(() => _body = model);
    } catch (e) {
      debugPrint('Glass figure: no body model in ${widget.folder}: $e');
    }
  }

  @override
  void didUpdateWidget(GlassFigure old) {
    super.didUpdateWidget(old);
    if (widget.turnAgain != null && widget.turnAgain != old.turnAgain) {
      _touched = false;
      _free = true;
    } else if (widget.turnAgain == null && old.turnAgain != null && _free) {
      // (nothing was chosen: back to its place, the short way on)
      _free = false;
      final eighth = widget.frames * 0.125;
      _rest = ((_spin - eighth) / widget.frames).ceilToDouble() * widget.frames + eighth;
    }
    if (widget.band != null && widget.band != _band) {
      _travelling = widget.travels && _band != null && _lastFill > 0.01;
      _bandFade.duration = _travelling ? Duration(milliseconds: (MistTravel.seconds * 1000).round()) : const Duration(milliseconds: 1400);
      if (_band != null && _lastFill > 0.01) {
        // (still on its way to the last one: on from where it is)
        _prevBand = _bandFade.isAnimating && _onWay != null ? _onWay : _band;
        _prevA = _lastA;
        _prevB = _lastB;
        _prevFill = _lastFill;
        _bandFade.forward(from: 0);
      }
      _band = widget.band;
    }
    if (widget.ground != old.ground) widget.ground ? _groundFade.forward() : _groundFade.reverse();
    if (widget.groundGlow != old.groundGlow) _groundGlow.animateTo(widget.groundGlow, curve: Curves.easeInOut);
    if (old.fill != widget.fill) {
      _fill.animateTo(widget.fill, curve: Curves.easeInOut);
    }
    if (_needsBody && _body == null) {
      _loadBody();
    }
    if (old.sphereVisible != widget.sphereVisible) {
      _sphereShown.animateTo(widget.sphereVisible, duration: const Duration(seconds: 4), curve: Curves.easeInOut);
    }
    if (old.sphere != null && widget.sphere == null) {
      // the choice was undone (going back to the choosing step)
      _sphere = null;
      _grow.value = 0;
      _zoom.value = 0;
      _sphereShown.value = 1;
    }
  }

  @override
  void dispose() {
    _ticker.dispose();
    _bandFade.dispose();
    _fill.dispose();
    _grow.dispose();
    _zoom.dispose();
    _sphereShown.dispose();
    _holdTimer?.cancel();
    _shader?.dispose();
    _orb?.dispose();
    _line?.dispose();
    _groundFade.dispose();
    _groundGlow.dispose();
    for (final i in _images.values) {
      i.dispose();
    }
    super.dispose();
  }

  /// Where in the turn we are, in frames (fractional).
  double get _position {
    final p = _spin % widget.frames;
    return p < 0 ? p + widget.frames : p;
  }

  /// Route mode (Quick Scan): `progressOf` (which may switch the mist off
  /// by returning null) or `progress`.
  bool get _route => widget.progressOf != null || widget.progress != null;
  double? get _progress => widget.progressOf != null ? widget.progressOf!() : widget.progress;

  /// Sphere mode: the route maps' alpha (the body's silhouette, per frame)
  /// keeps the orb inside the body.
  // (the silhouette maps keep orbs inside the body)
  bool get _sphereMode =>
      widget.placeSphere ||
      // a hold under way carries on through a change of step, until let go
      _growing ||
      widget.sphere != null ||
      widget.marks.isNotEmpty ||
      // a breath spreading through the whole body, before any place is chosen
      widget.breath != null ||
      widget.orbsOf != null;

  /// Needs the body model (to place things in 3D).
  bool get _needsBody =>
      widget.placeSphere ||
      _growing ||
      widget.sphere != null ||
      widget.drawing != null ||
      widget.marks.isNotEmpty ||
      widget.orbsOf != null ||
      widget.rootsOf != null ||
      widget.treeOf != null ||
      widget.breath != null;
  String get _mapName => _route || _sphereMode || _band != null ? 'path' : (widget.region ?? '');
  bool get _hasMaps => _route || _sphereMode || _band != null || widget.region != null;

  String _glass(int i) => '${widget.folder}/glass_${i.toString().padLeft(3, '0')}.webp';
  String _map(int i) => '${widget.folder}/${_mapName}_${i.toString().padLeft(3, '0')}.png';

  /// Loads the frames around [i] and lets go of the rest (memory stays small).
  void _keepNear(int i) {
    final want = <String>{};
    // ahead in the direction of turning (both ways while turning to face
    // a sphere, which may go either way), nearest first so the frame wanted
    // now decodes first
    final behind = widget.focus ? -14 : -4;
    final order = [for (var d = behind; d <= 14; d++) d]..sort((x, y) => x.abs().compareTo(y.abs()));
    for (final d in order) {
      final k = (i + d) % widget.frames;
      want.add(_glass(k < 0 ? k + widget.frames : k));
      if (_hasMaps) want.add(_map(k < 0 ? k + widget.frames : k));
    }
    // keep the frame on screen until a nearer one is ready (never blank)
    final last = _lastShown;
    if (last != null) {
      want.add(_glass(last));
      if (_hasMaps) want.add(_map(last));
    }
    for (final path in want) {
      if (_images.containsKey(path) || _loading.contains(path)) continue;
      _loading.add(path);
      rootBundle.load(path).then((data) async {
        final codec = await ui.instantiateImageCodec(data.buffer.asUint8List());
        final frame = await codec.getNextFrame();
        codec.dispose();
        _loading.remove(path);
        if (!mounted) {
          frame.image.dispose();
          return;
        }
        _images[path] = frame.image;
      }).catchError((Object e) {
        _loading.remove(path);
        debugPrint('Glass figure: could not load $path: $e');
      });
    }
    for (final path in _images.keys.toList()) {
      if (!want.contains(path)) _images.remove(path)!.dispose();
    }
  }

  /// The nearest frame at or before [i] that's ready (decoding can fall
  /// behind on slow devices): never show nothing.
  int? _readyAtOrBefore(int i) {
    for (var d = 0; d <= 4; d++) {
      final k = (i - d) % widget.frames;
      if (_images.containsKey(_glass(k))) return k;
    }
    // further off (a quick turn): the nearest loaded frame either way
    for (var d = 1; d <= widget.frames ~/ 2; d++) {
      for (final k in [(i + d) % widget.frames, (i - d) % widget.frames]) {
        if (_images.containsKey(_glass(k))) return k;
      }
    }
    return null;
  }

  /// How far a card facing straight out of the body at [p] is turned from
  /// facing the viewer, with the body turned by [angle] (0 = facing us).
  static double _outwardTurn(Vec3 p, double angle) {
    final r = math.sqrt(p.x * p.x + p.y * p.y);
    if (r < 1e-4) return 0;
    final c = math.cos(angle), s = math.sin(angle);
    final nx = (p.x * c - p.y * s) / r, ny = (p.x * s + p.y * c) / r;
    return math.atan2(nx, -ny); // the camera looks along +y: facing it is (0, -1)
  }

  /// The frame position actually on screen (set in build).
  double _shown = 0;
  int? _lastShown;

  /// The turn the sphere was placed at.
  double _chosenFrame = 0;

  // touch: a quick sideways move turns the figure; holding still grows a
  // sphere (with placeSphere) where the finger is
  void _down(PointerDownEvent e) {
    _touched = true;
    _free = false;
    _rest = null; // (it stays where they leave it)
    _downAt = e.localPosition;
    _fingerAt = e.localPosition;
    _pressing = true;
    _dragging = false;
    _holdTimer?.cancel();
    if (!widget.placeSphere) return;
    _holdTimer = Timer(const Duration(milliseconds: 180), () {
      if (!mounted || !_pressing || _dragging) return;
      final body = _body;
      final size = context.size;
      if (body == null || size == null) return;
      final c = widget.crop ?? Offset.zero & widget.frameSize;
      // the sphere's centre: a quarter of the way into the body under the
      // finger (user), growing out from there
      final p = body.inside(c.topLeft + _downAt! * (c.width / size.width), body.angleAt(_shown), depth: widget.orb.depth);
      if (p == null) return; // off the body
      _chosenFrame = _shown;
      _sizePhase = 0;
      _hueShift = 0;
      _valueShift = 0;
      _lastMoved = -1;
      setState(() {
        _sphere = p;
        _growing = true;
      });
      _grow.forward(from: 0);
    });
  }

  void _move(PointerMoveEvent e) {
    if (_downAt == null) return;
    _fingerAt = e.localPosition;
    // holding the orb: moving the finger sets its colour (not the turn)
    if (_growing) {
      if (widget.cyclesColour && widget.orb.holdCycles && e.delta.distance > 0.3) {
        // down: on round the wheel (pink to red...), up: back; right lighter,
        // left darker; about a third of the wheel across a hand's height
        _hueShift += e.delta.dy * 0.5;
        _valueShift = (_valueShift + e.delta.dx / 320).clamp(-0.7, 0.5);
        _lastMoved = _elapsed.inMicroseconds / 1e6;
      }
      return;
    }
    if (!_dragging && !_grow.isAnimating && (e.localPosition - _downAt!).distance > 10) {
      _dragging = true;
      _holdTimer?.cancel();
      widget.onTurned?.call();
    }
    if (_dragging) {
      final w = context.size?.width ?? 1;
      // the body's front moves right as the turn advances: dragging right
      // turns it that way, so the surface follows the finger
      _spin += e.delta.dx / w * widget.frames * 0.6;
    }
  }

  void _up(PointerEvent e) {
    _holdTimer?.cancel();
    final grew = _grow.isAnimating || _growing;
    _grow.stop();
    _growing = false;
    _pressing = false;
    _downAt = null;
    final s = _sphere;
    if (s != null && grew) {
      widget.onSphere?.call(s, _radius, _chosenFrame,
          widget.cyclesColour && widget.orb.holdCycles ? _heldColour : widget.orb.colours.first);
      if (!widget.keepsSphere) setState(() => _sphere = null);
    }
    _dragging = false;
  }

  @override
  Widget build(BuildContext context) {
    final pos = _position;
    final want = pos.floor() % widget.frames;
    _keepNear(want);
    final a = _readyAtOrBefore(want) ?? want;
    var b = (a + 1) % widget.frames;
    // blend toward the next frame only when it's the one we want next and ready
    var t = a == want ? pos - pos.floor() : 0.0;
    if (!_images.containsKey(_glass(b))) {
      b = a;
      t = 0;
    }
    _shown = a + t;
    if (_images.containsKey(_glass(a))) _lastShown = a;
    final sphere = _chosen;
    final body = _body;
    final sp = sphere != null && body != null ? body.project(sphere, body.angleAt(_shown)) : null;
    // the chosen place spreads over the body from where it is, evenly (into
    // an arm from the shoulder, down a leg from the hip), never across a gap
    // (the arm hanging beside it, the other leg): user
    PartMask? partOf(Vec3 p, double radius) => body?.reach(p, radius, body.angleAt(_shown));
    final level = widget.sphereLevel;
    if (level != null) {
      final c = widget.crop ?? Offset.zero & widget.frameSize;
      final v = sp == null ? null : (sp.at.dy - c.top) / c.height;
      if (level.value != v) WidgetsBinding.instance.addPostFrameCallback((_) => level.value = v);
    }
    // where the drawing goes: the sphere, or the body's middle at a height
    Projected? dp;
    if (widget.drawing != null && body != null) {
      final h = widget.drawingAtHeight;
      dp = h != null ? body.project(Vec3(0, 0, h * body.top), body.angleAt(_shown)) : sp;
    }
    final flow = widget.breath;
    // (a breath that spreads through the whole body needs no chosen place:
    // Breath shows it before anything is located)
    final target = sphere ?? (flow != null && body != null && flow.look.then == 'body' ? Vec3(0, 0, body.top * 0.72) : null);
    final breath = flow != null && body != null && target != null && !_growing
        ? flow.frame(body, body.angleAt(_shown), target)
        : null;
    final mist = widget.mistOf?.call();
    final grown = widget.rootsOf?.call();
    var roots = grown != null && body != null
        ? RootsFlow(progress: grown, colours: widget.rootsColours, tendrilColours: widget.tendrilColours)
            .frame(body, body.angleAt(_shown))
        : null;
    final tree = widget.treeOf?.call();
    if (tree != null && body != null) {
      final t = LifeTree(grown: tree.$1, leaves: tree.$2, fruit: tree.$3).frame(body, body.angleAt(_shown));
      if (roots == null) {
        roots = t;
      } else {
        roots.outside.addAll(t.outside);
      }
    }
    final orbs = body == null || widget.orbsOf == null
        ? const <((double, double, double), double, List<Color>, bool, String, bool)>[]
        : widget.orbsOf!();
    // (fixed: as if the body faced the viewer, whatever its turn)
    Projected at3((double, double, double) at, bool fixed) =>
        body!.project(Vec3(at.$1, at.$2, at.$3 * body.top), fixed ? body.angleAt(0) : body.angleAt(_shown));
    final placed = <(Projected, double, List<Color>, bool)>[
      for (final (at, r, colours, clip, style, fixed) in orbs)
        if (r > 0.001 && style != 'moon') (at3(at, fixed), r, colours, clip),
    ];
    final moons = <(Projected, double, List<Color>)>[
      for (final (at, r, colours, _, style, fixed) in orbs)
        if (r > 0.001 && style == 'moon') (at3(at, fixed), r, colours),
    ];
    final view = widget.crop ?? Offset.zero & widget.frameSize;
    return LayoutBuilder(builder: (context, outer) => AspectRatio(
      aspectRatio: view.width / view.height,
      child: Listener(
        onPointerDown: _down,
        onPointerMove: _move,
        onPointerUp: _up,
        onPointerCancel: _up,
        child: AnimatedBuilder(
          animation: Listenable.merge([_fill, _grow, _zoom, _sphereShown, _groundFade, _groundGlow, _bandFade]),
          builder: (_, __) {
            final fill = _route ? (_progress == null ? 0.0 : 1.0) : _fill.value * (mist?.$3 ?? 1);
            final colourA = mist?.$1 ?? widget.mistA, colourB = mist?.$2 ?? widget.mistB;
            final fading = !_route && _prevBand != null && _bandFade.value < 1;
            if (!_route) {
              _lastA = colourA;
              _lastB = colourB;
              _lastFill = fill;
            }
            final way = fading && _travelling ? MistTravel.at(_prevBand!, _band!, _bandFade.value) : null;
            _onWay = way?.last.$1;
            return CustomPaint(
            painter: _GlassFigurePainter(
              travel: way,
              prevMist: fading && way == null ? (_prevBand!, _prevA, _prevB, _prevFill * (1 - _bandFade.value)) : null,
              glassA: _images[_glass(a)],
              glassB: _images[_glass(b)],
              mapA: _hasMaps ? _images[_map(a)] : null,
              mapB: _hasMaps ? _images[_map(b)] : null,
              t: t,
              shader: _shader,
              orb: _orb,
              dissolve: _dissolve,
              time: _elapsed.inMicroseconds / 1e6,
              fill: fading && way == null ? fill * _bandFade.value : fill,
              progress: _route ? (_progress ?? 0) : null,
              // (travelling mist: no area window)
              band: _route ? null : _band,
              mistA: way == null ? colourA : Color.lerp(_prevA, colourA, _bandFade.value)!,
              mistB: way == null ? colourB : Color.lerp(_prevB, colourB, _bandFade.value)!,
              frameWidth: widget.frameSize.width,
              frameHeight: widget.frameSize.height,
              crop: widget.crop,
              sphere: sp,
              sphereRadius: widget.sphere != null && !_growing
                  ? (widget.sphereRadius ?? _radius) * (widget.sphereScaleOf?.call() ?? 1)
                  : _radius,
              sphereColor: widget.sphereColor,
              breath: breath,
              roots: roots,
              spherePart: sphere == null
                  ? null
                  : partOf(sphere, widget.sphere != null && !_growing ? (widget.sphereRadius ?? _radius) : _radius),
              moons: moons,
              sphereColours: _growing && widget.cyclesColour && widget.orb.holdCycles
                  ? _heldColours
                  : flow != null && !_growing
                      ? GlassMark.orbColours(flow.placeColour)
                      : widget.sphereColours ?? widget.orb.colours,
              marks: [
                for (final (at, r, colours, clip) in placed) (at, r, colours, clip, null),
                if (body != null)
                  // (a feeling's haze kept tighter: its solid core is drawn over it)
                  for (final m in widget.marks)
                    (body.project(m.at, body.angleAt(_shown)), m.radius * 0.8, GlassMark.orbColours(m.colour),
                        !(m.at.z > body.top * 0.93), partOf(m.at, m.radius)),
              ],
              markCores: [
                if (body != null)
                  for (final m in widget.marks)
                    (body.project(m.at, body.angleAt(_shown)), m.radius, m.colour, !(m.at.z > body.top * 0.93),
                        partOf(m.at, m.radius)),
              ],
              markLabels: [
                if (body != null)
                  for (final m in widget.marks)
                    if (m.label case final label?) (body.project(m.at, body.angleAt(_shown)), m.radius, label),
              ],
              drawing: dp == null ? null : widget.drawing,
              drawingAt: dp,
              drawingVanishes: widget.drawingAtHeight != null,
              drawingProgress: widget.drawingProgressOf?.call() ?? 1,
              drawingOpacity: widget.drawingOpacityOf?.call() ?? 1,
              drawingBackground: widget.drawingBackground,
              // the card faces straight out of the body at the sphere (away
              // from the body's turning axis), and turns with it
              drawingTurn: body == null || sphere == null || widget.drawingAtHeight != null
                  ? 0
                  : _outwardTurn(sphere, body.angleAt(_shown)),
              sphereOpacity: _sphereShown.value,
              // at the crown the orb may rise out of the head; elsewhere it
              // stays inside the body
              sphereClipped: !(body != null && sphere != null && sphere.z > body.top * 0.93),
              zoom: _zoom.value,
              line: _line,
              ground: _groundFade.value,
              groundGlow: _groundGlow.value,
              groundLevel: widget.groundLevel,
              groundSpan: outer.maxWidth.isFinite ? outer.maxWidth : 0,
            ),
          );
          },
        ),
      ),
    ));
  }
}

class _GlassFigurePainter extends CustomPainter {
  final ui.Image? glassA, glassB, mapA, mapB;
  final double t, time, fill;
  final double? progress;
  final (double, double)? band;
  final ui.FragmentShader? shader, orb;
  /// Letting go: the drawing dissolving into mist (Body Scan's vanishing
  /// drawing; null: it shrinks away into its area as before).
  final ui.FragmentShader? dissolve;
  final Color mistA, mistB;
  final double frameWidth, frameHeight;
  final Rect? crop;
  final Projected? sphere;
  final double sphereRadius;
  final Color sphereColor;
  final List<Color> sphereColours;
  /// Feelings' orbs: where, how big, their colours, kept inside the body.
  final List<(Projected, double, List<Color>, bool, PartMask?)> marks;
  /// The feelings' solid cores (Body Map): a bright middle and a firm edge,
  /// so neighbouring feelings stay apart instead of melting into one haze.
  final List<(Projected, double, Color, bool, PartMask?)> markCores;
  /// The words beside the feelings' orbs that carry one (mark_labels.dart).
  final List<(Projected, double, String)> markLabels;
  /// The chosen place's part of the body on this frame: the orb stays
  /// inside it.
  final PartMask? spherePart;
  final BreathFrame? breath;
  final BreathFrame? roots;
  /// On its way from one area to the next: the windows it fills now.
  final List<((double, double), double)>? travel;

  /// The previous area's mist, fading out (band, colours, strength).
  final ((double, double), Color, Color, double)? prevMist;
  /// Moons: where, how big (metres), their colours (light, mid, dark).
  final List<(Projected, double, List<Color>)> moons;
  final double sphereOpacity;
  final bool sphereClipped;
  final ui.Image? drawing;
  final Projected? drawingAt;
  final bool drawingVanishes;
  final double drawingProgress, drawingOpacity;
  final Color drawingBackground;
  /// How far the body has turned since the drawing's card faced the viewer.
  final double drawingTurn;

  /// 0 = whole figure .. 1 = zoomed in on the sphere.
  final double zoom;

  /// The ground horizon: its shader, strength (0 = none), height (fraction
  /// of the box) and width (the whole area this figure is centred in).
  final ui.FragmentShader? line;
  final double ground, groundLevel, groundSpan, groundGlow;

  _GlassFigurePainter({
    required this.glassA,
    required this.glassB,
    required this.mapA,
    required this.mapB,
    required this.t,
    required this.shader,
    required this.orb,
    this.dissolve,
    required this.time,
    required this.fill,
    required this.progress,
    required this.band,
    this.travel,
    required this.mistA,
    required this.mistB,
    required this.frameWidth,
    required this.frameHeight,
    required this.crop,
    required this.sphere,
    required this.sphereRadius,
    required this.sphereColor,
    required this.sphereColours,
    required this.marks,
    this.markLabels = const [],
    this.markCores = const [],
    this.breath,
    this.roots,
    this.spherePart,
    this.prevMist,
    this.moons = const [],
    required this.sphereOpacity,
    required this.sphereClipped,
    required this.drawing,
    required this.drawingAt,
    required this.drawingVanishes,
    required this.drawingProgress,
    required this.drawingOpacity,
    required this.drawingBackground,
    required this.drawingTurn,
    required this.zoom,
    required this.line,
    required this.ground,
    required this.groundLevel,
    required this.groundSpan,
    required this.groundGlow,
  });

  void _image(Canvas canvas, Size size, ui.Image img, double opacity, {BlendMode blend = BlendMode.srcOver}) {
    final src = Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble());
    canvas.drawImageRect(
      img,
      src,
      Offset.zero & size,
      Paint()
        ..filterQuality = FilterQuality.medium
        ..blendMode = blend
        ..color = Color.fromRGBO(255, 255, 255, opacity),
    );
  }

  @override
  void paint(Canvas canvas, Size box) {
    // cropped: draw the whole frame larger, shifted so the crop fills the box
    final c = crop;
    var size = box;
    if (c != null) {
      final k = box.width / c.width;
      size = Size(frameWidth * k, frameHeight * k);
      canvas.save();
      canvas.translate(-c.left * k, -c.top * k);
    }
    _paintGround(canvas, box, size);
    _paintAll(canvas, size);
    if (c != null) canvas.restore();
    _paintDrawing(canvas, box);
  }

  /// The ground horizon, behind the glass: a wisp of mist across the whole
  /// area, dimmed wherever the body is (this frame's silhouette): seen
  /// beside and between the legs, and faintly through the glass.
  void _paintGround(Canvas canvas, Size box, Size size) {
    final s = line;
    final mask = mapA;
    if (s == null || ground <= 0.001 || groundSpan <= 0) return;
    final c = crop ?? Rect.fromLTWH(0, 0, frameWidth, frameHeight);
    final k = box.width / c.width;
    final left = c.left * k - (groundSpan - box.width) / 2;
    final y = c.top * k + groundLevel * box.height;
    canvas.saveLayer(null, Paint()..blendMode = BlendMode.screen);
    canvas.save();
    canvas.translate(left, 0);
    var i = 0;
    void f(double v) => s.setFloat(i++, v);
    f(groundSpan);
    f(size.height);
    f(y);
    f(time);
    f((ground * 4).clamp(0.0, 1.0) * groundGlow); // bright at once: it bursts out
    f(Curves.easeOutCubic.transform(ground)); // opening from the middle
    for (final col in const [Color(0xFF2EE6FF), Color(0xFF3D7BFF)]) {
      f(col.r);
      f(col.g);
      f(col.b);
    }
    canvas.drawRect(Rect.fromLTWH(0, 0, groundSpan, size.height), Paint()..shader = s);
    canvas.restore();
    if (mask != null) {
      canvas.drawImageRect(
        mask,
        Rect.fromLTWH(0, 0, mask.width.toDouble(), mask.height.toDouble()),
        Offset.zero & size,
        // the body is glass: the horizon still shows through it, dimmed
        Paint()
          ..blendMode = BlendMode.dstOut
          ..color = const Color.fromRGBO(0, 0, 0, 0.55)
          ..filterQuality = FilterQuality.medium,
      );
    }
    canvas.restore();
  }

  /// The finished drawing on its card, moving from the middle of the view
  /// into the body (see GlassFigure.drawing).
  void _paintDrawing(Canvas canvas, Size box) {
    final img = drawing;
    final at = drawingAt;
    if (img == null || at == null || drawingOpacity <= 0.001) return;
    final d = dissolve;
    if (drawingVanishes && d != null) {
      _lettingGo(canvas, box, img, d);
      return;
    }
    final c = crop ?? Rect.fromLTWH(0, 0, frameWidth, frameHeight);
    final k = box.width / c.width;
    final target = at.at * k - c.topLeft * k;
    final p = Curves.easeInOutCubic.transform(drawingProgress.clamp(0.0, 1.0));
    // the card: the drawing with a little margin, at first large in the middle
    const pad = 0.08;
    final aspect = img.width / img.height;
    final fit = math.min(box.width * 0.8 / aspect, box.height * 0.6);
    final startH = fit;
    // in the sphere: at least about a fifth of the figure's height, so the
    // drawing can still be made out (user)
    final endH = drawingVanishes ? 0.0 : math.max(sphereRadius * at.scale * k * 2.2, box.height * 0.2);
    final h = startH + (endH - startH) * p;
    if (h < 1) return;
    final w = h * aspect;
    final centre = Offset.lerp(box.center(Offset.zero), target, p)!;
    final rect = Rect.fromCenter(center: centre, width: w * (1 + pad), height: h * (1 + pad));
    var opacity = drawingOpacity;
    if (drawingVanishes) opacity *= 1 - Curves.easeIn.transform(((p - 0.55) / 0.45).clamp(0.0, 1.0));
    if (!drawingVanishes) opacity *= 1 - 0.45 * (((at.back + 0.2) / 0.8).clamp(0.0, 1.0)) * p;
    // turning with the body, in perspective (as it settles in it takes up
    // the body's turn); its back, seen through the glass, is dimmer
    final turn = drawingVanishes ? 0.0 : drawingTurn * p;
    if (math.cos(turn) < 0) opacity *= 0.7;
    canvas.save();
    canvas.translate(centre.dx, centre.dy);
    canvas.transform((Matrix4.identity()
          ..setEntry(3, 2, 0.0012)
          ..rotateY(-turn))
        .storage);
    canvas.translate(-centre.dx, -centre.dy);
    canvas.saveLayer(null, Paint()..color = Color.fromRGBO(255, 255, 255, opacity));
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect, Radius.circular(h * 0.06 + 2)),
      // only a light tint behind it (user: the drawing keeps its own
      // colours, just a little see-through)
      Paint()..color = drawingBackground.withValues(alpha: 0.2),
    );
    canvas.drawImageRect(
      img,
      Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble()),
      Rect.fromCenter(center: centre, width: w, height: h),
      Paint()
        ..filterQuality = FilterQuality.medium
        ..color = const Color.fromRGBO(255, 255, 255, 0.88),
    );
    canvas.restore();
    canvas.restore();
  }

  /// Letting go (Body Scan): the drawing, large in the middle, dissolves
  /// into soft mist of its colours that rises and fades into the stars; its
  /// card melts away first.
  void _lettingGo(Canvas canvas, Size box, ui.Image img, ui.FragmentShader d) {
    final p = Curves.easeInOutSine.transform(drawingProgress.clamp(0.0, 1.0));
    if (p >= 0.999) return;
    const pad = 0.08;
    final aspect = img.width / img.height;
    final h = math.min(box.width * 0.8 / aspect, box.height * 0.6);
    final w = h * aspect;
    // drifting gently upwards as it goes
    final centre = box.center(Offset.zero) - Offset(0, h * 0.12 * p);
    final card = Rect.fromCenter(center: centre, width: w * (1 + pad), height: h * (1 + pad));
    canvas.saveLayer(null, Paint()..color = Color.fromRGBO(255, 255, 255, drawingOpacity));
    final cardFade = 1 - Curves.easeOut.transform((p / 0.4).clamp(0.0, 1.0));
    if (cardFade > 0.01) {
      canvas.drawRRect(RRect.fromRectAndRadius(card, Radius.circular(h * 0.06 + 2)),
          Paint()..color = drawingBackground.withValues(alpha: 0.5 * cardFade));
    }
    final rect = Rect.fromCenter(center: centre, width: w, height: h);
    var i = 0;
    void f(double v) => d.setFloat(i++, v);
    f(rect.width);
    f(rect.height);
    f(p);
    f(time);
    d.setImageSampler(0, img);
    canvas.save();
    canvas.translate(rect.left, rect.top);
    canvas.drawRect(Offset.zero & rect.size, Paint()..shader = d);
    canvas.restore();
    canvas.restore();
  }

  void _paintAll(Canvas canvas, Size size) {
    final sp = sphere;
    final zoomed = sp != null && zoom > 0;
    if (zoomed) {
      // move the sphere to the middle and enlarge, so it (as it was when
      // chosen) fills about two thirds of the width; at most 3.5x
      final k = size.width / frameWidth;
      final c = sp.at * k;
      final r = math.max(1.0, sphereRadius * sp.scale * k);
      final target = (size.width * 0.66 / (2 * r)).clamp(1.0, 3.5);
      final z = 1 + (target - 1) * zoom;
      final to = Offset.lerp(c, size.center(Offset.zero), zoom)!;
      canvas.save();
      canvas.translate(to.dx, to.dy);
      canvas.scale(z);
      canvas.translate(-c.dx, -c.dy);
    }
    // roots behind the body, in the ground
    final rt = roots;
    if (rt != null) _paintBreath(canvas, size, rt);
    _paintFigure(canvas, size);
    for (final (at, radius, colours, clipped, part) in marks) {
      _inPart(canvas, size, clipped ? part : null, () => _orbAt(canvas, size, at, radius, colours, colours.first, 1, clipped));
    }
    for (final (at, radius, colour, clipped, part) in markCores) {
      _inPart(canvas, size, clipped ? part : null, () => _markCore(canvas, size, at, radius, colour));
    }
    if (markLabels.isNotEmpty) {
      final k = size.width / frameWidth;
      paintMarkLabels(canvas, size, [for (final (at, r, label) in markLabels) (at.at * k, r * at.scale * k, label)],
          text: const Color(0xE6FFFFFF), background: const Color(0x99101530));
    }
    if (sp != null && sphereOpacity > 0.001) _sphere(canvas, size, sp);
    for (final (at, radius, colours) in moons) {
      _moon(canvas, size, at, radius, colours);
    }
    final br = breath;
    if (br != null) _paintBreath(canvas, size, br);
    if (zoomed) canvas.restore();
  }

  /// A feeling's core: solid in its colour with a white-hot middle and a
  /// firm (not hazy) edge; dimmer seen through the glass from behind.
  void _markCore(Canvas canvas, Size size, Projected at, double radius, Color colour) {
    final k = size.width / frameWidth;
    final c = at.at * k;
    final r = radius * at.scale * k * 0.62;
    if (r <= 0.5) return;
    final light = 1 - 0.4 * ((at.back + 0.2) / 0.8).clamp(0.0, 1.0);
    canvas.drawCircle(
        c,
        r,
        Paint()
          ..shader = RadialGradient(colors: [
            Color.lerp(colour, const Color(0xFFFFFFFF), 0.55)!.withValues(alpha: light),
            colour.withValues(alpha: 0.95 * light),
            colour.withValues(alpha: 0.85 * light),
            colour.withValues(alpha: 0),
          ], stops: const [0, 0.35, 0.82, 1]).createShader(Rect.fromCircle(center: c, radius: r)));
  }

  /// A moon: a softly lit sphere (light from the upper left) with a faint
  /// glow; as it gets small and far it is mostly glow, like a star. Dimmer
  /// on the far side of the body.
  void _moon(Canvas canvas, Size size, Projected at, double radius, List<Color> colours) {
    final k = size.width / frameWidth;
    final c = at.at * k;
    final r = radius * at.scale * k;
    if (r < 0.3) return;
    final light = 1 - 0.4 * ((at.back + 0.2) / 0.8).clamp(0.0, 1.0);
    final bright = colours.first, mid = colours.length > 1 ? colours[1] : bright, dark = colours.last;
    // starlike when small: a glow several times its size
    final star = (1 - (r - 4) / 10).clamp(0.0, 1.0);
    final glowR = r * (2.2 + 3 * star);
    canvas.drawCircle(
      c,
      glowR,
      Paint()
        ..shader = RadialGradient(colors: [
          mid.withValues(alpha: (0.25 + 0.35 * star) * light),
          mid.withValues(alpha: 0),
        ]).createShader(Rect.fromCircle(center: c, radius: glowR)),
    );
    canvas.drawCircle(
      c,
      r,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(-0.4, -0.45),
          radius: 1.1,
          colors: [bright, mid, dark],
          stops: const [0, 0.45, 1],
        ).createShader(Rect.fromCircle(center: c, radius: r))
        ..color = Color.fromRGBO(255, 255, 255, light),
    );
  }

  /// Colour Breathing's mist: threads and orbs inside the body (in one
  /// layer, kept to this frame's silhouette), then what leaves the mouth.
  void _paintBreath(Canvas canvas, Size size, BreathFrame br) {
    final k = size.width / frameWidth;
    final light2 = Color.lerp(br.colour, const Color(0xFFFFFFFF), 0.3)!;
    // what earlier breaths left in the whole body, and this breath
    // spreading out from the chest
    if (br.residual > 0.01) _mist(canvas, size, br.residual, (0.0, 1.2), br.colour, light2, null);
    final d = br.diffuse;
    if (d != null && d.$3 > 0.01) _mist(canvas, size, d.$3, (d.$1, d.$2), br.colour, light2, null);
    for (final m in br.alsoDiffuse) {
      if (m.$3 > 0.01) _mist(canvas, size, m.$3, (m.$1, m.$2), br.colour, light2, null);
    }
    double light(Projected p) => 1 - 0.45 * ((p.back + 0.2) / 0.8).clamp(0.0, 1.0);
    // threads together in one layer, kept to the silhouette; orbs each
    // clipped on their own (a nested layer inside the clipped one escaped
    // the clip on device)
    void draw(List<BreathShape> shapes, {required bool orbs, required bool clip}) {
      for (final s in shapes) {
        if ((s is BreathOrb) != orbs) continue;
        if (s is BreathTree) {
          if (s.alpha <= 0.01 || s.lines.isEmpty) continue;
          final path = Path();
          var scale = 0.0, n = 0;
          for (final l in s.lines) {
            if (l.length < 2) continue;
            path.moveTo(l.first.at.dx * k, l.first.at.dy * k);
            for (final q in l.skip(1)) {
              path.lineTo(q.at.dx * k, q.at.dy * k);
            }
            scale += l.first.scale;
            n++;
          }
          if (n == 0) continue;
          final w = s.width * scale / n * k;
          for (final (wide, blur, a, c) in [
            (3.2, 1.6, 0.3, s.colour),
            (1.1, 0.7, 0.45, Color.lerp(s.colour, const Color(0xFFFFFFFF), 0.25)!),
          ]) {
            canvas.drawPath(
                path,
                Paint()
                  ..style = PaintingStyle.stroke
                  ..strokeCap = StrokeCap.round
                  ..strokeJoin = StrokeJoin.round
                  ..strokeWidth = w * wide
                  ..color = c.withValues(alpha: a * s.alpha)
                  ..maskFilter = MaskFilter.blur(BlurStyle.normal, math.max(0.5, w * blur))
                  ..blendMode = BlendMode.screen);
          }
          continue;
        }
        switch (s) {
          case BreathThread(:final points, :final width, :final colour, :final alpha):
            if (points.length < 2 || alpha <= 0.01) continue;
            final mid = points[points.length ~/ 2];
            final w = width * mid.scale * k;
            final a = alpha * light(mid);
            final core = Color.lerp(colour, const Color(0xFFFFFFFF), 0.25)!;
            // a misty trail, fading in from its tail to its leading end
            const pieces = 6;
            final n = points.length - 1;
            for (var j = 0; j < pieces; j++) {
              final from = (n * j / pieces).floor(), to = math.min(n, (n * (j + 1) / pieces).ceil());
              if (to <= from) continue;
              final path = Path()..moveTo(points[from].at.dx * k, points[from].at.dy * k);
              for (var q = from + 1; q <= to; q++) {
                path.lineTo(points[q].at.dx * k, points[q].at.dy * k);
              }
              final ramp = a * (0.2 + 0.8 * (j + 1) / pieces);
              canvas.drawPath(
                  path,
                  Paint()
                    ..style = PaintingStyle.stroke
                    ..strokeCap = StrokeCap.round
                    ..strokeJoin = StrokeJoin.round
                    ..strokeWidth = w * 4
                    ..color = colour.withValues(alpha: 0.28 * ramp)
                    ..maskFilter = MaskFilter.blur(BlurStyle.normal, w * 2.2)
                    ..blendMode = BlendMode.screen);
              canvas.drawPath(
                  path,
                  Paint()
                    ..style = PaintingStyle.stroke
                    ..strokeCap = StrokeCap.round
                    ..strokeJoin = StrokeJoin.round
                    ..strokeWidth = w * 1.4
                    ..color = core.withValues(alpha: 0.42 * ramp)
                    ..maskFilter = MaskFilter.blur(BlurStyle.normal, w * 1.1)
                    ..blendMode = BlendMode.screen);
            }
          case BreathTree():
            break;
          case BreathOrb(:final at, :final radius, :final colour, :final alpha):
            if (alpha <= 0.01) continue;
            _orbAt(canvas, size, at, radius, GlassMark.orbColours(colour), colour, alpha, clip);
        }
      }
    }

    final mask = mapA;
    if (br.inside.isNotEmpty) {
      canvas.saveLayer(null, Paint());
      draw(br.inside, orbs: false, clip: true);
      if (mask != null) {
        canvas.drawImageRect(
          mask,
          Rect.fromLTWH(0, 0, mask.width.toDouble(), mask.height.toDouble()),
          Offset.zero & size,
          Paint()
            ..blendMode = BlendMode.dstIn
            ..filterQuality = FilterQuality.medium,
        );
      }
      canvas.restore();
      draw(br.inside, orbs: true, clip: true);
    }
    draw(br.outside, orbs: false, clip: false);
    draw(br.outside, orbs: true, clip: false);
  }

  void _paintFigure(Canvas canvas, Size size) {
    // the glass: a true blend of this frame and the next, A*(1-t) + B*t, in a
    // layer of its own. (Laying B over a fully drawn A made the see-through
    // glass denser through each step and snap back at the next: flicker.)
    final a = glassA;
    final b = glassB;
    if (a != null && b != null && t > 0.005) {
      // (unbounded: when zoomed in, the figure reaches past its own box)
      canvas.saveLayer(null, Paint());
      _image(canvas, size, a, 1 - t);
      _image(canvas, size, b, t, blend: BlendMode.plus);
      canvas.restore();
    } else if (a != null) {
      _image(canvas, size, a, 1);
    }

    // the mist, glowing within it: screen-blended over the glass, so the
    // glass's own shading and edges still show through the mist
    final route = progress;
    final prev = prevMist;
    if (prev != null && prev.$4 > 0.001) _mist(canvas, size, prev.$4, prev.$1, prev.$2, prev.$3, null);
    final way = travel;
    if (way != null) {
      for (final (window, strength) in way) {
        _mist(canvas, size, fill * strength, window, mistA, mistB, null);
      }
    } else if (route == null || route > 0) {
      _mist(canvas, size, fill, band, mistA, mistB, route);
    }
  }

  /// The mist shader over the whole figure (see mist.frag): [fill] strength,
  /// [band] a window on the route, [route] Quick Scan's progress.
  void _mist(Canvas canvas, Size size, double fill, (double, double)? band, Color mistA, Color mistB,
      double? route) {
    final s = shader;
    final ma = mapA, mb = mapB ?? mapA;
    if (s != null && ma != null && mb != null && fill > 0.001) {
      var i = 0;
      void f(double v) => s.setFloat(i++, v);
      f(size.width);
      f(size.height);
      f(time);
      f(fill);
      f(t);
      for (final c in [mistA, mistB]) {
        f(c.r);
        f(c.g);
        f(c.b);
      }
      f(1 / ma.width);
      f(1 / ma.height);
      f(route ?? -1);
      f(band?.$1 ?? -1);
      f(band?.$2 ?? -1);
      s.setImageSampler(0, ma);
      s.setImageSampler(1, mb);
      canvas.drawRect(
        Offset.zero & size,
        Paint()
          ..shader = s
          ..blendMode = BlendMode.screen,
      );
    }
  }

  /// The sphere: an orb of moving blue mist (as the breathing form), glowing
  /// within the glass; dimmer when it's on the far side of the body.
  void _sphere(Canvas canvas, Size size, Projected sp) => _inPart(canvas, size, sphereClipped ? spherePart : null,
      () => _orbAt(canvas, size, sp, sphereRadius, sphereColours, sphereColor, sphereOpacity, sphereClipped));

  /// Draws [draw] kept inside its part of the body, with soft edges: the
  /// other parts cut away (blurred, so the coarse body model's triangles
  /// don't show), and faded out beyond the part's band of height.
  void _inPart(Canvas canvas, Size size, PartMask? part, void Function() draw) {
    if (part == null) return draw();
    final k = size.width / frameWidth;
    Path triangles(List<List<Offset>> ts) {
      final path = Path();
      for (final t in ts) {
        // all wound the same way, so front and back triangles add up
        final a = t[0] * k, b = t[1] * k, c = t[2] * k;
        final cross = (b.dx - a.dx) * (c.dy - a.dy) - (b.dy - a.dy) * (c.dx - a.dx);
        path.addPolygon(cross >= 0 ? [a, b, c] : [a, c, b], true);
      }
      return path;
    }

    final soft = 6.0 * k;
    canvas.saveLayer(null, Paint());
    draw();
    final reach = part.reach;
    if (reach != null) {
      // kept to the surface within reach over the body, softly
      canvas.saveLayer(null, Paint()
        ..blendMode = BlendMode.dstIn
        ..imageFilter = ui.ImageFilter.blur(sigmaX: soft, sigmaY: soft));
      canvas.save();
      canvas.scale(k);
      canvas.drawVertices(reach, BlendMode.dst, Paint());
      canvas.restore();
      canvas.restore();
    }
    final keep = part.keep;
    if (keep != null) {
      canvas.drawPath(
          triangles(keep),
          Paint()
            ..blendMode = BlendMode.dstIn
            ..maskFilter = MaskFilter.blur(BlurStyle.normal, soft));
    }
    if (part.cut.isNotEmpty) {
      canvas.drawPath(
          triangles(part.cut),
          Paint()
            ..blendMode = BlendMode.dstOut
            ..maskFilter = MaskFilter.blur(BlurStyle.normal, soft));
    }
    final band = part.band;
    if (band != null) {
      final feather = 14.0 * k;
      final top = band.$1.isFinite ? band.$1 * k : -1e5, bottom = band.$2.isFinite ? band.$2 * k : 1e5;
      final from = math.max(-1e5, top - feather), to = math.min(1e5, bottom + feather);
      final rect = Rect.fromLTRB(-1e5, from, 1e5, to);
      final h = to - from;
      canvas.drawRect(
        rect,
        Paint()
          ..blendMode = BlendMode.dstIn
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: const [Color(0x00FFFFFF), Color(0xFFFFFFFF), Color(0xFFFFFFFF), Color(0x00FFFFFF)],
            stops: [
              0,
              band.$1.isFinite ? (2 * feather / h).clamp(0.0, 0.5) : 0,
              band.$2.isFinite ? (1 - 2 * feather / h).clamp(0.5, 1.0) : 1,
              1,
            ],
          ).createShader(rect),
      );
      // (outside the band entirely: nothing)
      canvas.drawRect(Rect.fromLTRB(-1e5, -1e5, 1e5, from), Paint()..blendMode = BlendMode.clear);
      canvas.drawRect(Rect.fromLTRB(-1e5, to, 1e5, 1e5), Paint()..blendMode = BlendMode.clear);
    }
    canvas.restore();
  }


  /// An orb of moving mist in [colours] (deep, lighter, near-white) at [sp].
  void _orbAt(Canvas canvas, Size size, Projected sp, double radius, List<Color> colours, Color flat,
      double opacity, bool clipped) {
    final k = size.width / frameWidth;
    final c = sp.at * k;
    final r = radius * sp.scale * k;
    if (r <= 0.5) return;
    final light = (1 - 0.45 * ((sp.back + 0.2) / 0.8).clamp(0.0, 1.0)) * opacity;
    final ms = orb;
    if (ms != null) {
      // the orb shader draws round the middle of its own square
      final side = r * 4.4;
      var i = 0;
      void f(double v) => ms.setFloat(i++, v);
      f(side);
      f(side);
      f(r);
      f(time);
      for (final col in colours) {
        f(col.r);
        f(col.g);
        f(col.b);
      }
      f(1); // concentrated
      canvas.saveLayer(null, Paint()..color = Color.fromRGBO(255, 255, 255, light));
      canvas.save();
      canvas.translate(c.dx - side / 2, c.dy - side / 2);
      canvas.drawRect(Rect.fromLTWH(0, 0, side, side), Paint()..shader = ms);
      canvas.restore();
      // only inside the body: keep it where this frame's silhouette is
      final mask = mapA;
      if (clipped && mask != null) {
        canvas.drawImageRect(
          mask,
          Rect.fromLTWH(0, 0, mask.width.toDouble(), mask.height.toDouble()),
          Offset.zero & size,
          Paint()
            ..blendMode = BlendMode.dstIn
            ..filterQuality = FilterQuality.medium,
        );
      }
      canvas.restore();
      return;
    }
    final col = flat;
    Color o(Color x, double a) => x.withValues(alpha: a * light);
    canvas.drawCircle(
      c,
      r * 1.7,
      Paint()
        ..blendMode = BlendMode.screen
        ..shader = RadialGradient(colors: [o(col, 0.45), o(col, 0.0)]).createShader(
          Rect.fromCircle(center: c, radius: r * 1.7),
        ),
    );
    canvas.drawCircle(
      c,
      r,
      Paint()
        ..blendMode = BlendMode.screen
        ..shader = RadialGradient(
          center: const Alignment(-0.35, -0.4),
          radius: 1.15,
          colors: [o(Colors.white, 0.95), o(col, 0.85), o(col, 0.45), o(col, 0.15)],
          stops: const [0, 0.35, 0.8, 1],
        ).createShader(Rect.fromCircle(center: c, radius: r)),
    );
  }

  @override
  bool shouldRepaint(_GlassFigurePainter old) => true;
}
