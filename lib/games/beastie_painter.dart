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

  static Rect cell(FeelingBeastie b) {
    final w = image!.width / FeelingKind.values.length, h = image!.height / 9;
    return Rect.fromLTWH(b.feeling.index * w, b.cast * h, w, h);
  }
}

/// Beastie Drift: the beasties, the shots, the sparks and the ship.
class BeastiePainter extends CustomPainter {
  final BeastieDrift f;
  final List<Offset> trail;
  final double flash;
  final bool paper;
  BeastiePainter(this.f, this.trail, this.flash, {required this.paper});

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
    for (var i = 0; i < 46; i++) {
      final depth = 0.15 + 0.35 * ((i * 0.618) % 1);
      final px = w * (1.02 - ((i * 0.381 + f.time * second * depth / w) % 1.04));
      canvas.drawCircle(Offset(px, h * ((i * 0.7548) % 1)), 0.8 + 1.8 * depth,
          Paint()..color = ink.withValues(alpha: (paper ? 0.16 : 0.5) * depth * 1.6));
    }

    paintWay(canvas, f, x, y, ink);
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
    paintShip(canvas, size, f, trail, flash, x, y, paper: paper, shipAt: DriftPainter.shipAt);
  }

  @override
  bool shouldRepaint(BeastiePainter old) => true;
}
