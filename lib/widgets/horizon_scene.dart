import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../models/look.dart';
import 'glass_bubble.dart';
import '../config/flavor.dart';
import 'watercolour_bloom.dart';
import 'watercolour_release.dart';
import 'mist_orb.dart';

/// Envision (Inner Lands): a horizon of light across deep space, with no
/// body: lights on or above it (a wish, the dawn of a future, a future self
/// coming nearer, a seed) and paths of light towards them, as the step's
/// look describes. Positions are fractions of this area (x across, y down);
/// sizes fractions of its width. Moving and growing over the step.
class HorizonScene extends StatefulWidget {
  /// The horizon's height (fraction of the area, from the top).
  final double horizon;
  final List<SceneLight> lights;
  final List<ScenePath> paths;
  /// Seconds into the step (asked each frame).
  final double Function() elapsed;
  /// The drawings made so far, each in a glass sphere floating just in
  /// front of the horizon; [fresh] (an index) was just made: it arrives
  /// large in the middle, then drifts to its place. Tap one to bring it
  /// close; tap again to send it back.
  final List<ui.Image> drawings;
  final int? fresh;
  /// Let the drawings go: each sphere rises into the sky and bursts, its
  /// colours spreading into a nebula that stays, drifting.
  final bool release;

  const HorizonScene({
    super.key,
    this.horizon = 0.62,
    required this.lights,
    required this.paths,
    required this.elapsed,
    this.drawings = const [],
    this.fresh,
    this.release = false,
  });

  @override
  State<HorizonScene> createState() => _HorizonSceneState();
}

class _HorizonSceneState extends State<HorizonScene> with TickerProviderStateMixin {
  late final Ticker _ticker;
  double _time = 0;
  /// Per drawing: 0 = in its place, 1 = close (large in the middle).
  final _close = <int, AnimationController>{};
  int? _closeOne;
  Timer? _settle;

  AnimationController _ctrl(int i) => _close.putIfAbsent(
      i, () => AnimationController(vsync: this, duration: const Duration(milliseconds: 900)));

  void _bringClose(int? i) {
    _closeOne = i;
    for (var k = 0; k < widget.drawings.length; k++) {
      k == i
          ? _ctrl(k).animateTo(1, curve: Curves.easeOutCubic)
          : _ctrl(k).animateBack(0, curve: Curves.easeInOutCubic);
    }
  }

  void _arrive(int? i) {
    if (i == null) return;
    _closeOne = i;
    _ctrl(i).value = 1;
    _settle?.cancel();
    _settle = Timer(const Duration(milliseconds: 1600), () {
      if (mounted && _closeOne == i) _bringClose(null);
    });
  }

  // letting go: seconds since it began (null: not yet), and each drawing's
  // specks of colour (sampled from its pixels)
  double? _releasedAt;
  final _specks = <int, List<_Speck>>{};

  /// Paper: each drawing's colours, softened, for its wash.
  final _soft = <int, ui.Image>{};

  void _startRelease() {
    _releasedAt = _time;
    _bringClose(null);
    if (Look.paper) {
      WatercolourRelease.load().then((_) {
        if (mounted) setState(() {});
      });
      for (var i = 0; i < widget.drawings.length; i++) {
        WatercolourRelease.soften(widget.drawings[i]).then((img) {
          if (mounted) setState(() => _soft[i] = img);
        });
      }
    }
    for (var i = 0; i < widget.drawings.length; i++) {
      _sample(widget.drawings[i], i).then((sp) {
        if (mounted) setState(() => _specks[i] = sp);
      });
    }
  }

  /// A few hundred specks of [image]'s own colours, from where they are in
  /// it (relative to its middle, in its radius), each with a direction and
  /// speed to burst out with.
  static Future<List<_Speck>> _sample(ui.Image image, int seed) async {
    final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
    if (data == null) return const [];
    final w = image.width, h = image.height;
    final rnd = math.Random(seed + 3);
    final out = <_Speck>[];
    for (var tries = 0; tries < 20000 && out.length < 520; tries++) {
      final x = rnd.nextInt(w), y = rnd.nextInt(h);
      final o = (y * w + x) * 4;
      final a = data.getUint8(o + 3);
      if (a < 60) continue;
      final at = Offset((x - w / 2) / (math.max(w, h) / 2), (y - h / 2) / (math.max(w, h) / 2));
      final angle = math.atan2(at.dy, at.dx) + (rnd.nextDouble() - 0.5) * 1.2;
      out.add(_Speck(
        at,
        Offset(math.cos(angle), math.sin(angle)) * (0.6 + rnd.nextDouble() * 1.8),
        _glow(Color.fromARGB(255, data.getUint8(o), data.getUint8(o + 1), data.getUint8(o + 2))),
        rnd.nextDouble(),
      ));
    }
    return out;
  }

