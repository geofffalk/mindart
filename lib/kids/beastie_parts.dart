import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'beastie_arms.dart';

/// A beastie a child built, in the cast's style (tool/beasties/cast.py): a
/// heavy body, a furry or smooth edge, one or two eyes, something on top,
/// arms, legs (or tentacles, or drips), a tail, a colour.
class BeastieRecipe {
  final String id;
  final String body, edge, top, arms, legs, tail;
  final int eyes;
  final int colour;

  const BeastieRecipe({
    required this.id,
    this.body = 'round',
    this.edge = 'fur',
    this.top = 'curly',
    this.eyes = 2,
    this.arms = 'wave',
    this.legs = 'stubby',
    this.tail = 'none',
    this.colour = 0xFF5B4B8A,
  });

  static const bodies = ['round', 'egg', 'pear', 'wide', 'lumpy'];
  static const edges = ['smooth', 'fur', 'sides'];
  static const tops = [
    'none',
    'curly',
    'horns',
    'ears',
    'antenna',
    'spikes',
    'wings',
    'hair',
    'pigtails'
  ];
  static const eyeCounts = [2, 1];
  static const armsOptions = ['wave', 'up', 'out', 'shaggy', 'none'];
  static const legsOptions = ['stubby', 'bigfeet', 'tentacles', 'drips'];
  static const tails = ['none', 'dragon', 'curly'];

  /// Body colours: deep enough for the white eyes and the felt-tips to show.
  /// Mid-tones (user): they read against the dark sky, with white eyes and
  /// the felt-tips still showing.
  static const colours = [
    0xFF5B4B8A, 0xFF7A4E9E, 0xFF3E7F86, 0xFF4F6FA8,
    0xFFA0525E, 0xFF3F8C7A, 0xFF8A6A45, 0xFF6A5A9E,
  ];

  BeastieRecipe copyWith({
    String? body,
    String? edge,
    String? top,
    int? eyes,
    String? arms,
    String? legs,
    String? tail,
    int? colour,
  }) =>
      BeastieRecipe(
        id: id,
        body: body ?? this.body,
        edge: edge ?? this.edge,
        top: top ?? this.top,
        eyes: eyes ?? this.eyes,
        arms: arms ?? this.arms,
        legs: legs ?? this.legs,
        tail: tail ?? this.tail,
        colour: colour ?? this.colour,
      );

  /// A random one ("Surprise me").
  static BeastieRecipe random(String id, [math.Random? rnd]) {
    final r = rnd ?? math.Random();
    T pick<T>(List<T> l) => l[r.nextInt(l.length)];
    return BeastieRecipe(
      id: id,
      body: pick(bodies),
      edge: pick(edges),
      top: pick(tops),
      eyes: pick(eyeCounts),
      arms: pick(armsOptions),
      legs: pick(legsOptions),
      tail: pick(tails),
      colour: pick(colours),
    );
  }

  /// What the body looks like (everything but its colour): the key its
  /// drawn image is kept under.
  String get shapeKey => '$body/$edge/$top/$eyes/$arms/$legs/$tail';

  Map<String, dynamic> toJson() => {
        'v': 2,
        'id': id,
        'body': body,
        'edge': edge,
        'top': top,
        'eyes': eyes,
        'arms': arms,
        'legs': legs,
        'tail': tail,
        'colour': colour,
      };

  /// From a saved one (one from before the cast's style gets a fur ball).
  factory BeastieRecipe.fromJson(Map<String, dynamic> j) {
    String pick(String key, List<String> from, String fallback) {
      final v = j[key];
      return v is String && from.contains(v) ? v : fallback;
    }

    return BeastieRecipe(
      id: j['id'] as String,
      body: pick('body', bodies, 'round'),
      edge: pick('edge', edges, 'fur'),
      top: pick('top', tops, 'curly'),
      eyes: j['eyes'] == 1 ? 1 : 2,
      arms: pick('arms', armsOptions, 'wave'),
      legs: pick('legs', legsOptions, 'stubby'),
      tail: pick('tail', tails, 'none'),
      colour: j['colour'] as int? ?? 0xFF5B4B8A,
    );
  }

  @override
  bool operator ==(Object o) =>
      o is BeastieRecipe &&
      o.id == id &&
      o.shapeKey == shapeKey &&
      o.colour == colour;
  @override
  int get hashCode => Object.hash(id, shapeKey, colour);
}

