import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../config/flavor.dart';
import '../glasses/breath_follower.dart';
import '../glasses/fine_follower.dart';
import '../glasses/glasses.dart';

/// What the glasses' scenes remember through one session (kept by the
/// player: the scene itself is rebuilt between steps).
class SignalMemory {
  /// Ridge Line: each range drawn so far, far to near: heights (0..1), from
  /// the left edge on.
  final ranges = <int, List<double>>{};

  /// Two Tides: the last stretch of breath and of heart rate (both 0..1).
  final breath = <double>[], heart = <double>[];

  /// Long Shore: where recent waves reached (0..1 up the sand) and how long
  /// ago; and how much of what was left on the sand still shows.
  final tideMarks = <(double, double)>[];
  double left = 1;
  bool kept = false;

  /// The Day's Sky.
  List<DayMoment>? day;

  /// Back to That Moment: the times offered, and the one chosen.
  List<DateTime> stirred = const [];
  DateTime? chosen;
}

/// The heart rate as a line (0..1) from the latest [beats]: where the last
/// one lies between the slowest and quickest of the last while.
double heartLevel(List<(DateTime, int)> beats) {
  if (beats.length < 3) return 0.5;
  final last = beats.sublist(math.max(0, beats.length - 24));
  final rate = [for (final b in last) if (b.$2 > 0) 60000 / b.$2];
  if (rate.length < 3) return 0.5;
  final lo = rate.reduce(math.min), hi = rate.reduce(math.max);
  final now = (rate[rate.length - 1] + rate[rate.length - 2]) / 2;
  // (a steady heart is a gentle line, not a jagged one)
  return 0.5 + (now - (lo + hi) / 2) / math.max(6.0, hi - lo);
}

/// Scenes drawn by the body (Inner Lands' glasses meditations): behind
/// Envision's horizon, in the look in use.
///
///  * ridge: the breath draws a range of hills
///  * shore: each out-breath is a wave running up the sand
///  * tides: the breath and the heart rate as two ribbons of light
///  * sky: the day the glasses saw, as clear sky and mist
class SignalScene extends StatefulWidget {
  final String kind;
  final int layer;
  final BreathFollower breath;
  final SignalMemory memory;
  /// How far through the step (0..1): a range is drawn across in one step.
  final double Function() progress;
  final bool paused;
  final double horizon;
  /// Long Shore: what was drawn, lying on the sand.
  final ui.Image? onSand;

  const SignalScene({
    super.key,
    required this.kind,
    this.layer = 0,
    required this.breath,
    required this.memory,
    required this.progress,
    this.paused = false,
    this.horizon = 0.62,
    this.onSand,
  });

  /// How many heights a range has, left to right.
  static const rangeSteps = 240;

  @override
  State<SignalScene> createState() => _SignalSceneState();
}

class _SignalSceneState extends State<SignalScene> with SingleTickerProviderStateMixin {
  late final Ticker _ticker = createTicker(_tick)..start();
  double _time = 0, _last = 0;
  double _height = 0.15; // the ridge's height now
  double _sampled = 0;
  double _reach = 0, _peak = 0;
  bool _wasIn = true;

  void _tick(Duration e) {
    _time = e.inMicroseconds / 1e6;
    final dt = math.min(0.1, _time - _last);
    _last = _time;
    if (!widget.paused && dt > 0) _live(dt);
    if (mounted) setState(() {});
  }

