import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui';

/// How Inner Lands' glass figure looks and moves, from the meditation
/// configs: named body areas (assets/meditations/areas.json), each
/// meditation's own look (`look` at its top level) and each step's (`look`
/// on a segment). Every value has a default that matches the app as it was
/// before these were configurable, so a config only states what it changes.

/// '#RRGGBB' (or '#AARRGGBB') -> a colour.
Color colourOf(String hex) {
  var h = hex.replaceFirst('#', '');
  if (h.length == 6) h = 'FF$h';
  return Color(int.parse(h, radix: 16));
}

List<Color>? _colours(Object? v) => v is List ? [for (final c in v) colourOf(c as String)] : null;
(double, double)? _pair(Object? v) =>
    v is List && v.length == 2 ? ((v[0] as num).toDouble(), (v[1] as num).toDouble()) : null;
double? _num(Object? v) => v is num ? v.toDouble() : null;

/// A named area of the glass body: a window on its route maps (feet 0 ..
/// torso .. arms .. neck to crown 1.16) and, for Body Scan's areas, the
/// height of its middle (a fraction of the body's height).
class BodyArea {
  final (double, double) route;
  final double? centre;
  const BodyArea(this.route, [this.centre]);
}

class BodyAreas {
  BodyAreas._();
  static const asset = 'assets/meditations/areas.json';
  static Map<String, BodyArea> _all = const {};

  static void use(String source) {
    final j = jsonDecode(source) as Map<String, dynamic>;
    _all = {
      for (final e in (j['areas'] as Map<String, dynamic>).entries)
        e.key: BodyArea(_pair((e.value as Map)['route'])!, _num((e.value as Map)['centre'])),
    };
  }

  static BodyArea? of(String? name) => name == null ? null : _all[name];
  static Iterable<String> get names => _all.keys;
}

/// The mist in an area: its two colours (it swirls between them), changing
/// to [to] over [changeSeconds], and its strength going from the first of
/// [strength] to the second over [strengthSeconds] (delay, duration).
class MistLook {
  final List<Color> from;
  final List<Color>? to;
  final double changeSeconds;
  final (double, double) strength;
  final (double, double) strengthSeconds;

  const MistLook({
    required this.from,
    this.to,
    this.changeSeconds = 4,
    this.strength = (1, 1),
    this.strengthSeconds = (0, 4),
  });

  static MistLook? fromJson(Object? v) {
    if (v is! Map) return null;
    return MistLook(
      from: _colours(v['colours'])!,
      to: _colours(v['to']),
      changeSeconds: _num(v['changeSeconds']) ?? 4,
      strength: _pair(v['strength']) ?? (1, 1),
      strengthSeconds: _pair(v['strengthSeconds']) ?? (0, 4),
    );
  }

  static double _smooth(double x) {
    final k = x.clamp(0.0, 1.0);
    return k * k * (3 - 2 * k);
  }

  /// The colours and strength [t] seconds into the step.
  (Color, Color, double) at(double t) {
    final k = to == null ? 0.0 : _smooth(t / changeSeconds);
    Color c(int i) => to == null ? from[i % from.length] : Color.lerp(from[i % from.length], to![i % to!.length], k)!;
    final (delay, length) = strengthSeconds;
    final s = strength.$1 + (strength.$2 - strength.$1) * _smooth((t - delay) / (length <= 0 ? 1 : length));
    return (c(0), c(1), s);
  }
}

/// The place chosen in the body by pressing and holding: an orb of mist.
class OrbLook {
  /// Deep, lighter, near-white.
  final List<Color> colours;
  /// Held on past full size, its colour moves through the spectrum.
  final bool holdCycles;
  final double cycleSeconds;
  final double growSeconds;
  /// Its largest radius, and its centre's depth into the body under the
  /// finger (fraction of the way through), in the body's metres.
  final double size;
  final double depth;

  const OrbLook({
    this.colours = const [Color(0xFF3D7BFF), Color(0xFF38D6F5), Color(0xFFE4F3FF)],
    this.holdCycles = true,
    this.cycleSeconds = 18,
    // (user: twice as fast and twice as big as Mind Art's circle, since it's
    // diffuse; then it cycles through colours if [holdCycles])
    this.growSeconds = 1.25,
    this.size = 0.3,
    this.depth = 0.25,
  });