/// A body to build on (tool/beasties/gen_beasties.py BODIES, in its 400 x
/// 520 frame), with where its mouth opens for one eye or two.
class BodyShape {
  final Offset centre;
  final double rx, ry, bell, top, lump;
  final List<double> phases;

  /// Where the mouth opens (app image pixels, twice the frame), by eyes.
  final Map<int, Offset> mouth;
  /// How wide and tall it opens, by eyes.
  final Map<int, Size> mouthSize;

  const BodyShape({
    required this.centre,
    required this.rx,
    required this.ry,
    required this.bell,
    required this.top,
    required this.lump,
    required this.phases,
    required this.mouth,
    this.mouthSize = const {},
  });

  static Map<String, BodyShape> all = const {};
  static const frame = Size(400, 520);

  /// Loads the bodies (once). Missing outside the kids flavour: none.
  static Future<Map<String, BodyShape>> load() async {
    if (all.isNotEmpty) return all;
    try {
      all = parse(jsonDecode(
              await rootBundle.loadString('assets/kids/maker/maker.json'))
          as Map<String, dynamic>);
    } catch (_) {
      all = const {};
    }
    return all;
  }

  static Map<String, BodyShape> parse(Map<String, dynamic> j) {
    Offset pt(dynamic p) =>
        Offset((p[0] as num).toDouble(), (p[1] as num).toDouble());
    final phases = [for (final p in j['phases'] as List) (p as num).toDouble()];
    return {
      for (final MapEntry(:key, :value)
          in (j['bodies'] as Map<String, dynamic>).entries)
        key: BodyShape(
          centre: pt(value['c']),
          rx: ((value['r'] as List)[0] as num).toDouble(),
          ry: ((value['r'] as List)[1] as num).toDouble(),
          bell: (value['bell'] as num).toDouble(),
          top: (value['top'] as num).toDouble(),
          lump: (value['lump'] as num).toDouble(),
          phases: phases,
          mouth: {1: pt(value['mouth1']), 2: pt(value['mouth2'])},
          mouthSize: {
            for (final n in [1, 2])
              if (value['mouthSize$n'] case [final num w, final num h]) n: Size(w.toDouble(), h.toDouble()),
          },
        ),
    };
  }
}

/// Draws a recipe's body and parts, then melts them into one silhouette
/// (blurred and cut at a threshold, as tool/beasties/cast.py does). Done on
/// the pixels in Dart, so it looks the same at every size and renderer.
class BeastieParts {
  /// Where the feet stand: a little below the body, as in the cast.
  static double _ground(BodyShape s) => s.centre.dy + s.ry + 32;

  /// The parts, sharp, in the frame's coordinates (scale the canvas first).
  static void paintParts(Canvas c, BeastieRecipe r, BodyShape s, Paint p, {bool withArms = true}) {
    _body(c, r, s, p);
    _top(c, r.top, s, p);
    if (withArms) BeastieArms.paint(c, arms(r, s), rest(r), p);
    _legs(c, r.legs, s, p);
    _tail(c, r.tail, s, p);
  }

  static final _made = <String, ui.Image>{};

  /// The melted body as a white image, [scale] times the frame (2: the size
  /// BeastieFigure uses; small for the maker's buttons). Kept.
  static Future<ui.Image> render(BeastieRecipe r, BodyShape s,
      {double scale = 2, bool arms = true}) async {
    final key = '${r.shapeKey}@$scale$arms';
    final kept = _made[key];
    if (kept != null) return kept;
    final w = (BodyShape.frame.width * scale).round(),
        h = (BodyShape.frame.height * scale).round();
    final rec = ui.PictureRecorder();
    final c = Canvas(rec)..scale(scale);
    paintParts(c, r, s, Paint()..color = Colors.white, withArms: arms);
    final sharp = await rec.endRecording().toImage(w, h);
    final data = (await sharp.toByteData(format: ui.ImageByteFormat.rawRgba))!
        .buffer
        .asUint8List();
    sharp.dispose();
    final alpha = Float32List(w * h);
    for (var i = 0; i < w * h; i++) {
      alpha[i] = data[i * 4 + 3].toDouble();
    }
    // a gaussian of sigma 1.6 frame units: three box blurs each way
    final sigma = 1.6 * scale;
    final radius =
        math.max(1, ((math.sqrt(4 * sigma * sigma + 1) - 1) / 2).round());
    final tmp = Float32List(w * h);
    for (var pass = 0; pass < 3; pass++) {
      _boxBlur(alpha, tmp, w, h, radius, horizontal: true);
      _boxBlur(tmp, alpha, w, h, radius, horizontal: false);
    }
    for (var i = 0; i < w * h; i++) {
      alpha[i] = ((alpha[i] - 110) * 18).clamp(0.0, 255.0);
    }
    final light = _shade(alpha, w, h, scale);
    final px = Uint8List(w * h * 4);
    for (var i = 0; i < w * h; i++) {
      final a = alpha[i].round(), g = (alpha[i] * light[i]).round(); // (premultiplied)
      px[i * 4] = g;
      px[i * 4 + 1] = g;
      px[i * 4 + 2] = g;
      px[i * 4 + 3] = a;
    }
    final done = Completer<ui.Image>();
    ui.decodeImageFromPixels(px, w, h, ui.PixelFormat.rgba8888, done.complete);
    return _made[key] = await done.future;
  }