  void _live(double dt) {
    final b = widget.breath, m = widget.memory;
    switch (widget.kind) {
      case 'ridge':
        // rising for as long as the breath comes in, running down as it goes
        // out: long breaths make high, wide hills
        final goal = b.breathingIn ? 1.0 : 0.1;
        final climb = b is FineFollower ? b.climb : null;
        if (climb != null) {
          // (fine control: the line is the breath, moment by moment)
          _height = (_height + climb * 0.75 * dt).clamp(0.08, 1.0);
        } else {
          _height += (goal - _height) * (1 - math.exp(-dt / (b.breathingIn ? 3.4 : 2.8)));
        }
        final line = m.ranges.putIfAbsent(widget.layer, () => []);
        final want = (widget.progress().clamp(0.0, 1.0) * SignalScene.rangeSteps).floor() + 1;
        while (line.length < want && line.length <= SignalScene.rangeSteps) {
          line.add(_height);
        }
      case 'tides':
        _sampled += dt;
        while (_sampled >= 0.1) {
          _sampled -= 0.1;
          void add(List<double> to, double v) {
            to.add(to.isEmpty ? v : to.last + (v - to.last) * 0.18);
            if (to.length > 260) to.removeAt(0);
          }

          add(m.breath, b.fullness);
          add(m.heart, heartLevel(Glasses.instance?.beats ?? const []).clamp(0.0, 1.0));
        }
      case 'shore':
        // the wave: up the sand on the out-breath, further the longer it is
        final goal = b.breathingIn ? 0.0 : 1.0;
        _reach += (goal - _reach) * (1 - math.exp(-dt / (b.breathingIn ? 1.1 : 3.0)));
        if (!b.breathingIn) _peak = math.max(_peak, _reach);
        if (b.breathingIn && !_wasIn) {
          if (_peak > 0.15) m.tideMarks.add((_peak, _time));
          if (m.tideMarks.length > 6) m.tideMarks.removeAt(0);
          // each wave takes a little of what was left there
          if (widget.onSand != null && !m.kept) m.left = math.max(0, m.left - 0.2);
          _peak = 0;
        }
        _wasIn = b.breathingIn;
    }
  }

  @override
  void initState() {
    super.initState();
    _ticker; // starts it
    final m = widget.memory;
    m.tideMarks.clear(); // (their times are this scene's own)
    if (widget.kind == 'sky' && m.day == null) {
      m.day = const [];
      Glasses.instance?.today().then((d) {
        if (mounted) setState(() => m.day = d);
      });
    }
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => IgnorePointer(
        child: CustomPaint(
          size: Size.infinite,
          painter: SignalPainter(
            kind: widget.kind,
            memory: widget.memory,
            time: _time,
            reach: _reach,
            horizon: widget.horizon,
            breathIn: widget.breath.breathingIn,
            fullness: widget.breath.fullness,
            onSand: widget.onSand,
            paper: Look.paper,
            water: Look.water,
          ),
        ),
      );
}

class SignalPainter extends CustomPainter {
  final String kind;
  final SignalMemory memory;
  final double time, reach, horizon, fullness;
  final bool breathIn, paper, water;
  final ui.Image? onSand;

  SignalPainter({
    required this.kind,
    required this.memory,
    this.time = 0,
    this.reach = 0,
    this.horizon = 0.62,
    this.breathIn = true,
    this.fullness = 0,
    this.onSand,
    required this.paper,
    this.water = false,
  });

  @override
  void paint(Canvas canvas, Size size) {
    switch (kind) {
      case 'ridge':
        paintRanges(canvas, size, memory.ranges, paper: paper, water: water, base: horizon, pen: true, glow: fullness);
      case 'shore':
        _shore(canvas, size);
      case 'tides':
        _tides(canvas, size);
      case 'sky':
        _sky(canvas, size);
    }
  }

