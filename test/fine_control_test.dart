// Fine control: things move when the air moves, as fast as it moves, and stop
// when it stops.
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:glasses_kit/glasses_kit.dart' show FineBreath;
import 'package:mindart_flutter/breathe/boxes.dart';
import 'package:mindart_flutter/breathe/canvas_art.dart';
import 'package:mindart_flutter/breathe/tidemarks.dart';
import 'package:mindart_flutter/games/cave_flight.dart' show FlightEvent;
import 'package:mindart_flutter/games/star_drift.dart';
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

  test('twice as strong is twice as fast; still is still, for as long as it lasts', () {
    double moved(double flow) {
      final f = FineFollower();
      blow(f, flow, 1);
      return f.fullness;
    }

    expect(moved(0.8) / moved(0.4), closeTo(2, 0.1));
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
    double after(double flow, double seconds, {double gain = 1}) {
      final f = FineFollower()..gain = gain, g = StarDrift();
      blow(f, flow, seconds, each: (dt) => g.tick(dt, f.breathingIn, stroke: f.stroke));
      return g.height;
    }

    test('a stronger moment is faster, within reach; still holds its height anywhere', () {
      expect(after(1.0, 1), greaterThan(after(0.4, 1) * 1.3));
      expect(after(0.6, 1, gain: 1.5), greaterThan(after(0.6, 1) * 1.4));
      final f = FineFollower(), g = StarDrift();
      void go(double dt) => g.tick(dt, f.breathingIn, stroke: f.stroke);
      blow(f, 0.6, 2, each: go);
      final mid = g.height;
      expect(mid, inInclusiveRange(0.3, 0.7), reason: 'two seconds is about half the way');
      blow(f, 0, 3, way: 1, each: go);
      expect(g.height, closeTo(mid, 0.05));
    });

    test('Star Drift: long and gentle goes all the way, for soft and strong breathers alike; short and hard does not', () {
      for (final strong in [0.25, 0.55, 0.9]) {
        final f = FineFollower(), g = StarDrift();
        var top = 0.0;
        void go(double dt) {
          g.tick(dt, f.breathingIn, stroke: f.stroke);
          top = math.max(top, g.height);
        }

        for (var i = 0; i < 8; i++) {
          blow(f, i.isEven ? strong : -strong, i.isEven ? 4.6 : 5.4, each: go);
          if (i == 5) top = 0;
        }
        expect(top, greaterThan(0.9), reason: 'at $strong');
      }
      expect(after(1.5, 1.5), lessThan(0.65), reason: 'a gulp');
    });

    test('Star Drift: long breaths earn more than quick ones in the same time', () {
      (int, int) fly(double secs) {
        final f = FineFollower(), g = StarDrift(seed: 2);
        g.rocks.clear();
        for (var i = 0; i * secs < 40; i++) {
          blow(f, i.isEven ? 0.5 : -0.5, secs, each: (dt) => g.tick(dt, f.breathingIn, stroke: f.stroke));
        }
        return (g.score, g.cleanBreaths);
      }

      final (slow, long) = fly(5);
      final (quick, none) = fly(1.5);
      expect(long, greaterThanOrEqualTo(6));
      expect(none, 0);
      expect(slow, greaterThan(quick + 100));
    });

    test('Star Drift: slow breathing along the way picks up nearly every light, for four minutes', () {
      for (var seed = 1; seed <= 6; seed++) {
        final f = FineFollower(), g = StarDrift(seed: seed);
        final lights = <Object>{};
        var taken = 0, turns = 0, up = true, reading = 0.0;
        for (var i = 0; i < 60 * 240 && !g.over; i++) {
          // someone watching the lights ahead: in or out towards where the way
          // goes next, and resting when they are there
          final want = g.wayAt(g.time + 0.35), off = want - g.height;
          final still = off.abs() < 0.035;
          if (!still && (off > 0) != up) {
            up = off > 0;
            turns++;
          }
          if (i * frame >= reading) {
            reading += 0.04;
            f.air(AirNow(still ? 0 : (up ? 0.45 : -0.45), up ? 1 : -1, going: !still));
          }
          f.tick(frame);
          taken += g.tick(frame, f.breathingIn, stroke: f.stroke).where((e) => e == FlightEvent.light).length;
          lights.addAll(g.lights.where((l) => l.at < g.time));
        }
        expect(g.over, isFalse);
        expect(taken / lights.length, greaterThan(0.9), reason: 'seed $seed: $taken of ${lights.length}');
        expect(turns / 2 / 4, lessThan(7.5), reason: 'breaths a minute');
      }
    });
  });

  group('boxes, all four sides the wearer\'s own', () {
    BoxDrawing draw(List<(double, double)> halves, {double side = 4}) {
      final f = FineFollower(), d = BoxDrawing(side: side);
      void go(double dt) => d.tick(dt, f.breathingIn, air: f.fine ? f.flow : null, stillFor: f.stillFor, going: f.going);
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
      void go(double dt) => d.tick(dt, f.breathingIn, air: f.fine ? f.flow : null, stillFor: f.stillFor, going: f.going);
      blow(f, -0.4, 1, each: go);
      blow(f, 0.5, 0.6, each: go);
      final at = d.pen!.$2;
      blow(f, 0, 0.6, way: 1, each: go);
      expect((d.pen!.$2 - at).distance, lessThan(0.03));
      expect(draw([(0.7, 4), (0.7, 4)]).done, isEmpty);
    });
    test('the circle leads and never runs away, however slow, quick, weak or strong the breath', () {
      for (final secs in [2.5, 4.0, 5.5, 7.0]) {
        for (final strong in [0.15, 0.4, 0.9]) {
          final f = FineFollower(), d = BoxDrawing();
          var far = 0.0;
          void go(double dt) {
            d.tick(dt, f.breathingIn, air: f.fine ? f.flow : null, stillFor: f.stillFor, going: f.going);
            if (d.guide case final g?) far = math.max(far, (g - d.pen!.$2).distance);
          }

          blow(f, -strong, 1, each: go);
          for (var i = 0; i < 6; i++) {
            blow(f, i.isEven ? strong : -strong, secs, each: go);
            blow(f, 0, 4, way: i.isEven ? 1 : -1, each: go);
          }
          blow(f, strong, 0.6, each: go);
          expect(far, lessThan(0.16), reason: '$secs s at $strong');
          expect(d.done, hasLength(3), reason: '$secs s at $strong');
          // a full side's breath gets there, soft or strong
          if (secs >= 4) expect(d.done.last.rise, greaterThan(0.9), reason: '$secs s at $strong');
          if (secs == 4) expect(d.done.last.square, greaterThan(90), reason: 'at $strong');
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
    expect(strong.inFor, greaterThan(soft.inFor * 1.8));
    expect(strong.long, closeTo(soft.long, 0.2));
    expect(strong.long, closeTo(3, 0.3));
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
      f.air(AirNow(e.flow, e.way, clear: e.clear, usualIn: e.usualIn, usualOut: e.usualOut));
      final dt = last == null ? 0.04 : t - last;
      last = t;
      for (var k = 0; k < (dt * 60).round(); k++) {
        f.tick(frame);
        time += frame;
        if (f.stroke != null) g.steer(frame, f.breathingIn, 1 / 2.4, 1 / 2.8, f.stroke);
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

  test('real box breathing (28 Dec 2026, three rounds): every side drawn, three good boxes', () {
    final e = FineBreath(), f = FineFollower(), d = BoxDrawing();
    var part = '';
    double? last;
    final sides = <int>[];
    var far = 0.0;
    for (final l in File('test/fixtures/raw_cued.txt').readAsLinesSync()) {
      if (l.startsWith('#')) {
        if (part == 'usual') e.use(e.profile); // tuned, as the Fine control page does
        part = l.substring(1);
        continue;
      }
      final p = l.split(','), t = int.parse(p[0]) / 1000;
      e.add(t, int.parse(p[1]) / 100);
      f.air(AirNow(e.flow, e.way, clear: e.clear, going: e.going, usualIn: e.usualIn, usualOut: e.usualOut));
      final n = last == null ? 2 : ((t - last) * 60).round();
      last = t;
      for (var i = 0; i < n; i++) {
        f.tick(frame);
        if (part != 'box' && part != 'end') continue;
        d.tick(frame, f.breathingIn, air: f.fine ? f.flow : null, stillFor: f.stillFor, going: f.going);
        if (d.guide case final g?) far = math.max(far, (g - d.pen!.$2).distance);
        if (d.part case final s? when sides.isEmpty || sides.last != s) sides.add(s);
      }
    }
    expect(sides.take(12), [0, 1, 2, 3, 0, 1, 2, 3, 0, 1, 2, 3]);
    expect(d.done, hasLength(3));
    expect(d.done.map((b) => b.square), everyElement(greaterThan(78)));
    expect(far, lessThan(0.16), reason: 'the circle stays with the pen');
  });
}
