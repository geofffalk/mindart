// A body scan's light goes up through the body from one part to the next, never out of one and into another.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mindart_flutter/widgets/glass_figure.dart';
import 'package:mindart_flutter/widgets/mist_travel.dart';

import 'support/player_harness.dart';

void main() {
  final areas = (jsonDecode(File('assets/meditations/areas.json').readAsStringSync())['areas'] as Map).cast<String, dynamic>();
  (double, double) of(String n) => ((areas[n]['route'][0] as num).toDouble(), (areas[n]['route'][1] as num).toDouble());
  const order = ['feetlegs', 'hips', 'tummy', 'chestarms', 'neckjaw', 'facehead'];

  /// How strongly the mist is at [r] on the route.
  double mist(List<((double, double), double)> windows, double r) {
    var m = 0.0;
    for (final ((lo, hi), k) in windows) {
      if (r >= lo && r <= hi && k > m) m = k;
    }
    return m;
  }

  for (var i = 0; i + 1 < order.length; i++) {
    test('${order[i]} to ${order[i + 1]}: always some mist, moving on up, smoothly, and back down the same way', () {
      final from = of(order[i]), to = of(order[i + 1]);
      expect(MistTravel.at(from, to, 0), [(from, 1.0)]);
      expect(MistTravel.at(from, to, 1), [(to, 1.0)]);
      var was = MistTravel.at(from, to, 0);
      for (var t = 0.01; t <= 1.0001; t += 0.01) {
        final now = MistTravel.at(from, to, t.clamp(0.0, 1.0));
        expect([for (final r in [for (var r = 0.0; r < 1.17; r += 0.005) r]) mist(now, r)].reduce((a, b) => a > b ? a : b), greaterThan(0.55),
            reason: 'never gone, at $t');
        // no part of the body more than a little way off lights or goes dark at once
        for (final ((lo, hi), k) in now) {
          final near = was.where((w) => (w.$1.$1 - lo).abs() < 0.03 && (w.$1.$2 - hi).abs() < 0.03);
          expect(near.isNotEmpty || k < 0.2, isTrue, reason: 'no jump at $t: $was to $now');
        }
        was = now;
        final back = MistTravel.at(to, from, 1 - t.clamp(0.0, 1.0));
        expect(back, hasLength(now.length));
        for (final (n, ((lo, hi), k)) in now.indexed) {
          expect([back[n].$1.$1 - lo, back[n].$1.$2 - hi, back[n].$2 - k].every((d) => d.abs() < 1e-9), isTrue);
        }
      }
      // the front arrives before the rest has left
      expect(mist(MistTravel.at(from, to, 0.6), to.$1 + 0.01), greaterThan(0.5));
    });
  }

  test('chest to neck: up the chest and back up the arms, by way of the shoulders', () {
    final from = of('chestarms'), to = of('neckjaw');
    final half = MistTravel.at(from, to, 0.5);
    expect(mist(half, 0.97), greaterThan(0.9), reason: 'the neck is lit already');
    expect(mist(half, 0.55), greaterThan(0.5), reason: 'at the shoulders');
    expect(mist(half, 0.78), 0, reason: 'gone from the hands');
    expect(mist(half, 0.45), 0, reason: 'and from the ribs');
  });

  test('where the areas are: the lower belly below the navel, the tummy round it, the chest from the ribs', () {
    // (the figures' own: route to height, both bodies; the navel is at 0.395)
    const navel = 0.395, soft = 0.03;
    expect(of('hips').$2 + soft, lessThan(navel));
    final (lo, hi) = of('tummy');
    expect((lo + hi) / 2, closeTo(navel, 0.015));
    expect(hi + soft, lessThan(0.46), reason: 'below the chest');
    for (var i = 0; i + 1 < 4; i++) {
      expect(of(order[i + 1]).$1 - of(order[i]).$2, inInclusiveRange(0, 0.021), reason: '${order[i]} meets ${order[i + 1]}');
    }
  });

  testWidgets('the glass body: the mist travels there; without it, it fades as before', (tester) async {
    serveProjectAssets(tester);
    Widget body((double, double) band, bool travels) => MaterialApp(
        home: Center(child: GlassFigure(folder: 'assets/innerlands/figures/man', band: band, fill: 1, travels: travels, sitting: 'x')));
    for (final travels in [true, false]) {
      await tester.pumpWidget(body(of('hips'), travels));
      await tester.pump(const Duration(seconds: 5));
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pumpWidget(body(of('tummy'), travels));
      await tester.pump(const Duration(milliseconds: 1800));
      final d = tester.state(find.byType(GlassFigure)) as dynamic;
      final on = d.debugOnWay as (double, double)?;
      if (travels) {
        expect(on!.$1, inInclusiveRange(of('hips').$1, of('tummy').$1));
        expect(on.$2, inExclusiveRange(of('hips').$2, of('tummy').$2));
        await tester.pump(const Duration(seconds: 5));
        await tester.pump(const Duration(milliseconds: 50));
      }
      expect(d.debugOnWay, isNull);
      await tester.pumpWidget(const SizedBox());
    }
  });
}

Matcher inExclusiveRange(num a, num b) => allOf(greaterThan(a), lessThan(b));
