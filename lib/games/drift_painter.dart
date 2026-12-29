import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../config/flavor.dart';
import 'cave_flight.dart';
import 'star_drift.dart';

/// The ship's light on a pale page: Paper's crimson; amber for children (no
/// red in the breath's own light).
Color get pageGlow => Flavor.isKids ? const Color(0xFFF0980F) : const Color(0xFFB3233B);

/// The ship, a small lantern with a glowing wake, and the flash of a bump.
void paintShip(Canvas canvas, Size size, BreathFlight f, List<Offset> trail, double flash, double Function(double) x,
    double Function(double) y,
    {required bool paper, required double shipAt, double full = 0}) {
  final w = size.width, h = size.height;
  final ship = Offset(w * shipAt, y(f.height));
  final lit = paper ? pageGlow : const Color(0xFFFFF3D6);
  if (trail.length > 2) {
    for (var i = 1; i < trail.length; i += 2) {
      final a = i / trail.length;
      canvas.drawLine(
          Offset(x(trail[i - 1].dx), y(trail[i - 1].dy)),
          Offset(x(trail[i].dx) + 1, y(trail[i].dy)),
          Paint()
            ..strokeWidth = 2 + 7 * a
            ..strokeCap = StrokeCap.round
            ..color = lit.withValues(alpha: 0.28 * a * a));
    }
  }
  // shaken: it flickers, and can't be bumped again yet
  final seen = f.shaken && (f.time * 6).floor().isOdd ? 0.35 : 1.0;
  // ([full]: filled with light by a breath in, 0 to 1)
  final glow = h * (0.13 + 0.2 * full);
  canvas.drawCircle(ship, glow,
      Paint()..shader = ui.Gradient.radial(ship, glow, [lit.withValues(alpha: (0.45 + 0.5 * full) * seen), lit.withValues(alpha: 0)]));
  if (full > 0.01) {
    // brightest close about it, and brighter still the fuller it is
    canvas.drawCircle(ship, glow * 0.6,
        Paint()..shader = ui.Gradient.radial(ship, glow * 0.6, [const Color(0xFFFFFBEF).withValues(alpha: 0.85 * full), const Color(0x00FFE3A0)]));
  }
  canvas.save();
  canvas.translate(ship.dx, ship.dy);
  final s = h * 0.045 * (1 + 0.8 * full);
  final hull = Path()
    ..moveTo(s * 1.7, 0)
    ..quadraticBezierTo(s * 0.7, -s * 0.95, -s * 0.9, -s * 0.55)
    ..lineTo(-s * 1.6, -s * 1.05)
    ..quadraticBezierTo(-s * 1.15, 0, -s * 1.6, s * 1.05)
    ..lineTo(-s * 0.9, s * 0.55)
    ..quadraticBezierTo(s * 0.7, s * 0.95, s * 1.7, 0)
    ..close();
  canvas.drawPath(hull, Paint()..color = (paper ? const Color(0xFF243B58) : const Color(0xFFEAF7FF)).withValues(alpha: seen));
  canvas.drawCircle(Offset(s * 0.45, 0), s * 0.32, Paint()..color = (paper ? const Color(0xFFF3C98B) : const Color(0xFFFF9E5E)).withValues(alpha: seen));
  canvas.restore();
  if (flash > 0) {
    canvas.drawRect(Offset.zero & size, Paint()..color = const Color(0xFFFFB45A).withValues(alpha: 0.18 * flash));
  }
}

/// Star Drift: far lights sliding by, the rocks turning slowly, the ship.
class DriftPainter extends CustomPainter {
  final StarDrift f;
  final double flash;
  final bool paper, water;
  DriftPainter(this.f, this.flash, {required this.paper, required this.water});