  /// A drawing's colour as nebula light: richer and brighter (pale or grey
  /// marks still glow, gently tinted). On paper: as pigment, a touch deeper.
  static Color _glow(Color c) {
    if (Look.paper) {
      // greys would only read as dirt: the sky takes them, tinting them blue
      final h = HSVColor.fromColor(c);
      final grey = (1 - h.saturation / 0.25).clamp(0.0, 1.0);
      final tinted = HSVColor.fromColor(Color.lerp(c, const Color(0xFF7FA8D8), 0.7 * grey)!);
      return tinted.withSaturation(math.min(1.0, tinted.saturation * 1.3 + 0.1)).withValue(math.min(0.9, math.max(0.55, tinted.value))).toColor();
    }
    final hsv = HSVColor.fromColor(c);
    return hsv
        .withSaturation(math.min(1.0, hsv.saturation * 1.6 + 0.15))
        .withValue(math.max(0.75, hsv.value))
        .toColor();
  }

  @override
  void initState() {
    super.initState();
    _ticker = createTicker((e) => setState(() => _time = e.inMicroseconds / 1e6))..start();
    _arrive(widget.fresh);
    if (widget.release) WidgetsBinding.instance.addPostFrameCallback((_) => _startRelease());
  }

  @override
  void didUpdateWidget(HorizonScene old) {
    super.didUpdateWidget(old);
    if (widget.fresh != old.fresh) _arrive(widget.fresh);
    if (widget.release && !old.release) _startRelease();
    if (!widget.release && old.release) {
      _releasedAt = null; // (going back)
      _specks.clear();
    }
  }

  /// Letting go: how far each sphere has risen (0..1) and how far it has
  /// burst into a nebula (0..1), [secs] after it began.
  static const _riseFor = 2.8, _burstFor = 6.0;
  (double, double) _releasePhase(int i) {
    final (rise, burst, _) = _releaseTimes(i);
    return (rise, burst);
  }

  /// As [_releasePhase], with the seconds since its nebula finished
  /// bursting (it lives on: sparkling, glowing, then fading away).
  (double, double, double) _releaseTimes(int i) {
    final r = _releasedAt;
    if (r == null) return (0, 0, 0);
    // (on paper the colours run into the sky: the same timing)
    final t = _time - r - i * 0.9; // one after the other
    final rise = Curves.easeInOutCubic.transform((t / _riseFor).clamp(0.0, 1.0));
    final burst = ((t - _riseFor) / _burstFor).clamp(0.0, 1.0);
    final after = math.max(0.0, t - _riseFor - _burstFor);
    return (rise, burst, after);
  }

  /// Where drawing [i] becomes a nebula: up in the sky, spread across.
  Offset _skyAt(int i, int n, double w, double h) {
    // off to the sides, clear of what's in the middle of the sky
    final x = n == 1 ? 0.28 : 0.24 + 0.52 * i / (n - 1);
    return Offset(x * w, h * (0.3 + 0.06 * (i % 2)));
  }

  @override
  void dispose() {
    _settle?.cancel();
    _ticker.dispose();
    for (final c in _close.values) {
      c.dispose();
    }
    super.dispose();
  }

