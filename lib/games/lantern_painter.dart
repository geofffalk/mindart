import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import 'lantern.dart';

/// Lantern Steps' night: hills under a moon, the platforms with their lamps,
/// the fireflies, and the lantern.
class LanternPainter extends CustomPainter {
  final LanternSteps g;

  /// How full the breath is, 0 to 1: the flame in the lantern.
  final double fullness;

  /// 1 just after both platforms are reached, falling away.
  final double glow;

  /// 0 following the lantern, to 1: the whole way at once.
  final double whole;
  final bool paper;
  LanternPainter(this.g, {required this.fullness, this.glow = 0, this.whole = 0, required this.paper});

  /// How much of the way is seen at a time (a step is 5.6): from the water
  /// before a pair to the foot of its way down.
  static const inView = 5.0, lead = 0.75;

  static double get _all => LanternSteps.count * LanternSteps.length + 1;

  /// The whole way, to be completed with the drawing tools.
  static Future<ui.Image> picture(LanternSteps g, {required bool paper}) {
    const size = Size(2000, 900);
    final rec = ui.PictureRecorder();
    LanternPainter(g, fullness: 0.5, whole: 1, paper: paper).paint(Canvas(rec), size);
    final pic = rec.endRecording();
    return pic.toImage(size.width.round(), size.height.round()).whenComplete(pic.dispose);
  }

  static double _noise(int i, int salt) => ((math.sin(i * 127.1 + salt * 311.7) * 43758.5453) % 1).abs();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height, k = Curves.easeInOut.transform(whole.clamp(0.0, 1.0));
    canvas.clipRect(Offset.zero & size);
    final sky = paper
        ? const [Color(0xFF52608F), Color(0xFF8791B8), Color(0xFFC6B9CC)]
        : const [Color(0xFF070C22), Color(0xFF15204A), Color(0xFF34406F)];
    canvas.drawRect(Offset.zero & size, Paint()..shader = ui.Gradient.linear(Offset.zero, Offset(0, h), sky, const [0, 0.55, 1]));

    // where things are: along [seen] of the way, over the ground at [ground]
    final seen = ui.lerpDouble(inView, _all, k)!, per = w / seen;
    final left = ui.lerpDouble(g.x - lead, -0.5, k)!;
    final ground = h * ui.lerpDouble(0.86, 0.7, k)!, high = h * ui.lerpDouble(0.68, 0.5, k)!;
    // (small enough for two platforms side by side; and for the whole way at once)
    final unit = math.min(h * 0.115, w * 0.062) * ui.lerpDouble(1, 0.42, k)!;
    Offset at(double x, double y) => Offset((x - left) * per, ground - y * high);

    for (var i = 0; i < 90; i++) {
      final twinkle = 0.35 + 0.3 * math.sin(g.time * (0.5 + _noise(i, 3)) + i);
      canvas.drawCircle(Offset(((_noise(i, 1) * 1.2 - left * 0.006) % 1.1) * w, _noise(i, 2) * h * 0.7), 0.6 + 1.1 * _noise(i, 4),
          Paint()..color = Colors.white.withValues(alpha: twinkle));
    }
    final moon = Offset(w * 0.84 - left * w * 0.002, h * 0.2), r = h * 0.07;
    canvas.drawCircle(moon, r * 2.6, Paint()..shader = ui.Gradient.radial(moon, r * 2.6, const [Color(0x33DDE6FF), Color(0x00DDE6FF)]));
    canvas.drawCircle(moon, r, Paint()..color = const Color(0xFFE4EAF8));

    // three lines of hills, the further ones moving less
    final hills = paper
        ? const [Color(0xFF6F78A4), Color(0xFF535C8A), Color(0xFF39426C)]
        : const [Color(0xFF1C2852), Color(0xFF141E42), Color(0xFF0C1431)];
    for (final (i, c) in hills.indexed) {
      final along = left * (0.12 + 0.2 * i) * (1 - 0.6 * k), base = ground - h * (0.2 - 0.075 * i);
      final p = Path()..moveTo(0, h);
      for (var s = 0; s <= 48; s++) {
        final u = s / 48 * 4 + along + i * 9;
        p.lineTo(w * s / 48, base - h * 0.055 * (math.sin(u * 1.7) + 0.5 * math.sin(u * 3.9 + i)));
      }
      canvas.drawPath(p..lineTo(w, h), Paint()..color = c);
    }

