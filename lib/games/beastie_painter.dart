import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'beastie_drift.dart';
import 'drift_painter.dart';
import 'star_drift.dart';

/// The beasties' picture (tool/beasties/gen_feeling_beasties.py): a row for
/// each of the cast, a column for each [FeelingKind].
class FeelingSheet {
  static ui.Image? image;
  static Future<void> load() async {
    if (image != null) return;
    try {
      final data = await rootBundle.load('assets/innerlands/beasties/feelings.png');
      final codec = await ui.instantiateImageCodec(data.buffer.asUint8List());
      image = (await codec.getNextFrame()).image;
    } catch (_) {
      // (not in Mind Art or the tests: plain round ones are drawn instead)
    }
  }

  /// The bosses, large, body and faces apart (gen_boss_beasties.py): each read
  /// when it is met.
  static final Map<int, ui.Image> bosses = {};
  static final Set<int> _asked = {};
  static Future<void> loadBoss(int cast) async {
    if (!_asked.add(cast)) return;
    try {
      final data = await rootBundle.load('assets/innerlands/beasties/boss_$cast.png');
      bosses[cast] = (await (await ui.instantiateImageCodec(data.buffer.asUint8List())).getNextFrame()).image;
    } catch (_) {
      // (as above: a plain round one)
    }
  }

  static Rect cell(FeelingBeastie b) => at(b.feeling, b.cast);
  static Rect at(FeelingKind feeling, int cast) {
    final w = image!.width / FeelingKind.values.length, h = image!.height / 9;
    return Rect.fromLTWH(feeling.index * w, cast * h, w, h);
  }
}

/// Beastie Drift: the beasties, the shots, the sparks and the ship.
class BeastiePainter extends CustomPainter {
  final BeastieDrift f;
  final double flash;
  final bool paper, water;
  BeastiePainter(this.f, this.flash, {required this.paper, this.water = false});

  static const _glow = {
    FeelingKind.happy: Color(0xFFFFC24D),
    FeelingKind.excited: Color(0xFFFF9E7D),
    FeelingKind.calm: Color(0xFF8FE0C0),
  };
  static const _dusk = Color(0xFF7A6BA8);

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final second = h * DriftPainter.tall / StarDrift.heightInSeconds;
    double x(double t) => w * DriftPainter.shipAt + (t - f.time) * second;
    double y(double v) => h * (0.87 - DriftPainter.tall * v);
    final ink = paper ? const Color(0xFF243B58) : Colors.white;
    // (the whole sky shakes as the star bursts)
    final burst = f.boss?.burst ?? -1, shake = burst < 0 ? 0.0 : h * 0.016 * math.exp(-burst * 3.2);
    canvas.save();
    canvas.translate(shake * math.sin(burst * 47), shake * math.sin(burst * 61 + 1));
    for (var i = 0; i < 46; i++) {
      final depth = 0.15 + 0.35 * ((i * 0.618) % 1);
      final px = w * (1.02 - ((i * 0.381 + f.time * second * depth / w) % 1.04));
      canvas.drawCircle(Offset(px, h * ((i * 0.7548) % 1)), 0.8 + 1.8 * depth,
          Paint()..color = ink.withValues(alpha: (paper ? 0.16 : 0.5) * depth * 1.6));
    }

