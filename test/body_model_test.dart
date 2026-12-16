import 'dart:io';
import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:mindart_flutter/models/body_model.dart';

void main() {
  for (final who in ['woman', 'man']) {
    final body = BodyModel.fromJson(File('assets/innerlands/figures/$who/body.json').readAsStringSync());

    test('$who: the body stands in the middle of the frame', () {
      final mid = body.project(const Vec3(0, 0, 0.9), 0);
      expect(mid.at.dx, closeTo(body.width / 2, 1));
      expect(mid.at.dy, inInclusiveRange(0, body.height));
      // the soles near the bottom, the crown near the top
      final feet = body.project(const Vec3(0, 0, 0), 0).at.dy;
      expect(feet, greaterThan(body.height * 0.8));
    });

    test('$who: a spot pressed on the body is found inside it, under the finger, at any turn', () {
      var found = 0;
      for (final turn in [0.0, 0.7, math.pi / 2, 2.5, math.pi, 4.4]) {
        for (final at in const [Offset(300, 380), Offset(300, 520), Offset(300, 700), Offset(300, 180)]) {
          final p = body.inside(at, turn);
          if (p == null) continue;
          found++;
          // seen from the same turn it is exactly under the finger
          final back = body.project(p, turn).at;
          expect((back - at).distance, lessThan(0.5), reason: '$turn $at');
          // and it is inside the body (trunk, or an arm at the side), not out in front
          expect(math.sqrt(p.x * p.x + p.y * p.y), lessThan(0.5), reason: '$p');
          expect(p.z, inInclusiveRange(0, 1.8));
        }
      }
      expect(found, greaterThan(18)); // the trunk and head are hit from every side
    });

    test('$who: the sphere starts on the skin under the finger, in front of the middle', () {
      for (final turn in [0.0, 1.2, math.pi, 4.0]) {
        const at = Offset(300, 380);
        final skin = body.surface(at, turn);
        final mid = body.inside(at, turn);
        if (skin == null) continue;
        expect((body.project(skin, turn).at - at).distance, lessThan(0.5));
        // nearer the camera than the middle of the body there
        expect(body.project(skin, turn).back, lessThan(body.project(mid!, turn).back));
      }
      expect(body.surface(const Offset(20, 550), 0), isNull);
    });

    test('$who: the sphere sits a quarter of the way into the body under the finger', () {
      const at = Offset(300, 380);
      final skin = body.surface(at, 0)!;
      final quarter = body.inside(at, 0, depth: 0.25)!;
      final mid = body.inside(at, 0)!;
      expect((body.project(quarter, 0).at - at).distance, lessThan(0.5));
      // between the skin and the middle, a quarter of the way to the back
      final toMid = (mid - skin).dot(mid - skin);
      expect((quarter - skin).dot(quarter - skin), closeTo(toMid / 4, toMid / 4 * 0.02));
    });

    test('$who: off the body there is nothing', () {
      expect(body.inside(const Offset(20, 550), 0), isNull);
      expect(body.inside(const Offset(300, 15), 0), isNull);
    });

    test('$who: a point inside turns with the body (front, side, behind)', () {
      // a point in the arm, found from the side, away from the turning axis
      final p = body.inside(const Offset(300, 520), math.pi / 2)!;
      final r = math.sqrt(p.x * p.x + p.y * p.y);
      expect(r, greaterThan(0.2));
      // facing the camera at one turn, on the far side half a turn later
      final near = body.project(p, math.atan2(p.x, p.y) + math.pi); // turned toward the camera
      final far = body.project(p, math.atan2(p.x, p.y));
      expect(near.back, lessThan(-0.5));
      expect(far.back, greaterThan(0.5));
      expect(near.scale, greaterThan(far.scale)); // nearer looks bigger
      // a point in the middle of the chest stays in the middle
      final c = body.inside(const Offset(300, 380), 0)!;
      expect(body.project(c, 1.3).back.abs(), lessThan(0.3));
    });
  }

  for (final who in ['woman', 'man']) {
    test('$who: the body divides into head, torso, arms and legs', () {
      final body = BodyModel.fromJson(File('assets/innerlands/figures/$who/body.json').readAsStringSync());
      final t = body.top;
      final counts = <String, int>{};
      for (final p in body.vertexParts) {
        counts[p] = (counts[p] ?? 0) + 1;
      }
      expect(counts.keys.toSet(), {'head', 'torso', 'armL', 'armR', 'legL', 'legR'}, reason: '$counts');
      expect(body.partAt(Vec3(0, 0, 0.6 * t)), 'torso');
      expect(body.partAt(Vec3(0, 0, 0.72 * t)), 'torso');
      expect(body.partAt(Vec3(0, 0, 0.95 * t)), 'head');
      // the hands, hanging at about 0.47 of the height, 0.39 m out
      expect(body.partAt(Vec3(0.39, -0.03, 0.47 * t)), 'armR');
      expect(body.partAt(Vec3(-0.39, -0.03, 0.47 * t)), 'armL');
      // a knee on each side
      final knee = who == 'man' ? 0.17 : 0.12;
      expect(body.partAt(Vec3(knee, 0, 0.28 * t)), 'legR');
      expect(body.partAt(Vec3(-knee, 0, 0.28 * t)), 'legL');
      // the torso's sides and shoulders stay torso, not arm
      for (final h in [0.55, 0.65, 0.75]) {
        expect(body.partAt(Vec3(0.1, 0, h * t)), 'torso', reason: 'side at $h');
        expect(body.partAt(Vec3(-0.1, 0, h * t)), 'torso', reason: 'side at $h');
      }
      // both arms alike
      expect((counts['armL']! - counts['armR']!).abs(), lessThan(12), reason: '$counts');
    });
  }

  test('distances over the body: from a thigh, up into the hip, not across to the other leg', () {
    for (final who in ['woman', 'man']) {
      final body = BodyModel.fromJson(File('assets/innerlands/figures/$who/body.json').readAsStringSync());
      final top = body.top;
      // the front of the left thigh, a little above the knee
      final thigh = Vec3(-0.09, -0.04, 0.35 * top);
      final d = body.surfaceDistances(thigh);
      double nearest(Vec3 p) {
        var best = 0, bd = double.infinity;
        for (var i = 0; i < body.vertices.length; i++) {
          final q = body.vertices[i] - p;
          if (q.dot(q) < bd) {
            bd = q.dot(q);
            best = i;
          }
        }
        return d[best];
      }

      // the other thigh, straight across the gap (~0.2 m away), is reached
      // only by going up and round through the crotch: much further
      final other = nearest(Vec3(0.09, -0.04, 0.35 * top));
      expect(other, greaterThan(0.3), reason: who);
      // the same leg, the same distance down: about as far as it looks
      expect(nearest(Vec3(-0.09, -0.04, 0.23 * top)), lessThan(0.3), reason: who);
    }
  });
}