  /// Where drawing [i] of [n] floats, and how big: spread across the
  /// foreground just below the horizon; when close, large in the middle.
  (Offset, double) _place(int i, int n, double w, double h) {
    final r = math.min(w * (n > 2 ? 0.12 : 0.15), h * 0.11);
    final x = n == 1 ? 0.5 : 0.18 + 0.64 * i / (n - 1);
    final y = widget.horizon + 0.16;
    final bob = math.sin(_time * 0.8 + i * 2.1) * h * 0.006;
    var place = (Offset(x * w, y * h + bob), r);
    final (rise, _) = _releasePhase(i);
    if (rise > 0) {
      place = (Offset.lerp(place.$1, _skyAt(i, n, w, h), rise)!, place.$2 * (1 - 0.35 * rise));
    }
    final k = _close[i]?.value ?? 0;
    if (k <= 0) return place;
    final big = (Offset(w / 2, h * 0.42), math.min(w * 0.4, h * 0.3));
    return (Offset.lerp(place.$1, big.$1, k)!, place.$2 + (big.$2 - place.$2) * k);
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.elapsed();
    return LayoutBuilder(builder: (context, c) {
      final w = c.maxWidth, h = c.maxHeight;
      Offset px((double, double) p) => Offset(p.$1 * w, p.$2 * h);
      final n = widget.drawings.length;
      // the one brought close drawn last (on top)
      final order = [for (var i = 0; i < n; i++) i]
        ..sort((a, b) => (_close[a]?.value ?? 0).compareTo(_close[b]?.value ?? 0));
      return Stack(children: [
        Positioned.fill(
          child: IgnorePointer(
            child: CustomPaint(
              foregroundPainter: _DrawingsPainter([
                for (final i in order)
                  if (_releasePhase(i).$2 < 0.08)
                    (widget.drawings[i], _place(i, n, w, h), 1 - _releasePhase(i).$2 / 0.08, _releasePhase(i).$1),
              ], widget.horizon * h, [
                for (final i in order)
                  if (_releasePhase(i).$2 > 0 && _specks[i] != null)
                    (_specks[i]!, _place(i, n, w, h), _releasePhase(i).$2, _releaseTimes(i).$3),
              ], _time, releases: [
                // paper: each drawing, risen into the sky, runs into a wash
                if (Look.paper && _releasedAt != null)
                  for (final i in order)
                    if (_soft[i] != null && _releasePhase(i).$1 >= 1)
                      () {
                        final (c, r) = _place(i, n, w, h);
                        final t = _time - _releasedAt! - i * 0.9 - _riseFor;
                        return (widget.drawings[i], _soft[i]!, Rect.fromCircle(center: c, radius: r * 0.75), t);
                      }(),
              ]),
              painter: _ScenePainter(
                horizon: widget.horizon,
                paths: [for (final p in widget.paths) (p, p.shownAt(t))],
                lights: [
                  for (final l in widget.lights)
                    // (on paper only the stars are painted here: moons are blooms)
                    if (l.style != 'mist' && !(Look.paper && l.style == 'moon'))
                      (px(l.positionAt(t)), l.sizeAt(t) * w, l.coloursAt(t), l.style),
                ],
                time: _time,
              ),
            ),
          ),
        ),
        // lights of moving mist (each its own shader)
        for (final l in widget.lights)
          if ((l.style == 'mist' || (Look.paper && l.style == 'moon')) && l.sizeAt(t) > 0.002)
            () {
              final at = px(l.positionAt(t));
              final r = l.sizeAt(t) * w;
              final cs = l.coloursAt(t);
              return Positioned(
                left: at.dx - r * 1.1,
                top: at.dy - r * 1.1,
                width: r * 2.2,
                height: r * 2.2,
                child: IgnorePointer(
                  child: Look.paper
                      // on paper: a warm wet bloom
                      ? WatercolourBloom(radius: r * 0.85, colourA: cs.first, colourB: cs[1 % cs.length])
                      : MistOrb(size: r, colorA: cs.first, colorB: cs[1 % cs.length], core: cs.last),
                ),
              );
            }(),
        // tapping a sphere brings its drawing close (again: back)
        for (final i in order)
          if (_releasedAt == null)
          () {
            final (c, r) = _place(i, n, w, h);
            return Positioned.fromRect(
              rect: Rect.fromCircle(center: c, radius: r),
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () {
                  _settle?.cancel();
                  setState(() => _bringClose(_closeOne == i ? null : i));
                },
              ),
            );
          }(),
      ]);
    });
  }
}

/// A speck of a drawing's colour: where it was in the drawing (relative to
/// its middle, in its radius), which way and how fast it bursts out, its
/// colour, and a random number (for size and twinkle).
class _Speck {
  final Offset at, out;
  final Color colour;
  final double seed;
  const _Speck(this.at, this.out, this.colour, this.seed);
}

/// The drawings in their glass spheres, each with a soft pool of light on
/// the ground below it (while it's in its place); and, once let go, the
/// nebulae they burst into: their own colours spreading out, slowing,
/// swelling into soft cloud with a few bright stars, then drifting.
class _DrawingsPainter extends CustomPainter {
  final List<(ui.Image, (Offset, double), double, double)> spheres; // image, place, opacity, risen
  final double horizonY;
  final List<(List<_Speck>, (Offset, double), double, double)> nebulae; // specks, where, how far burst, s since
  final double time;
  /// Paper: drawings letting go (image, softened, where, seconds since).
  final List<(ui.Image, ui.Image, Rect, double)> releases;
  _DrawingsPainter(this.spheres, this.horizonY, this.nebulae, this.time, {this.releases = const []});

