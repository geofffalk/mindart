import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';

import 'canvas_art.dart' show breathColour;

/// One breath's stain, on a sheet of side 1.
class Stain {
  final Offset at;
  double radius; // where the water has spread to (the breath in)
  double drawn = 0; // how far it has drawn back in (the breath out)
  double pigment = 0; // its colour coming up, as it spreads
  double outFor = 0;

  /// Its colour for good, from start to end: by the length of the breath out
  /// before it.
  final double long;
  double dry = 0;
  /// Being painted into the sheet for good: 0 not yet .. 1 done.
  double baked = 0;
  Stain(this.at, this.radius, {this.long = 4.8});

  /// How far the edge has dried where the breath in ended (0 wet, 1 dry): the
  /// line there comes up slowly, all through the breath out and on after it.
  double mark = 0;

  Color colourOn({required bool paper}) => breathColour(long, paper: paper, at: Tidemarks.colours);

  /// How wide the water is now: it draws well back from its mark.
  double get shown => radius * (1 - 0.68 * drawn);
}

/// Tidemarks: painting wet in wet with the breath. The breath in spreads a
/// drop of colour, wider the longer it is; where it ends the water leaves its
/// mark, a line that stays; the breath out draws the same colour back in from
/// that line, all the way through; and then it dries. One breath, one colour (user, 28 Dec 2026: a
/// new colour bursting out on the breath out was disconcerting); it is the
/// next breath that takes its colour from how long this one was. Each drop
/// falls beside the last, turned aside by how long the last breath out was,
/// so the wearer steers the painting as they breathe.
class Tidemarks {
  static const wet = 6, most = 16;

  /// How long a breath out gives each colour. Slow breathing is the way of it
  /// here, so rose and yellow come of an easy shorter breath, not a hurried one
  /// (user, 29 Dec 2026: "nearly impossible to get red/yellow").
  static const colours = [2.6, 3.4, 4.1, 4.8, 5.7, 7.0, 9.0];
  final List<Stain> stains = [];

  /// The page, in sides of its shorter one: 1 by 1 is square, and it lies
  /// evenly round (0.5, 0.5).
  /// (Drops are placed on it; the water may well run on past its edge.)
  Size get page => _page;
  Size _page = const Size(1, 1);
  set page(Size v) {
    _shape = v;
    if (stains.isEmpty) {
      _page = v;
      view = Rect.fromCenter(center: const Offset(0.5, 0.5), width: v.width, height: v.height);
    }
  }

  // The shape of the space it is shown in (it changes as the phone is turned).
  Size _shape = const Size(1, 1);

  /// The part of the picture on show. It draws back, gently, so that all the
  /// water is always seen, whatever the shape of the screen (user, 28 Dec 2026:
  /// "the mark should not be cropped").
  Rect view = const Rect.fromLTWH(0, 0, 1, 1);

  /// All the water there is or has been, and a little room round it.
  Rect get reachOf {
    var all = Rect.fromCenter(center: const Offset(0.5, 0.5), width: 0.1, height: 0.1);
    for (final s in stains) {
      // (its edge wanders out past its radius)
      all = all.expandToInclude(Rect.fromCircle(center: s.at, radius: s.radius * 1.32 + 0.02));
    }
    return all;
  }

  /// What must be shown: the page as it is shaped now, or more.
  Rect get wanted {
    final all = stains.isEmpty ? Rect.fromCenter(center: const Offset(0.5, 0.5), width: 0.1, height: 0.1) : reachOf;
    // (the page itself at the least, so it never closes in on one drop)
    var w = math.max(_shape.width, all.width), h = math.max(_shape.height, all.height);
    w = math.max(w, h * _shape.width / _shape.height);
    h = w * _shape.height / _shape.width;
    double middle(double lo, double hi, double size) => (0.5).clamp(math.min(hi - size / 2, lo + size / 2), math.max(hi - size / 2, lo + size / 2)).toDouble();
    return Rect.fromCenter(center: Offset(middle(all.left, all.right, w), middle(all.top, all.bottom, h)), width: w, height: h);
  }

  void _look(double dt) {
    final to = wanted;
    if ((view.width / view.height - to.width / to.height).abs() > 0.01) {
      view = to; // (the phone was turned)
      return;
    }
    view = Rect.lerp(view, to, 1 - math.exp(-dt / 0.6))!;
  }
  Rect get sheet => Rect.fromCenter(center: const Offset(0.5, 0.5), width: page.width, height: page.height);
  int breaths = 0;
  double time = 0;

  /// The drop of the breath under way, or null.
  Stain? water;
  bool? _was;
  double _in = 0, _out = 0, _outFor = 0, _usualOut = 4;
  double _heading = -0.7;