  // ------------------------------------------------------------ ridge line
  /// The ranges, far to near, each lower on the page, larger and deeper in
  /// colour, with mist lying at its foot. Also makes the picture that the
  /// drawing starts from (see [rangesPicture]).
  static void paintRanges(Canvas canvas, Size size, Map<int, List<double>> ranges,
      {required bool paper, bool water = false, double base = 0.62, bool pen = false, double glow = 0}) {
    final w = size.width, h = size.height;
    // far to near: paler and bluer with distance, as land is
    final tones = paper
        ? const [Color(0xFFBFCDDD), Color(0xFF8FA6BF), Color(0xFF5B7796)]
        : water
            ? const [Color(0xFF3C86AE), Color(0xFF1F5F8A), Color(0xFF0E3A5E)]
            : const [Color(0xFF7078BE), Color(0xFF454C8E), Color(0xFF252A5C)];
    final mist = paper ? const Color(0xFFF6F1E4) : (water ? const Color(0xFF6FC0DE) : const Color(0xFFA9A6E6));
    if (ranges.isEmpty) return;
    final near = ranges.keys.reduce(math.max);
    for (final k in ranges.keys.toList()..sort()) {
      final line = ranges[k]!;
      if (line.length < 2) continue;
      final i = k.clamp(0, 2);
      final growing = pen && k == near && line.length <= SignalScene.rangeSteps;
      // (a step skipped almost at once left no land worth seeing)
      if (!growing && line.length < 90) continue;
      final foot = h * (base + 0.02 + 0.12 * i);
      final tall = h * (0.27 + 0.02 * i);
      // a range left half made (its step skipped) is stretched across
      final across = growing ? w * (line.length - 1) / SignalScene.rangeSteps : w;
      final heights = _rolling(line);
      Offset at(int n) => Offset(across * n / (line.length - 1), foot - tall * heights[n]);
      final top = Path()..moveTo(at(0).dx, at(0).dy);
      for (var n = 1; n < line.length; n++) {
        top.lineTo(at(n).dx, at(n).dy);
      }
      final low = h * (base + 0.36);
      final land = Path.from(top)
        ..lineTo(across, low)
        ..lineTo(0, low)
        ..close();
      final area = Rect.fromLTRB(0, foot - tall - 20, w, low);
      canvas.saveLayer(area, Paint());
      canvas.drawPath(
          land,
          Paint()
            ..shader = ui.Gradient.linear(Offset(0, foot - tall), Offset(0, low), [
              tones[i],
              Color.lerp(tones[i], mist, paper ? 0.55 : 0.28)!,
              Color.lerp(tones[i], mist, paper ? 0.8 : 0.4)!.withValues(alpha: 0),
            ], [0, 0.55, 1]));
      // light along the tops, no hard line
      canvas.save();
      canvas.clipPath(land);
      canvas.drawPath(
          top,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = h * 0.02
            ..maskFilter = MaskFilter.blur(BlurStyle.normal, h * 0.008)
            ..color = (paper ? const Color(0xFF3C5878) : const Color(0xFFE3ECFF)).withValues(alpha: paper ? 0.4 : 0.3));
      canvas.restore();
      if (growing) {
        // still being made: it comes out of the mist
        final fade = math.max(24.0, w * 0.16);
        canvas.drawRect(
            area,
            Paint()
              ..blendMode = BlendMode.dstIn
              ..shader = ui.Gradient.linear(Offset(across - fade, 0), Offset(across + 1, 0),
                  const [Color(0xFFFFFFFF), Color(0x00FFFFFF)]));
      }
      canvas.restore();
      if (growing) {
        final end = at(line.length - 1);
        final r = h * (0.02 + 0.02 * glow);
        final lit = paper ? const Color(0xFF6F9CCB) : const Color(0xFFD6F0FF);
        canvas.drawCircle(end, r * 1.8,
            Paint()..shader = ui.Gradient.radial(end, r * 1.8, [lit.withValues(alpha: 0.6), lit.withValues(alpha: 0)]));
      }
    }
  }

  /// A range's heights rounded into rolling land: a breath's turn is sharp,
  /// a hill's top isn't.
  static List<double> _rolling(List<double> line) {
    const reach = 9;
    final out = List<double>.filled(line.length, 0);
    for (var n = 0; n < line.length; n++) {
      var sum = 0.0, weight = 0.0;
      for (var d = -reach; d <= reach; d++) {
        final j = (n + d).clamp(0, line.length - 1);
        final k = 1 - (d / (reach + 1)) * (d / (reach + 1));
        sum += line[j] * k;
        weight += k;
      }
      // a little unevenness, the same each time
      out[n] = sum / weight + 0.012 * math.sin(n * 0.9) + 0.01 * math.sin(n * 0.37 + 2);
    }
    return out;
  }