  @override
  void paint(Canvas canvas, Size size) {
    if (Look.paper) return _paintPaper(canvas, size);
    if (Look.water) {
      for (final (specks, (c, r), burst, after) in nebulae) {
        _paintBubbles(canvas, size, specks, c, r, burst, after);
      }
    }
    for (final (specks, (c, r), burst, after) in Look.water ? const <(List<_Speck>, (Offset, double), double, double)>[] : nebulae) {
      // after bursting it lives on for a while: still swelling a little,
      // glowing and sparkling, then thinning and fading away (gone by ~35 s)
      final life = 1 - Curves.easeInOut.transform(((after - 6) / 28).clamp(0.0, 1.0));
      if (life <= 0.001) continue;
      final spread = Curves.easeOutCubic.transform(burst) * (1 + 0.25 * (after / 34).clamp(0.0, 1.0));
      final breathe = 0.85 + 0.15 * math.sin(time * 0.8 + c.dx * 0.01);
      // a flash as it bursts
      if (burst < 0.25) {
        final f = 1 - burst / 0.25;
        canvas.drawCircle(
          c,
          r * (1 + 2 * burst),
          Paint()
            ..shader = RadialGradient(colors: [
              Colors.white.withValues(alpha: 0.7 * f),
              Colors.white.withValues(alpha: 0),
            ]).createShader(Rect.fromCircle(center: c, radius: r * (1 + 2 * burst))),
        );
      }
      final drift = Offset(math.sin(time * 0.05) * r * 0.2, math.cos(time * 0.04) * r * 0.12) * spread;
      // a soft glow of its colours at the heart, swelling
      if (specks.isNotEmpty) {
        var rr = 0.0, gg = 0.0, bb = 0.0;
        for (final s in specks) {
          rr += s.colour.r;
          gg += s.colour.g;
          bb += s.colour.b;
        }
        final avg = Color.from(alpha: 1, red: rr / specks.length, green: gg / specks.length, blue: bb / specks.length);
        final gr = r * (0.8 + 1.8 * spread);
        canvas.drawCircle(
          c + drift,
          gr,
          Paint()
            ..blendMode = BlendMode.plus
            ..shader = RadialGradient(colors: [
              avg.withValues(alpha: 0.16 * math.min(1.0, burst * 3) * life * breathe),
              avg.withValues(alpha: 0),
            ]).createShader(Rect.fromCircle(center: c + drift, radius: gr)),
        );
      }
      // soft cloud: big blurred specks, then fine ones, then a few stars
      // (thin enough that the drawing's own shapes show through as wisps)
      // the cloud (two layers of haze); the stars are drawn one by one below
      for (final (sizeK, blurK, alpha, every) in [(1.0, 0.9, 0.075, 1), (0.35, 0.6, 0.22, 2)]) {
        final dot = r * (0.1 + 0.32 * spread) * sizeK + 1.2;
        final byColour = <int, List<Offset>>{};
        for (var k = 0; k < specks.length; k += every) {
          final s = specks[k];
          // a cloud about two and a half times the sphere's size
          final p = c + drift + (s.at * (1 + 0.6 * spread) + s.out * (1.1 * spread)) * r;
          // grouped by colour (coarsely), one draw each
          final key = ((s.colour.r * 7).round() << 6) | ((s.colour.g * 7).round() << 3) | (s.colour.b * 7).round();
          (byColour[key] ??= []).add(p);
        }
        for (final e in byColour.entries) {
          final colour = Color.fromARGB(255, ((e.key >> 6) & 7) * 255 ~/ 7, ((e.key >> 3) & 7) * 255 ~/ 7, (e.key & 7) * 255 ~/ 7);
          canvas.drawPoints(
            ui.PointMode.points,
            e.value,
            Paint()
              ..strokeWidth = dot
              ..strokeCap = StrokeCap.round
              ..blendMode = BlendMode.plus
              ..color = colour.withValues(alpha: alpha * math.min(1.0, burst * 4) * life * breathe)
              ..maskFilter = MaskFilter.blur(BlurStyle.normal, dot * blurK),
          );
        }
      }
      // the stars in it: each twinkling on its own rhythm, the brightest
      // now and then glinting (a soft four-point sparkle), fading with it
      for (var k = 0; k < specks.length; k += 7) {
        final sp = specks[k];
        final p = c + drift + (sp.at * (1 + 0.6 * spread) + sp.out * (1.1 * spread)) * r;
        final tw = 0.5 + 0.5 * math.sin(time * (1.5 + 2.5 * sp.seed) + sp.seed * 40);
        final a = math.min(1.0, burst * 4) * life * (0.35 + 0.65 * tw);
        if (a <= 0.02) continue;
        final light = Color.lerp(sp.colour, Colors.white, 0.65)!;
        canvas.drawCircle(p, 1.2 + 1.3 * tw, Paint()..color = light.withValues(alpha: a));
        canvas.drawCircle(
            p,
            4 + 3 * tw,
            Paint()
              ..color = light.withValues(alpha: 0.25 * a)
              ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3));
        // a glint: a few stars, at the top of their twinkle
        if (sp.seed > 0.78 && tw > 0.85) {
          final g = (tw - 0.85) / 0.15 * a;
          final len = 7 + 9 * g;
          final glint = Paint()
            ..color = Colors.white.withValues(alpha: 0.7 * g)
            ..strokeWidth = 1
            ..strokeCap = StrokeCap.round;
          canvas.drawLine(p - Offset(len, 0), p + Offset(len, 0), glint);
          canvas.drawLine(p - Offset(0, len), p + Offset(0, len), glint);
        }
      }
    }
    for (final (image, (c, r), opacity, risen) in spheres) {
      // its light on the ground: a flattened glow under it (fading as it rises)
      if (risen < 1) {
        final ground = Rect.fromCenter(center: Offset(c.dx, c.dy + r * 1.15), width: r * 2.4, height: r * 0.45);
        canvas.drawOval(
          ground,
          Paint()
            ..shader = RadialGradient(colors: [
              const Color(0xFF9FD8FF).withValues(alpha: 0.22 * (1 - risen)),
              const Color(0xFF9FD8FF).withValues(alpha: 0),
            ]).createShader(ground),
        );
      }
      paintGlassBubble(canvas, image, c, r, opacity);
    }
  }

  /// In Deep Blue, a drawing let go rises as bubbles: its colours in a
  /// stream of small bubbles, each tinted with its speck's colour, wobbling
  /// up and growing a little as they climb, faster as they go, out of
  /// sight; a soft cloud of its colours lingering where it was, drifting
  /// and thinning like dye.
  void _paintBubbles(Canvas canvas, Size size, List<_Speck> specks, Offset c, double r, double burst, double after) {
    if (specks.isEmpty) return;
    // the dye cloud
    var rr = 0.0, gg = 0.0, bb = 0.0;
    for (final s in specks) {
      rr += s.colour.r;
      gg += s.colour.g;
      bb += s.colour.b;
    }
    final avg = Color.from(alpha: 1, red: rr / specks.length, green: gg / specks.length, blue: bb / specks.length);
    final cloud = (math.min(1.0, burst * 3) * (1 - ((after - 3) / 12).clamp(0.0, 1.0)));
    if (cloud > 0.01) {
      final at = c + Offset(after * 4, -after * 2);
      final cr = r * (1 + 0.15 * after);
      canvas.drawCircle(
          at,
          cr,
          Paint()
            ..blendMode = BlendMode.plus
            ..shader = RadialGradient(colors: [
              avg.withValues(alpha: 0.2 * cloud),
              avg.withValues(alpha: 0),
            ]).createShader(Rect.fromCircle(center: at, radius: cr)));
    }
    // the bubbles
    final ring = Paint()..style = PaintingStyle.stroke;
    final fill = Paint();
    for (var k = 0; k < specks.length; k += 3) {
      final sp = specks[k];
      // each sets off a moment apart, from where its colour was
      final t = after - sp.seed * 1.5;
      if (t <= 0) continue;
      final rise = 18 * t + 7 * t * t * (0.6 + 0.8 * sp.seed);
      final wobble = math.sin(time * (2 + 2 * sp.seed) + sp.seed * 40) * (2 + 3 * sp.seed);
      final p = c + sp.at * r + sp.out * r * 0.35 * Curves.easeOut.transform(t.clamp(0.0, 1.0)) + Offset(wobble, -rise);
      if (p.dy < -20) continue;
      final br = 1.6 + 3.2 * sp.seed + 0.15 * math.min(t, 8.0);
      final a = math.min(1.0, t * 2) * (p.dy < 40 ? (p.dy + 20) / 60 : 1).clamp(0.0, 1.0);
      final tint = Color.lerp(sp.colour, Colors.white, 0.45)!;
      canvas.drawCircle(p, br, fill..color = tint.withValues(alpha: 0.12 * a));
      canvas.drawCircle(p, br, ring
        ..strokeWidth = math.max(0.8, br * 0.22)
        ..color = tint.withValues(alpha: 0.75 * a));
      // the glint
      canvas.drawCircle(p + Offset(-br * 0.35, -br * 0.35), br * 0.28, fill..color = Colors.white.withValues(alpha: 0.8 * a));
    }
  }

  /// On paper: each drawing in a painted bubble with a faint pencil shadow;
  /// let go, its own colours run out into the sky as a wet cloud that
  /// spreads, lingers and fades into the paper.
  void _paintPaper(Canvas canvas, Size size) {
    for (final (image, soft, rect, t) in releases) {
      WatercolourRelease.paint(canvas, size, image, soft, rect, t, time);
    }
    for (final (image, (c, r), opacity, _) in spheres) {
      paintPaperBubble(canvas, image, c, r, opacity);
    }
  }

  @override
  bool shouldRepaint(covariant _DrawingsPainter old) => true;
}