  /// Depth, as the cast's (gen_beasties.py `shade`): the silhouette puffed up
  /// and lit from the top left, as shares its colour is multiplied by.
  /// Worked out at half the frame's size: it's soft anyway.
  static Float32List _shade(Float32List alpha, int w, int h, double scale) {
    final sw = BodyShape.frame.width ~/ 2, sh = BodyShape.frame.height ~/ 2;
    final small = Float32List(sw * sh);
    final f = w / sw;
    for (var y = 0; y < sh; y++) {
      for (var x = 0; x < sw; x++) {
        final sx = (x * f).floor(), sy = (y * f).floor();
        final ex = math.max(sx + 1, ((x + 1) * f).floor()), ey = math.max(sy + 1, ((y + 1) * f).floor());
        var sum = 0.0;
        for (var j = sy; j < ey; j++) {
          for (var i = sx; i < ex; i++) {
            sum += alpha[math.min(j, h - 1) * w + math.min(i, w - 1)];
          }
        }
        small[y * sw + x] = sum / ((ex - sx) * (ey - sy)) / 255;
      }
    }
    final height = Float32List(sw * sh);
    for (final (weight, sigma) in const [(0.2, 2.5), (0.35, 7.0), (0.45, 17.0)]) {
      final a = Float32List.fromList(small), tmp = Float32List(sw * sh);
      final r = math.max(1, ((math.sqrt(4 * sigma * sigma + 1) - 1) / 2).round());
      for (var pass = 0; pass < 3; pass++) {
        _boxBlur(a, tmp, sw, sh, r, horizontal: true);
        _boxBlur(tmp, a, sw, sh, r, horizontal: false);
      }
      for (var i = 0; i < a.length; i++) {
        height[i] += a[i] * weight;
      }
    }
    final g = Float32List(sw * sh);
    for (var y = 0; y < sh; y++) {
      for (var x = 0; x < sw; x++) {
        double at(int i, int j) => height[j.clamp(0, sh - 1) * sw + i.clamp(0, sw - 1)];
        final gx = (at(x + 1, y) - at(x - 1, y)) * 23, gy = (at(x, y + 1) - at(x, y - 1)) * 23;
        final lam = (0.42 * gx + 0.62 * gy + 0.66) / math.sqrt(gx * gx + gy * gy + 1);
        g[y * sw + x] = ((0.42 + 0.62 * lam).clamp(0.42, 1.0) * (1.04 - 0.16 * y / (sh - 1))).clamp(0.0, 1.0);
      }
    }
    // back up to size, smoothly
    final out = Float32List(w * h);
    for (var y = 0; y < h; y++) {
      final fy = ((y + 0.5) / f - 0.5).clamp(0.0, sh - 1.0), y0 = fy.floor(), y1 = math.min(sh - 1, y0 + 1);
      final ty = fy - y0;
      for (var x = 0; x < w; x++) {
        final fx = ((x + 0.5) / f - 0.5).clamp(0.0, sw - 1.0), x0 = fx.floor(), x1 = math.min(sw - 1, x0 + 1);
        final tx = fx - x0;
        out[y * w + x] = (g[y0 * sw + x0] * (1 - tx) + g[y0 * sw + x1] * tx) * (1 - ty) +
            (g[y1 * sw + x0] * (1 - tx) + g[y1 * sw + x1] * tx) * ty;
      }
    }
    return out;
  }