  static OrbLook fromJson(Object? v) {
    if (v is! Map) return const OrbLook();
    const d = OrbLook();
    return OrbLook(
      colours: _colours(v['colours']) ?? d.colours,
      holdCycles: v['holdCycles'] as bool? ?? d.holdCycles,
      cycleSeconds: _num(v['cycleSeconds']) ?? d.cycleSeconds,
      growSeconds: _num(v['growSeconds']) ?? d.growSeconds,
      size: _num(v['size']) ?? d.size,
      depth: _num(v['depth']) ?? d.depth,
    );
  }
}

/// Breathing a colour in (Colour Breathing).
class BreathLook {
  /// 'nostrils' or 'mouth'.
  final String enter;
  /// The windpipe divides and the lungs fill and swell.
  final bool lungs;
  /// Then: 'body' (it diffuses through the whole body, soaking into the
  /// chosen place) or 'place' (it flows from the lungs to the chosen place
  /// and gathers there).
  final String then;
  /// The colour breathed in: 'chosen' (picked by holding the guide) or a
  /// colour; and the one breathed out: 'place' (the chosen place's old
  /// colour), a colour, or 'none'.
  final String inColour;
  final String outColour;

  const BreathLook({
    this.enter = 'nostrils',
    this.lungs = true,
    this.then = 'body',
    this.inColour = 'chosen',
    this.outColour = 'place',
  });

  static BreathLook? fromJson(Object? v) {
    if (v is! Map) return null;
    const d = BreathLook();
    return BreathLook(
      enter: v['enter'] as String? ?? d.enter,
      lungs: v['lungs'] as bool? ?? d.lungs,
      then: v['then'] as String? ?? d.then,
      inColour: v['in'] as String? ?? d.inColour,
      outColour: v['out'] as String? ?? d.outColour,
    );
  }
}

/// Roots growing from the soles of the feet, spreading through the ground
/// (Roots, Tree of Life): over [growSeconds] from the step's start, or
/// already grown (null).
class RootsLook {
  final double? growSeconds;
  final List<Color> colours;
  /// Tendrils of light growing in from the horizon to meet the roots (their
  /// colours; null = none).
  final List<Color>? tendrils;
  const RootsLook({this.growSeconds, this.colours = const [Color(0xFFFFB45A), Color(0xFFC8783A)], this.tendrils});

  static RootsLook? fromJson(Object? v) {
    if (v is! Map) return null;
    return RootsLook(
      growSeconds: _num(v['growSeconds']),
      colours: _colours(v['colours']) ?? const RootsLook().colours,
      tendrils: _colours(v['tendrils']),
    );
  }
}

/// An orb of mist placed in or around the body (Backpack's pack on the
/// back, the stones set down, Tree of Life's fruit): at [at] (x, y in
/// metres, height as a fraction of the body's; the face is towards -y),
/// its radius going from the first of [size] to the second over
/// [seconds]; kept to the body's silhouette with [clip].
class PlacedOrb {
  final (double, double, double) at;
  final (double, double) size;
  final double seconds;
  final List<Color> colours;
  /// The colours it changes to over [seconds] (null: it keeps its own).
  final List<Color>? toColours;
  final bool clip;
  /// Circling the body instead of staying at [at] (Moons).
  final OrbitLook? orbit;
  /// Stays where it is on the screen as the body turns (the body's front
  /// as it faces the viewer at the start), instead of turning with it.
  final bool fixed;
  /// 'mist' (an orb of moving mist) or 'moon' (a softly lit sphere that
  /// glows like a star when small and far).
  final String style;
  const PlacedOrb({
    required this.at,
    required this.size,
    this.seconds = 3,
    required this.colours,
    this.toColours,
    this.clip = false,
    this.orbit,
    this.style = 'mist',
    this.fixed = false,
  });

  static PlacedOrb fromJson(Map v) {
    final a = v['at'] as List;
    final sz = v['size'];
    return PlacedOrb(
      at: ((a[0] as num).toDouble(), (a[1] as num).toDouble(), (a[2] as num).toDouble()),
      size: sz is num ? (sz.toDouble(), sz.toDouble()) : _pair(sz)!,
      seconds: _num(v['seconds']) ?? 3,
      colours: _colours(v['colours']) ?? const OrbLook().colours,
      toColours: _colours(v['to']),
      clip: v['clip'] as bool? ?? false,
      orbit: OrbitLook.fromJson(v['orbit']),
      style: v['style'] as String? ?? 'mist',
      fixed: v['fixed'] as bool? ?? false,
    );
  }