class _ScenePainter extends CustomPainter {
  final double horizon;
  final List<(ScenePath, double)> paths;
  final List<(Offset, double, List<Color>, String)> lights;
  final double time;
  _ScenePainter({required this.horizon, required this.paths, required this.lights, required this.time});

  @override
  void paint(Canvas canvas, Size size) {
    if (Look.paper) return _paintPaper(canvas, size);
    // the horizon: a line of soft light, brightest in the middle
    final y = horizon * size.height;
    final line = Rect.fromLTWH(0, y - 30, size.width, 60);
    canvas.drawRect(
      line,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0x003D7BFF), Color(0x333D7BFF), Color(0x003D7BFF)],
        ).createShader(line),
    );
    canvas.drawLine(
      Offset(0, y),
      Offset(size.width, y),
      Paint()
        ..strokeWidth = 2
        ..shader = const LinearGradient(colors: [
          Color(0x005CC8FF),
          Color(0xCC8FDCFF),
          Color(0x005CC8FF),
        ]).createShader(Rect.fromLTWH(0, y - 1, size.width, 2))
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.5),
    );
    // paths of light, growing along their points
    for (final (p, shown) in paths) {
      if (shown <= 0.001 || p.points.length < 2) continue;
      final pts = [for (final q in p.points) Offset(q.$1 * size.width, q.$2 * size.height)];
      final full = Path()..moveTo(pts.first.dx, pts.first.dy);
      for (var i = 1; i < pts.length - 1; i++) {
        final mid = Offset.lerp(pts[i], pts[i + 1], 0.5)!;
        full.quadraticBezierTo(pts[i].dx, pts[i].dy, mid.dx, mid.dy);
      }
      full.lineTo(pts.last.dx, pts.last.dy);
      final metric = full.computeMetrics().first;
      final part = metric.extractPath(0, metric.length * shown);
      final c = p.colours.first;
      final wPx = p.width * size.width;
      canvas.drawPath(
        part,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round
          ..strokeWidth = wPx * 3
          ..color = c.withValues(alpha: 0.25)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, wPx * 1.5),
      );
      canvas.drawPath(
        part,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round
          ..strokeWidth = wPx
          ..color = Color.lerp(c, Colors.white, 0.3)!.withValues(alpha: 0.8)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, wPx * 0.4),
      );
    }
    // moons and stars
    for (final (c, r, colours, style) in lights) {
      if (r < 0.5) continue;
      if (style == 'person') {
        _person(canvas, c, r, colours);
        continue;
      }
      if (style == 'door') {
        _door(canvas, c, r, colours);
        continue;
      }
      if (style == 'fog') {
        _fog(canvas, c, r, colours);
        continue;
      }
      final glowR = r * (style == 'star' ? 5 : 2.2);
      final glowC = colours[colours.length > 1 ? 1 : 0];
      canvas.drawCircle(
        c,
        glowR,
        Paint()
          ..shader = RadialGradient(colors: [
            glowC.withValues(alpha: style == 'star' ? 0.55 : 0.28),
            glowC.withValues(alpha: 0),
          ]).createShader(Rect.fromCircle(center: c, radius: glowR)),
      );
      if (style == 'star') {
        final a = 0.85 + 0.15 * math.sin(time * 3);
        canvas.drawCircle(c, r, Paint()..color = colours.first.withValues(alpha: a));
        continue;
      }
      canvas.drawCircle(
        c,
        r,
        Paint()
          ..shader = RadialGradient(
            center: const Alignment(-0.4, -0.45),
            radius: 1.1,
            colors: [colours.first, colours[1 % colours.length], colours.last],
            stops: const [0, 0.45, 1],
          ).createShader(Rect.fromCircle(center: c, radius: r)),
      );
    }
  }

  /// The wish as a place (review #27): a doorway of warm light standing on
  /// the horizon, its light spilling out onto the ground in front of it. [c]
  /// is the foot of the doorway, [r] its height.
  void _door(Canvas canvas, Offset c, double r, List<Color> colours) {
    final w = r * 0.55;
    final arch = Path()
      ..moveTo(c.dx - w / 2, c.dy)
      ..lineTo(c.dx - w / 2, c.dy - r + w / 2)
      ..arcToPoint(Offset(c.dx + w / 2, c.dy - r + w / 2), radius: Radius.circular(w / 2))
      ..lineTo(c.dx + w / 2, c.dy)
      ..close();
    // the glow round it, and the light spilling out on the ground
    canvas.drawCircle(c - Offset(0, r * 0.5), r * 1.6, Paint()
      ..shader = RadialGradient(colors: [colours.first.withValues(alpha: 0.35), colours.first.withValues(alpha: 0)])
          .createShader(Rect.fromCircle(center: c - Offset(0, r * 0.5), radius: r * 1.6)));
    final spill = Path()
      ..moveTo(c.dx - w / 2, c.dy)
      ..lineTo(c.dx + w / 2, c.dy)
      ..lineTo(c.dx + w * 1.6, c.dy + r * 0.9)
      ..lineTo(c.dx - w * 1.6, c.dy + r * 0.9)
      ..close();
    canvas.drawPath(spill, Paint()
      ..shader = LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [
        colours.first.withValues(alpha: 0.45),
        colours.first.withValues(alpha: 0),
      ]).createShader(spill.getBounds()));
    canvas.drawPath(arch, Paint()
      ..shader = LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [
        colours[1 % colours.length],
        colours.last,
      ]).createShader(arch.getBounds())
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, r * 0.03));
    canvas.drawPath(arch, Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(1, r * 0.03)
      ..color = colours.first.withValues(alpha: 0.9));
  }

  /// The obstacle as a bank of fog lying across the near path (review #27):
  /// low, wide, drifting slowly. [c] its middle, [r] its half width.
  void _fog(Canvas canvas, Offset c, double r, List<Color> colours) {
    for (var i = 0; i < 6; i++) {
      final dx = math.sin(time * 0.15 + i * 1.3) * r * 0.12 + (i - 2.5) * r * 0.28;
      final dy = math.cos(time * 0.11 + i) * r * 0.03 + (i.isEven ? -1 : 1) * r * 0.05;
      final band = Rect.fromCenter(center: c + Offset(dx, dy), width: r * 0.9, height: r * 0.32);
      canvas.drawOval(band, Paint()
        ..color = colours[1 % colours.length].withValues(alpha: 0.45)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, r * 0.1));
    }
    canvas.drawOval(Rect.fromCenter(center: c, width: r * 2.1, height: r * 0.3), Paint()
      ..color = colours.first.withValues(alpha: 0.2)
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, r * 0.14));
  }

  /// A presence made of stars (Letter from Further On's future self; review
  /// #15: a person, not a blob): a standing figure of a dozen stars, [r] its
  /// half height, centred at [c], each star twinkling; faint lines between
  /// them only as a breath of light.
  void _person(Canvas canvas, Offset c, double r, List<Color> colours) =>
      paintStarPerson(canvas, c, r, colours, time);

  /// On paper: a sky of graded wash above a pen horizon, paths drawn in
  /// pencil, moons as round washes, stars as little pencil stars.
  void _paintPaper(Canvas canvas, Size size) {
    final y = horizon * size.height;
    // the sky: a soft graded wash, palest at the horizon
    final sky = Rect.fromLTWH(0, 0, size.width, y);
    canvas.drawRect(
      sky,
      Paint()
        ..blendMode = BlendMode.multiply
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0x3A7FA8D8), Color(0x1A9CB8DE), Color(0x00FFFFFF)],
          stops: [0, 0.6, 1],
        ).createShader(sky),
    );
    // the horizon: a pen line, the slightest wander
    final pen = Paint()
      ..color = const Color(0xFF243B58).withValues(alpha: 0.7)
      ..strokeWidth = 1.6
      ..style = PaintingStyle.stroke;
    final line = Path()..moveTo(0, y);
    for (var x = 0.0; x <= size.width; x += 6) {
      line.lineTo(x, y + 0.6 * math.sin(x / 37) + 0.4 * math.sin(x / 11));
    }
    canvas.drawPath(line, pen);
    // paths: a soft ribbon of warm colour, painted as it grows (the way)
    for (final (p, shown) in paths) {
      if (shown <= 0.001 || p.points.length < 2) continue;
      final pts = [for (final q in p.points) Offset(q.$1 * size.width, q.$2 * size.height)];
      final full = Path()..moveTo(pts.first.dx, pts.first.dy);
      for (var i = 1; i < pts.length - 1; i++) {
        final mid = Offset.lerp(pts[i], pts[i + 1], 0.5)!;
        full.quadraticBezierTo(pts[i].dx, pts[i].dy, mid.dx, mid.dy);
      }
      full.lineTo(pts.last.dx, pts.last.dy);
      final metric = full.computeMetrics().first;
      final part = metric.extractPath(0, metric.length * shown);
      final c = p.colours.first;
      final wPx = math.max(6.0, p.width * size.width * 3);
      for (final (wide, blur, a) in [(2.2, 0.9, 0.22), (1.0, 0.45, 0.3)]) {
        canvas.drawPath(
            part,
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeCap = StrokeCap.round
              ..strokeWidth = wPx * wide
              ..color = c.withValues(alpha: a)
              ..maskFilter = MaskFilter.blur(BlurStyle.normal, wPx * blur)
              ..blendMode = BlendMode.multiply);
      }
    }
    for (final (c, r, colours, style) in lights) {
      if (r < 0.5) continue;
      if (style == 'door') {
        _door(canvas, c, r, colours);
        continue;
      }
      if (style == 'fog') {
        _fog(canvas, c, r, const [Color(0xFF8C93A8), Color(0xFFB5BACB), Color(0x008C93A8)]);
        continue;
      }
      if (style == 'person') {
        // (pencil-blue stars on paper)
        _person(canvas, c, r, const [Color(0xFF2F5DA8), Color(0xFF7D9BD0), Color(0x002F5DA8)]);
        continue;
      }
      if (style == 'star') {
        final a = 0.75 + 0.25 * math.sin(time * 1.5);
        final star = Paint()
          ..color = const Color(0xFF243B58).withValues(alpha: 0.7 * a)
          ..strokeWidth = 1.3
          ..strokeCap = StrokeCap.round;
        final len = math.max(5.0, r * 2.5);
        for (var i = 0; i < 4; i++) {
          final ang = i * math.pi / 4 + 0.1;
          final d = Offset(math.cos(ang), math.sin(ang)) * (i.isEven ? len : len * 0.6);
          canvas.drawLine(c - d, c + d, star);
        }
        continue;
      }
      // a moon: a round wash, darker at its rim
      final mid = colours[1 % colours.length];
      canvas.drawCircle(
          c,
          r,
          Paint()
            ..blendMode = BlendMode.multiply
            ..shader = RadialGradient(colors: [
              mid.withValues(alpha: 0.28),
              mid.withValues(alpha: 0.38),
              colours.last.withValues(alpha: 0.5),
            ], stops: const [0, 0.8, 1]).createShader(Rect.fromCircle(center: c, radius: r))
            ..maskFilter = MaskFilter.blur(BlurStyle.normal, math.max(0.5, r * 0.04)));
    }
  }

  @override
  bool shouldRepaint(covariant _ScenePainter old) => true;
}