  /// A running-sum box blur of [src] into [dst], along rows or columns.
  static void _boxBlur(Float32List src, Float32List dst, int w, int h, int r,
      {required bool horizontal}) {
    final lines = horizontal ? h : w, len = horizontal ? w : h;
    final stride = horizontal ? 1 : w;
    final size = 2 * r + 1;
    for (var line = 0; line < lines; line++) {
      final start = horizontal ? line * w : line;
      double at(int i) => src[start + i.clamp(0, len - 1) * stride];
      var sum = 0.0;
      for (var i = -r; i <= r; i++) {
        sum += at(i);
      }
      for (var i = 0; i < len; i++) {
        dst[start + i * stride] = sum / size;
        sum += at(i + r + 1) - at(i - r);
      }
    }
  }

  // ---- the pieces (as cast.py) ----

  static Offset _cubic(Offset p0, Offset p1, Offset p2, Offset p3, double t) {
    final u = 1 - t;
    return p0 * (u * u * u) +
        p1 * (3 * u * u * t) +
        p2 * (3 * u * t * t) +
        p3 * (t * t * t);
  }

  /// A limb along a curve: circles from radius r0 to r1.
  static void _noodle(Canvas c, Offset p0, Offset p1, Offset p2, Offset p3,
      double r0, double r1, Paint p,
      [int n = 60]) {
    for (var i = 0; i <= n; i++) {
      c.drawCircle(_cubic(p0, p1, p2, p3, i / n),
          math.max(2.2, r0 + (r1 - r0) * i / n), p);
    }
  }

  /// The body: an outline around its centre, wider below ([BodyShape.bell]),
  /// narrower above, a little lumpy, with a jagged fur fringe all round or
  /// on the sides.
  static void _body(Canvas c, BeastieRecipe r, BodyShape s, Paint p) {
    final path = Path();
    const n = 720;
    const furn = 46.0;
    for (var i = 0; i < n; i++) {
      final a = i / n * 2 * math.pi;
      final co = math.cos(a), si = math.sin(a);
      final k = 1 +
          s.lump *
              (math.sin(3 * a + s.phases[0]) +
                  0.6 * math.sin(5 * a + s.phases[1]));
      var x = s.rx *
          co *
          k *
          (1 + s.bell * math.max(0, si) - s.top * math.max(0, -si));
      var y = s.ry * si * k;
      final deg = (a * 180 / math.pi) % 360;
      final furry = switch (r.edge) {
        'fur' => true,
        'sides' => (deg >= 150 && deg <= 210) || deg >= 330 || deg <= 30,
        _ => false,
      };
      if (furry) {
        final saw = (i * furn / n) % 1;
        final amp = 9 *
            (0.6 + 0.4 * math.sin(i * 0.37 + s.phases[2])) *
            math.pow(1 - saw, 1.6);
        x += co * amp;
        y += si * amp;
      }
      final q = s.centre + Offset(x, y);
      i == 0 ? path.moveTo(q.dx, q.dy) : path.lineTo(q.dx, q.dy);
    }
    c.drawPath(path..close(), p);
  }

  /// A point just inside the body's edge at an angle (degrees, 0 = right,
  /// 90 = down).
  static Offset _edge(BodyShape s, double deg, [double inset = 10]) {
    final a = deg * math.pi / 180;
    return s.centre +
        Offset((s.rx - inset) * math.cos(a), (s.ry - inset) * math.sin(a));
  }

  /// The app icon's hairline: five chunky, uneven spikes (cast.py's `hair`).
  static void _hair(Canvas c, Offset at, double w, Paint p) {
    const tips = [(-0.97, 0.32), (-0.56, 0.68), (-0.02, 0.84), (0.54, 0.7), (0.97, 0.34)];
    const dips = [(-1.0, 0.0), (-0.68, 0.16), (-0.24, 0.25), (0.22, 0.25), (0.67, 0.16), (1.0, 0.0)];
    final pts = [
      (-0.92, -0.35),
      for (final (i, t) in tips.indexed) ...[dips[i], t],
      dips.last,
      (0.92, -0.35),
    ];
    c.drawPath(Path()..addPolygon([for (final (x, y) in pts) at + Offset(x * w, -y * w * 1.45)], true), p);
  }

  static void _horn(Canvas c, Offset at, double d, double size, Paint p) =>
      _noodle(
          c,
          at,
          at + Offset(d * 14 * size, -24 * size),
          at + Offset(d * 30 * size, -36 * size),
          at + Offset(d * 42 * size, -62 * size),
          15 * size,
          2,
          p);

