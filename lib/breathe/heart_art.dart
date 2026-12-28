import 'dart:math' as math;

import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';

import 'canvas_art.dart' show breathColour;

/// One heartbeat, as the pictures use it: the time since the one before (ms),
/// and where in the breath it fell (0 the start of the breath in, 0.5 the
/// turn, 1 the end of the breath out; null: no breath sensed).
class Beat {
  final double ms;
  final double? breath;
  const Beat(this.ms, [this.breath]);
}

enum HeartStyle {
  rings('Rings', 'Each breath is a ring, like a tree\'s. Your heartbeats shape its edge'),
  weave('Weave', 'Each beat is a stitch, worked light as you breathe in and deep as you breathe out'),
  strings('Strings', 'One thread for every beat');

  final String label, words;
  const HeartStyle(this.label, this.words);
  bool get needsBreath => this != HeartStyle.strings;
}

class HeartRow {
  final List<Beat> beats = [];
  /// A breath in (a row's direction); how long it took (s).
  final bool inward;
  double seconds = 0;
  HeartRow(this.inward);
}

/// A slow picture: a minute is about seventy beats and a dozen breaths.
class HeartArt {
  HeartArt({this.style = HeartStyle.rings});
  HeartStyle style;

  /// Beats by half breath (in, out, in...); all in one row without breath.
  final List<HeartRow> rows = [];
  final List<double> _late = []; // the last beats, for what is usual
  double _mean = 850, _range = 60;
  int beats = 0;

  static const mostRings = 56, mostStrings = 240;
  int get breaths => rows.where((r) => !r.inward && r.beats.isNotEmpty).length;
  bool get full => switch (style) {
        HeartStyle.rings => breaths >= mostRings,
        HeartStyle.weave => beats >= HeartPainter.across * HeartPainter.up,
        HeartStyle.strings => beats >= mostStrings,
      };

  /// Quicker (towards 1) or slower (towards -1) than is usual for this heart
  /// just now. Its own last minute is the measure: no two hearts compare.
  double pace(double ms) => ((_mean - ms) / (2.2 * _range)).clamp(-1.0, 1.0);

  // what has been drawn, kept until the next beat (a picture of hundreds of
  // marks isn't made again for every frame)
  ui.Picture? _kept;
  (int, HeartStyle, bool)? _keptFor;
  Offset _tip = const Offset(0.5, 0.5);
  List<double> _edge = const [];
  double _wide = 0;

  final List<double> paces = []; // as each beat was judged when it came

  void beat(double ms, {bool? breathingIn, double? at}) {
    if (ms < 300 || ms > 2000 || full) return;
    _late.add(ms);
    if (_late.length > 60) _late.removeAt(0);
    if (_late.length >= 4) {
      _mean = _late.reduce((a, b) => a + b) / _late.length;
      final v = _late.fold<double>(0, (a, b) => a + (b - _mean) * (b - _mean)) / _late.length;
      _range = math.sqrt(v).clamp(18.0, 160.0);
    }
    beats++;
    paces.add(pace(ms));
    if (rows.isEmpty || (breathingIn != null && rows.last.inward != breathingIn)) rows.add(HeartRow(breathingIn ?? true));
    rows.last.beats.add(Beat(ms, at));
    rows.last.seconds += ms / 1000;
  }

  void clear() {
    rows.clear();
    paces.clear();
    beats = 0;
  }
}

Color paceColour(double pace, {required bool paper}) {
  final t = (pace + 1) / 2;
  const dark = [Color(0xFF6B7BFF), Color(0xFF58C6E8), Color(0xFFFFD28A), Color(0xFFFF7F8E)];
  const light = [Color(0xFF3B4B9E), Color(0xFF2F7F9A), Color(0xFFB9812B), Color(0xFFB23A4E)];
  final c = paper ? light : dark;
  final k = (t * 3).clamp(0.0, 2.999);
  return Color.lerp(c[k.floor()], c[k.floor() + 1], k - k.floor())!;
}

class HeartPainter extends CustomPainter {
  final HeartArt a;
  final bool paper, art;
  /// How lately the last beat came: 1 at the beat, falling to 0.
  final double glow;
  /// The breath now (0..1), for the ring being made.
  final double? breath;
  const HeartPainter(this.a, {required this.paper, this.glow = 0, this.breath, this.art = false});