  bool get full => breaths >= most;

  /// How far a breath in of [seconds] spreads.
  static double reach(double seconds) => 0.05 + 0.44 * (1 - math.exp(-math.max(0, seconds - 0.2) / 4.0));

  Offset _next() {
    if (stains.isEmpty) return const Offset(0.5, 0.5);
    final last = stains.last;
    // on from the last, just touching; aside by the length of its breath out
    _heading += 0.5 + 0.42 * (last.outFor - 3.5);
    // near the way it was turned, but out of the thick of what's there, and
    // on the page
    Offset? best;
    var most = -1e9;
    for (var i = 0; i < 24; i++) {
      final aside = (i.isEven ? 1 : -1) * (i ~/ 2 + (i.isOdd ? 1 : 0)) * math.pi / 12;
      final to = last.at + Offset.fromDirection(_heading + aside, last.radius * 0.7 + 0.08);
      if (!sheet.deflate(0.28).contains(to)) continue;
      var near = 0.0;
      for (final s in stains) {
        near += math.max(0, 1 - (s.at - to).distance / 0.24);
      }
      final good = -near - 0.22 * aside.abs();
      if (good > most) {
        most = good;
        best = to;
      }
    }
    if (best == null) {
      // (nowhere near: across the page, where there's most room)
      final r = sheet.deflate(0.28), i = stains.length * 0.6180339;
      return Offset(r.left + r.width * (i % 1), r.top + r.height * ((i * 1.7) % 1));
    }
    _heading = (best - last.at).direction;
    return best;
  }

  /// Moves on; true when a breath is finished.
  /// [pace]: how fast the air is moving beside a usual breath (fine
  /// control); null: only its direction is known.
  bool tick(double dt, bool? breathingIn, {double? pace}) {
    time += dt;
    _look(dt);
    for (final s in stains) {
      // (it goes on drying after its own breath)
      if (s.drawn > 0) s.mark = math.min(1, s.mark + dt / (s == stains.last ? 14 : 5));
      if (_was == null || s != stains.last) s.dry = math.min(1, s.dry + dt / 14);
    }
    if (breathingIn == null || full) return false;
    var finished = false;
    if (_was != breathingIn) {
      if (breathingIn) {
        finished = _was == false && _out > 0.4;
        if (finished) breaths++;
        if (full) {
          _was = breathingIn;
          water = null;
          return finished;
        }
        _in = 0;
        water = Stain(_next(), reach(0), long: stains.isEmpty ? 4.8 : math.max(1.5, stains.last.outFor));
        stains.add(water!);
      } else if (water != null) {
        _usualOut += ((_outFor > 1 ? _outFor : _usualOut) - _usualOut) * 0.4;
        _out = _outFor = 0;
      }
      _was = breathingIn;
    }
    final w = water;
    if (breathingIn) {
      _in += dt * (pace ?? 1);
      if (w != null) {
        w.radius = reach(_in);
        w.pigment = 0.8 * (1 - math.exp(-_in / 1.4));
      }
    } else {
      final p = pace ?? 1;
      // (steadily while the air goes, a little faster with a stronger breath: a tail too faint to measure still draws)
      if (p > 0.03) _out += dt * (0.6 + 0.4 * math.min(2, p));
      if (p > 0.08) _outFor += dt; // (its colour: how long the air really went out)
      if (w != null && stains.isNotEmpty && identical(stains.last, w)) {
        w.outFor = _outFor;
        // seen all through the breath: evenly to its usual end, then more slowly
        final k = _out / _usualOut.clamp(2.5, 9.0);
        w.drawn = k < 0.8 ? k : 0.8 + 0.2 * (1 - math.exp(-(k - 0.8) / 0.2));
        w.mark = math.max(w.mark, 0.8 * w.drawn * w.drawn);
        w.pigment = math.max(w.pigment, 0.8) + (1 - math.max(w.pigment, 0.8)) * w.drawn;
      }
    }
    return finished;
  }
}

/// Paints a sheet of [Tidemarks]: what has dried is a picture ([sheet]); the
/// last few are wet and alive.
class TidemarksPainter extends CustomPainter {
  final Tidemarks t;
  final ui.FragmentProgram? program;
  final ui.Image? sheet;

  /// Where on the page [sheet] lies (as it was when it was begun).
  final Rect sheetAt;
  /// The paper under it (null: clear, for the drawing tools' own sheet).
  final Color? paper;
  final ui.Image? grain;

  /// Colours that sink into paper; else light, on a dark look.
  final bool onPaper;