  static void _hornCurl(Canvas c, Offset at, double d, double size, Paint p) {
    final pts = [
      at,
      at + Offset(d * 4 * size, -30 * size),
      at + Offset(d * 2 * size, -58 * size),
      at + Offset(d * 16 * size, -70 * size),
      at + Offset(d * 34 * size, -70 * size),
      at + Offset(d * 40 * size, -55 * size),
      at + Offset(d * 30 * size, -45 * size),
    ];
    for (var i = 0; i < pts.length - 1; i++) {
      final r0 = 12 * size * (1 - i / pts.length) + 3,
          r1 = 12 * size * (1 - (i + 1) / pts.length) + 3;
      _noodle(c, pts[i], pts[i], pts[i + 1], pts[i + 1], r0, r1, p, 20);
    }
  }

  static void _wing(Canvas c, Offset at, double d, double size, Paint p) {
    final tip = at + Offset(d * 120 * size, -40 * size);
    final path = Path()
      ..moveTo(at.dx, at.dy + 10)
      ..lineTo(at.dx + d * 40 * size, at.dy - 45 * size)
      ..lineTo(tip.dx, tip.dy);
    // a scalloped trailing edge back to the body
    for (var i = 1; i < 4; i++) {
      final t = i / 4;
      final q = Offset(
          tip.dx + (at.dx - tip.dx) * t, tip.dy + (at.dy + 30 - tip.dy) * t);
      path
        ..lineTo(q.dx + d * 8, q.dy + 26 * size)
        ..lineTo(q.dx, q.dy);
    }
    path.lineTo(at.dx, at.dy + 30);
    c.drawPath(path..close(), p);
  }

  static Offset _pigtailAt(BodyShape s, double d) =>
      s.centre + Offset(d * s.rx * 0.57 * (1 - s.top * 0.5), -s.ry * 0.78);

  /// The pigtails' bobbles: where, and how big.
  static List<(Offset, double)> bobbles(BeastieRecipe r, BodyShape s) => [
        if (r.top == 'pigtails')
          for (final d in [-1.0, 1.0]) (_pigtailAt(s, d) + Offset(d * 9, -9), 12),
      ];

  static void _top(Canvas c, String top, BodyShape s, Paint p) {
    final t = s.centre + Offset(0, -s.ry);
    final hw = s.rx * 0.55;
    for (final d in [-1.0, 1.0]) {
      switch (top) {
        case 'curly':
          _hornCurl(c, t + Offset(d * hw * 0.85, 22), d, 0.95, p);
        case 'horns':
          _horn(c, t + Offset(d * hw * 0.7, 22), d, 0.75, p);
        case 'ears':
          final b = t + Offset(d * hw * 0.5, 18);
          _noodle(c, b, b + Offset(d * 8, -45), b + Offset(d * 22, -95),
              b + Offset(d * 16, -118), 22, 14, p);
        case 'pigtails':
          // out at 45 degrees from a bobble, flopping over (cast.py's `pigtail`)
          final b = _pigtailAt(s, d);
          Offset at(double x, double y) => b + Offset(d * x, y);
          _noodle(c, at(-10, 10), at(-4, 4), at(0, 0), at(6, -6), 8, 6, p, 20);
          c.drawCircle(at(9, -9), 12, p);
          _noodle(c, at(16, -16), at(20, -20), at(24, -24), at(28, -28), 6, 13, p, 20);
          for (final (c1, c2, end, r) in [
            (at(44, -50), at(84, -76), at(100, -14), 15.0),
            (at(42, -44), at(76, -62), at(84, 2), 17.0),
            (at(40, -36), at(62, -46), at(66, 8), 15.0),
          ]) {
            _noodle(c, at(26, -26), c1, c2, end, r, 4, p);
          }
        case 'wings':
          _wing(c, s.centre + Offset(d * s.rx * 0.7, -s.ry * 0.3), d, 0.9, p);
      }
    }
    switch (top) {
      case 'hair':
        _hair(c, s.centre - Offset(0, s.ry * 0.77), s.rx * 0.78 * (1 - s.top * 0.5), p);
      case 'antenna':
        final b = t + const Offset(0, 10);
        _noodle(c, b, b + const Offset(-5, -40), b + const Offset(15, -60),
            b + const Offset(35, -75), 5, 4, p);
        c.drawCircle(b + const Offset(38, -78), 11, p);
      case 'spikes':
        for (final (x, d, k) in [
          (-0.6, -1.0, 0.45),
          (0.0, 0.2, 0.55),
          (0.6, 1.0, 0.45)
        ]) {
          _horn(c, t + Offset(x * hw, 20), d, k, p);
        }
    }
  }

