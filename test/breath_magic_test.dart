// Balloon belly's breath toys: five different ones a session, each drawn at
// every moment of its breath, and the done ones waiting along the top.
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mindart_flutter/kids/breath_magic.dart';

/// A canvas that only counts what's drawn on it.
class _Counting implements Canvas {
  int calls = 0;
  @override
  dynamic noSuchMethod(Invocation i) {
    if (i.memberName.toString().contains('draw')) calls++;
    return null;
  }
}

BreathToysPainter _p(List<BreathToy> order, int breath, {bool inward = false, double t = 0.5}) => BreathToysPainter(
      mouth: const Offset(150, 300),
      reach: 400,
      order: order,
      breath: breath,
      inward: inward,
      t: t,
      seconds: 3 + breath * 9 + t,
    );

void main() {
  test('each session: five different toys, in its own order', () {
    final orders = {for (var seed = 0; seed < 40; seed++) shuffledToys(seed).join()};
    expect(orders.length, greaterThan(20));
    for (var seed = 0; seed < 5; seed++) {
      expect(shuffledToys(seed).toSet(), hasLength(5));
    }
  });

  test('every toy draws at every moment of its breath', () {
    for (final toy in BreathToy.values) {
      final order = [toy, ...BreathToy.values.where((k) => k != toy)].take(5).toList();
      for (final inward in [true, false]) {
        for (final t in [0.0, 0.3, 0.7, 1.0]) {
          final rec = ui.PictureRecorder();
          _p(order, 0, inward: inward, t: t).paint(Canvas(rec), const Size(400, 600));
          rec.endRecording().dispose();
        }
      }
    }
  });

  test('the toys done wait along the top: more of them each breath', () {
    final order = shuffledToys(3);
    int drawn(int breath) {
      final c = _Counting();
      // (before the blow: only the toys done, the air and this one's toy)
      _p(order, breath, inward: true, t: 0).paint(c, const Size(400, 600));
      return c.calls;
    }

    for (var breath = 1; breath < 5; breath++) {
      expect(drawn(breath) - drawn(0), greaterThan(0), reason: 'breath ${breath + 1}');
    }
  });
}