  static const shipAt = 0.2, tall = 0.68;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    // one height of flight is [heightInSeconds] long: rocks stay round
    final second = h * tall / StarDrift.heightInSeconds;
    double x(double t) => w * shipAt + (t - f.time) * second;
    double y(double v) => h * (0.87 - tall * v);
    final ink = paper ? const Color(0xFF243B58) : Colors.white;
    for (var i = 0; i < 46; i++) {
      final depth = 0.15 + 0.35 * ((i * 0.618) % 1);
      final px = w * (1.02 - ((i * 0.381 + f.time * second * depth / w) % 1.04));
      final py = h * ((i * 0.7548) % 1);
      canvas.drawCircle(Offset(px, py), 0.8 + 1.8 * depth, Paint()..color = ink.withValues(alpha: (paper ? 0.16 : 0.5) * depth * 1.6));
    }
    final gold = paper ? const Color(0xFFC7862B) : const Color(0xFFFFE0A3);
    for (final l in f.lights) {
      if (l.taken) continue;
      final at = Offset(x(l.at), y(l.height));
      if (at.dx < -20 || at.dx > w + 20) continue;
      canvas.drawCircle(at, 11, Paint()..shader = ui.Gradient.radial(at, 11, [gold.withValues(alpha: 0.6), gold.withValues(alpha: 0)]));
      canvas.drawCircle(at, 3, Paint()..color = gold);
    }
    for (final r in f.rocks) {
      if (r.length <= 0) {
        _rock(canvas, Offset(x(r.at), y(r.height)), r.radius * h * tall, r.seed, w);
      } else {
        // a belt: rocks shoulder to shoulder
        final gap = r.radius * StarDrift.heightInSeconds * 0.8;
        final n = (r.length / gap).ceil();
        for (var i = 0; i <= n; i++) {
          _rock(canvas, Offset(x(r.at + r.length * i / n), y(r.height)), r.radius * h * tall, r.seed * 7 + i, w);
        }
      }
    }
    paintShip(canvas, size, f, const [], flash, x, y, paper: paper, shipAt: shipAt);
  }

  void _rock(Canvas canvas, Offset at, double radius, int seed, double w) =>
      paintRock(canvas, at, radius, seed, w, time: f.time, paper: paper, water: water);

  @override
  bool shouldRepaint(DriftPainter old) => true;
}

/// A rock, turning slowly.
void paintRock(Canvas canvas, Offset at, double radius, int seed, double w, {required double time, required bool paper, required bool water}) {
    if (at.dx < -radius * 2 || at.dx > w + radius * 2) return;
    final rnd = math.Random(seed);
    final spin = time * (rnd.nextDouble() - 0.5) * 0.5;
    const n = 11;
    final pts = [
      for (var i = 0; i < n; i++)
        at + Offset.fromDirection(spin + 2 * math.pi * i / n, radius * (0.86 + 0.24 * rnd.nextDouble())),
    ];
    final path = Path()..moveTo((pts.last.dx + pts.first.dx) / 2, (pts.last.dy + pts.first.dy) / 2);
    for (var i = 0; i < n; i++) {
      final next = pts[(i + 1) % n];
      path.quadraticBezierTo(pts[i].dx, pts[i].dy, (pts[i].dx + next.dx) / 2, (pts[i].dy + next.dy) / 2);
    }
    path.close();
    final (Color lit, Color dark) = paper
        ? (const Color(0xFFAFBDCB), const Color(0xFF5B7089))
        : water
            ? (const Color(0xFF5FA9C4), const Color(0xFF123F5E))
            : (const Color(0xFF9C95C9), const Color(0xFF2E2855));
    final sun = at - Offset(radius * 0.45, radius * 0.5);
    canvas.drawPath(path, Paint()..shader = ui.Gradient.radial(sun, radius * 1.9, [lit, dark]));
    canvas.save();
    canvas.clipPath(path);
    for (var i = 0; i < 3; i++) {
      final c = at + Offset.fromDirection(spin + rnd.nextDouble() * 6.3, radius * (0.2 + 0.5 * rnd.nextDouble()));
      canvas.drawCircle(c, radius * (0.12 + 0.12 * rnd.nextDouble()), Paint()..color = dark.withValues(alpha: 0.45));
    }
    canvas.restore();
    canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.4
          ..color = (paper ? const Color(0xFF243B58) : lit).withValues(alpha: 0.7));
}