  Paint _line(Color c, double w) => Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = w
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round
    ..color = c;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.shortestSide;
    canvas.save();
    canvas.translate((size.width - s) / 2, (size.height - s) / 2);
    canvas.scale(s);
    final key = (a.beats, a.style, paper);
    if (a._keptFor != key) {
      final rec = ui.PictureRecorder();
      _draw(Canvas(rec));
      a._kept?.dispose();
      a._kept = rec.endRecording();
      a._keptFor = key;
    }
    canvas.drawPicture(a._kept!);
    if (!art) _alive(canvas);
    canvas.restore();
  }

  /// Over it, what moves: the latest beat's glow, and where the breath is.
  void _alive(Canvas canvas) {
    final light = paper ? const Color(0xFFB23A4E) : const Color(0xFFFFE9C8);
    if (a.style == HeartStyle.rings) {
      final b = breath;
      if (b == null) return;
      final i = (b * _around).floor() % _around;
      final r = (a._edge.isEmpty ? 0.012 : a._edge[i]) + math.max(0.006, a._wide * 0.9);
      final at = const Offset(0.5, 0.5) + Offset.fromDirection(-math.pi / 2 + 2 * math.pi * b, r);
      canvas.drawCircle(at, 0.007 + 0.013 * glow, Paint()..color = light.withValues(alpha: 0.45 + 0.5 * glow));
    } else if (a.beats > 0) {
      canvas.drawCircle(a._tip, 0.008 + 0.02 * glow, Paint()..color = paceColour(a.paces.last, paper: paper).withValues(alpha: 0.25 + 0.5 * glow));
    }
  }

  void _draw(Canvas canvas) {
    switch (a.style) {
      case HeartStyle.rings:
        _rings(canvas);
      case HeartStyle.weave:
        _weave(canvas);
      case HeartStyle.strings:
        _strings(canvas);
    }
  }

  // A trunk: once round is one breath, in on the right, out on the left.
  // Quicker beats push the edge out. Each ring grows on the one inside it,
  // keeping something of its shape, as wood does; a longer breath grows a
  // wider ring.
  static const _around = 96;
  void _rings(Canvas canvas) {
    var edge = List<double>.filled(_around, 0.012);
    var k = 0; // which beat, for its pace
    final rows = a.rows;
    final centre = const Offset(0.5, 0.5);
    Offset at(int i, double r) => centre + Offset.fromDirection(-math.pi / 2 + 2 * math.pi * i / _around, r);
    final last = rows.length;
    // the rings grow finer so the whole trunk always fits
    final n = math.max(14, a.breaths + 1);
    final wide = 0.44 / math.max(n, 14);
    final paths = <(Path, Color, double)>[];
    for (var r = 0; r < last;) {
      // one breath: a row in and the row out after it
      final marks = <(double, double)>[];
      var seconds = 0.0, out = 0.0;
      var took = 0;
      while (r < last && took < 2) {
        final row = rows[r];
        if (took == 1 && row.inward) break;
        for (final b in row.beats) {
          marks.add((b.breath ?? 0, a.paces[k++]));
        }
        seconds += row.seconds;
        if (!row.inward) out = row.seconds;
        took += row.inward ? 1 : 2;
        r++;
      }
      if (marks.isEmpty) continue;
      final next = <double>[];
      for (var i = 0; i < _around; i++) {
        final here = i / _around;
        // the beats near this part of the breath, nearer ones more
        var sum = 0.0, weight = 0.02;
        for (final (p, pace) in marks) {
          var d = (p - here).abs();
          d = math.min(d, 1 - d);
          final w = math.exp(-d * d / 0.006);
          sum += pace * w;
          weight += w;
        }
        final grown = wide * (0.62 + 0.45 * (seconds / 9).clamp(0.3, 1.6)) * (1 + 0.85 * sum / weight);
        next.add(edge[i] + math.max(wide * 0.12, grown));
      }
      // (the outline eased a little back towards round, or it would run away)
      final mean = next.reduce((x, y) => x + y) / _around;
      edge = [for (final e in next) e + (mean - e) * 0.05];
      final path = Path()..addPolygon([for (var i = 0; i < _around; i++) at(i, edge[i])], true);
      paths.add((path, breathColour(math.max(1.5, out), paper: paper), seconds));
    }
    // (a heart that varies a good deal grows a trunk well off its middle: it
    // is always kept on the page)
    final most = edge.reduce(math.max);
    final fit = most > 0.47 ? 0.47 / most : 1.0;
    canvas.save();
    canvas.translate(0.5 - 0.5 * fit, 0.5 - 0.5 * fit);
    canvas.scale(fit);
    // outside in: each ring's wood, then its line
    for (var i = paths.length - 1; i >= 0; i--) {
      final (path, colour, seconds) = paths[i];
      final ring = i.isEven;
      canvas.drawPath(path, Paint()..color = Color.lerp(paper ? const Color(0xFFEAD9B8) : const Color(0xFF14233F), colour, ring ? 0.32 : 0.2)!.withValues(alpha: art ? 0.9 : 0.85));
      canvas.drawPath(path, _line(colour.withValues(alpha: 0.95), wide * 0.13 * (0.6 + (seconds / 8).clamp(0.3, 1.5))));
    }
    canvas.restore();
    a._edge = [for (final e in edge) e * fit];
    a._wide = wide * fit;
  }

  // Knitting: a stitch for every beat, back and forth. Its colour is the
  // beat's pace; the breath in is worked light and the breath out deep, so
  // breathing makes the pattern: bands that lean, drift or line up as its
  // length changes against the row's.
  static const across = 24, up = 22;
  void _weave(Canvas canvas) {
    const w = 0.92 / across, h = 0.92 / up;
    var k = 0;
    for (final row in a.rows) {
      for (var n = 0; n < row.beats.length; n++, k++) {
        final line = k ~/ across, col = line.isEven ? k % across : across - 1 - k % across;
        final x = 0.04 + (col + 0.5) * w, y = 0.96 - (line + 1) * h;
        final base = paceColour(a.paces[k], paper: paper);
        final colour = row.inward
            ? Color.lerp(base, const Color(0xFFFFFFFF), paper ? 0.5 : 0.42)!
            : Color.lerp(base, paper ? const Color(0xFF1B2A4A) : const Color(0xFF0B1230), paper ? 0.12 : 0.38)!;
        // a knit stitch: two leaning strands meeting at the foot
        for (final side in const [-1.0, 1.0]) {
          final p = Path()
            ..moveTo(x + side * w * 0.06, y + h * 1.12)
            ..cubicTo(x + side * w * 0.5, y + h * 0.8, x + side * w * 0.56, y + h * 0.3, x + side * w * 0.33, y + h * 0.02)
            ..cubicTo(x + side * w * 0.2, y + h * 0.2, x + side * w * 0.14, y + h * 0.5, x + side * w * 0.06, y + h * 0.72)
            ..close();
          canvas.drawPath(p, Paint()..color = Color.lerp(colour, const Color(0xFF000000), side > 0 ? 0.14 : 0)!);
        }
        a._tip = Offset(x, y + h * 0.5);
      }
    }
  }

  // String art: pins round a circle, a thread from pin to pin at each beat.
  // The usual beat goes a fixed way on round; quicker or slower ones go a
  // little further or less, and the threads' crossings make the curves.
  void _strings(Canvas canvas) {
    const centre = Offset(0.5, 0.5), r = 0.47;
    var angle = -math.pi / 2, k = 0;
    canvas.drawCircle(centre, r, _line((paper ? const Color(0xFF243B58) : const Color(0xFFEAF4FF)).withValues(alpha: 0.25), 0.0016));
    var from = centre + Offset.fromDirection(angle, r);
    for (final row in a.rows) {
      for (final _ in row.beats) {
        final pace = a.paces[k];
        // slowly tightening: the inner curve closes as the piece goes on
        final way = 2 * math.pi * (0.302 + 0.17 * k / HeartArt.mostStrings);
        angle += way + pace * 0.045;
        final to = centre + Offset.fromDirection(angle, r);
        canvas.drawLine(from, to, _line(paceColour(pace, paper: paper).withValues(alpha: 0.6), 0.0017));
        from = to;
        k++;
      }
    }
    a._tip = from;
  }

  @override
  bool shouldRepaint(HeartPainter old) => true;
}

