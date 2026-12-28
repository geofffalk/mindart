// Barely a Breeze: soft, long breaths leave it lying; puffs stir it; holding and quick little breaths earn nothing.
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:glasses_kit/glasses_kit.dart' show FineBreath;
import 'package:mindart_flutter/games/breeze.dart';

const f = 1 / 60;

class Player {
  final Breeze b;
  final events = <BreezeEvent>[];
  Player(BreezeThing t) : b = Breeze(t) {
    for (var i = 0; i < 4; i++) {
      breathe(1, 2.5, 3);
    }
    expect(b.part, BreezePart.playing);
  }

  /// In for [a] and out for [c] seconds, peaking at [hard] of the usual.
  void breathe(double hard, double a, double c, {double hold = 0}) {
    for (final (way, secs) in [(true, a), (false, c)]) {
      for (var t = 0.0; t < secs; t += f) {
        final rate = 5 * hard * math.sin(math.pi * t / secs);
        events.addAll(b.tick(f, way, rate: rate, moving: true));
      }
    }
    for (var t = 0.0; t < hold; t += f) {
      events.addAll(b.tick(f, false, rate: 0, moving: false));
    }
  }
}

void main() {
  for (final t in BreezeThing.values) {
    test('${t.title}: soft and long lies still, all the way through', () {
      final p = Player(t);
      while (p.b.part != BreezePart.over) {
        p.breathe(0.7, 4, 5);
        expect(p.b.gust, 0);
      }
      // (all but the last ordinary one, taken before it was known)
      expect(p.b.calm, greaterThanOrEqualTo(p.b.breaths - 1));
      expect(p.b.spin.abs() + p.b.lift + p.b.drift.abs(), lessThan(0.05));
      expect(p.b.seedsOn, greaterThan(Breeze.seedCount - 6));
      expect(p.b.score, greaterThan(200));
    });
  }

  test('a puff stirs each of them; then it settles', () {
    final mill = Player(BreezeThing.windmill)..breathe(1.6, 1.5, 1.5);
    expect(mill.b.spin.abs(), greaterThan(1));
    mill.breathe(0.6, 4, 5);
    expect(mill.events.last, BreezeEvent.stirred);
    mill.breathe(0.6, 4, 5);
    expect(mill.b.spin.abs(), lessThan(0.2));

    final feather = Player(BreezeThing.feather);
    var most = 0.0;
    feather.breathe(1.6, 1.5, 0.8);
    most = feather.b.lift;
    expect(most, greaterThan(0.15));
    feather.breathe(0.6, 4, 5);
    feather.breathe(0.6, 4, 5);
    expect(feather.b.lift, lessThan(0.05));

    final seeds = Player(BreezeThing.dandelion)..breathe(1.6, 1.5, 1.5);
    final left = seeds.b.seedsOn;
    expect(left, lessThan(Breeze.seedCount - 4));
    seeds.breathe(0.6, 4, 5);
    seeds.breathe(0.6, 4, 5);
    expect(seeds.b.seedsOn, greaterThan(left), reason: 'calm breaths bring them back');
  });

  test('ordinary breathing is nearly soft enough for the windmill, not for the dandelion', () {
    final mill = Player(BreezeThing.windmill)..breathe(0.98, 2.5, 3);
    expect(mill.b.calm, 1);
    final seeds = Player(BreezeThing.dandelion)..breathe(0.98, 2.5, 3);
    expect(seeds.b.calm, 0);
  });

  test('holding the breath, and quick little breaths, earn nothing', () {
    final hold = Player(BreezeThing.feather)..breathe(0.6, 1, 1, hold: 30);
    expect(hold.b.holding, isTrue);
    expect(hold.b.score, 0);
    final quick = Player(BreezeThing.feather);
    for (var i = 0; i < 20; i++) {
      quick.breathe(0.5, 1, 1.2);
    }
    expect(quick.b.score, 0);
  });

  test('longer soft breaths earn more', () {
    int of(double a, double c) {
      final p = Player(BreezeThing.feather);
      while (p.b.part != BreezePart.over) {
        p.breathe(0.7, a, c);
      }
      return p.b.score;
    }

    expect(of(4, 7), greaterThan(of(2.6, 3)));
  });

  test('a real wearer (28 Dec 2026), usual then gentle then strong: the gentle ones pass, the strong ones do not', () {
    final e = FineBreath();
    var part = '';
    double? last;
    final got = <String, List<BreezeEvent>>{};
    final b = Breeze(BreezeThing.feather);
    for (final l in File('test/fixtures/raw_cued.txt').readAsLinesSync()) {
      if (l.startsWith('#')) {
        part = l.substring(1);
        continue;
      }
      final p = l.split(','), t = int.parse(p[0]) / 1000;
      e.add(t, int.parse(p[1]) / 100);
      final n = last == null ? 2 : ((t - last) * 60).round();
      last = t;
      for (var i = 0; i < n; i++) {
        final events = b.tick(f, e.way == 0 ? null : e.way > 0, rate: e.rate.abs(), moving: e.flow != 0 || e.going);
        (got[part] ??= []).addAll(events);
      }
    }
    int calm(String k) => got[k]!.where((x) => x == BreezeEvent.calm).length;
    int stirred(String k) => got[k]!.where((x) => x == BreezeEvent.stirred).length;
    expect(calm('gentle'), greaterThanOrEqualTo(4));
    expect(stirred('gentle'), lessThanOrEqualTo(1));
    expect(calm('strong'), 0);
    expect(stirred('strong'), greaterThanOrEqualTo(3));
  });
}