  double _k(double t) => MistLook._smooth(t / (seconds <= 0 ? 1 : seconds));

  /// Its radius [t] seconds into the step.
  double radiusAt(double t) => size.$1 + (size.$2 - size.$1) * _k(t);

  /// Its colours [t] seconds into the step.
  List<Color> coloursAt(double t) {
    final to = toColours;
    if (to == null) return colours;
    final k = _k(t);
    return [for (var i = 0; i < colours.length; i++) Color.lerp(colours[i], to[i % to.length], k)!];
  }

  /// Where it is [t] seconds into the step, [clock] seconds into the
  /// meditation (x, y in metres, height as a fraction of the body's).
  (double, double, double) positionAt(double t, double clock) {
    final o = orbit;
    if (o == null) return at;
    final k = _k(t);
    final r = o.radius.$1 + (o.radius.$2 - o.radius.$1) * k;
    final h = o.height.$1 + (o.height.$2 - o.height.$1) * k;
    final a = 2 * math.pi * (o.phase + clock / o.periodSeconds);
    return (r * math.cos(a), r * math.sin(a), h);
  }
}

/// A circle round the body (about its upright middle): its radius and
/// height (a fraction of the body's) going from the first to the second of
/// each over the orb's [PlacedOrb.seconds], once round every
/// [periodSeconds], starting [phase] of the way round.
class OrbitLook {
  final (double, double) radius;
  final (double, double) height;
  final double periodSeconds;
  final double phase;
  const OrbitLook({required this.radius, required this.height, this.periodSeconds = 24, this.phase = 0});

  static OrbitLook? fromJson(Object? v) {
    if (v is! Map) return null;
    (double, double) pairOrOne(Object? x) => x is num ? (x.toDouble(), x.toDouble()) : _pair(x)!;
    return OrbitLook(
      radius: pairOrOne(v['radius']),
      height: pairOrOne(v['height']),
      periodSeconds: _num(v['periodSeconds']) ?? 24,
      phase: _num(v['phase']) ?? 0,
    );
  }
}

/// A light in the horizon scene (Envision): at [at] (fractions of the area,
/// x across, y down), moving to [moveTo] and its radius (a fraction of the
/// width) going from the first of [size] to the second over [seconds];
/// 'mist' (moving mist), 'moon' (a lit sphere) or 'star' (a bright point).
class SceneLight {
  final (double, double) at;
  final (double, double)? moveTo;
  final (double, double) size;
  final double seconds;
  final List<Color> colours;
  final List<Color>? toColours;
  final String style;
  const SceneLight({
    required this.at,
    this.moveTo,
    required this.size,
    this.seconds = 4,
    required this.colours,
    this.toColours,
    this.style = 'mist',
  });

  static SceneLight fromJson(Map v) {
    final sz = v['size'];
    return SceneLight(
      at: _pair(v['at'])!,
      moveTo: _pair(v['moveTo']),
      size: sz is num ? (sz.toDouble(), sz.toDouble()) : _pair(sz)!,
      seconds: _num(v['seconds']) ?? 4,
      colours: _colours(v['colours']) ?? const OrbLook().colours,
      toColours: _colours(v['to']),
      style: v['style'] as String? ?? 'mist',
    );
  }

  double _k(double t) => MistLook._smooth(t / (seconds <= 0 ? 1 : seconds));
  double sizeAt(double t) => size.$1 + (size.$2 - size.$1) * _k(t);
  (double, double) positionAt(double t) {
    final m = moveTo;
    if (m == null) return at;
    final k = _k(t);
    return (at.$1 + (m.$1 - at.$1) * k, at.$2 + (m.$2 - at.$2) * k);
  }

  List<Color> coloursAt(double t) {
    final to = toColours;
    if (to == null) return colours;
    final k = _k(t);
    return [for (var i = 0; i < colours.length; i++) Color.lerp(colours[i], to[i % to.length], k)!];
  }
}

/// A path of light in the horizon scene through [points] (fractions of the
/// area), drawn along over [growSeconds] (null: already there), [width] a
/// fraction of the area's width.
class ScenePath {
  final List<(double, double)> points;
  final double? growSeconds;
  final List<Color> colours;
  final double width;
  const ScenePath({required this.points, this.growSeconds, required this.colours, this.width = 0.008});

