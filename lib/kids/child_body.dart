import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import 'body_marks.dart';
import 'child_body_data.dart';
import 'kids_app.dart';

/// The child's own body, for the body exercises (user, 23 Dec 2026): one
/// universal, gender-neutral, child-proportioned outline, no hair, no
/// clothes, no skin tone, paper-white with the soft line of the "Who's in my
/// head?" head (tool/beasties/gen_child_outline.py makes it).
///
/// Its parts light up as the named part itself, shape-true (never a circle
/// standing near it), and it moves through poses (shoulders up, fists, tummy
/// tight or full, toes curled, arms out like branches) that morph the same
/// outline, so tensing shows by shape and motion first; colour is second.
class ChildBody {
  ChildBody._();

  static const parts = ['feet', 'legs', 'tummy', 'chest', 'shoulders', 'arms', 'hands', 'face', 'head'];
  static const poses = ['shouldersUp', 'shouldersDown', 'fists', 'handsOpen', 'tummyTight', 'toesCurled', 'tummyOut', 'branches'];
  static const size = Size(600, 1000);

  /// The warm light the body exercises use (one colour for every part: no
  /// colour stands for any feeling or part).
  static const light = Color(0xFFF2A23C);

  static final List<Offset> _relaxed = _read('relaxed');
  static final Map<String, List<Offset>> _deltas = {
    for (final p in poses)
      p: [for (final (i, o) in _read(p).indexed) o - _relaxed[i]],
  };

  static List<Offset> _read(String pose) {
    final f = childBodyPoses[pose]!;
    return [for (var i = 0; i + 1 < f.length; i += 2) Offset(f[i], f[i + 1])];
  }

  /// The outline in [pose]: relaxed plus each pose's change by its weight
  /// (0 = not at all, 1 = fully).
  static List<Offset> points([Map<String, double> pose = const {}]) {
    if (pose.values.every((w) => w == 0)) return _relaxed;
    final out = [..._relaxed];
    for (final MapEntry(key: name, value: w) in pose.entries) {
      if (w == 0) continue;
      final d = _deltas[name]!;
      for (var i = 0; i < out.length; i++) {
        out[i] += d[i] * w;
      }
    }
    return out;
  }

  static Path _poly(List<Offset> pts, Iterable<int> idx) {
    final path = Path();
    var first = true;
    for (final i in idx) {
      final p = pts[i];
      first ? path.moveTo(p.dx, p.dy) : path.lineTo(p.dx, p.dy);
      first = false;
    }
    return path..close();
  }

  static Path outline(List<Offset> pts) => _poly(pts, List.generate(pts.length, (i) => i));

  /// [part]'s area (face: an oval in the head; body: all of it).
  static Path part(String part, List<Offset> pts) {
    if (part == 'body') return outline(pts);
    if (part == 'face') {
      final f = childBodyFace;
      final oval = Path()
        ..addOval(Rect.fromCenter(center: Offset(f.centre.$1, f.centre.$2), width: f.rx * 2, height: f.ry * 2));
      return Path.combine(PathOperation.intersect, oval, ChildBody.part('head', pts));
    }
    final path = Path();
    for (final ring in childBodyParts[part]!) {
      path.addPath(_poly(pts, ring), Offset.zero);
    }
    return path;
  }

  /// Where a named point is (right side; [left] for its mirror).
  static Offset at(String name, List<Offset> pts, {bool left = false}) {
    final i = childBodyAnchors[name]!;
    return pts[left ? (childBodyPoints - i) % childBodyPoints : i];
  }

  /// Which part is at [p] (body pixels), or null outside the body.
  static String? partAt(Offset p, [List<Offset>? pts]) {
    pts ??= _relaxed;
    for (final name in ['face', ...parts.where((n) => n != 'face')]) {
      if (part(name, pts).contains(p)) return name;
    }
    return outline(pts).contains(p) ? 'body' : null;
  }

  /// The box the body is drawn in, fitted into [box] (whole, centred).
  static Rect fit(Size box, {Alignment alignment = Alignment.center}) {
    final k = math.min(box.width / size.width, box.height / size.height);
    final s = size * k;
    return alignment.inscribe(s, Offset.zero & box);
  }
}

