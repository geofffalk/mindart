import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// A beastie a child built: a body shape and parts, in a colour. Every
/// combination keeps the rules (two eyes, two arms, two legs in the usual
/// places, a clear head, chest, tummy, arms and legs to colour into).
class BeastieRecipe {
  final String id;
  final String shape, top, arms, legs, tail;
  final int colour;

  const BeastieRecipe({
    required this.id,
    this.shape = 'bean',
    this.top = 'horns',
    this.arms = 'dangle',
    this.legs = 'straight',
    this.tail = 'none',
    this.colour = 0xFF2B3F5C,
  });

  static const shapes = ['bean', 'pear', 'ball', 'tall'];
  static const tops = ['none', 'horns', 'spikes', 'cat', 'round', 'antennae', 'tuft'];
  static const armsOptions = ['dangle', 'raised', 'wave', 'hips', 'short'];
  static const legsOptions = ['straight', 'wide', 'chunky', 'bandy'];
  static const tails = ['none', 'curly', 'long', 'spiky'];
  /// Body colours: deep enough for the white eyes and the felt-tips to show.
  static const colours = [
    0xFF2E2B3A, 0xFF3A2E4F, 0xFF22333A, 0xFF2F4A3A,
    0xFF4A2E3A, 0xFF4A3626, 0xFF2B3F5C, 0xFF5A2B2B,
  ];

  BeastieRecipe copyWith({String? shape, String? top, String? arms, String? legs, String? tail, int? colour}) =>
      BeastieRecipe(
        id: id,
        shape: shape ?? this.shape,
        top: top ?? this.top,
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
      shape: pick(shapes),
      top: pick(tops),
      arms: pick(armsOptions),
      legs: pick(legsOptions),
      tail: pick(tails),
      colour: pick(colours),
    );
  }

  Map<String, dynamic> toJson() =>
      {'id': id, 'shape': shape, 'top': top, 'arms': arms, 'legs': legs, 'tail': tail, 'colour': colour};

  factory BeastieRecipe.fromJson(Map<String, dynamic> j) => BeastieRecipe(
        id: j['id'] as String,
        shape: j['shape'] as String? ?? 'bean',
        top: j['top'] as String? ?? 'none',
        arms: j['arms'] as String? ?? 'dangle',
        legs: j['legs'] as String? ?? 'straight',
        tail: j['tail'] as String? ?? 'none',
        colour: j['colour'] as int? ?? 0xFF2B3F5C,
      );

  @override
  bool operator ==(Object o) => o is BeastieRecipe && jsonEncode(o.toJson()) == jsonEncode(toJson());
  @override
  int get hashCode => jsonEncode(toJson()).hashCode;
}

/// A body shape's outline and where the parts join (tool/beasties/
/// gen_beasties.py SHAPES, in its 400 x 520 frame).
class BodyShape {
  final List<Offset> blob;
  /// The head: centre, radii and turn; null when the body is the head.
  final (Offset, double, double, double)? head;
  /// The top of the head and its half-width.
  final Offset top;
  final double topHalf;
  final List<Offset> shoulders, hips;
  final Offset tail;
  /// Where the mouth opens, in the app's image pixels (twice the frame).
  final Offset mouth;

  const BodyShape({
    required this.blob,
    required this.head,
    required this.top,
    required this.topHalf,
    required this.shoulders,
    required this.hips,
    required this.tail,
    required this.mouth,
  });

  static Map<String, BodyShape> all = const {};
  static const frame = Size(400, 520);

  /// Loads the shapes (once). Missing outside the kids flavour: none.
  static Future<Map<String, BodyShape>> load() async {
    if (all.isNotEmpty) return all;
    try {
      final j = jsonDecode(await rootBundle.loadString('assets/kids/maker/maker.json')) as Map<String, dynamic>;
      all = parse(j);
    } catch (_) {
      all = const {};
    }
    return all;
  }

  static Map<String, BodyShape> parse(Map<String, dynamic> j) {
    Offset pt(dynamic p) => Offset((p[0] as num).toDouble(), (p[1] as num).toDouble());
    return {
      for (final MapEntry(:key, :value) in (j['shapes'] as Map<String, dynamic>).entries)
        key: BodyShape(
          blob: [for (final p in value['blob'] as List) pt(p)],
          head: switch (value['head']) {
            [final num x, final num y, final num rx, final num ry, final num rot] =>
              (Offset(x.toDouble(), y.toDouble()), rx.toDouble(), ry.toDouble(), rot.toDouble()),
            _ => null,
          },
          top: pt(value['top']),
          topHalf: ((value['top'] as List)[2] as num).toDouble(),
          shoulders: [for (final p in value['shoulders'] as List) pt(p)],
          hips: [for (final p in value['hips'] as List) pt(p)],
          tail: pt(value['tail']),
          mouth: pt(value['mouth']),
        ),
    };
  }
}

