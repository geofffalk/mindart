import 'dart:math' as math;
import 'dart:typed_data';

/// Forgiving fills (user, all the apps): a shape whose line doesn't quite
/// meet fills as if it did.
///
/// [region] is what an ordinary flood fill from pixel [tap] found, in an
/// image [w] x [h]. If it leaked out to the image's edge, the smallest gap
/// (up to twice [reach] wide) that explains the leak is taken as closed and
/// the inside alone is returned; the fill then ends across the gap. A leak
/// into another closed area counts only through a very small gap
/// ([smallReach]). A line right across the paper (a horizon) with a break in
/// it, up to twice [crossReach] wide, divides it all the same. Null: nothing to close, fill [region] as it is.
List<bool>? closeGaps(List<bool> region, int w, int h, int tap, {required double reach, double smallReach = 3, double crossReach = 8}) {
  if (tap < 0 || tap >= w * h || !region[tap]) return null;
  // a big image (zoomed in) is looked over small first: mostly there's
  // nothing to close, and that's quickly known
  final f = (math.max(w, h) / 600).ceil();
  if (f == 1) return _close(region, w, h, tap, reach, smallReach, crossReach, 1.5)?.$1;
  final sw = (w / f).ceil(), sh = (h / f).ceil();
  final small = List.filled(sw * sh, true);
  for (var i = 0; i < w * h; i++) {
    if (!region[i]) small[(i ~/ w ~/ f) * sw + (i % w) ~/ f] = false;
  }
  final at = (tap ~/ w ~/ f) * sw + (tap % w) ~/ f;
  if (!small[at]) return null; // (tapped right against a line)
  final found = _close(small, sw, sh, at, reach / f + 1, smallReach / f, crossReach / f, 1.5);
  if (found == null) return null;
  return _close(region, w, h, tap, reach, smallReach, crossReach, math.max(1.5, (found.$2 - 1.5) * f))?.$1;
}