/// A person made of stars, with NO joining lines (user: constellation
/// figures are stars only, "you can just make out the shape"): a couple of
/// dozen stars along a standing figure, unevenly spaced, each with a glow and
/// a core, the brighter ones with cross spikes, twinkling. [c] its middle,
/// [r] its half height. Shared by Letter from Further On and Inner Helper.
void paintStarPerson(Canvas canvas, Offset c, double r, List<Color> colours, double time, [double alpha = 1]) {
  // (x, y in half heights; brightness 0..1)
  const stars = [
    (0.0, -0.9, 1.0), (0.07, -0.8, 0.4), (-0.06, -0.78, 0.35), // head
    (0.0, -0.64, 0.5), // neck
    (-0.25, -0.57, 0.8), (0.27, -0.56, 0.75), (-0.12, -0.6, 0.3), (0.13, -0.58, 0.3), // shoulders
    (-0.34, -0.27, 0.45), (0.37, -0.22, 0.5), // elbows
    (-0.41, 0.12, 0.7), (0.4, 0.16, 0.65), // hands
    (0.0, -0.32, 0.6), (0.03, -0.05, 0.4), // body
    (-0.16, 0.18, 0.55), (0.16, 0.2, 0.5), // hips
    (-0.19, 0.55, 0.45), (0.17, 0.6, 0.5), // knees
    (-0.21, 0.93, 0.7), (0.21, 0.94, 0.75), // feet
  ];
  for (final (i, (x, y, b)) in stars.indexed) {
    // (a little uneven: a figure you can just make out)
    final p = c + Offset(x + 0.03 * math.sin(i * 2.3), y + 0.025 * math.cos(i * 1.7)) * r;
    final tw = 0.8 + 0.2 * math.sin(time * 2.1 + i * 1.9);
    final s = r * (0.016 + 0.024 * b) * tw;
    canvas.drawCircle(p, s * 6, Paint()
      ..shader = RadialGradient(colors: [colours[1 % colours.length].withValues(alpha: 0.45 * alpha * b), colours.last.withValues(alpha: 0)])
          .createShader(Rect.fromCircle(center: p, radius: s * 6)));
    canvas.drawCircle(p, s, Paint()..color = colours.first.withValues(alpha: alpha));
    if (b >= 0.65) {
      // cross spikes on the brighter stars
      final spike = Paint()
        ..strokeWidth = math.max(0.8, s * 0.35)
        ..strokeCap = StrokeCap.round
        ..color = colours.first.withValues(alpha: 0.55 * alpha * tw);
      canvas.drawLine(p - Offset(s * 4, 0), p + Offset(s * 4, 0), spike);
      canvas.drawLine(p - Offset(0, s * 4), p + Offset(0, s * 4), spike);
    }
  }
}

