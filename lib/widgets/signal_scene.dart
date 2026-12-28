import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../config/flavor.dart';
import '../glasses/breath_follower.dart';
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
        _height += (goal - _height) * (1 - math.exp(-dt / (b.breathingIn ? 3.4 : 2.8)));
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
    final tones = paper
        ? const [Color(0xFFB9C7DA), Color(0xFF8199B8), Color(0xFF4E6A8C)]
        : water
            ? const [Color(0xFF2B7FA8), Color(0xFF1B5F88), Color(0xFF0F3F63)]
            : const [Color(0xFF7D86D8), Color(0xFF5661B0), Color(0xFF343C7C)];
    for (final k in ranges.keys.toList()..sort()) {
      final line = ranges[k]!;
      if (line.length < 2) continue;
      final i = k.clamp(0, 2);
      final foot = h * (base - 0.06 + 0.13 * i);
      final tall = h * (0.24 + 0.05 * i);
      Offset at(int n) => Offset(w * n / SignalScene.rangeSteps, foot - tall * _smoothed(line, n));
      final top = Path()..moveTo(at(0).dx, at(0).dy);
      for (var n = 1; n < line.length; n++) {
        top.lineTo(at(n).dx, at(n).dy);
      }
      final end = at(line.length - 1);
      final body = Path.from(top)
        ..lineTo(end.dx, foot + h * 0.16)
        ..lineTo(0, foot + h * 0.16)
        ..close();
      final rect = Rect.fromLTRB(0, foot - tall, w, foot + h * 0.16);
      final c = tones[i];
      canvas.drawPath(
          body,
          Paint()
            ..blendMode = paper ? BlendMode.multiply : BlendMode.srcOver
            ..shader = ui.Gradient.linear(rect.topCenter, rect.bottomCenter,
                [c.withValues(alpha: paper ? 0.75 : 0.92), c.withValues(alpha: paper ? 0.45 : 0.7), c.withValues(alpha: 0)], [0, 0.55, 1]));
      canvas.drawPath(
          top,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = paper ? 1.4 : 1.6
            ..strokeJoin = StrokeJoin.round
            ..color = (paper ? const Color(0xFF243B58) : const Color(0xFFDDE6FF)).withValues(alpha: paper ? 0.55 : 0.6));
      // the point still being drawn, brighter as the breath fills
      if (pen && line.length <= SignalScene.rangeSteps && k == ranges.keys.reduce(math.max)) {
        final r = 5.0 + 5 * glow;
        final lit = paper ? const Color(0xFF2F5DA8) : const Color(0xFFBFE6FF);
        canvas.drawCircle(end, r * 2.4,
            Paint()..shader = ui.Gradient.radial(end, r * 2.4, [lit.withValues(alpha: 0.55), lit.withValues(alpha: 0)]));
        canvas.drawCircle(end, r * 0.45, Paint()..color = paper ? lit : Colors.white);
      }
    }
  }

  /// A height along a range, rounded off (a breath's turn is sharp).
  static double _smoothed(List<double> line, int n) {
    var sum = 0.0, weight = 0.0;
    for (var d = -3; d <= 3; d++) {
      final j = n + d;
      if (j < 0 || j >= line.length) continue;
      final k = 4.0 - d.abs();
      sum += line[j] * k;
      weight += k;
    }
    return sum / weight;
  }

  // ------------------------------------------------------------ long shore
  void _shore(Canvas canvas, Size size) {
    final w = size.width, h = size.height, y0 = h * horizon;
    final sea = paper ? const Color(0xFF7FA5CC) : (water ? const Color(0xFF1E86B8) : const Color(0xFF2F62B8));
    final sand = paper ? const Color(0xFFE2CFA8) : const Color(0xFF6B5A78);
    final blend = paper ? BlendMode.multiply : BlendMode.srcOver;
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    // the sand, near; the sea beyond it
    final edge0 = y0 + h * 0.09;
    canvas.drawRect(
        Rect.fromLTRB(0, edge0 - h * 0.02, w, h),
        Paint()
          ..blendMode = blend
          ..shader = ui.Gradient.linear(Offset(0, edge0), Offset(0, h),
              [sand.withValues(alpha: paper ? 0.65 : 0.5), sand.withValues(alpha: paper ? 0.3 : 0.12)]));
    Path water0(double down, double wobble) {
      final p = Path()..moveTo(0, y0);
      p.lineTo(w, y0);
      for (var i = 24; i >= 0; i--) {
        final x = w * i / 24;
        final e = down + h * 0.012 * math.sin(i * 0.8 + time * 0.5) + h * 0.009 * wobble * math.sin(i * 1.9 - time * 0.7);
        p.lineTo(x, e);
      }
      return p..close();
    }

    Path line(double down, double wobble) {
      final p = Path();
      for (var i = 0; i <= 24; i++) {
        final x = w * i / 24;
        final e = down + h * 0.012 * math.sin(i * 0.8 + time * 0.5) + h * 0.009 * wobble * math.sin(i * 1.9 - time * 0.7);
        i == 0 ? p.moveTo(x, e) : p.lineTo(x, e);
      }
      return p;
    }

    double edgeOf(double r) => edge0 + h * 0.23 * r;
    // the lines earlier waves left, fading
    for (final (r, at) in memory.tideMarks) {
      final a = (1 - (time - at) / 30).clamp(0.0, 1.0);
      if (a <= 0) continue;
      canvas.drawPath(
          line(edgeOf(r), 1),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.2
            ..color = (paper ? const Color(0xFF8A744A) : const Color(0xFFE9DDF5)).withValues(alpha: 0.35 * a));
    }
    // what was left on the sand, under the water
    final img = onSand;
    if (img != null && memory.left > 0.01) {
      final box = Rect.fromCenter(center: Offset(w / 2, edgeOf(0.55)), width: w * 0.42, height: h * 0.2);
      final fit = applyBoxFit(BoxFit.contain, Size(img.width.toDouble(), img.height.toDouble()), box.size);
      canvas.drawImageRect(img, Offset.zero & fit.source, Alignment.center.inscribe(fit.destination, box),
          Paint()..color = Color.fromRGBO(0, 0, 0, memory.left)..filterQuality = FilterQuality.medium);
    }
    final edge = edgeOf(reach);
    canvas.drawPath(
        water0(edge, 1),
        Paint()
          ..blendMode = blend
          ..shader = ui.Gradient.linear(Offset(0, y0), Offset(0, edge + 1),
              [sea.withValues(alpha: paper ? 0.6 : 0.75), sea.withValues(alpha: paper ? 0.28 : 0.3)]));
    // foam at its edge, brightest while it's running up
    for (final (wide, a) in [(9.0, 0.22), (2.2, 0.85)]) {
      canvas.drawPath(
          line(edge, 1),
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
    for (final (list, c) in [(memory.breath, breath), (memory.heart, heart)]) {
      final off = list.length - n;
      final p = Path()..moveTo(x(0), y(list[off]));
      for (var i = 1; i < n; i++) {
        p.lineTo(x(i), y(list[off + i]));
      }
      for (final (wide, a, blur) in [(11.0, 0.22, 7.0), (2.6, 0.95, 0.0)]) {
        canvas.drawPath(
            p,
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = wide
              ..strokeCap = StrokeCap.round
              ..strokeJoin = StrokeJoin.round
              ..maskFilter = blur > 0 ? MaskFilter.blur(BlurStyle.normal, blur) : null
              ..shader = ui.Gradient.linear(Offset.zero, Offset(w * 0.5, 0), [c.withValues(alpha: 0), c.withValues(alpha: a)]));
      }
      final tip = Offset(x(n - 1) - 3, y(list.last));
      canvas.drawCircle(tip, 4.5, Paint()..color = c);
    }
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
      final jitter = [for (var k = 0; k < 9; k++) rnd.nextDouble()]; // (the same sky each frame)
      if (worn[i] == 0) continue;
      final x = w * (0.06 + 0.88 * i / (parts - 1));
      final y = h * (0.3 - 0.1 * math.sin(math.pi * i / (parts - 1)));
      final stir = known[i] == 0 ? 0.3 : sum[i] / known[i];
      // quiet: a soft clear light
      final calm = Offset(x, y);
      canvas.drawCircle(
          calm,
          w * 0.07,
          Paint()
            ..shader = ui.Gradient.radial(calm, w * 0.07,
                [glow.withValues(alpha: 0.22 * (1 - stir)), glow.withValues(alpha: 0)]));
      // stirred: mist, more and thicker
      final many = (stir * 3.4).floor();
      for (var k = 0; k < many; k++) {
        final c = Offset(x + (jitter[k] - 0.5) * w * 0.08 + 5 * math.sin(time * 0.15 + i + k * 2),
            y + (jitter[k + 3] - 0.4) * h * 0.13);
        final r = w * (0.05 + 0.05 * jitter[k + 6]);
        canvas.drawCircle(
            c,
            r,
            Paint()
              ..blendMode = paper ? BlendMode.multiply : BlendMode.screen
              ..shader = ui.Gradient.radial(c, r, [cloud.withValues(alpha: 0.18 + 0.3 * stir), cloud.withValues(alpha: 0)]));
      }
    }
  }

  @override
  bool shouldRepaint(SignalPainter old) => true;
}

/// Ridge Line's ranges as a picture for the drawing to start from, cropped to
/// the land. Null when there are none.
Future<ui.Image?> rangesPicture(Map<int, List<double>> ranges, {required bool paper, bool water = false}) async {
  if (!ranges.values.any((r) => r.length > 1)) return null;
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