/// The inside, and how wide a gap (half of it) it took; trying from [from].
(List<bool>, double)? _close(List<bool> region, int w, int h, int tap, double reach, double smallReach, double crossReach, double from) {
  final n = w * h;
  var leaks = false, area = 0;
  for (var i = 0; i < n; i++) {
    if (!region[i]) continue;
    area++;
    final x = i % w;
    if (x == 0 || x == w - 1 || i < w || i >= n - w) leaks = true;
  }

  // how far each pixel is from a line (thirds of a pixel; the image's own
  // edge is no line)
  const far = 1 << 29;
  final dist = Int32List(n);
  for (var i = 0; i < n; i++) {
    if (!region[i]) continue;
    var d = far;
    final x = i % w;
    if (x > 0) d = math.min(d, dist[i - 1] + 3);
    if (i >= w) {
      d = math.min(d, dist[i - w] + 3);
      if (x > 0) d = math.min(d, dist[i - w - 1] + 4);
      if (x < w - 1) d = math.min(d, dist[i - w + 1] + 4);
    }
    dist[i] = d;
  }
  for (var i = n - 1; i >= 0; i--) {
    if (!region[i]) continue;
    var d = dist[i];
    final x = i % w;
    if (x < w - 1) d = math.min(d, dist[i + 1] + 3);
    if (i < n - w) {
      d = math.min(d, dist[i + w] + 3);
      if (x < w - 1) d = math.min(d, dist[i + w + 1] + 4);
      if (x > 0) d = math.min(d, dist[i + w - 1] + 4);
    }
    dist[i] = d;
  }

  final queue = Int32List(n);
  final limit = leaks ? reach : math.min(reach, smallReach);
  for (var r = from; r <= limit + 0.01; r = r < limit ? math.min(limit, r * 1.25 + 0.4) : limit + 1) {
    final deep = (r * 3).round();
    // from the tap, the nearest place wider than such a gap
    final seed = _nearest(dist, region, w, h, tap, deep, r * 3, queue);
    if (seed < 0) continue;
    // everything reached from there without squeezing through one
    final mark = Uint8List(n); // 1: inside, 2: beyond the gap
    var head = 0, tail = 0, inside = 0, deepest = 0, out = false;
    mark[seed] = 1;
    queue[tail++] = seed;
    while (head < tail) {
      final i = queue[head++];
      inside++;
      deepest = math.max(deepest, dist[i]);
      final x = i % w;
      if (x == 0 || x == w - 1 || i < w || i >= n - w) {
        out = true;
        if (r > crossReach) break;
      }
      void reachTo(int j) {
        if (mark[j] != 0 || dist[j] <= deep) return;
        mark[j] = 1;
        queue[tail++] = j;
      }

      if (x > 0) reachTo(i - 1);
      if (x < w - 1) reachTo(i + 1);
      if (i >= w) reachTo(i - w);
      if (i < n - w) reachTo(i + w);
    }
    // still leaking, or hardly bigger than the gap itself: no shape
    if (deepest < deep * 1.6) continue;
    if (out) {
      // unless it's one side of a line across the paper: another big part,
      // reaching the edge as well, lies beyond the break
      if (r > crossReach || inside < area * 0.12) continue;
      final seen = Uint8List.fromList(mark);
      final base = tail;
      var across = false;
      for (var e = 0; e < n && !across; e++) {
        final ex = e % w;
        if (ex != 0 && ex != w - 1 && e >= w && e < n - w) continue;
        if (seen[e] != 0 || dist[e] <= deep) continue;
        var a = base, z = base;
        seen[e] = 1;
        queue[z++] = e;
        while (a < z) {
          final i = queue[a++], x = i % w;
          void on(int j) {
            if (seen[j] != 0 || dist[j] <= deep) return;
            seen[j] = 1;
            queue[z++] = j;
          }

          if (x > 0) on(i - 1);
          if (x < w - 1) on(i + 1);
          if (i >= w) on(i - w);
          if (i < n - w) on(i + w);
        }
        across = z - base > area * 0.12;
      }
      if (!across) continue;
    }
    // both sides grow back to the lines, meeting in the middle of the gap
    // ([queue] holds the inside; the rest are the outside)
    for (var i = 0; i < n; i++) {
      if (mark[i] == 0 && dist[i] > deep) {
        mark[i] = 2;
        queue[tail++] = i;
      }
    }
    if (tail == inside) continue; // (all of it: this isn't the gap)
    head = 0;
    while (head < tail) {
      final i = queue[head++], x = i % w;
      void grow(int j) {
        if (mark[j] != 0 || !region[j]) return;
        mark[j] = mark[i];
        queue[tail++] = j;
      }

      if (x > 0) grow(i - 1);
      if (x < w - 1) grow(i + 1);
      if (i >= w) grow(i - w);
      if (i < n - w) grow(i + w);
    }
    final result = [for (var i = 0; i < n; i++) mark[i] == 1];
    if (!result[tap]) continue; // (tapped in the gap itself, or outside)
    if (!leaks) {
      final kept = result.where((v) => v).length;
      if (kept > area * 0.6) continue; // only a nook, not another area
    }
    return (result, r);
  }
  return null;
}

/// The nearest pixel to [from], going round lines, further than [deep] from
/// any (within [steps] pixels); -1: none.
int _nearest(Int32List dist, List<bool> region, int w, int h, int from, int deep, double steps, Int32List queue) {
  if (dist[from] > deep) return from;
  final n = w * h, seen = <int, int>{from: 0};
  var head = 0, tail = 0;
  queue[tail++] = from;
  while (head < tail) {
    final i = queue[head++], x = i % w, at = seen[i]!;
    if (dist[i] > deep) return i;
    if (at >= steps) continue;
    for (final j in [if (x > 0) i - 1, if (x < w - 1) i + 1, if (i >= w) i - w, if (i < n - w) i + w]) {
      if (!region[j] || seen.containsKey(j)) continue;
      seen[j] = at + 1;
      queue[tail++] = j;
    }
  }
  return -1;
}