  /// The part of the picture to paint (null: what is on show).
  final Rect? view;
  const TidemarksPainter(this.t, this.program, this.sheet, {this.paper, this.grain, required this.onPaper, this.sheetAt = const Rect.fromLTWH(0, 0, 1, 1), this.view});

  @override
  void paint(Canvas canvas, Size size) {
    // (as many pixels to a side of the page as the part on show allows)
    final look = view ?? t.view, s = size.width / look.width;
    final page = Offset.zero & size;
    canvas.save();
    canvas.clipRRect(RRect.fromRectAndRadius(page, Radius.circular(paper == null ? 0 : size.shortestSide * 0.02)));
    if (paper != null) canvas.drawRect(page, Paint()..color = paper!);
    final g = grain;
    if (g != null) {
      canvas.drawRect(
          page,
          Paint()
            ..shader = ui.ImageShader(g, TileMode.repeated, TileMode.repeated, Matrix4.identity().storage));
    }
    canvas.translate(-look.left * s, -look.top * s);
    final whole = Rect.fromLTWH(look.left * s, look.top * s, size.width, size.height);
    final img = sheet;
    if (img != null) {
      canvas.drawImageRect(img, Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble()), Rect.fromLTWH(sheetAt.left * s, sheetAt.top * s, sheetAt.width * s, sheetAt.height * s),
          Paint()
            ..blendMode = onPaper ? BlendMode.multiply : BlendMode.screen
            ..filterQuality = FilterQuality.medium);
    }
    final p = program;
    if (p != null) wash(canvas, s, p, [for (final d in t.stains) if (d.baked < 1) d], time: t.time, onPaper: onPaper, over: whole);
    canvas.restore();
  }

  /// [drops] (the last six at most), wet, on a sheet of side [s].
  static void wash(Canvas canvas, double s, ui.FragmentProgram program, List<Stain> drops,
      {required double time, required bool onPaper, bool whole = false, Rect? over}) {
    final list = drops.length > Tidemarks.wet ? drops.sublist(drops.length - Tidemarks.wet) : drops;
    final sh = program.fragmentShader();
    var i = 0;
    void f(double v) => sh.setFloat(i++, v);
    f(s);
    f(s);
    f(time);
    f(onPaper ? 0 : 1);
    for (var k = 0; k < Tidemarks.wet; k++) {
      final d = k < list.length ? list[k] : null;
      f((d?.at.dx ?? 0) * s);
      f((d?.at.dy ?? 0) * s);
      f((d?.shown ?? 0) * s);
      f(d?.dry ?? 0);
    }
    for (var k = 0; k < Tidemarks.wet; k++) {
      final d = k < list.length ? list[k] : null;
      final c = d?.colourOn(paper: onPaper) ?? const Color(0xFFFFFFFF);
      f(c.r);
      f(c.g);
      f(c.b);
      // (going into the sheet, it fades from the wet as the sheet takes it)
      f(d == null ? 0 : d.pigment * (whole ? 1 : 1 - d.baked));
    }
    for (var k = 0; k < Tidemarks.wet; k++) {
      final d = k < list.length ? list[k] : null;
      f((d?.radius ?? 0) * s);
      f(d == null ? 0 : d.mark);
      f(d?.drawn ?? 0);
      f(0);
    }
    canvas.drawRect(over ?? Rect.fromLTWH(0, 0, s, s), Paint()
      ..shader = sh
      ..blendMode = onPaper ? BlendMode.multiply : BlendMode.screen);
  }

  /// [stain] dried into [sheet] (or a new one), [side] pixels to the page's
  /// shorter side, lying at [at].
  static ui.Image dryInto(ui.Image? sheet, Stain stain, ui.FragmentProgram program, int side, double time,
      {required bool onPaper, Rect at = const Rect.fromLTWH(0, 0, 1, 1)}) {
    final rec = ui.PictureRecorder();
    final canvas = Canvas(rec);
    final page = Rect.fromLTWH(0, 0, side * at.width, side * at.height);
    // (multiplied stain on stain: on white, taken clear again by the caller)
    if (onPaper) canvas.drawRect(page, Paint()..color = const Color(0xFFFFFFFF));
    if (sheet != null) canvas.drawImageRect(sheet, Rect.fromLTWH(0, 0, sheet.width.toDouble(), sheet.height.toDouble()), page, Paint());
    canvas.translate(-at.left * side, -at.top * side);
    wash(canvas, side.toDouble(), program, [stain], time: time, onPaper: onPaper, whole: true, over: page.shift(at.topLeft * side.toDouble()));
    final pic = rec.endRecording();
    final img = pic.toImageSync(page.width.round(), page.height.round());
    pic.dispose();
    return img;
  }

  @override
  bool shouldRepaint(TidemarksPainter old) => true;
}
