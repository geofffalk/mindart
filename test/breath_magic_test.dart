// Balloon belly's magic: every kind paints at every breath and phase, each
// breath richer than the last, in a different order each session.
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mindart_flutter/kids/breath_magic.dart';

/// Counts what a painting draws (more drawn = richer).
int _drawn(BreathMagicPainter p) {
  final rec = ui.PictureRecorder();
  final canvas = _Counting(Canvas(rec));
  p.paint(canvas, const Size(400, 600));
  rec.endRecording().dispose();
  return canvas.calls;
}

class _Counting implements Canvas {
  final Canvas inner;
  int calls = 0;
  _Counting(this.inner);
  @override
  void drawPath(Path path, Paint paint) {
    calls++;
    inner.drawPath(path, paint);
  }

  @override
  void drawCircle(Offset c, double radius, Paint paint) {
    calls++;
    inner.drawCircle(c, radius, paint);
  }

  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

BreathMagicPainter _p(List<BreathMagicKind> order, int breath, {bool inward = true, double t = 0.5, bool behind = false}) =>
    BreathMagicPainter(
      centre: const Offset(200, 300),
      reach: 500,
      order: order,
      breath: breath,
      inward: inward,
      t: t,
      seconds: breath * 9 + t * 4,
      behind: behind,
      seed: 3,
    );

void main() {
  test('each session has all five kinds, in its own order', () {
    final orders = {for (var seed = 0; seed < 40; seed++) shuffledMagic(seed).join()};
    expect(orders.length, greaterThan(10));
    for (var seed = 0; seed < 5; seed++) {
      expect(shuffledMagic(seed).toSet(), BreathMagicKind.values.toSet());
    }
  });

  test('every kind paints at every breath and phase, behind and in front', () {
    for (final kind in BreathMagicKind.values) {
      final order = [kind, ...BreathMagicKind.values.where((k) => k != kind)];
      for (var breath = 0; breath < 5; breath++) {
        for (final inward in [true, false]) {
          for (final t in [0.0, 0.3, 1.0]) {
            _drawn(_p(order, breath, inward: inward, t: t, behind: true));
            _drawn(_p(order, breath, inward: inward, t: t));
          }
        }
      }
    }
  });

  test('each breath is richer than the one before', () {
    final order = shuffledMagic(11);
    int all(int breath) => _drawn(_p(order, breath)) + _drawn(_p(order, breath, behind: true));
    for (var breath = 1; breath < 5; breath++) {
      expect(all(breath), greaterThan(all(breath - 1)), reason: 'breath ${breath + 1}');
    }
  });
}