    void scene() {
      for (final (i, s) in g.steps.indexed) {
        final from = i * LanternSteps.length;
        if (at(from + LanternSteps.length + 1, 0).dx < 0 || at(from, 0).dx > w) continue;
        _step(canvas, i, s, from, at, unit, k);
      }
      if (k < 1) _lantern(canvas, at(g.x, g.y), unit, 1 - k);
    }

    // still water below, and the lights in it
    final shore = ground + unit * 0.34, water = Rect.fromLTRB(0, shore, w, h);
    canvas.drawRect(
        water,
        Paint()
          ..shader = ui.Gradient.linear(Offset(0, shore), Offset(0, h),
              paper ? const [Color(0xFF55609A), Color(0xFF343D6B)] : const [Color(0xFF17224C), Color(0xFF070C20)]));
    canvas.save();
    canvas.clipRect(water);
    canvas.saveLayer(water, Paint()..color = Colors.white.withValues(alpha: 0.38));
    canvas.translate(0, 2 * shore);
    canvas.scale(1, -1);
    scene();
    canvas.restore();
    final ripple = Paint()..strokeWidth = math.max(0.8, h * 0.003);
    for (var i = 0; i < 26; i++) {
      final y = shore + (h - shore) * math.pow(_noise(i, 6), 1.4), long = w * (0.03 + 0.07 * _noise(i, 7));
      final x = ((_noise(i, 9) * 1.3 - left * 0.03 + 0.01 * math.sin(g.time * 0.4 + i)) % 1.2 - 0.1) * w;
      canvas.drawLine(Offset(x, y), Offset(x + long, y), ripple..color = const Color(0xFFB9C8F0).withValues(alpha: 0.07 + 0.1 * _noise(i, 11)));
    }
    canvas.restore();
    scene();
  }

  void _step(Canvas canvas, int i, LanternStep s, double from, Offset Function(double, double) at, double unit, double k) {
    // (dark while any breath will do; alight says the next is the double one)
    final now = i == g.index && g.alight, lv = g.level;
    final landed = now && g.part == LanternPart.landed;
    final one = at(from + LanternSteps.firstAt, lv.first), two = at(from + LanternSteps.secondAt, lv.second);

    // the way it goes, plain from the start: up, up again, and down
    if (!s.done && k < 1) {
      final dot = Paint()..color = Colors.white.withValues(alpha: (now ? 0.55 : 0.16) * (1 - k));
      void dots(Offset a, Offset b, Offset bend, int n) {
        for (var j = 1; j < n; j++) {
          final t = j / n;
          canvas.drawCircle(a * ((1 - t) * (1 - t)) + bend * (2 * t * (1 - t)) + b * (t * t), unit * 0.045, dot);
        }
      }

      final foot = at(from + LanternSteps.jetty + 0.1, 0.05);
      dots(foot, one, Offset(foot.dx + (one.dx - foot.dx) * 0.85, foot.dy), 9);
      dots(one, two, Offset(one.dx + (two.dx - one.dx) * 0.8, one.dy), 5);
    }

    // the fireflies down the other side
    for (var j = 0; j < LanternSteps.trail; j++) {
      final got = j < s.gathered;
      // (gathered, they are with the lantern; they shine in their places again
      // only in the picture at the end. Behind it as it went on, they looked to
      // be lighting up anew: user, 30 Dec 2026)
      if (got && k == 0) continue;
      if (s.done && !got) continue;
      final (dx, up) = g.way(LanternSteps.flyAt(j));
      final wander = Offset(math.sin(g.time * 1.1 + j * 2 + i), math.cos(g.time * 0.9 + j * 1.7)) * unit * 0.09;
      _fly(canvas, at(from + dx, up) - Offset(0, unit * 0.4) + wander, unit * 0.075, awake: s.lit ? 1 : (now ? 0.45 : 0.2), spark: i * 31 + j, shown: got ? k : 1);
    }

    _platform(canvas, one, unit, lamp: s.lit || landed ? 1 : (now ? 0.7 : 0.1));
    _platform(canvas, two, unit, lamp: s.lit ? 1 : (now ? 0.7 : 0.1));
    _jetty(canvas, at(from + LanternSteps.jetty, 0), unit, lamp: s.lit ? 1 : (now ? 1 : 0.15));
    // those sparkling over each, till they go with the lantern
    for (final (p, here, salt) in [(one, !s.rested, 0), (two, !s.lit, 50)]) {
      // (after a miss they have flown)
      final shown = s.misses == 0 ? 1.0 : (i == g.index ? 1 - g.sinceMiss / 1.2 : 0.0);
      if (!here || s.done || shown <= 0) continue;
      for (var j = 0; j < LanternSteps.cluster; j++) {
        final a = g.time * 0.9 + j * 1.9 + salt + i;
        final at = p + Offset((j - 1.5) * unit * 0.36 + math.sin(a) * unit * 0.06, -unit * (0.3 + 0.26 * (j % 2)) + math.cos(a * 1.3) * unit * 0.07);
        _fly(canvas, at, unit * 0.08, awake: now ? 1 : 0.25, spark: now ? i * 31 + j + salt : null, shown: shown.clamp(0.0, 1.0));
      }
    }
  }

  static const _light = Color(0xFFFFC9A3), _flies = Color(0xFFD9F7A8);

  /// ([spark]: which one it is, for each glints in its own time.)
  void _fly(Canvas canvas, Offset p, double r, {required double awake, int? spark, double shown = 1}) {
    if (awake > 0.4) {
      canvas.drawCircle(p, r * 4, Paint()..shader = ui.Gradient.radial(p, r * 4, [_flies.withValues(alpha: 0.4 * awake * shown), _flies.withValues(alpha: 0)]));
    }
    canvas.drawCircle(p, r, Paint()..color = _flies.withValues(alpha: (0.35 + 0.6 * awake) * shown));
    if (spark == null) return;
    final glint = math.pow(math.max(0, math.sin(g.time * (1.6 + _noise(spark, 12)) + spark * 2.3)), 3) * awake * shown;
    if (glint < 0.05) return;
    final ray = Paint()
      ..color = Colors.white.withValues(alpha: 0.9 * glint.clamp(0.0, 1.0))
      ..strokeWidth = math.max(0.8, r * 0.35)
      ..strokeCap = StrokeCap.round;
    final long = r * (1.2 + 2.2 * glint);
    canvas.drawLine(p - Offset(long, 0), p + Offset(long, 0), ray);
    canvas.drawLine(p - Offset(0, long), p + Offset(0, long), ray);
  }

  /// A few boards on the water and a lamp: where it waits for the double breath.
  void _jetty(Canvas canvas, Offset p, double unit, {required double lamp}) {
    final wood = Paint()..color = paper ? const Color(0xFF454B72) : const Color(0xFF2E3860);
    canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTRB(p.dx - unit * 0.8, p.dy + unit * 0.02, p.dx + unit * 0.8, p.dy + unit * 0.14), Radius.circular(unit * 0.05)), wood);
    for (final x in const [-0.6, 0.0, 0.6]) {
      canvas.drawRect(Rect.fromLTWH(p.dx + x * unit - unit * 0.04, p.dy + unit * 0.1, unit * 0.08, unit * 0.26), wood);
    }
    _lamp(canvas, Offset(p.dx + unit * 0.68, p.dy + unit * 0.02), unit, lamp);
  }

  /// A mossy stone in the air, a lamp at its edge. The lantern stands on [p].
  void _platform(Canvas canvas, Offset p, double unit, {required double lamp}) {
    final half = unit * 0.78;
    final stone = Path()
      ..moveTo(p.dx - half, p.dy)
      ..lineTo(p.dx + half, p.dy)
      ..quadraticBezierTo(p.dx + half * 0.9, p.dy + unit * 0.3, p.dx + half * 0.25, p.dy + unit * 0.46)
      ..quadraticBezierTo(p.dx - half * 0.6, p.dy + unit * 0.42, p.dx - half, p.dy)
      ..close();
    canvas.drawPath(stone, Paint()..color = paper ? const Color(0xFF4A5078) : const Color(0xFF3A4570));
    canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTRB(p.dx - half, p.dy - unit * 0.03, p.dx + half, p.dy + unit * 0.09), Radius.circular(unit * 0.06)),
        Paint()..color = Color.lerp(const Color(0xFF6E8FA0), const Color(0xFFA9D6C0), lamp)!);
    _lamp(canvas, Offset(p.dx + half * 0.86, p.dy), unit, lamp);
  }

  void _lamp(Canvas canvas, Offset foot, double unit, double lamp) {
    final top = foot - Offset(0, unit * 0.5);
    canvas.drawLine(foot, top, Paint()..color = const Color(0xFF9AA6C6)..strokeWidth = math.max(1, unit * 0.05));
    if (lamp > 0.3) {
      final r = unit * 1.5;
      canvas.drawCircle(top, r, Paint()..shader = ui.Gradient.radial(top, r, [_light.withValues(alpha: 0.5 * lamp), _light.withValues(alpha: 0)]));
    }
    canvas.drawCircle(top, unit * 0.12, Paint()..color = Color.lerp(const Color(0xFF55618C), const Color(0xFFFFE6D2), lamp)!);
  }

  void _lantern(Canvas canvas, Offset p, double unit, double alpha) {
    final flame = (0.45 + 0.45 * fullness + 0.25 * glow).clamp(0.0, 1.0);
    // (it stands on its foot at [p], and sways a little)
    final sway = 0.05 * math.sin(g.time * 1.4), c = p - Offset(0, unit * 0.62);
    canvas.save();
    canvas.translate(p.dx, p.dy);
    canvas.rotate(sway);
    canvas.translate(-p.dx, -p.dy);
    final r = unit * (2.0 + 1.2 * glow);
    canvas.drawCircle(c, r, Paint()..shader = ui.Gradient.radial(c, r, [_light.withValues(alpha: 0.55 * flame * alpha), _light.withValues(alpha: 0)]));
    final wide = unit * 0.42, body = Path()
      ..moveTo(p.dx - wide * 0.55, p.dy - unit * 0.08)
      ..quadraticBezierTo(p.dx - wide * 1.25, p.dy - unit * 0.75, p.dx - wide * 0.7, p.dy - unit * 1.12)
      ..quadraticBezierTo(p.dx, p.dy - unit * 1.3, p.dx + wide * 0.7, p.dy - unit * 1.12)
      ..quadraticBezierTo(p.dx + wide * 1.25, p.dy - unit * 0.75, p.dx + wide * 0.55, p.dy - unit * 0.08)
      ..close();
    canvas.drawPath(
        body,
        Paint()
          ..shader = ui.Gradient.radial(Offset(p.dx, p.dy - unit * 0.35), unit * 1.05, [
            Color.lerp(const Color(0xFFFFB08A), const Color(0xFFFFF1E2), flame)!.withValues(alpha: alpha),
            const Color(0xFFE9776B).withValues(alpha: alpha),
          ]));
    final rib = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(0.8, unit * 0.022)
      ..color = const Color(0xFFB24E52).withValues(alpha: 0.45 * alpha);
    for (final s in const [-0.5, 0.5]) {
      canvas.drawPath(
          Path()
            ..moveTo(p.dx + wide * 0.4 * s, p.dy - unit * 0.08)
            ..quadraticBezierTo(p.dx + wide * 1.1 * s, p.dy - unit * 0.7, p.dx + wide * 0.45 * s, p.dy - unit * 1.2),
          rib);
    }
    canvas.drawLine(Offset(p.dx - wide * 0.55, p.dy - unit * 0.08), Offset(p.dx + wide * 0.55, p.dy - unit * 0.08),
        Paint()..color = const Color(0xFF8C3F48).withValues(alpha: alpha)..strokeWidth = math.max(1.5, unit * 0.07)..strokeCap = StrokeCap.round);
    canvas.restore();

    // the ones it has gathered go round it
    final with_ = g.score == 0 ? 0 : math.min(14, 2 + g.score ~/ 6);
    for (var i = 0; i < with_; i++) {
      final a = g.time * (0.5 + 0.35 * _noise(i, 8)) + i * 2.4;
      _fly(canvas, c + Offset(math.cos(a) * unit * (0.75 + 0.3 * _noise(i, 5)), math.sin(a * 1.3) * unit * 0.7), unit * 0.055, awake: 0.9 * alpha);
    }
  }

  @override
  bool shouldRepaint(LanternPainter old) => true;
}
