// Fine control: things move when the air moves, as fast as it moves, and stop
// when it stops.
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:glasses_kit/glasses_kit.dart' show FineBreath;
import 'package:mindart_flutter/breathe/boxes.dart';
import 'package:mindart_flutter/breathe/canvas_art.dart';
import 'package:mindart_flutter/breathe/tidemarks.dart';
import 'package:mindart_flutter/games/star_drift.dart';
import 'package:mindart_flutter/glasses/air_of.dart';
import 'package:mindart_flutter/glasses/fine_follower.dart';

const frame = 1 / 60;

/// Air at [flow] for [seconds]: a reading every 40 ms, a frame every 1/60 s.
void blow(FineFollower f, double flow, double seconds, {int? way, void Function(double)? each}) {
  var next = 0.0;
  final w = way ?? (flow > 0 ? 1 : -1);
  for (var t = 0.0; t < seconds; t += frame) {
    if (t >= next) {
      next += 0.04;
      f.air(AirNow(flow, w, going: flow != 0, usualIn: 1.5, usualOut: 1.5));
    }
    f.tick(frame);
    each?.call(frame);
  }
}

void main() {
  test('a turn shows within a twentieth of a second, whatever the breaths before were like', () {
    final f = FineFollower();
    for (var i = 0; i < 4; i++) {
      blow(f, 0.6, 2.5);
      blow(f, -0.6, 2.5);
    }
    blow(f, 0.6, 0.7); // much sooner than usual
    blow(f, -0.6, 0.05);
    expect(f.breathingIn, isFalse);
    expect(f.climb!, lessThan(-0.1));
  });

  test('stronger is a little faster, never much; still is still, for as long as it lasts', () {
    double moved(double flow) {
      final f = FineFollower();
      blow(f, flow, 1);
      return f.fullness;
    }

    expect(moved(0.8) / moved(0.4), inInclusiveRange(1.05, 1.5));
    final f = FineFollower();
    blow(f, 0.6, 1);
    final at = f.fullness, phase = f.phase;
    blow(f, 0, 12, way: 1);
    expect(f.fullness, closeTo(at, 0.03));
    expect(f.phase, closeTo(phase, 0.02));
    expect(f.stillFor, closeTo(12, 0.3));
    expect(f.live, isTrue, reason: 'a hold is not a lost breath');
  });

  test('a gap in the readings is a pause, not movement; a long one hands over to the plain breath', () {
    final f = FineFollower();
    blow(f, 0.6, 1);
    final at = f.fullness;
    for (var t = 0.0; t < 1.6; t += frame) {
      f.tick(frame);
    }
    expect(f.fullness - at, lessThan(0.13));
    for (var t = 0.0; t < 2; t += frame) {
      f.tick(frame);
    }
    expect(f.fine, isFalse);
    expect(f.climb, isNull);
  });

  test('the cycle only goes forward, one for each breath', () {
    final f = FineFollower();
    var last = 0.0;
    void look(double _) {
      expect(f.cycle, greaterThanOrEqualTo(last));
      last = f.cycle;
    }

    for (var i = 0; i < 5; i++) {
      blow(f, 0.7, 2, each: look);
      blow(f, 0, 1, way: 1, each: look);
      blow(f, -0.7, 2, each: look);
    }
    expect(f.cycle, inInclusiveRange(4, 6));
  });

  group('the ship', () {
    double after(double flow, double seconds) {
      final f = FineFollower(), g = StarDrift();
      blow(f, flow, seconds, each: (dt) => g.tick(dt, f.breathingIn, stroke: f.stroke));
      return g.height;
    }

    test('strength never moves it faster: the softest breath goes as far as the hardest', () {
      for (final secs in [1.0, 2.0, 3.0]) {
        expect(after(2.2, secs), closeTo(after(0.12, secs), 0.02), reason: '$secs s');
      }
      expect(after(0.3, 3), greaterThan(after(2.2, 1.5) * 1.8), reason: 'long and soft beats short and hard');
    });

    test('still holds its height anywhere', () {
      final f = FineFollower(), g = StarDrift();
      void go(double dt) => g.tick(dt, f.breathingIn, stroke: f.stroke);
      blow(f, 0.6, 2, each: go);
      final mid = g.height;
      expect(mid, inInclusiveRange(0.35, 0.65));
      blow(f, 0, 3, way: 1, each: go);
      expect(g.height, closeTo(mid, 0.07));
    });

    test('a little of the breath\'s speed: quicker lifts it somewhat faster, never much', () {
      double lifted(double flow) {
        final f = FineFollower();
        var h = 0.0;
        blow(f, flow, 3, each: (dt) => h += f.helm! * dt);
        return h;
      }

      expect(lifted(2.2) / lifted(0.12), inInclusiveRange(1.2, 1.6));
      expect(lifted(0.12), greaterThan(2.5), reason: 'the softest still goes nearly all the way');
    });

    test('without the raw sensor the glasses\' own gates hold it', () {
      final f = FineFollower();
      double go(int phase, int gate, double seconds) {
        var h = 0.0;
        for (var i = 0; i < seconds * 60; i++) {
          if (i % 6 == 0) {
            f.gate(gate);
            f.line(phase: phase, flow: phase == 1 ? 0.6 : -0.6, unworn: false);
          }
          f.tick(1 / 60);
          h += (f.stroke ?? 9) / 60;
        }
        return h;
      }

      go(2, 3, 2);
      go(1, 1, 2);
      go(2, 3, 2);
      expect(go(1, 1, 2), greaterThan(1.7));
      expect(go(1, 2, 4), lessThan(0.3), reason: 'held');
      expect(go(2, 3, 2), lessThan(-1.6));
    });

    test('real holds, from soon after the air stops, as the flights ask for them: the ship stays level', () {
      // seconds into the box part that the breath was held
      const holds = {
        'raw_cued': [(6.2, 9.0), (14.0, 17.2), (22.0, 25.0), (30.0, 33.0), (38.0, 41.0)],
        // (the first is told 0.7 s after it begins, 0.1 s before 29 Dec 2026: the flights glide back what they went meanwhile)
        'raw_holds': [(6.8, 9.3), (13.0, 17.2), (31.3, 33.2), (38.2, 44.5), (54.5, 57.0), (62.3, 65.2)],
      };
      for (final MapEntry(key: file, value: spans) in holds.entries) {
        final e = FineBreath()..holdSensitivity = 0.5, f = FineFollower(), moved = List.filled(spans.length, 0.0);
        var part = '', began = 0.0;
        double? last;
        for (final l in File('test/fixtures/$file.txt').readAsLinesSync()) {
          if (l.startsWith('#')) {
            part = l.substring(1);
            began = 0;
            continue;
          }
          final p = l.split(','), t = int.parse(p[0]) / 1000;
          if (began == 0) began = t;
          e.add(t, int.parse(p[1]) / 100);
          f.air(airOf(e));
          final n = last == null ? 2 : ((t - last) * 60).round();
          last = t;
          for (var i = 0; i < n; i++) {
            f.tick(frame);
            if (part != 'box') continue;
            for (final (k, (from, to)) in spans.indexed) {
              if (t - began >= from && t - began <= to) moved[k] += ((f.helm ?? 0) / 4 * frame).abs();
            }
          }
        }
        // (one is told just after its span begins: 0.058)
        expect(moved, everyElement(lessThan(0.07)), reason: file);
      }
    });

    test('real holds, two sessions: the ship stays where it is', () {
      for (final file in ['raw_cued', 'raw_holds']) {
        final e = FineBreath(), f = FineFollower();
        var part = '', h = 0.0, crept = 0.0, held = 0.0, from = 0.0;
        double? last;
        for (final l in File('test/fixtures/$file.txt').readAsLinesSync()) {
          if (l.startsWith('#')) {
            part = l.substring(1);
            continue;
          }
          final p = l.split(','), t = int.parse(p[0]) / 1000;
          e.add(t, int.parse(p[1]) / 100);
          f.air(airOf(e));
          final n = last == null ? 2 : ((t - last) * 60).round();
          last = t;
          for (var i = 0; i < n; i++) {
            f.tick(frame);
            if (part != 'box' && part != 'long') continue;
            h += (f.helm ?? 0) / 4 * frame;
            // (what it does once the air has been still for half a second)
            if (e.held) {
              if (held == 0) from = h;
              held += frame;
              crept = math.max(crept, (h - from).abs());
            } else {
              held = 0;
            }
          }
        }
        expect(crept, lessThan(0.03), reason: file);
      }
    });
  });

  group('boxes, all four sides the wearer\'s own', () {
    BoxDrawing draw(List<(double, double)> halves, {double side = 4}) {
      final f = FineFollower(), d = BoxDrawing(side: side);
      void go(double dt) => d.tick(dt, f.breathingIn, air: f.fine ? f.flow : null, heldFor: f.heldFor, since: f.since);
      blow(f, -0.4, 1, each: go);
      var way = 1;
      for (final (move, hold) in halves) {
        // (one usual breath's worth, over [move] seconds)
        blow(f, way * 1.5 / move, move, each: go);
        blow(f, 0, hold, way: way, each: go);
        way = -way;
      }
      blow(f, way * 0.4, 0.5, each: go);
      return d;
    }

    test('box breathing makes a square', () {
      final d = draw([(4, 4), (4, 4), (4, 4), (4, 4)]);
      expect(d.done, hasLength(2));
      expect(d.done.map((b) => b.square), everyElement(greaterThan(94)));
    });
    test('a hold cut short is a short side, and costs', () {
      final b = draw([(4, 1.5), (4, 4)]).done.single;
      expect(b.top, lessThan(0.5));
      expect(b.square, lessThan(90));
    });
    test('no hold at all: a side of nothing', () {
      expect(draw([(4, 0), (4, 0)]).done.single.top, lessThan(0.1));
    });
    test('the pen stops dead with the breath, and a gulp draws no box', () {
      final f = FineFollower(), d = BoxDrawing();
      void go(double dt) => d.tick(dt, f.breathingIn, air: f.fine ? f.flow : null, heldFor: f.heldFor, since: f.since);
      blow(f, -0.4, 1, each: go);
      blow(f, 0.5, 0.6, each: go);
      final at = d.pen!.$2;
      blow(f, 0, 0.6, way: 1, each: go);
      expect((d.pen!.$2 - at).distance, lessThan(0.03));
      expect(draw([(0.7, 4), (0.7, 4)]).done, isEmpty);
    });
    test('while the breath goes on, so do the pen and the circle, the same way; however slow, quick, weak or strong', () {
      for (final secs in [2.5, 4.0, 5.5, 7.0]) {
        for (final strong in [0.15, 0.4, 0.9]) {
          final f = FineFollower(), d = BoxDrawing();
          var far = 0.0, into = 0.0;
          Offset? pen, circle;
          void go(double dt) {
            d.tick(dt, f.breathingIn, air: f.fine ? f.flow : null, heldFor: f.heldFor, since: f.since);
            if (d.guide case final g?) far = math.max(far, (g - d.pen!.$2).distance);
          }

          // a breath under way: each frame further on, straight, never stopping
          void breathe(double dt) {
            go(dt);
            into += dt;
            if (into < 0.6 || d.pen == null) return;
            final p = d.pen!.$2, g = d.guide!, up = f.breathingIn ? 1 : -1;
            if (pen != null) {
              expect((p.dy - pen!.dy) * up, greaterThan(0), reason: '$secs s at $strong, $into s in');
              expect((g.dy - circle!.dy) * up, greaterThan(0), reason: '$secs s at $strong, $into s in');
              expect((p.dx - pen!.dx).abs() + (g.dx - circle!.dx).abs(), lessThan(1e-9));
            }
            pen = p;
            circle = g;
          }

          blow(f, -strong, 1, each: go);
          for (var i = 0; i < 6; i++) {
            into = 0;
            pen = null;
            blow(f, i.isEven ? strong : -strong, secs, each: breathe);
            blow(f, 0, 4, way: i.isEven ? 1 : -1, each: go);
          }
          blow(f, strong, 0.6, each: go);
          expect(far, lessThan(0.21), reason: '$secs s at $strong: it never runs away');
          expect(d.done, hasLength(3), reason: '$secs s at $strong');
          // a side is as long as its breath, soft or strong
          expect(d.done.last.rise, closeTo(secs / 4, 0.12), reason: '$secs s at $strong');
          if (secs == 4) expect(d.done.last.square, greaterThan(90), reason: 'at $strong');
          if (secs > 5) expect(d.done.last.square, lessThan(88), reason: 'longer than asked costs a little: $secs s');
        }
      }
    });
  });

  test('a mark in Breath Canvas grows with the air, and keeps its colour by the seconds', () {
    BreathMark mark(double flow) {
      final f = FineFollower(), c = BreathCanvas();
      void go(double dt) => c.tick(dt, f.breathingIn, pace: f.pace);
      blow(f, -0.4, 1, each: go);
      blow(f, flow, 2, each: go);
      blow(f, -flow, 3, each: go);
      blow(f, 0.4, 0.2, each: go);
      return c.marks.single;
    }

    final soft = mark(0.35), strong = mark(0.9);
    expect(strong.inFor, inInclusiveRange(soft.inFor * 1.05, soft.inFor * 1.6));
    expect(strong.long, closeTo(soft.long, 0.2));
    expect(strong.long, closeTo(3, 0.3));
  });

  test('a long, even breath in: every kind of breath art goes on growing to its very end, and then holds', () {
    for (var seed = 0; seed < 12; seed++) {
      final r = math.Random(seed), e = FineBreath(), f = FineFollower();
      final canvas = BreathCanvas(), tide = Tidemarks();
      double u(double a, double b) => a + (b - a) * r.nextDouble();
      final room = u(12, 26), warm = u(31, 35), quick = u(.7, 1.5), still = u(.1, .4), rest = room + (warm - room) * u(.4, .7);
      var t = 0.0, bead = rest;
      (double, double, double) sizes() => (f.fullness, canvas.now?.$1 ?? 0, tide.water?.radius ?? 0);
      void go(double to, double strong, double secs, [void Function(double into)? each]) {
        for (final from = t; t < from + secs; t += 0.04) {
          final x = (t - from) / secs, k = strong * math.min(1, math.min(x, 1 - x) * 12);
          for (var q = 0; q < 4; q++) {
            bead += .01 * (k * (to - bead) + still * (rest - bead));
          }
          e.add(t, bead + 0.04 * (r.nextDouble() + r.nextDouble() - 1));
          f.air(airOf(e));
          for (var i = 0; i < 2; i++) {
            f.tick(0.02);
            canvas.tick(0.02, f.breathingIn, pace: f.pace);
            tide.tick(0.02, f.breathingIn, pace: f.pace);
          }
          each?.call(t - from);
        }
      }

      for (var i = 0; i < 4; i++) {
        go(room, quick, 2.6);
        go(warm, quick, 3);
      }
      var second = 1, was = (0.0, 0.0, 0.0);
      go(room, quick * .8, 8, (into) {
        if (into < second + 0.5) return;
        final now = sizes();
        if (second > 1) {
          expect(now.$1, greaterThan(was.$1 + 0.004), reason: 'fullness, second $second, wearer $seed');
          expect(now.$2, greaterThan(was.$2 + 0.4), reason: 'canvas, second $second, wearer $seed');
          expect(now.$3, greaterThan(was.$3 + 0.008), reason: 'tidemarks, second $second, wearer $seed');
        }
        was = now;
        second++;
      });
      expect(was.$3, greaterThan(0.35), reason: 'a long breath in fills most of the page');
      go(rest, 0, 2);
      final held = sizes();
      go(rest, 0, 2);
      expect(sizes().$3 - held.$3, lessThan(0.02), reason: 'held is held');
    }
  });

  test('Breath Canvas: every breath out goes through the colours, short after long too, and nothing jumps as it ends', () {
    final c = BreathCanvas(style: CanvasStyle.glass);
    var last = (3.0, 0.0);
    (double, double) shown() => (c.long, c.filled);
    void go(bool way, double seconds, {void Function(double into)? each}) {
      for (var t = 0.0; t < seconds; t += 1 / 60) {
        c.tick(1 / 60, way, pace: 1);
        each?.call(t);
      }
    }

    go(false, 1);
    go(true, 3);
    for (final out in [7.0, 2.5, 4.0, 2.0, 6.0]) {
      final seen = <double>[];
      go(false, out, each: (t) {
        final now = shown();
        if (t > 0.05) {
          expect((now.$1 - last.$1).abs(), lessThan(0.25), reason: 'no jump, $t s into $out');
          expect(now.$2, greaterThanOrEqualTo(last.$2 - 1e-9));
        }
        last = now;
        if (t > 1.2) seen.add(now.$1);
      });
      expect(BreathCanvas.blush(1.4), lessThan(0.35), reason: 'the red is faint');
      expect(last.$1, closeTo(out, 0.1), reason: 'its own length, whatever the one before was');
      expect(seen.last - seen.first, greaterThan((out - 1.3) * 0.8), reason: 'on through the colours');
      final end = last;
      c.tick(1 / 60, true, pace: 1); // the next breath in begins
      expect(c.marks.last.long, closeTo(end.$1, 0.05), reason: 'kept as it was seen');
      expect(c.lastFilled, closeTo(end.$2, 0.05), reason: 'no sudden colour');
      go(true, 3);
      expect(c.lastFilled, 1);
      last = (c.long, 0);
    }
  });

  test('Tidemarks: the water spreads as fast as the breath, and waits with it', () {
    final f = FineFollower(), t = Tidemarks();
    void go(double dt) => t.tick(dt, f.breathingIn, pace: f.pace);
    blow(f, -0.4, 1, each: go);
    blow(f, 0.8, 1, each: go);
    final wide = t.water!.radius;
    blow(f, 0, 3, way: 1, each: go);
    expect(t.water!.radius - wide, lessThan(0.01));
  });

  test('real breathing (five minutes, raw from the glasses): every breath carries the ship right up and down', () {
    final e = FineBreath(), f = FineFollower(), g = StarDrift();
    final tops = <double>[], lows = <double>[];
    double? last;
    var top = 0.0, low = 1.0, way = true, time = 0.0;
    for (final l in File('test/fixtures/raw_breath.txt').readAsLinesSync().take(4500)) {
      final p = l.split(',');
      final t = int.parse(p[0]) / 1000;
      e.add(t, int.parse(p[1]) / 100);
      f.air(airOf(e));
      final dt = last == null ? 0.04 : t - last;
      last = t;
      for (var k = 0; k < (dt * 60).round(); k++) {
        f.tick(frame);
        time += frame;
        if (f.stroke != null) g.steer(frame, f.breathingIn, 1 / 2.2, 1 / 2.4, f.stroke);
        if (f.breathingIn != way && time > 15) {
          way ? tops.add(top) : lows.add(low);
          top = 0;
          low = 1;
        }
        way = f.breathingIn;
        if (g.height > top) top = g.height;
        if (g.height < low) low = g.height;
      }
    }
    expect(tops.length, greaterThan(25));
    tops.sort();
    lows.sort();
    expect(tops[tops.length ~/ 2], greaterThan(0.9));
    expect(lows[lows.length ~/ 2], lessThan(0.1));
  });

  // Two sessions told by a voice (28 Dec 2026). In the second the nose warmed the bead in every hold, which had been
  // read as a breath out.
  for (final (file, rounds, least) in [('raw_cued', 3, 2), ('raw_holds', 4, 3)]) {
    test('real box breathing, $file: every side drawn, good boxes', () {
      final e = FineBreath()..holdSensitivity = 0.5, f = FineFollower(), d = BoxDrawing(); // (as Breath Boxes asks)
      var part = '';
      double? last;
      final sides = <int>[];
      var far = 0.0;
      for (final l in File('test/fixtures/$file.txt').readAsLinesSync()) {
        if (l.startsWith('#')) {
          if (part == 'usual' && file == 'raw_cued') e.use(e.profile); // tuned, as the Fine control page does
          part = l.substring(1);
          continue;
        }
        if (part == 'long') break;
        final p = l.split(','), t = int.parse(p[0]) / 1000;
        e.add(t, int.parse(p[1]) / 100);
        f.air(airOf(e));
        final n = last == null ? 2 : ((t - last) * 60).round();
        last = t;
        for (var i = 0; i < n; i++) {
          f.tick(frame);
          if (part != 'box' && part != 'end') continue;
          d.tick(frame, f.breathingIn, air: f.fine ? f.flow : null, heldFor: f.heldFor, since: f.since);
          if (d.guide case final g?) far = math.max(far, (g - d.pen!.$2).distance);
          if (d.part case final s? when sides.isEmpty || sides.last != s) sides.add(s);
        }
      }
      expect(d.done.length, greaterThanOrEqualTo(least));
      // (a breath that falters goes on along the same side: that isn't a new one)
      final each = <int>[];
      for (final s in sides) {
        if (each.length > 1 && s == each[each.length - 2] && s.isEven) {
          each.removeLast();
        } else {
          each.add(s);
        }
      }
      // (the second session's last round went astray by itself, and in its first the breath out can't be seen: the bead creeps
      // up all through it as in the hold before. The rule before 29 Dec 2026 told one there, and a hold, by luck)
      final n = file == 'raw_cued' ? 12 : 9;
      expect(each.take(n), [for (var i = 0; i < n; i++) i % 4], reason: 'in, held, out, held, each time');
      // (the second wearer's rounds were uneven: how square they are is theirs)
      if (file == 'raw_cued') expect(d.done.map((b) => b.square), everyElement(greaterThan(80)));
      expect(far, lessThan(0.21), reason: 'the circle stays with the pen');
      printOnFailure('$file ${[for (final b in d.done) '${b.rise.toStringAsFixed(2)} ${b.top.toStringAsFixed(2)} ${b.drop.toStringAsFixed(2)} ${b.bottom.toStringAsFixed(2)} = ${b.square}']}');
    });
  }
}