    if (f.boss case final boss?) _boss(canvas, size, boss, y(f.height), y(boss.height));
    for (final r in f.rocks) {
      paintRock(canvas, Offset(x(r.at), y(r.height)), r.radius * h * DriftPainter.tall, r.seed, w, time: f.time, paper: paper, water: water);
    }
    for (final b in f.beasties) {
      // (a little leap as it turns)
      final leap = 1 + 0.35 * math.sin(math.pi * ((f.time - b.turned) / 0.5).clamp(0.0, 1.0));
      final r = b.radius * h * DriftPainter.tall * leap;
      var at = Offset(x(b.at), y(b.height));
      if (at.dx > w + r * 2 || at.dx < -r * 2) continue;
      final hurt = (1 - (f.time - b.hurt) / 0.25).clamp(0.0, 1.0);
      at += Offset(hurt * r * 0.25, 0);
      if (b.good) {
        // a warm light round the good ones: told apart by more than colour
        final glow = r * (1.75 + 0.12 * math.sin(f.time * 2.4 + b.seed));
        final c = _glow[b.feeling]!;
        canvas.drawCircle(at, glow, Paint()..shader = ui.Gradient.radial(at, glow, [c.withValues(alpha: 0.55), c.withValues(alpha: 0)]));
      }
      canvas.save();
      canvas.translate(at.dx, at.dy);
      canvas.rotate(0.08 * math.sin(f.time * 1.6 + b.seed * 2.1));
      final sheet = FeelingSheet.image;
      if (sheet != null) {
        final tall = r * 3.1;
        canvas.drawImageRect(sheet, FeelingSheet.cell(b), Rect.fromCenter(center: Offset.zero, width: tall * 200 / 260, height: tall),
            Paint()..filterQuality = FilterQuality.medium);
      } else {
        canvas.drawCircle(Offset.zero, r, Paint()..color = _glow[b.feeling] ?? _dusk);
      }
      canvas.restore();
      if (hurt > 0) canvas.drawCircle(at, r * 1.1, Paint()..color = Colors.white.withValues(alpha: 0.35 * hurt));
      if (b.radius > 0.15 && !b.good) {
        // how much more the big one takes
        for (var i = 0; i < b.hits; i++) {
          canvas.drawCircle(at + Offset((i - (b.hits - 1) / 2) * 10, -r * 1.35), 3, Paint()..color = ink.withValues(alpha: 0.8));
        }
      }
    }

    final light = paper ? const Color(0xFFB3233B) : const Color(0xFFFFF0C8);
    for (final s in f.bolts) {
      final at = Offset(x(s.at), y(s.height));
      canvas.drawLine(
          at - Offset(h * 0.055, 0),
          at,
          Paint()
            ..strokeWidth = h * 0.012
            ..strokeCap = StrokeCap.round
            ..shader = ui.Gradient.linear(at - Offset(h * 0.055, 0), at, [light.withValues(alpha: 0), light]));
    }

    for (final p in f.puffs) {
      final k = ((f.time - p.since) / 1.1).clamp(0.0, 1.0), out = 1 - math.pow(1 - k, 3).toDouble();
      final r = p.radius * h * DriftPainter.tall;
      final ship = Offset(w * DriftPainter.shipAt, y(f.height));
      final from = Offset(x(p.at), y(p.height));
      final c = switch (p.kind) {
        PuffKind.turned => light,
        PuffKind.bumped => ink.withValues(alpha: 0.6),
        PuffKind.takenIn => _glow[p.feeling] ?? light,
      };
      for (var i = 0; i < 16; i++) {
        final away = Offset.fromDirection(i * 2.399, r * (0.5 + 1.6 * ((i * 0.618) % 1)));
        // (taken in: the sparks gather into the ship instead of flying off)
        final at = p.kind == PuffKind.takenIn ? Offset.lerp(ship + away * 1.4, ship, out)! : from + away * out;
        canvas.drawCircle(at, r * 0.09 * (1 - k) + 0.6, Paint()..color = c.withValues(alpha: c.a * (1 - k)));
      }
    }