  static ScenePath fromJson(Map v) => ScenePath(
        points: [for (final p in v['points'] as List) _pair(p)!],
        growSeconds: _num(v['growSeconds']),
        colours: _colours(v['colours']) ?? const [Color(0xFFFFD9A0)],
        width: _num(v['width']) ?? 0.008,
      );

  /// How much of it shows [t] seconds into the step (0..1).
  double shownAt(double t) {
    final g = growSeconds;
    return g == null ? 1 : MistLook._smooth(t / g);
  }
}

/// A meditation's look (Inner Lands).
class MeditationLook {
  /// 'route' (mist travelling through the body: Quick Scan), 'regions'
  /// (areas filling with mist: Body Scan), 'choose' (a place chosen inside
  /// it), 'mandala' (no body: feelings placed on a circle), 'horizon' (no
  /// body: a horizon of light with the steps' lights and paths), or null
  /// (no glass figure).
  final String? figure;
  /// The body turns slowly, once every [turnSeconds].
  final bool turning;
  final double turnSeconds;
  /// The mist's two colours (areas and the travelling mist).
  final List<Color> mist;
  /// The horizon of light behind the feet opens when this area's step
  /// begins ('always': as soon as the body has arrived; null: never), glowing [horizonGlowAway] as bright once the
  /// steps have moved on from it.
  final String? horizonAt;
  final double horizonGlowAway;
  final OrbLook orb;
  /// The breathing guide: its colour, and the length of one breath.
  final Color guideColour;
  final double breathSeconds;
  /// The share of a breath that is the in-breath (0.5: as long in as out;
  /// 0.4: a longer out-breath, 4 in / 6 out).
  final double breathIn;

  /// The breathing guide's size at [phase] (0..1 through one breath): from
  /// 0.6 (out) to 1.4 (in), growing for the in-breath, shrinking for the out.
  double breathScale(double phase) => phase < breathIn
      ? 0.6 + 0.8 * (phase / breathIn)
      : 1.4 - 0.8 * ((phase - breathIn) / (1 - breathIn));
  /// Extra room shown below the feet (a fraction of the frame's height), for
  /// what grows into the ground (Roots).
  final double roomBelow;

  /// The bubble (Balloon): its size (fraction of the width) and how long
  /// it takes to rise away.
  final double bubbleSize;
  final double bubbleRiseSeconds;

  /// Led by the BreathSense glasses: every breath shown is the wearer's own
  /// (lib/glasses/breath_follower.dart), the glasses' lights keep quiet.
  final bool glasses;

  const MeditationLook({
    this.figure,
    this.turning = true,
    this.turnSeconds = 36,
    this.mist = const [Color(0xFF2EE6FF), Color(0xFF3D7BFF)],
    this.horizonAt,
    this.horizonGlowAway = 0.4,
    this.orb = const OrbLook(),
    this.guideColour = const Color(0xFF3D7BFF),
    this.breathSeconds = 10,
    this.breathIn = 0.5,
    this.bubbleSize = 0.15,
    this.bubbleRiseSeconds = 9,
    this.roomBelow = 0,
    this.glasses = false,
  });

  static MeditationLook fromJson(Object? v) {
    if (v is! Map) return const MeditationLook();
    const d = MeditationLook();
    final horizon = v['horizon'];
    final bubble = v['bubble'];
    final figure = v['figure'] as String?;
    return MeditationLook(
      figure: figure,
      turning: v['turning'] as bool? ?? d.turning,
      turnSeconds: _num(v['turnSeconds']) ?? d.turnSeconds,
      mist: _colours(v['mist']) ?? d.mist,
      // (user: every meditation with the glass body shows the horizon once
      // the body has arrived, unless its look says when)
      horizonAt: horizon is Map
          ? horizon['at'] as String?
          : (const {'route', 'regions', 'choose'}.contains(figure) ? 'always' : null),
      horizonGlowAway: horizon is Map ? _num(horizon['glowAway']) ?? d.horizonGlowAway : d.horizonGlowAway,
      orb: OrbLook.fromJson(v['orb']),
      guideColour: v['guideColour'] is String ? colourOf(v['guideColour'] as String) : d.guideColour,
      breathSeconds: _num(v['breathSeconds']) ?? d.breathSeconds,
      breathIn: _num(v['breathIn']) ?? d.breathIn,
      bubbleSize: bubble is Map ? _num(bubble['size']) ?? d.bubbleSize : d.bubbleSize,
      bubbleRiseSeconds: bubble is Map ? _num(bubble['riseSeconds']) ?? d.bubbleRiseSeconds : d.bubbleRiseSeconds,
      roomBelow: _num(v['roomBelow']) ?? 0,
      glasses: v['glasses'] as bool? ?? false,
    );
  }
}

