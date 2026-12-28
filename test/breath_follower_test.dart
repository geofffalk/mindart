// The breath follower against real recordings from the glasses
// (test/fixtures: B lines, 10 a second): in step with the wearer's turns,
// smooth, only ever forward, resting in a held breath, and carrying on
// gently when there is no signal.
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:mindart_flutter/glasses/breath_follower.dart';

/// Plays [name] at 60 frames a second; [each] is told the time, the glasses'
/// phase and the follower every frame.
BreathFollower replay(String name, void Function(double t, int phase, BreathFollower f) each) {
  final lines = [
    for (final l in File('test/fixtures/$name.txt').readAsLinesSync())
      if (l.split(',') case final p when p.length > 12) (int.parse(p[1]) / 1000, int.parse(p[2]), double.parse(p[3]), p[12] == '1'),
  ];
  final f = BreathFollower();
  final from = lines.first.$1;
  var i = 0, phase = 0;
  for (var t = 0.0; t < lines.last.$1 - from; t += 1 / 60) {
    while (i < lines.length && lines[i].$1 - from <= t) {
      phase = lines[i].$2;
      f.line(phase: phase, flow: lines[i].$3, unworn: lines[i].$4);
      i++;
    }
    f.tick(1 / 60);
    each(t, phase, f);
  }
  return f;
}

void main() {
  test('normal breathing: the picture is in the same half as the breath, nearly always', () {
    var frames = 0, together = 0, worst = 0.0, run = 0.0;
    replay('breathe_normal', (t, phase, f) {
      if (t < 8 || phase == 0) return;
      frames++;
      if ((f.phase < 0.5) == (phase == 1)) {
        together++;
        run = 0;
      } else {
        run += 1 / 60;
        worst = math.max(worst, run);
      }
    });
    expect(together / frames, greaterThan(0.88));
    expect(worst, lessThan(0.6), reason: 'never behind a turn for long');
  });

  test('one breath seen for each one taken, smoothly and only forward', () {
    var last = 0.0, fastest = 0.0, turns = 0, was = 0;
    double? cycleAt8;
    final f = replay('breathe_normal', (t, phase, f) {
      expect(f.cycle, greaterThanOrEqualTo(last - 1e-9));
      if (t > 8) {
        cycleAt8 ??= f.cycle;
        fastest = math.max(fastest, f.cycle - last);
        if (phase == 1 && was == 2) turns++;
      }
      was = phase;
      last = f.cycle;
    });
    expect(f.cycle - cycleAt8!, closeTo(turns, 1.2));
    expect(fastest, lessThan(0.06), reason: 'glides, never jumps');
    expect(f.live, isTrue);
  });

  test('a held breath (13 s, twice) rests where it is instead of breathing on', () {
    final held = <double>[];
    var since = 0.0, was = 0;
    replay('hold_test5', (t, phase, f) {
      since = phase == was ? since + 1 / 60 : 0;
      was = phase;
      if (since > 7 && since < 12) held.add(f.cycle);
    });
    expect(held, isNotEmpty);
    // while held it moves on by less than a twentieth of a breath
    for (var i = 60; i < held.length; i++) {
      final d = held[i] - held[i - 60];
      if (d < 0.4) expect(d, lessThan(0.05));
    }
  });

  test('no glasses, or no breath: a gentle timed breath, and it says so', () {
    final f = BreathFollower();
    for (var i = 0; i < 60 * 40; i++) {
      f.tick(1 / 60);
    }
    expect(f.live, isFalse);
    expect(f.cycle, closeTo(4, 0.3)); // 10 s a breath
    // glasses on the table: lines, but never a turn
    for (var i = 0; i < 300; i++) {
      f.line(phase: 2, flow: 0, unworn: false);
      f.tick(0.1);
    }
    expect(f.live, isFalse);
  });

  test('losing the signal carries on from the same place', () {
    final f = BreathFollower();
    var phase = 1;
    for (var i = 0; i < 200; i++) {
      if (i % 30 == 0) phase = 3 - phase;
      f.line(phase: phase, flow: phase == 1 ? 1 : -1, unworn: false);
      f.tick(0.1);
    }
    expect(f.live, isTrue);
    var last = f.cycle;
    for (var i = 0; i < 600; i++) {
      f.tick(1 / 60);
      expect(f.cycle - last, inInclusiveRange(-1e-9, 0.03));
      last = f.cycle;
    }
    expect(f.live, isFalse);
  });
}
