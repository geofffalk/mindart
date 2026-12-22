// Balloon belly's whirlwind: every flyer paints at every breath and phase,
// each breath fuller than the last, a different mix each session.
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mindart_flutter/kids/breath_magic.dart';

/// How much a painting draws (more drawn = fuller).
int _drawn(WhirlwindPainter p) {
  final canvas = _Counting();
  p.paint(canvas, const Size(400, 600));
  return canvas.calls;
}

/// A canvas that only counts what's drawn on it.
class _Counting implements Canvas {
  int calls = 0;
  @override
  dynamic noSuchMethod(Invocation i) {
    if (i.memberName.toString().contains('draw')) calls++;
    return null;
  }
}

WhirlwindPainter _p(List<Flyer> order, int breath, {bool inward = true, double t = 0.5, bool behind = false, double secs = 3}) =>
    WhirlwindPainter(
      centre: const Offset(200, 300),
      reach: 500,
      order: order,
      breath: breath,
      inward: inward,
      t: t,
      seconds: secs,
      behind: behind,
      seed: 3,
    );

int _both(List<Flyer> order, int breath) {
  var n = 0;
  // over a few moments (flyers pass in front and behind)
  for (final secs in [1.0, 2.3, 3.7, 5.1]) {
    n += _drawn(_p(order, breath, secs: secs)) + _drawn(_p(order, breath, secs: secs, behind: true));
  }
  return n;
}

void main() {
  test('each session has five different flyers, in its own mix', () {
    final mixes = {for (var seed = 0; seed < 40; seed++) shuffledFlyers(seed).join()};
    expect(mixes.length, greaterThan(20));
    for (var seed = 0; seed < 5; seed++) {
      expect(shuffledFlyers(seed).toSet(), hasLength(5));
    }
  });

  testWidgets('every flyer paints at every breath and phase, behind and in front', (tester) async {
    for (final kind in Flyer.values) {
      final order = [kind, ...Flyer.values.where((k) => k != kind)].take(5).toList();
      for (var breath = 0; breath < 5; breath++) {
        for (final inward in [true, false]) {
          for (final t in [0.0, 0.4, 1.0]) {
            for (final behind in [true, false]) {
              final rec = ui.PictureRecorder();
              _p(order, breath, inward: inward, t: t, behind: behind).paint(Canvas(rec), const Size(400, 600));
              rec.endRecording().dispose();
            }
          }
        }
      }
    }
  });

  test('each breath is fuller than the one before', () {
    final order = shuffledFlyers(11);
    for (var breath = 1; breath < 5; breath++) {
      expect(_both(order, breath), greaterThan(_both(order, breath - 1)), reason: 'breath ${breath + 1}');
    }
  });
}