/// Draws a recipe's body and parts, then melts them into one silhouette:
/// blurred and cut at a threshold, so every join flows (as
/// tool/beasties/sil.py does). Done on the pixels in Dart, so it looks the
/// same at every size and on every renderer.
class BeastieParts {
  /// The parts, sharp, in the frame's coordinates (scale the canvas first).
  static void paintParts(Canvas canvas, BeastieRecipe r, BodyShape s, Paint p) {
    _blob(canvas, s.blob, p);
    if (s.head case (final c, final rx, final ry, final rot)) _ell(canvas, c, rx, ry, rot, p);
    _top(canvas, r.top, s, p);
    _arms(canvas, r.arms, s, p);
    _legs(canvas, r.legs, s, p);
    _tail(canvas, r.tail, s, p);
  }

  static final _made = <String, ui.Image>{};

  /// The melted body as a white image, [scale] times the frame (2: the
  /// size BeastieFigure uses; small for the maker's buttons). Kept.
  static Future<ui.Image> render(BeastieRecipe r, BodyShape s, {double scale = 2}) async {
    final key = '${jsonEncode(r.copyWith().toJson()..remove('id')..remove('colour'))}@$scale';
    final kept = _made[key];
    if (kept != null) return kept;
    final w = (BodyShape.frame.width * scale).round(), h = (BodyShape.frame.height * scale).round();
    final rec = ui.PictureRecorder();
    final c = Canvas(rec)..scale(scale);
    paintParts(c, r, s, Paint()..color = Colors.white);
    final sharp = await rec.endRecording().toImage(w, h);
    final data = (await sharp.toByteData(format: ui.ImageByteFormat.rawRgba))!.buffer.asUint8List();
    sharp.dispose();
    final alpha = Float32List(w * h);
    for (var i = 0; i < w * h; i++) {
      alpha[i] = data[i * 4 + 3].toDouble();
    }
    // a gaussian of sigma 3 frame units: three box blurs each way
    final sigma = 3 * scale;
    final radius = math.max(1, ((math.sqrt(4 * sigma * sigma + 1) - 1) / 2).round());
    final tmp = Float32List(w * h);
    for (var pass = 0; pass < 3; pass++) {
      _boxBlur(alpha, tmp, w, h, radius, horizontal: true);
      _boxBlur(tmp, alpha, w, h, radius, horizontal: false);
    }
    final px = Uint8List(w * h * 4);
    for (var i = 0; i < w * h; i++) {
      final a = ((alpha[i] - 100) * 24).clamp(0.0, 255.0).round();
      // premultiplied white
      px[i * 4] = a;
      px[i * 4 + 1] = a;
      px[i * 4 + 2] = a;
      px[i * 4 + 3] = a;
    }
    final done = Completer<ui.Image>();
    ui.decodeImageFromPixels(px, w, h, ui.PixelFormat.rgba8888, done.complete);
    return _made[key] = await done.future;
  }

