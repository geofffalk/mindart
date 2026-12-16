import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';

/// How far each point of the flat figure is from a starting point,
/// travelling only inside the body (so a wash spreads outwards evenly
/// through it: from the chest into an arm, but never across the gap to the
/// other leg or from the side to the arm beside it). Worked out on the route
/// map's grid (its alpha = the body) and handed to the shader as an image:
/// red = distance / [maxDistance] grid pixels (1 = as far or further, or
/// outside the body).
class GeodesicField {
  final Uint8List inside; // 1 = body, per grid pixel
  final int width, height;
  GeodesicField(this.inside, this.width, this.height);

  static const maxDistance = 220.0;

  /// From the route map's pixels (RGBA): its alpha marks the body.
  static GeodesicField fromRgba(ByteData rgba, int width, int height) {
    final inside = Uint8List(width * height);
    for (var i = 0; i < inside.length; i++) {
      inside[i] = rgba.getUint8(i * 4 + 3) > 110 ? 1 : 0;
    }
    return GeodesicField(inside, width, height);
  }

  bool contains(double gx, double gy) {
    final x = gx.round(), y = gy.round();
    return x >= 0 && y >= 0 && x < width && y < height && inside[y * width + x] == 1;
  }

  /// The distances from grid point ([gx], [gy]), as an image.
  Future<ui.Image> from(double gx, double gy) async {
    final px = await compute(_distances, (inside, width, height, gx, gy));
    final done = Completer<ui.Image>();
    ui.decodeImageFromPixels(px, width, height, ui.PixelFormat.rgba8888, done.complete);
    return done.future;
  }
}

/// Dijkstra over the body's pixels (8 neighbours), to RGBA bytes.
Uint8List _distances((Uint8List, int, int, double, double) args) {
  final (inside, w, h, sx, sy) = args;
  final n = w * h;
  final dist = Float64List(n)..fillRange(0, n, double.infinity);
  // the nearest body pixel to the start
  var start = -1;
  var best = double.infinity;
  final cx = sx.round().clamp(0, w - 1), cy = sy.round().clamp(0, h - 1);
  for (var r = 0; r < 12 && start < 0; r++) {
    for (var y = math.max(0, cy - r); y <= math.min(h - 1, cy + r); y++) {
      for (var x = math.max(0, cx - r); x <= math.min(w - 1, cx + r); x++) {
        final i = y * w + x;
        if (inside[i] == 0) continue;
        final d = (x - sx) * (x - sx) + (y - sy) * (y - sy);
        if (d < best) {
          best = d;
          start = i;
        }
      }
    }
  }
  final out = Uint8List(n * 4);
  for (var i = 0; i < n; i++) {
    out[i * 4] = 255;
    out[i * 4 + 3] = 255;
  }
  if (start < 0) return out;
  // a binary heap of (distance, pixel)
  var heapD = Float64List(1024), heapI = Int32List(1024);
  var size = 0;
  void push(double d, int i) {
    if (size == heapD.length) {
      heapD = Float64List(size * 2)..setRange(0, size, heapD);
      heapI = Int32List(size * 2)..setRange(0, size, heapI);
    }
    var k = size++;
    while (k > 0) {
      final p = (k - 1) >> 1;
      if (heapD[p] <= d) break;
      heapD[k] = heapD[p];
      heapI[k] = heapI[p];
      k = p;
    }
    heapD[k] = d;
    heapI[k] = i;
  }

  (double, int) pop() {
    final d = heapD[0], i = heapI[0];
    final ld = heapD[--size], li = heapI[size];
    var k = 0;
    while (true) {
      var c = 2 * k + 1;
      if (c >= size) break;
      if (c + 1 < size && heapD[c + 1] < heapD[c]) c++;
      if (heapD[c] >= ld) break;
      heapD[k] = heapD[c];
      heapI[k] = heapI[c];
      k = c;
    }
    heapD[k] = ld;
    heapI[k] = li;
    return (d, i);
  }

  const diag = 1.41421356;
  dist[start] = 0;
  push(0, start);
  final limit = GeodesicField.maxDistance;
  while (size > 0) {
    final (d, i) = pop();
    if (d > dist[i] || d > limit) continue;
    final x = i % w, y = i ~/ w;
    for (var dy = -1; dy <= 1; dy++) {
      final yy = y + dy;
      if (yy < 0 || yy >= h) continue;
      for (var dx = -1; dx <= 1; dx++) {
        if (dx == 0 && dy == 0) continue;
        final xx = x + dx;
        if (xx < 0 || xx >= w) continue;
        final j = yy * w + xx;
        if (inside[j] == 0) continue;
        final nd = d + (dx != 0 && dy != 0 ? diag : 1.0);
        if (nd < dist[j]) {
          dist[j] = nd;
          push(nd, j);
        }
      }
    }
  }
  for (var i = 0; i < n; i++) {
    final d = dist[i];
    out[i * 4] = d.isFinite ? (math.min(1.0, d / limit) * 255).round() : 255;
  }
  return out;
}