/// One step's look (Inner Lands): only what differs from the meditation's.
class StepLook {
  /// The body area its mist fills (an areas.json name), over the step's
  /// own graphic.
  final String? area;
  final MistLook? mist;
  /// Overrides the meditation's turning for this step.
  final bool? turning;
  /// The breathing guide: 'centre' or 'corner'; null = none.
  final String? guide;
  /// 'colour': holding the guide picks the colour breathed in.
  final String? choose;
  final BreathLook? breath;
  /// 'hold': the latest drawing in a glass bubble, swiped up to let go;
  /// 'away': it rises into the stars (let go now if it wasn't).
  final String? bubble;
  final RootsLook? roots;
  /// Mist rising through the body from the feet to the crown over this
  /// many seconds (the travelling mist of Quick Scan), in the mist colours.
  final double? riseSeconds;
  /// Seconds into the step before it starts rising (the body arriving).
  final double riseDelay;
  /// The part of the way it travels in this step (0 = entering at the feet,
  /// 1 = gone out through the crown), so a journey can be split over several
  /// steps, each with its own words (Quick Body Scan).
  final double riseFrom, riseTo;
  /// 'named' (step look `marks`): the feelings placed so far each show their
  /// word beside them (Body Map's whole map).
  final bool namesMarks;

  /// A journey split over steps (from/to given): Paper's wash should reach
  /// each part with the words too (see [onPaper]).
  bool get risesInParts => riseFrom != 0 || riseTo != 1;

  /// The glass mist's place on the way, [p], as Paper's wash takes it: the
  /// glass mist's leading edge is at 1.32 p along route maps whose neck and
  /// head are shifted on by its 0.16 length (it leaves the hands before it
  /// jumps to the neck); Paper's wash leads at its progress on the plain
  /// route. So the wash waits in the arms while the mist leaves the hands,
  /// then carries on up the neck.
  static double onPaper(double p) {
    final head = p * 1.32;
    if (head <= 0.8) return head;
    if (head < 0.96) return 0.8;
    return head - 0.16;
  }

  /// How far along the way the rising mist is [elapsed] seconds into the step.
  double riseAt(double elapsed) =>
      riseFrom + (riseTo - riseFrom) * ((elapsed - riseDelay) / riseSeconds!).clamp(0.0, 1.0);
  final List<PlacedOrb> orbs;
  /// The chosen place, answering the step's words (review G4): growing to
  /// [orbGrow] times its size over the step ("let it grow"), and with
  /// [orbPulse] rising and falling with the breathing guide ("feel it rise
  /// and fall"). Step look "orb": {"grow": 1.3, "pulse": "breath"}.
  final double orbGrow;
  final bool orbPulse;
  /// The horizon scene's lights and paths (figure 'horizon').
  final List<SceneLight> lights;
  final List<ScenePath> paths;
  /// 'nebula': the drawings in the horizon scene rise into the sky and
  /// burst into nebulae of their own colours.
  final String? drawings;
  /// Clearing a Space's stones (review #19): 'add' (the person sets each
  /// concern down as a stone on the ground beside the figure, and slides it
  /// out as far as feels right), 'keep' (they stay), 'back' (tap one to bring
  /// it back near).
  final String? stones;
  /// Tree of Life's tree of light on the figure (review #18): 'branches'
  /// (they grow out and up from the shoulders), 'leaves' / 'fruit' (the
  /// person taps to add one for each person who matters / each gift
  /// received), 'keep'.
  final String? tree;
  /// Wish and the Way (review #27): 'draw' (the person traces the way with a
  /// finger, through or round the obstacle), 'keep' (it stays).
  final String? trace;
  /// Inner Weather (review #27): 'choose' (the person picks the weather that
  /// is like how they feel: it plays softly over the scene), 'show', 'kinder'
  /// (a slider eases it, only as far as feels right).
  final String? weather;
  /// The person moves the scene on (review #27, Best Possible Self and
  /// Rehearsal): the scene's lights move only while they hold the button
  /// labelled [drive] ("Bring up the dawn", "Walk on").
  final String? drive;
  /// Inner Helper: 'invite' (the helper, a presence of stars, comes beside
  /// the body when the person taps "It's here"), 'show'.
  final String? presence;
  /// Mask: 'lift' = the outside page (drawing 1) lifts and turns over like a
  /// mask, showing the page underneath with the outside faintly through it.
  final String? flip;

