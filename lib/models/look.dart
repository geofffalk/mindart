import 'dart:convert';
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
    this.growSeconds = 2.5,
    this.size = 0.15,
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

/// A meditation's look (Inner Lands).
class MeditationLook {
  /// 'route' (mist travelling through the body: Quick Scan), 'regions'
  /// (areas filling with mist: Body Scan), 'choose' (a place chosen inside
  /// it), or null (no glass figure).
  final String? figure;
  /// The body turns slowly, once every [turnSeconds].
  final bool turning;
  final double turnSeconds;
  /// The mist's two colours (areas and the travelling mist).
  final List<Color> mist;
  /// The horizon of light behind the feet opens when this area's step
  /// begins (null: never), glowing [horizonGlowAway] as bright once the
  /// steps have moved on from it.
  final String? horizonAt;
  final double horizonGlowAway;
  final OrbLook orb;
  /// The breathing guide: its colour, and the length of one breath.
  final Color guideColour;
  final double breathSeconds;
  /// The bubble (Balloon): its size (fraction of the width) and how long
  /// it takes to rise away.
  final double bubbleSize;
  final double bubbleRiseSeconds;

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
    this.bubbleSize = 0.15,
    this.bubbleRiseSeconds = 9,
  });

  static MeditationLook fromJson(Object? v) {
    if (v is! Map) return const MeditationLook();
    const d = MeditationLook();
    final horizon = v['horizon'];
    final bubble = v['bubble'];
    return MeditationLook(
      figure: v['figure'] as String?,
      turning: v['turning'] as bool? ?? d.turning,
      turnSeconds: _num(v['turnSeconds']) ?? d.turnSeconds,
      mist: _colours(v['mist']) ?? d.mist,
      horizonAt: horizon is Map ? horizon['at'] as String? : null,
      horizonGlowAway: horizon is Map ? _num(horizon['glowAway']) ?? d.horizonGlowAway : d.horizonGlowAway,
      orb: OrbLook.fromJson(v['orb']),
      guideColour: v['guideColour'] is String ? colourOf(v['guideColour'] as String) : d.guideColour,
      breathSeconds: _num(v['breathSeconds']) ?? d.breathSeconds,
      bubbleSize: bubble is Map ? _num(bubble['size']) ?? d.bubbleSize : d.bubbleSize,
      bubbleRiseSeconds: bubble is Map ? _num(bubble['riseSeconds']) ?? d.bubbleRiseSeconds : d.bubbleRiseSeconds,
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

  const StepLook({this.area, this.mist, this.turning, this.guide, this.choose, this.breath, this.bubble});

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
    );
  }
}