  // ------------------------------------------------------------ long shore
  void _shore(Canvas canvas, Size size) {
    final w = size.width, h = size.height, y0 = h * horizon;
    final sea = paper ? const Color(0xFF7FA5CC) : (water ? const Color(0xFF1E86B8) : const Color(0xFF2F62B8));
    final sand = paper ? const Color(0xFFE2CFA8) : const Color(0xFF6B5A78);
    final blend = paper ? BlendMode.multiply : BlendMode.srcOver;
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    // the sand, near, coming out of the sea's haze
    canvas.drawRect(
        Rect.fromLTRB(0, y0, w, h),
        Paint()
          ..blendMode = blend
          ..shader = ui.Gradient.linear(Offset(0, y0), Offset(0, h), [
            sand.withValues(alpha: 0),
            sand.withValues(alpha: paper ? 0.6 : 0.5),
            sand.withValues(alpha: paper ? 0.55 : 0.42),
            sand.withValues(alpha: 0),
          ], [0, 0.35, 0.75, 1]));
    // a wave's edge: long slow scallops, never quite the same
    double edgeAt(double x, double down) {
      final u = x / w;
      return down +
          h * 0.016 * math.sin(u * 5.1 + time * 0.22) +
          h * 0.010 * math.sin(u * 11.3 - time * 0.31 + 1) +
          h * 0.005 * math.sin(u * 23 + time * 0.4);
    }

    const steps = 90;
    Path line(double down) {
      final p = Path();
      for (var i = 0; i <= steps; i++) {
        final x = w * i / steps;
        i == 0 ? p.moveTo(x, edgeAt(x, down)) : p.lineTo(x, edgeAt(x, down));
      }
      return p;
    }

    Path water0(double down) => line(down)
      ..lineTo(w, y0)
      ..lineTo(0, y0)
      ..close();

    final edge0 = y0 + h * 0.08;
    double edgeOf(double r) => edge0 + h * 0.23 * r;
    // the lines earlier waves left, fading
    for (final (r, at) in memory.tideMarks) {
      final a = (1 - (time - at) / 30).clamp(0.0, 1.0);
      if (a <= 0) continue;
      canvas.drawPath(
          line(edgeOf(r)),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.2
            ..color = (paper ? const Color(0xFF8A744A) : const Color(0xFFE9DDF5)).withValues(alpha: 0.35 * a));
    }
    // what was left on the sand, under the water
    final img = onSand;
    if (img != null && memory.left > 0.01) {
      final box = Rect.fromCenter(center: Offset(w / 2, edgeOf(0.42)), width: w * 0.4, height: h * 0.17);
      final fit = applyBoxFit(BoxFit.contain, Size(img.width.toDouble(), img.height.toDouble()), box.size);
      canvas.drawImageRect(img, Offset.zero & fit.source, Alignment.center.inscribe(fit.destination, box),
          Paint()..color = Color.fromRGBO(0, 0, 0, memory.left)..filterQuality = FilterQuality.medium);
    }
    final edge = edgeOf(reach);
    canvas.drawPath(
        water0(edge),
        Paint()
          ..blendMode = blend
          ..shader = ui.Gradient.linear(Offset(0, y0), Offset(0, edge + 1),
              [sea.withValues(alpha: paper ? 0.65 : 0.8), sea.withValues(alpha: paper ? 0.4 : 0.42)]));
    // light lying on the water
    for (var k = 0; k < 5; k++) {
      final y = y0 + (edge - y0) * (0.12 + 0.17 * k);
      final x = w * (0.5 + 0.3 * math.sin(k * 2.4 + time * 0.12));
      final half = w * (0.1 + 0.05 * math.sin(k * 1.7 + time * 0.2));
      canvas.drawLine(
          Offset(x - half, y),
          Offset(x + half, y),
          Paint()
            ..strokeWidth = 2 + k * 0.6
            ..strokeCap = StrokeCap.round
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3)
            ..color = (paper ? const Color(0xFFFDF8EC) : const Color(0xFFD8EEFF)).withValues(alpha: paper ? 0.5 : 0.22));
    }
    // foam at its edge, brightest while it's running up
    for (final (wide, a) in [(9.0, 0.22), (2.2, 0.85)]) {
      canvas.drawPath(
          line(edge),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = wide
            ..strokeCap = StrokeCap.round
            ..maskFilter = MaskFilter.blur(BlurStyle.normal, wide * 0.4)
            ..color = (paper ? const Color(0xFF3E6A9A) : const Color(0xFFEAF6FF)).withValues(alpha: a * (breathIn ? 0.5 : 0.9)));
    }
    canvas.restore();
  }