  /// A running-sum box blur of [src] into [dst], along rows or columns
  /// (edges clamped).
  static void _boxBlur(Float32List src, Float32List dst, int w, int h, int r, {required bool horizontal}) {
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

  // ---- the pieces (as sil.py) ----

  static void _ell(Canvas c, Offset centre, double rx, double ry, double rot, Paint p) {
    c.save();
    c.translate(centre.dx, centre.dy);
    c.rotate(rot);
    c.drawOval(Rect.fromCenter(center: Offset.zero, width: rx * 2, height: ry * 2), p);
    c.restore();
  }

  /// A smooth closed shape through the points (Catmull-Rom).
  static void _blob(Canvas c, List<Offset> pts, Paint p) {
    final path = Path();
    final n = pts.length;
    for (var i = 0; i < n; i++) {
      final p0 = pts[(i - 1 + n) % n], p1 = pts[i], p2 = pts[(i + 1) % n], p3 = pts[(i + 2) % n];
      for (var k = 0; k < 16; k++) {
        final t = k / 16, t2 = t * t, t3 = t2 * t;
        final q = (p1 * 2 + (p2 - p0) * t + (p0 * 2 - p1 * 5 + p2 * 4 - p3) * t2 + (-p0 + p1 * 3 - p2 * 3 + p3) * t3) * 0.5;
        i == 0 && k == 0 ? path.moveTo(q.dx, q.dy) : path.lineTo(q.dx, q.dy);
      }
    }
    c.drawPath(path..close(), p);
  }

  static Offset _bez(Offset a, Offset b, Offset d, double t) => a * ((1 - t) * (1 - t)) + b * (2 * (1 - t) * t) + d * (t * t);

  /// A tapering limb along a curve: circles from radius r0 to r1.
  static void _limb(Canvas c, Offset a, Offset ctrl, Offset b, double r0, double r1, Paint p) {
    const n = 48;
    for (var i = 0; i <= n; i++) {
      final q = _bez(a, ctrl, b, i / n);
      c.drawCircle(q, math.max(3.5, r0 + (r1 - r0) * i / n), p);
    }
  }

  static void _hand(Canvas c, Offset w, double ang, double size, Paint p) {
    for (final k in [-0.55, 0.0, 0.55]) {
      final a = ang + k;
      final d = Offset(math.cos(a), math.sin(a));
      _limb(c, w, w + d * size * 0.6, w + d * size * 1.3, 3.2, 2.6, p);
    }
  }

  static void _arm(Canvas c, Offset sh, Offset el, Offset wr, double r0, double r1, double r2, double handAng, Paint p,
      [double hand = 8]) {
    _limb(c, sh, (sh + el) / 2, el, r0, r1, p);
    c.drawCircle(el, r1 * 1.05, p);
    _limb(c, el, (el + wr) / 2, wr, r1, r2, p);
    _hand(c, wr, handAng, hand, p);
  }

  static void _leg(Canvas c, Offset hip, Offset knee, Offset ankle, double r0, double r1, double r2, double dirx, Paint p,
      [double size = 9]) {
    _limb(c, hip, (hip + knee) / 2, knee, r0, r1, p);
    _limb(c, knee, (knee + ankle) / 2, ankle, r1, r2, p);
    _ell(c, Offset(ankle.dx + dirx * size * 0.6, ankle.dy + 4), size * 1.15, size * 0.55, 0, p);
  }

  /// Something on top of the head, mirrored left and right.
  static void _top(Canvas c, String top, BodyShape s, Paint p) {
    final t = s.top, w = s.topHalf;
    void both(void Function(double side) f) {
      f(-1);
      f(1);
    }

    switch (top) {
      case 'horns':
        both((d) => _limb(c, t + Offset(d * w * 0.55, 14), t + Offset(d * w * 0.95, -18), t + Offset(d * w * 0.75, -44), 11, 3, p));
      case 'spikes':
        for (final (x, h) in [(-0.8, 34.0), (-0.4, 52.0), (0.0, 60.0), (0.4, 50.0), (0.8, 32.0)]) {
          final base = t + Offset(x * w, 18);
          _limb(c, base, base + Offset(x * 12, -h * 0.6), base + Offset(x * 25, -h), 12, 2, p);
        }
      case 'cat':
        both((d) => _limb(c, t + Offset(d * w * 0.6, 22), t + Offset(d * w * 0.72, -8), t + Offset(d * w * 0.82, -40), 18, 3, p));
      case 'round':
        both((d) => c.drawCircle(t + Offset(d * w * 0.9, 6), 17, p));
      case 'antennae':
        both((d) {
          final tip = t + Offset(d * w * 0.95, -48);
          _limb(c, t + Offset(d * w * 0.3, 12), t + Offset(d * w * 0.45, -36), tip, 6, 3, p);
          c.drawCircle(tip, 9, p);
        });
      case 'tuft':
        for (final x in [-0.35, 0.0, 0.35]) {
          final base = t + Offset(x * w, 10);
          _limb(c, base, base + Offset(x * 30 - 6, -26), base + Offset(x * 40 + 10, -34), 8, 3, p);
        }
    }
  }

  /// How far the body reaches left (side -1) or right (1) at height y
  /// (null: the body isn't there).
  static double? _edge(BodyShape s, double y, double side) {
    double? best;
    final pts = s.blob;
    for (var i = 0; i < pts.length; i++) {
      final a = pts[i], b = pts[(i + 1) % pts.length];
      if ((a.dy - y) * (b.dy - y) > 0 || a.dy == b.dy) continue;
      final x = a.dx + (b.dx - a.dx) * (y - a.dy) / (b.dy - a.dy);
      if (best == null || x * side > best * side) best = x;
    }
    final head = s.head;
    if (head != null) {
      final (c, rx, ry, _) = head;
      final t = (y - c.dy) / ry;
      if (t.abs() < 1) {
        final x = c.dx + side * rx * math.sqrt(1 - t * t);
        if (best == null || x * side > best * side) best = x;
      }
    }
    // the smooth outline bulges a little past its points
    return best == null ? null : best + side * 8;
  }

  /// Keeps a point of an arm (of radius r) outside the body on its side,
  /// so every arm shows.
  static Offset _clear(BodyShape s, Offset q, double r, double side) {
    final e = _edge(s, q.dy, side);
    if (e == null) return q;
    final x = e + side * (r + 10);
    return side < 0 ? Offset(math.min(q.dx, x), q.dy) : Offset(math.max(q.dx, x), q.dy);
  }

  static void _arms(Canvas c, String arms, BodyShape s, Paint p) {
    final l = s.shoulders[0], r = s.shoulders[1];
    void arm(Offset sh, Offset el, Offset wr, double r0, double r1, double r2, double hand, double size, double side) {
      final e = _clear(s, el, r1, side);
      // the hand moves out as far as the elbow did, and clear of the body
      final w = _clear(s, wr + Offset(e.dx - el.dx, 0), r2 + size, side);
      _arm(c, sh, e, w, r0, r1, r2, hand, p, size);
    }

    // the way each arm goes, for the left one (the right is mirrored)
    void pair(Offset el, Offset wr, double r0, double r1, double r2, double handDown, {double hand = 8}) {
      arm(l, l + el, l + wr, r0, r1, r2, handDown, hand, -1);
      arm(r, r + Offset(-el.dx, el.dy), r + Offset(-wr.dx, wr.dy), r0, r1, r2, math.pi - handDown, hand, 1);
    }

    // arms never reach below the feet
    double down(double dy) => math.min(dy, 452 - math.max(l.dy, r.dy));
    switch (arms) {
      case 'dangle':
        pair(Offset(-38, down(100) * 0.47), Offset(-26, down(212)), 16, 10, 6, 1.7, hand: 9);
      case 'raised':
        pair(const Offset(-55, 0), const Offset(-80, -60), 13, 9, 5, -1.7, hand: 9);
      case 'wave':
        arm(l, l + const Offset(-40, 60), l + Offset(-28, down(150)), 13, 9, 5, 1.7, 9, -1);
        arm(r, r + const Offset(48, 10), r + const Offset(40, -60), 13, 9, 5, -1.7, 9, 1);
      case 'hips':
        pair(const Offset(-50, 60), const Offset(4, 110), 18, 12, 9, 0.4, hand: 9);
      case 'short':
        pair(const Offset(-30, 36), const Offset(-48, 78), 14, 11, 9, 2.2);
    }
  }

  static void _legs(Canvas c, String legs, BodyShape s, Paint p) {
    const ground = 470.0;
    for (final (i, hip) in s.hips.indexed) {
      final d = i == 0 ? -1.0 : 1.0;
      final mid = (hip.dy + ground) / 2;
      switch (legs) {
        case 'straight':
          _leg(c, hip, Offset(hip.dx + d * 12, mid), Offset(hip.dx + d * 6, ground), 11, 8, 6, d, p);
        case 'wide':
          _leg(c, hip, Offset(hip.dx + d * 32, mid), Offset(hip.dx + d * 50, ground), 11, 8, 6, d, p);
        case 'chunky':
          _leg(c, hip, Offset(hip.dx + d * 8, mid), Offset(hip.dx + d * 6, ground - 2), 16, 13, 10, d, p, 12);
        case 'bandy':
          _leg(c, hip, Offset(hip.dx + d * 30, mid), Offset(hip.dx + d * 2, ground), 11, 8, 6, d, p);
      }
    }
  }

  static void _tail(Canvas c, String tail, BodyShape s, Paint p) {
    final a = s.tail;
    switch (tail) {
      case 'curly':
        _limb(c, a, a + const Offset(78, 20), a + const Offset(73, -70), 10, 4, p);
        _limb(c, a + const Offset(73, -70), a + const Offset(68, -105), a + const Offset(43, -98), 4, 2, p);
      case 'long':
        _limb(c, a, a + const Offset(70, 70), a + const Offset(105, 30), 9, 3, p);
        c.drawCircle(a + const Offset(106, 28), 8, p);
      case 'spiky':
        _limb(c, a, a + const Offset(60, 40), a + const Offset(100, 10), 12, 3, p);
        for (final t in [0.3, 0.55, 0.8]) {
          final q = _bez(a, a + const Offset(60, 40), a + const Offset(100, 10), t);
          _limb(c, q, q + const Offset(2, -12), q + const Offset(6, -22), 6, 1.5, p);
        }
    }
  }
}