  // ---- with the glasses (lib/glasses/)
  /// Breath Calming: a cloud of mist breathed down the body, its height
  /// going from the first to the second over the step's out-breaths (1 the
  /// crown, 0 the soles, below 0 into the earth).
  final (double, double)? descend;
  /// A scene drawn by the body (SignalScene): 'ridge', 'shore', 'tides',
  /// 'sky'; [signalLayer] which range is being drawn (null: just shown).
  final String? signal;
  final int? signalLayer;
  /// The drawing just made lies on the sand (Long Shore).
  final bool onSand;
  /// The chosen place beats with the heart.
  final bool heartPulse;
  /// 'heart' or 'guide': what the glasses' lights do (else dark).
  final String? glassesLights;
  /// A way out of attending to the heart, always there: this label.
  final String? toFeet;
  /// The day's stirred-up times are offered to choose from.
  final bool moments;

  const StepLook({
    this.area,
    this.mist,
    this.turning,
    this.guide,
    this.choose,
    this.breath,
    this.bubble,
    this.roots,
    this.riseSeconds,
    this.riseDelay = 0,
    this.riseFrom = 0,
    this.riseTo = 1,
    this.namesMarks = false,
    this.orbs = const [],
    this.orbGrow = 1,
    this.orbPulse = false,
    this.lights = const [],
    this.paths = const [],
    this.drawings,
    this.stones,
    this.tree,
    this.trace,
    this.weather,
    this.drive,
    this.presence,
    this.flip,
    this.descend,
    this.signal,
    this.signalLayer,
    this.onSand = false,
    this.heartPulse = false,
    this.glassesLights,
    this.toFeet,
    this.moments = false,
  });

  static const none = StepLook();

  static StepLook fromJson(Object? v) {
    if (v is! Map) return none;
    return StepLook(
      area: v['area'] as String?,
      mist: MistLook.fromJson(v['mist']),
      turning: v['turning'] as bool?,
      guide: v['guide'] as String?,
      choose: v['choose'] as String?,
      breath: BreathLook.fromJson(v['breath']),
      bubble: v['bubble'] as String?,
      roots: RootsLook.fromJson(v['roots']),
      riseSeconds: _num((v['rise'] as Map?)?['seconds']),
      riseDelay: _num((v['rise'] as Map?)?['delay']) ?? 0,
      riseFrom: _num((v['rise'] as Map?)?['from']) ?? 0,
      riseTo: _num((v['rise'] as Map?)?['to']) ?? 1,
      namesMarks: v['marks'] == 'named',
      orbs: [for (final o in (v['orbs'] as List?) ?? const []) PlacedOrb.fromJson(o as Map)],
      orbGrow: v['orb'] is Map ? _num((v['orb'] as Map)['grow']) ?? 1 : 1,
      orbPulse: v['orb'] is Map && (v['orb'] as Map)['pulse'] == 'breath',
      lights: [for (final o in (v['lights'] as List?) ?? const []) SceneLight.fromJson(o as Map)],
      paths: [for (final o in (v['paths'] as List?) ?? const []) ScenePath.fromJson(o as Map)],
      drawings: v['drawings'] as String?,
      stones: v['stones'] as String?,
      tree: v['tree'] as String?,
      trace: v['trace'] as String?,
      weather: v['weather'] as String?,
      drive: v['drive'] as String?,
      presence: v['presence'] as String?,
      flip: v['flip'] as String?,
      descend: _pair(v['descend']),
      signal: v['signal'] is Map ? (v['signal'] as Map)['kind'] as String? : v['signal'] as String?,
      signalLayer: v['signal'] is Map ? (v['signal'] as Map)['layer'] as int? : null,
      onSand: v['onSand'] as bool? ?? false,
      heartPulse: v['orb'] is Map && (v['orb'] as Map)['pulse'] == 'heart',
      glassesLights: v['glassesLights'] as String?,
      toFeet: v['toFeet'] as String?,
      moments: v['moments'] as bool? ?? false,
    );
  }
}