  // ------------------------------------------------------------ two tides
  void _tides(Canvas canvas, Size size) {
    final n = math.min(memory.breath.length, memory.heart.length);
    if (n < 2) return;
    final w = size.width, h = size.height;
    final mid = h * 0.34, swing = h * 0.13;
    final breath = paper ? const Color(0xFF2F79B8) : const Color(0xFF5CDCFF);
    final heart = paper ? const Color(0xFFC0586A) : const Color(0xFFFF9EC0);
    double x(int i) => w * (i + 260 - n) / 259;
    double y(double v) => mid + swing * (0.5 - v) * 2 * 0.8;
    // where they run together, a glow of both
    for (var i = 1; i < n; i += 2) {
      final near = 1 - ((memory.breath[i] - memory.heart[i]).abs() / 0.35).clamp(0.0, 1.0);
      if (near <= 0.05) continue;
      final c = Offset(x(i), (y(memory.breath[i]) + y(memory.heart[i])) / 2);
      final r = h * 0.05 * near;
      final both = Color.lerp(breath, heart, 0.5)!;
      canvas.drawCircle(
          c,
          r,
          Paint()
            ..blendMode = paper ? BlendMode.multiply : BlendMode.screen
            ..shader = ui.Gradient.radial(c, r, [both.withValues(alpha: 0.13 * near), both.withValues(alpha: 0)]));
    }
    for (final (k, (list, c)) in [(memory.breath, breath), (memory.heart, heart)].indexed) {
      final off = list.length - n;
      // each a ribbon of light, turning as it goes: now broad, now edge on
      double thick(int i) => h * (0.012 + 0.016 * (0.5 + 0.5 * math.sin((i + off) * 0.045 + k * 1.9 + time * 0.2)));
      final up = <Offset>[], down = <Offset>[];
      for (var i = 0; i < n; i += 2) {
        final at = Offset(x(i), y(_even(list, off + i)));
        up.add(at - Offset(0, thick(i)));
        down.add(at + Offset(0, thick(i)));
      }
      if (up.length < 2) continue;
      final ribbon = Path()..addPolygon([...up, ...down.reversed], true);
      final spread = ui.Gradient.linear(Offset.zero, Offset(w, 0),
          [c.withValues(alpha: 0), c.withValues(alpha: paper ? 0.42 : 0.4), c.withValues(alpha: paper ? 0.7 : 0.75), c.withValues(alpha: 0)],
          const [0, 0.35, 0.93, 1]);
      canvas.drawPath(
          ribbon,
          Paint()
            ..blendMode = paper ? BlendMode.multiply : BlendMode.screen
            ..maskFilter = MaskFilter.blur(BlurStyle.normal, h * 0.018)
            ..shader = spread);
      canvas.drawPath(
          ribbon,
          Paint()
            ..blendMode = paper ? BlendMode.multiply : BlendMode.screen
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 1.2)
            ..shader = spread);
    }
  }

  static double _even(List<double> list, int i) {
    var sum = 0.0, n = 0;
    for (var d = -4; d <= 4; d++) {
      if (i + d < 0 || i + d >= list.length) continue;
      sum += list[i + d];
      n++;
    }
    return sum / n;
  }

  // ------------------------------------------------------------ the day's sky
  /// The day from left (its first worn minute) to right (its last): mist
  /// where the body was stirred, clear sky where it was quiet; nothing at
  /// all where the glasses were off. No numbers, no times.
  void _sky(Canvas canvas, Size size) {
    final day = memory.day ?? const <DayMoment>[];
    if (day.length < 5) return;
    final w = size.width, h = size.height;
    final from = day.first.at, to = math.max(from + 60, day.last.at);
    // gathered into stretches, so it reads as weather
    const parts = 28;
    final sum = List<double>.filled(parts, 0), worn = List<int>.filled(parts, 0), known = List<int>.filled(parts, 0);
    for (final m in day) {
      final i = ((m.at - from) / (to - from) * (parts - 1)).round().clamp(0, parts - 1);
      worn[i]++;
      if (m.stir != null) {
        sum[i] += m.stir!;
        known[i]++;
      }
    }
    final rnd = math.Random(9);
    final glow = paper ? const Color(0xFFF3C98B) : const Color(0xFFFFE3B8);
    final cloud = paper ? const Color(0xFF7387A3) : (water ? const Color(0xFF9FD3EA) : const Color(0xFFB9B4E8));
    for (var i = 0; i < parts; i++) {
      final jitter = [for (var k = 0; k < 24; k++) rnd.nextDouble()]; // (the same sky each frame)
      if (worn[i] == 0) continue;
      final x = w * (0.06 + 0.88 * i / (parts - 1));
      final y = h * (0.36 - 0.1 * math.sin(math.pi * i / (parts - 1)));
      final stir = known[i] == 0 ? 0.3 : sum[i] / known[i];
      // quiet: a soft clear light
      final calm = Offset(x, y);
      canvas.drawCircle(
          calm,
          w * 0.2,
          Paint()
            ..shader = ui.Gradient.radial(calm, w * 0.2,
                [glow.withValues(alpha: (paper ? 0.07 : 0.04) * (1 - stir)), glow.withValues(alpha: 0)]));
      // stirred: mist, more and thicker
      final many = 2 + (stir * 6).floor();
      for (var k = 0; k < many; k++) {
        final c = Offset(x + (jitter[k] - 0.5) * w * 0.12 + 6 * math.sin(time * 0.12 + i + k * 2),
            y + (jitter[k + 8] - 0.45) * h * (0.12 + 0.26 * stir));
        final r = w * (0.05 + 0.1 * jitter[k + 16] * (0.5 + stir));
        canvas.drawCircle(
            c,
            r,
            Paint()
              ..blendMode = paper ? BlendMode.multiply : BlendMode.screen
              ..shader = ui.Gradient.radial(c, r, [cloud.withValues(alpha: 0.02 + (paper ? 0.34 : 0.4) * math.max(0, stir - 0.2)), cloud.withValues(alpha: 0)]));
      }
    }
  }

  @override
  bool shouldRepaint(SignalPainter old) => true;
}