/// How a part is lit: how strongly (0..1), how far its light has come into
/// it (0..1: rising from its foot, or down from the shoulder for the arms
/// and hands), and how far it spreads softly past its edges (0..1: a
/// released part's light spreading out).
class PartLight {
  final double strength, reveal, spread;
  const PartLight(this.strength, {this.reveal = 1, this.spread = 0});
}

/// The child's body, drawn: paper-white, a soft line, its [lit] parts in
/// [colour], posed by [pose] (pose name -> weight). [scrunch] (0..1) shows a
/// scrunched face (eyes squeezed, mouth pulled tight: the mouth is always
/// there with the eyes). [fill] (0..1) lights the whole body rising from the
/// feet (the roots' calm) in [fillColour].
class ChildBodyFigure extends StatelessWidget {
  final Map<String, double> pose;
  final Map<String, PartLight> lit;
  final Color colour;
  final double scrunch;
  final double fill;
  final Color? fillColour;
  final Alignment alignment;
  const ChildBodyFigure({
    super.key,
    this.pose = const {},
    this.lit = const {},
    this.colour = ChildBody.light,
    this.scrunch = 0,
    this.fill = 0,
    this.fillColour,
    this.alignment = Alignment.center,
    this.marks = const [],
  });

  /// Where the child coloured it (see body_marks.dart).
  final List<BodyMark> marks;

  @override
  Widget build(BuildContext context) => CustomPaint(
        painter: ChildBodyPainter(
            pose: pose,
            lit: lit,
            colour: colour,
            scrunch: scrunch,
            fill: fill,
            fillColour: fillColour,
            alignment: alignment,
            marks: marks),
        child: const SizedBox.expand(),
      );
}

class ChildBodyPainter extends CustomPainter {
  final Map<String, double> pose;
  final Map<String, PartLight> lit;
  final Color colour;
  final double scrunch, fill;
  final Color? fillColour;
  final Alignment alignment;
  ChildBodyPainter({
    required this.pose,
    required this.lit,
    required this.colour,
    required this.scrunch,
    required this.fill,
    required this.fillColour,
    required this.alignment,
    this.marks = const [],
  });
  final List<BodyMark> marks;

