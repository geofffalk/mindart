// Forgiving fills: a shape whose line doesn't quite meet fills as if it did;
// everything else fills as before.
import 'dart:collection';
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:mindart_flutter/utils/gap_fill.dart';

const w = 240, h = 240;

class _Page {
  final line = List.filled(w * h, false);

  /// An arc of a circle, leaving [gap] pixels open at the right.
  void ring(double cx, double cy, double r, {double gap = 0, double thick = 3}) {
    for (var y = 0; y < h; y++) {
      for (var x = 0; x < w; x++) {
        final dx = x - cx, dy = y - cy;
        final d = math.sqrt(dx * dx + dy * dy);
        if ((d - r).abs() > thick / 2) continue;
        if (gap > 0 && dx > 0 && dy.abs() < gap / 2) continue;
        line[y * w + x] = true;
      }
    }
  }

  void wall(int x0, int y0, int x1, int y1) {
    for (var y = y0; y <= y1; y++) {
      for (var x = x0; x <= x1; x++) {
        line[y * w + x] = true;
      }
    }
  }

  List<bool> flood(int x, int y) {
    final seen = List.filled(w * h, false), q = Queue<int>()..add(y * w + x);
    while (q.isNotEmpty) {
      final i = q.removeFirst();
      if (seen[i] || line[i]) continue;
      seen[i] = true;
      if (i % w > 0) q.add(i - 1);
      if (i % w < w - 1) q.add(i + 1);
      if (i >= w) q.add(i - w);
      if (i < w * h - w) q.add(i + w);
    }
    return seen;
  }

  List<bool>? close(int x, int y) => closeGaps(flood(x, y), w, h, y * w + x, reach: 22);
}

int _count(List<bool> l) => l.where((v) => v).length;

void main() {
  final inside = math.pi * 58.5 * 58.5;
  for (final gap in [3.0, 10.0, 24.0, 38.0]) {
    test('a circle left open by $gap px fills inside only, right up to its line', () {
      final p = _Page()..ring(120, 120, 60, gap: gap);
      expect(p.flood(120, 120)[0], isTrue, reason: 'it leaks');
      for (final tap in [(120, 120), (80, 120), (120, 170)]) {
        final got = p.close(tap.$1, tap.$2)!;
        expect(got[0], isFalse);
        expect(_count(got), closeTo(inside, inside * 0.06), reason: 'tapped at $tap');
        expect(got[(120 - 57) * w + 120], isTrue, reason: 'up to the line');
      }
    });
  }

  test('a closed circle, and the paper round an open one, fill as before', () {
    expect((_Page()..ring(120, 120, 60)).close(120, 120), isNull);
    expect((_Page()..ring(120, 120, 60, gap: 10)).close(10, 10), isNull);
    expect(_Page().close(50, 50), isNull);
  });

  test('a big image (zoomed in): the same, and quickly', () {
    // the circle four times the size
    const k = 6, bw = w * k, bh = h * k;
    final p = _Page()..ring(120, 120, 60, gap: 10);
    final small = p.flood(120, 120);
    final big = [for (var y = 0; y < bh; y++) for (var x = 0; x < bw; x++) small[(y ~/ k) * w + x ~/ k]];
    final time = Stopwatch()..start();
    final got = closeGaps(big, bw, bh, (120 * bw + 120) * k, reach: 22.0 * k)!;
    expect(_count(got) / (k * k), closeTo(inside, inside * 0.06));
    expect(closeGaps(big, bw, bh, (10 * bw + 10) * k, reach: 22.0 * k), isNull);
    expect(time.elapsedMilliseconds, lessThan(3000));
  });

  test('a wide opening is an opening', () {
    expect((_Page()..ring(120, 120, 60, gap: 80)).close(120, 120), isNull);
  });

  test('a corner that does not quite meet', () {
    final p = _Page()
      ..wall(60, 60, 180, 62)
      ..wall(60, 60, 62, 180)
      ..wall(178, 60, 180, 165) // stops short of the foot
      ..wall(60, 178, 170, 180);
    final got = p.close(120, 120)!;
    expect(_count(got), closeTo(115 * 115, 700));
  });

  test('inside another shape: a hair gap is closed, a passage is not', () {
    final hair = _Page()
      ..ring(120, 120, 110)
      ..ring(120, 120, 40, gap: 4);
    expect(_count(hair.close(120, 120)!), closeTo(math.pi * 38.5 * 38.5, 300));
    final passage = _Page()
      ..ring(120, 120, 110)
      ..ring(120, 120, 40, gap: 16);
    expect(passage.close(120, 120), isNull);
  });

  test('a line right across with a small break in it divides the paper; a wide break does not', () {
    final p = _Page()
      ..wall(0, 120, 100, 122)
      ..wall(112, 120, 239, 122);
    final got = p.close(50, 200)!;
    expect(got[230 * w + 200], isTrue);
    expect(got[20 * w + 200], isFalse);
    final wide = _Page()
      ..wall(0, 120, 100, 122)
      ..wall(130, 120, 239, 122);
    expect(wide.close(50, 200), isNull);
  });

  test('the paper round something drawn close to its edges fills whole', () {
    final p = _Page()..ring(120, 120, 105);
    expect(p.close(5, 5), isNull);
  });
}