/// Ridge Line's ranges as a picture for the drawing to start from, cropped to
/// the land. Null when there are none.
Future<ui.Image?> rangesPicture(Map<int, List<double>> ranges, {required bool paper, bool water = false}) async {
  if (!ranges.values.any((r) => r.length >= 90)) return null;
  const size = Size(900, 900);
  final rec = ui.PictureRecorder();
  SignalPainter.paintRanges(Canvas(rec), size, ranges, paper: paper, water: water, base: 0.5);
  final pic = rec.endRecording();
  final img = await pic.toImage(size.width.round(), size.height.round());
  pic.dispose();
  return img;
}

/// Back to That Moment: the day's most stirred times to choose from (or one
/// of the person's own). Says when, never what it was.
class MomentChoice extends StatelessWidget {
  final List<DateTime> times;
  final DateTime? chosen;
  final bool own;
  final void Function(DateTime? time) onChosen;
  const MomentChoice({super.key, required this.times, required this.chosen, required this.own, required this.onChosen});

  @override
  Widget build(BuildContext context) {
    final ink = Look.paper ? const Color(0xFF243B58) : Colors.white;
    Widget chip(String label, bool on, VoidCallback tap) => Semantics(
          button: true,
          selected: on,
          child: GestureDetector(
            onTap: tap,
            child: Container(
              constraints: const BoxConstraints(minHeight: 48),
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
              decoration: BoxDecoration(
                color: on ? const Color(0xFFFFB45A).withValues(alpha: 0.3) : ink.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(24),
                border: Border.all(color: on ? const Color(0xFFFFB45A) : ink.withValues(alpha: 0.3)),
              ),
              child: Text(label, style: TextStyle(color: ink, fontSize: 17)),
            ),
          ),
        );
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 48),
        child: Wrap(
          alignment: WrapAlignment.center,
          spacing: 12,
          runSpacing: 12,
          children: [
            for (final t in times)
              chip('Around ${TimeOfDay.fromDateTime(t).format(context)}', chosen == t, () => onChosen(t)),
            chip(times.isEmpty ? 'A moment of my own' : 'Another moment', own, () => onChosen(null)),
          ],
        ),
      ),
    );
  }
}