  @override
  void paint(Canvas canvas, Size size) {
    final box = ChildBody.fit(size, alignment: alignment);
    final k = box.width / ChildBody.size.width;
    canvas.save();
    canvas.translate(box.left, box.top);
    canvas.scale(k);
    final pts = ChildBody.points(pose);
    final body = ChildBody.outline(pts);
    // paper-white, rounded by a soft shade inside its edge (as the head)
    // small (a page's corner): a faint fill, so it doesn't vanish on white
    final small = box.height < 220;
    canvas.drawPath(body, Paint()..color = small ? const Color(0xFFEDE8F5) : Colors.white);
    canvas.save();
    canvas.clipPath(body);
    canvas.drawPath(
        body.shift(const Offset(-5, -6)),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 12
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6)
          ..color = const Color(0x40A596C9));
    canvas.restore();
    // the whole body filling from the feet up
    final fc = fillColour;
    if (fill > 0 && fc != null) {
      final b = body.getBounds();
      final level = b.bottom - (b.height + 40) * fill;
      canvas.save();
      canvas.clipPath(body);
      canvas.drawRect(
          b.inflate(20),
          Paint()
            ..shader = ui.Gradient.linear(Offset(0, level - 30), Offset(0, level + 30),
                [fc.withValues(alpha: 0), fc.withValues(alpha: 0.32)]));
      canvas.restore();
    }
    // each lit part: its own area, soft inside, crisp at the body's edge
    for (final MapEntry(key: name, value: l) in lit.entries) {
      if (l.strength <= 0.001 || l.reveal <= 0.001) continue;
      final path = ChildBody.part(name, pts);
      final pb = path.getBounds();
      final down = name == 'arms' || name == 'hands';
      // kept inside the body: crisp at its edge, soft where parts meet
      canvas.save();
      canvas.clipPath(body);
      final c = colour.withValues(alpha: (0.88 * l.strength).clamp(0.0, 1.0));
      final soft = 5.0 + 22 * l.spread;
      final paint = Paint()..maskFilter = MaskFilter.blur(BlurStyle.normal, soft);
      if (l.reveal >= 1) {
        paint.color = c;
      } else {
        // the light coming in: up from the part's foot (arms: down from the shoulder)
        final from = down ? pb.top : pb.bottom;
        final to = down ? pb.bottom : pb.top;
        final edge = from + (to - from) * l.reveal;
        final step = (to - from).sign * 24;
        paint.shader = ui.Gradient.linear(Offset(0, edge - step), Offset(0, edge + step), [c, c.withValues(alpha: 0)]);
      }
      canvas.drawPath(path, paint);
      if (l.spread > 0) {
        // released: the light spreads a little past the part, softly
        canvas.drawPath(
            path,
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = 40 * l.spread
              ..maskFilter = MaskFilter.blur(BlurStyle.normal, 18 + 14 * l.spread)
              ..color = colour.withValues(alpha: 0.35 * l.strength * l.reveal));
      }
      canvas.restore();
      // the part's own edge, a little deeper: it reads as that part
      canvas.save();
      canvas.clipPath(path);
      canvas.drawPath(
          body,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 7
            ..color = HSLColor.fromColor(colour).withLightness(0.45).toColor().withValues(alpha: 0.5 * l.strength * math.min(1, l.reveal * 1.5)));
      canvas.restore();
    }
    // (marks at least ~4 px across on screen, whatever the size)
    paintBodyMarks(canvas, body, marks, least: small ? 4.5 / k : 0);
    if (scrunch > 0.01) _face(canvas);
    _fists(canvas, pose['fists'] ?? 0);
    // the line
    canvas.drawPath(
        body,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = math.max(2.2, (small ? 1.3 : 1.6) / k)
          ..strokeJoin = StrokeJoin.round
          ..color = KidsColours.soft);
    canvas.restore();
  }

  /// Inside closed fists: the thumb across, the fingers' crease (both hands),
  /// coming in as they close.
  void _fists(Canvas canvas, double closed) {
    final a = ((closed - 0.35) / 0.4).clamp(0.0, 1.0);
    if (a <= 0) return;
    final ink = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 5
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..color = KidsColours.soft.withValues(alpha: a);
    const cx = 300.0;
    for (final line in childBodyFistLines) {
      for (final side in [1.0, -1.0]) {
        final path = Path();
        for (final (i, (x, y)) in line.indexed) {
          final px = cx + side * (x - cx);
          i == 0 ? path.moveTo(px, y) : path.lineTo(px, y);
        }
        canvas.drawPath(path, ink);
      }
    }
  }

  /// A scrunched face: eyes squeezed shut (chevrons), the mouth pulled into
  /// a tight line; both fade in together, so a face never lacks its mouth.
  void _face(Canvas canvas) {
    final f = childBodyFace;
    final a = scrunch.clamp(0.0, 1.0);
    final ink = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 4.5
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..color = KidsColours.soft.withValues(alpha: math.min(1, a * 2));
    for (final (i, e) in f.eyes.indexed) {
      final c = Offset(e.$1, e.$2);
      final out = i == 0 ? -1.0 : 1.0;
      final w = f.eyeWidth / 2;
      final h = 3 + 5 * a;
      canvas.drawPath(
          Path()
            ..moveTo(c.dx + out * w, c.dy - h)
            ..lineTo(c.dx - out * w * 0.6, c.dy)
            ..lineTo(c.dx + out * w, c.dy + h),
          ink);
    }
    final m = Offset(f.mouth.$1, f.mouth.$2);
    final mw = f.mouthWidth / 2 * (1 - 0.25 * a);
    canvas.drawPath(
        Path()
          ..moveTo(m.dx - mw, m.dy + 2 * a)
          ..quadraticBezierTo(m.dx, m.dy - 3 * a, m.dx + mw, m.dy + 2 * a),
        ink);
  }

  @override
  bool shouldRepaint(ChildBodyPainter old) => true;
}