  /// The arms the recipe asks for (drawn by [BeastieArms], so they move with
  /// the feeling).
  static List<BeastieArm> arms(BeastieRecipe r, BodyShape s) => [
        if (r.arms != 'none')
          for (final d in [-1.0, 1.0])
            r.arms == 'shaggy'
                ? BeastieArm(_edge(s, d < 0 ? 196 : 344, 14), d, r0: 21, r1: 14, length: 1.3, claw: 1.4)
                : BeastieArm(_edge(s, d < 0 ? 188 : 352), d),
      ];

  /// How they're held before any feeling: the way the child chose.
  static ArmsPose rest(BeastieRecipe r) => switch (r.arms) {
        'wave' => const ArmsPose(ArmPose(Offset(34, 6), Offset(56, -24), Offset(62, -72)),
            ArmPose(Offset(24, 16), Offset(46, 34), Offset(64, 26))),
        'up' => const ArmsPose.both(ArmPose(Offset(36, 4), Offset(56, -20), Offset(60, -66))),
        'out' => const ArmsPose.both(ArmPose(Offset(28, 0), Offset(52, -12), Offset(74, 0))),
        'shaggy' => const ArmsPose.both(ArmPose(Offset(26, 16), Offset(40, 50), Offset(34, 84))),
        _ => ArmsPose.ease,
      };

  static void _legs(Canvas c, String legs, BodyShape s, Paint p) {
    final bottom = s.centre.dy + s.ry;
    switch (legs) {
      case 'stubby':
      case 'bigfeet':
        final big = legs == 'bigfeet';
        final w = big ? 16.0 : 17.0, foot = big ? 1.4 : 1.0;
        for (final d in [-1.0, 1.0]) {
          final x = s.centre.dx + d * s.rx * 0.36;
          final ytop = bottom - 25;
          final g = _ground(s);
          c.drawRRect(
              RRect.fromLTRBR(x - w, ytop, x + w, g, Radius.circular(w)), p);
          c.drawOval(
              Rect.fromLTRB(x - w * 1.1 + d * 4, g - 11,
                  x + w * 1.35 * foot + d * 10, g + 7),
              p);
        }
      case 'tentacles':
        for (final (i, x) in [-0.6, -0.2, 0.2, 0.6].indexed) {
          final d = i.isEven ? -1.0 : 1.0;
          final top = Offset(s.centre.dx + x * s.rx, bottom - 30);
          final len = _ground(s) + 40 - top.dy;
          _noodle(
              c,
              top,
              top + Offset(d * 18, len * 0.4),
              top + Offset(-d * 14, len * 0.7),
              top + Offset(d * 16, len),
              11,
              3,
              p);
        }
      case 'drips':
        final base = bottom - 40;
        for (final (x, len) in [
          (-0.65, 100.0),
          (-0.38, 125.0),
          (-0.08, 92.0),
          (0.22, 135.0),
          (0.5, 108.0),
          (0.7, 80.0)
        ]) {
          final top = Offset(s.centre.dx + x * s.rx, base);
          final l = math.min(len, _ground(s) + 45 - base);
          _noodle(c, top + const Offset(0, -10), top, top + Offset(1, l * 0.6),
              top + Offset(0, l), 9, 9, p);
        }
    }
  }

  static void _tail(Canvas c, String tail, BodyShape s, Paint p) {
    final a = s.centre + Offset(s.rx * 0.65, s.ry * 0.6);
    switch (tail) {
      case 'dragon':
        final p1 = a + const Offset(65, 30),
            p2 = a + const Offset(95, -10),
            p3 = a + const Offset(105, -60);
        _noodle(c, a, p1, p2, p3, 22, 5, p);
        for (final t in [0.35, 0.6, 0.82]) {
          final q = _cubic(a, p1, p2, p3, t);
          c.drawPath(
              Path()
                ..moveTo(q.dx - 10, q.dy - 6)
                ..lineTo(q.dx + 8, q.dy - 34)
                ..lineTo(q.dx + 12, q.dy + 2)
                ..close(),
              p);
        }
      case 'curly':
        _noodle(c, a, a + const Offset(78, 20), a + const Offset(73, -70),
            a + const Offset(48, -70), 10, 4, p);
        _noodle(c, a + const Offset(48, -70), a + const Offset(30, -70),
            a + const Offset(32, -45), a + const Offset(48, -48), 4, 3, p);
    }
  }
}