    if (f.warmth > 0.01) {
      final ship = Offset(w * DriftPainter.shipAt, y(f.height)), g = h * (0.14 + 0.13 * f.warmth);
      const warm = Color(0xFFFFB45A);
      canvas.drawCircle(ship, g, Paint()..shader = ui.Gradient.radial(ship, g, [warm.withValues(alpha: 0.5 * f.warmth), warm.withValues(alpha: 0)]));
    }
    // (with a boss it fills with the light of the breath in, and swells)
    paintShip(canvas, size, f, const [], flash, x, y, paper: paper, shipAt: DriftPainter.shipAt, full: f.boss?.full ?? 0);
    canvas.restore();
    if (burst >= 0 && burst < 1.4) {
      // one flash over everything, going softly
      final k = math.exp(-burst * 3.2) * (1 - burst / 1.4);
      canvas.drawRect(Offset.zero & size, Paint()
        ..blendMode = paper ? BlendMode.srcOver : BlendMode.plus
        ..shader = ui.Gradient.radial(Offset(w * 0.73, y(f.boss!.height)), w * 0.85, [
          const Color(0xFFFFFBEF).withValues(alpha: k),
          const Color(0xFFFFD58A).withValues(alpha: k * 0.9),
          const Color(0xFFFF8E6B).withValues(alpha: k * 0.6),
        ], const [0, 0.45, 1]));
    }
  }

  /// A star's colours as it comes back to life: ash, ember, orange, gold,
  /// white gold.
  static const _star = [Color(0xFF50505C), Color(0xFF8C4A44), Color(0xFFF0864A), Color(0xFFFFC64A), Color(0xFFFFE08A)];
  static Color starColour(double life) {
    final at = (life.clamp(0.0, 1.0)) * (_star.length - 1), i = math.min(at.floor(), _star.length - 2);
    return Color.lerp(_star[i], _star[i + 1], at - i)!;
  }

  void _boss(Canvas canvas, Size size, GlowBoss b, double shipY, double bossY) {
    final w = size.width, h = size.height, t = b.age, life = b.life;
    final ship = Offset(w * DriftPainter.shipAt, shipY);
    final come = 1 - math.pow(1 - (t / 1.4).clamp(0.0, 1.0), 3).toDouble();
    // small and shrunken at first; larger with every beam, with a swell as each
    // one takes; and it breathes, more the more alive it is
    final swell = 1 + 0.16 * math.sin(math.pi * (b.sinceBeam / 0.7).clamp(0.0, 1.0));
    // before it bursts: larger yet, then all of it drawn in to a point
    final near = b.happy ? (b.happyFor / (GlowBoss.bang * 0.68)).clamp(0.0, 1.0) : 0.0;
    final into = b.happy ? ((b.happyFor / GlowBoss.bang - 0.68) / 0.32).clamp(0.0, 1.0) : 0.0;
    final r = h * (0.075 + 0.2 * life) * swell * (1 + 0.28 * near) * (1 - 0.93 * into * into) * (1 + (0.008 + 0.022 * life) * math.sin(t * (1.2 + 1.6 * life)));
    final tremble = h * 0.009 * near;
    final at = Offset(w * (1.15 - 0.42 * come) + tremble * math.sin(t * 53), bossY + h * 0.02 * math.sin(t * 1.1) + tremble * math.sin(t * 67));
    const gold = Color(0xFFFFE3A0), white = Color(0xFFFFFBEF);

    // the beam: as wide as the light that was gathered
    if (b.beam > 0.01 && !b.happy) {
      final to = Offset(at.dx - r * 0.55, at.dy), from = ship + Offset(h * (0.08 + 0.05 * b.full), 0);
      final wide = h * (0.02 + 0.075 * b.beam) * (1 + 0.06 * math.sin(t * 17));
      for (final (k, a) in const [(2.4, 0.16), (1.3, 0.35), (0.5, 0.95)]) {
        final p = Path()
          ..moveTo(from.dx, from.dy - wide * k * 0.35)
          ..lineTo(to.dx, to.dy - wide * k)
          ..quadraticBezierTo(to.dx + wide * k, to.dy, to.dx, to.dy + wide * k)
          ..lineTo(from.dx, from.dy + wide * k * 0.35)
          ..close();
        canvas.drawPath(p, Paint()..color = (k < 1 ? white : gold).withValues(alpha: a * math.min(1, b.beam * 1.5)));
      }
      canvas.drawCircle(to, wide * 3.4,
          Paint()..shader = ui.Gradient.radial(to, wide * 3.4, [white.withValues(alpha: 0.7), gold.withValues(alpha: 0)]));
    }
    // light gathering to the ship as the breath comes in
    if (b.charge > 0.01 && b.beam < 0.01) {
      for (var i = 0; i < 18; i++) {
        final k = (t * 0.7 + i * 0.618) % 1;
        canvas.drawCircle(ship + Offset.fromDirection(i * 2.399, h * (0.34 + 0.08 * b.charge) * (1 - k)), h * 0.007 * k + 0.5,
            Paint()..color = gold.withValues(alpha: 0.85 * k * (1 - b.charge * 0.4)));
      }
    }

    if (b.burst >= 0) return _nova(canvas, size, b, at, ship);
    if (b.happy) {
      // the light of the sky runs in to it, faster and faster
      for (var i = 0; i < 40; i++) {
        final k = (t * (0.9 + 0.5 * ((i * 0.381) % 1)) + i * 0.618) % 1, way = i * 2.399, far = h * (0.75 - 0.2 * into) * (1 - k * k);
        canvas.drawLine(at + Offset.fromDirection(way, far + h * 0.07 * k), at + Offset.fromDirection(way, far),
            Paint()
              ..strokeWidth = h * 0.006
              ..strokeCap = StrokeCap.round
              ..color = (paper ? const Color(0xFFE08A2A) : gold).withValues(alpha: 0.85 * k * near));
      }
    }
    const seen = 1.0;
    if (seen > 0) {
      final c = starColour(life);
      // its light: next to none at first (a cold gloom), then more and further
      if (life < 0.35) {
        final gloom = r * 2.2;
        canvas.drawCircle(at, gloom, Paint()..shader = ui.Gradient.radial(at, gloom, [_dusk.withValues(alpha: 0.4 * (1 - life / 0.35) * seen), _dusk.withValues(alpha: 0)]));
      }
      for (final (reach, a) in [(1.5 + 0.5 * life, 0.75), (2.1 + 1.6 * life, 0.4), (3.0 + 3.0 * life, 0.2)]) {
        final far = r * reach;
        canvas.drawCircle(at, far, Paint()
          ..blendMode = paper ? BlendMode.srcOver : BlendMode.plus
          ..shader = ui.Gradient.radial(at, far, [c.withValues(alpha: a * life * seen), c.withValues(alpha: 0)]));
      }
      // and rays, once it is well alive
      final rays = ((life - 0.45) / 0.55).clamp(0.0, 1.0);
      if (rays > 0) {
        for (var i = 0; i < 12; i++) {
          final way = i * math.pi / 6 + t * 0.12, long = r * (1.9 + 1.3 * rays * (0.7 + 0.3 * math.sin(t * 1.7 + i * 2.1)));
          final side = Offset.fromDirection(way + math.pi / 2, r * 0.16);
          canvas.drawPath(
              Path()..addPolygon([at + side, at + Offset.fromDirection(way, long), at - side], true),
              Paint()..shader = ui.Gradient.radial(at, long, [c.withValues(alpha: 0.5 * rays * seen), c.withValues(alpha: 0)], const [0.3, 1]));
        }
      }
      final art = FeelingSheet.bosses[b.cast];
      if (art == null) {
        FeelingSheet.loadBoss(b.cast);
        canvas.drawCircle(at, r, Paint()..color = c.withValues(alpha: seen));
      } else {
        final cw = art.width / 6, ch = art.height.toDouble(), tall = r * 2.7;
        final place = Rect.fromCenter(center: at, width: tall * 200 / 260, height: tall);
        void cell(int i, {Color? tint, double alpha = 1}) => canvas.drawImageRect(
            art,
            Rect.fromLTWH(cw * i, 0, cw, ch),
            place,
            Paint()
              ..filterQuality = FilterQuality.medium
              ..color = Colors.white.withValues(alpha: alpha * seen)
              ..colorFilter = tint == null ? null : ColorFilter.mode(tint, BlendMode.srcIn));
        cell(0, tint: c);
        // the face melting into the next, never none
        final mood = b.mood, face = math.min(mood.floor(), 3), next = math.min(face + 1, 3), k = mood - face;
        int at0(int m) => m == 0 ? (b.feeling == FeelingKind.scared ? 2 : 1) : m + 2;
        cell(at0(face), alpha: k > 0.5 ? 2 * (1 - k) : 1);
        if (k > 0) cell(at0(next), alpha: k < 0.5 ? 2 * k : 1);
      }
      // how much light it still needs
      if (!b.happy) {
        for (var i = 0; i < b.beams; i++) {
          final p = at + Offset((i - (b.beams - 1) / 2) * h * 0.055, -r * 1.55), k = (b.warmed - i).clamp(0.0, 1.0);
          canvas.drawCircle(p, h * 0.017, Paint()..color = (paper ? const Color(0xFF243B58) : Colors.white).withValues(alpha: 0.25));
          canvas.drawCircle(p, h * 0.017 * k, Paint()..color = gold);
        }
      }
    }
  }

  static const _novaColours = [Color(0xFFFF6FA8), Color(0xFF9A6BFF), Color(0xFF39C6E8), Color(0xFFFFB347), Color(0xFFFF7A59), Color(0xFF6FE3B4)];

  /// The star bursts: rings of light and streaming sparks right across the
  /// sky, a cloud of every colour left glowing where it was, and out of that
  /// the happy little ones, who come to the ship.
  void _nova(Canvas canvas, Size size, GlowBoss b, Offset at, Offset ship) {
    final w = size.width, h = size.height, s = b.burst, great = b.finale ? 1.3 : 1.0;
    final all = BeastieDrift.bossHappy - GlowBoss.bang, end = ((all - s) / 1.2).clamp(0.0, 1.0);
    final glow = paper ? BlendMode.srcOver : BlendMode.plus;
    double out(double over) => 1 - math.pow(1 - (s / over).clamp(0.0, 1.0), 3).toDouble();
    const white = Color(0xFFFFFBEF);

    // the cloud
    for (var i = 0; i < 16; i++) {
      final c = _novaColours[i % 6], way = i * 2.399 + s * 0.05, k = out(1.8);
      final here = at + Offset.fromDirection(way, h * great * (0.12 + 0.62 * ((i * 0.618) % 1)) * k), wide = h * great * (0.14 + 0.16 * ((i * 0.381) % 1)) * (0.3 + 0.7 * k) * (1 + 0.06 * s);
      final a = (paper ? 0.42 : 0.36) * end * (0.75 + 0.25 * math.sin(s * 1.6 + i));
      canvas.drawCircle(here, wide, Paint()
        ..blendMode = glow
        ..shader = ui.Gradient.radial(here, wide, [c.withValues(alpha: a), c.withValues(alpha: a * 0.45), c.withValues(alpha: 0)], const [0, 0.5, 1]));
    }
    // shafts of light, long at first
    final shafts = math.exp(-s * 1.5);
    if (shafts > 0.02) {
      for (var i = 0; i < 18; i++) {
        final way = i * math.pi / 9 + 0.2 * math.sin(i * 5.3) + s * 0.08, long = w * great * (0.45 + 0.45 * ((i * 0.618) % 1)) * out(0.5);
        if (long < 1) continue;
        final c = Color.lerp(_novaColours[i % 6], white, paper ? 0.1 : 0.55)!, side = Offset.fromDirection(way + math.pi / 2, h * 0.028);
        canvas.drawPath(Path()..addPolygon([at + side, at + Offset.fromDirection(way, long), at - side], true),
            Paint()
              ..blendMode = glow
              ..shader = ui.Gradient.radial(at, long, [c.withValues(alpha: 0.8 * shafts), c.withValues(alpha: 0)]));
      }
    }
    // rings going out past the edges
    for (final (i, late) in (b.finale ? const [0.0, 0.22, 0.5, 0.9] : const [0.0, 0.25, 0.6]).indexed) {
      final k = (s - late) / 1.7;
      if (k <= 0 || k >= 1) continue;
      final far = w * 1.05 * (1 - math.pow(1 - k, 2.2)), c = i == 0 ? (paper ? const Color(0xFFFF9A3C) : white) : _novaColours[i * 2 % 6];
      for (final (wide, a) in const [(0.07, 0.22), (0.016, 0.9)]) {
        canvas.drawCircle(at, far, Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = h * wide * (1 - 0.6 * k)
          ..color = c.withValues(alpha: a * (1 - k)));
      }
    }
    // sparks, streaming: fast, then drifting as they go out
    for (var i = 0; i < (b.finale ? 170 : 110); i++) {
      final u = (i * 0.618034) % 1, v = (i * 0.754877) % 1, life = 1.3 + 2.4 * v, k = s / life;
      if (k >= 1) continue;
      double far(double k) => w * great * (0.12 + 0.72 * u) * (1 - math.pow(1 - k, 3.2));
      final way = i * 2.399 + 0.3 * math.sin(i * 1.7), c = i % 3 == 0 && !paper ? white : _novaColours[i % 6], a = (1 - k) * (k > 0.4 ? 0.7 + 0.3 * math.sin(s * 14 + i) : 1);
      canvas.drawLine(at + Offset.fromDirection(way, far(math.max(0, k - 0.05))), at + Offset.fromDirection(way, far(k)),
          Paint()
            ..strokeWidth = h * (0.005 + 0.008 * v) * (1 - 0.6 * k)
            ..strokeCap = StrokeCap.round
            ..color = c.withValues(alpha: a.clamp(0.0, 1.0)));
    }
    // its heart, white hot
    final heart = h * great * (0.1 + 0.42 * math.exp(-s * 2.2)) * math.max(end, 0.01);
    canvas.drawCircle(at, heart, Paint()..shader = ui.Gradient.radial(at, heart, [white.withValues(alpha: 0.95 * end), const Color(0xFFFFE3A0).withValues(alpha: 0.5 * end), const Color(0x00FFE3A0)], const [0, 0.35, 1]));

    // the little ones: flung out, tumbling, and then to the ship
    final sheet = FeelingSheet.image;
    for (var i = 0; i < GlowBoss.littleOnes; i++) {
      final come = ((s - 0.25) / 0.9).clamp(0.0, 1.0), k = ((s - 2.0 - i * 0.14) / 1.0).clamp(0.0, 1.0);
      if (come <= 0 || k >= 1) continue;
      final way = -math.pi / 2 + (i + 0.5) * 2 * math.pi / GlowBoss.littleOnes;
      final flung = at + Offset(math.cos(way) * h * 0.4, math.sin(way) * h * 0.3) * Curves.easeOutBack.transform(come) + Offset(0, h * 0.015 * math.sin(s * 3 + i * 2));
      final here = Offset.lerp(flung, ship, k * k)!, tall = h * 0.17 * come * (1 - 0.6 * k), kind = FeelingKind.values[5 + i % 3], c = _glow[kind]!;
      if (tall < 1) continue;
      canvas.drawCircle(here, tall * 0.75, Paint()..shader = ui.Gradient.radial(here, tall * 0.75, [c.withValues(alpha: 0.6), c.withValues(alpha: 0)]));
      canvas.save();
      canvas.translate(here.dx, here.dy);
      canvas.rotate((1 - come) * (i.isEven ? 5 : -5) + 0.12 * math.sin(s * 4 + i));
      if (sheet != null) {
        canvas.drawImageRect(sheet, FeelingSheet.at(kind, (b.cast + i + 1) % 9), Rect.fromCenter(center: Offset.zero, width: tall * 200 / 260, height: tall),
            Paint()..filterQuality = FilterQuality.medium);
      } else {
        canvas.drawCircle(Offset.zero, tall * 0.4, Paint()..color = c);
      }
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(BeastiePainter old) => true;
}
