import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

/// Smudging: the finger picks up the paint under it and drags it along,
/// blending it into what it passes over (as a finger through wet paint).
///
/// Works on a picture of the layer being smudged ([px], premultiplied
/// RGBA, 0..1), covering [frame] (drawing coordinates) at [scale] pixels
/// per unit. Each dab mixes the paint it carries into the picture and picks
/// a little of the picture up in turn. What it changed is handed back as a
/// patch: the new pixels, and a "cut" marking where they replace the old.
class Smudge {
  final int w, h;
  final Float32List px;
  final Uint8List _touched;
  final ui.Rect frame;
  final double scale;

  /// How much of the carried paint goes down at each dab, and how much of
  /// the picture the finger picks up.
  static const strength = 0.55, pickup = 0.18;

  int _x0 = 1 << 30, _y0 = 1 << 30, _x1 = -1, _y1 = -1;
  Float32List? _carry;
  int _carryR = 0;
  ui.Offset? _last;

  Smudge(this.w, this.h, this.px, this.frame, this.scale) : _touched = Uint8List(w * h);

  /// From a premultiplied RGBA picture (as `toByteData(rawRgba)` gives).
  factory Smudge.fromRgba(Uint8List rgba, int w, int h, ui.Rect frame, double scale) {
    final f = Float32List(w * h * 4);
    for (var i = 0; i < f.length; i++) {
      f[i] = rgba[i] / 255.0;
    }
    return Smudge(w, h, f, frame, scale);
  }

  bool get touched => _x1 >= 0;

  /// The finger at [p] (drawing coordinates), [radius] units wide: dabs
  /// all along the way from where it last was.
  void to(ui.Offset p, double radius) {
    final q = (p - frame.topLeft) * scale;
    final r = math.max(2, (radius * scale).round());
    final last = _last;
    _last = q;
    if (last == null) {
      _pick(q.dx.round(), q.dy.round(), r);
      return;
    }
    final d = (q - last).distance;
    final step = math.max(1.0, r * 0.25);
    final n = (d / step).ceil();
    for (var i = 1; i <= n; i++) {
      final c = ui.Offset.lerp(last, q, i / n)!;
      _dab(c.dx.round(), c.dy.round(), r);
    }
  }

  /// The paint under the finger as it first touches: what it carries.
  void _pick(int cx, int cy, int r) {
    final side = 2 * r + 1;
    final carry = Float32List(side * side * 4);
    for (var dy = -r; dy <= r; dy++) {
      final y = cy + dy;
      for (var dx = -r; dx <= r; dx++) {
        final x = cx + dx;
        final k = ((dy + r) * side + (dx + r)) * 4;
        if (x < 0 || y < 0 || x >= w || y >= h) continue;
        final i = (y * w + x) * 4;
        for (var c = 0; c < 4; c++) {
          carry[k + c] = px[i + c];
        }
      }
    }
    _carry = carry;
    _carryR = r;
  }

  void _dab(int cx, int cy, int r) {
    final carry = _carry;
    if (carry == null || r != _carryR) {
      _pick(cx, cy, r);
      return;
    }
    final side = 2 * r + 1;
    final r2 = (r * r).toDouble();
    for (var dy = -r; dy <= r; dy++) {
      final y = cy + dy;
      if (y < 0 || y >= h) continue;
      for (var dx = -r; dx <= r; dx++) {
        final x = cx + dx;
        if (x < 0 || x >= w) continue;
        final d2 = (dx * dx + dy * dy).toDouble();
        if (d2 > r2) continue;
        // soft round tip: strongest in the middle
        final fall = 1 - math.sqrt(d2 / r2);
        final f = fall * fall;
        final put = strength * f, take = pickup * f;
        final i = (y * w + x) * 4;
        final k = ((dy + r) * side + (dx + r)) * 4;
        for (var c = 0; c < 4; c++) {
          final under = px[i + c];
          final held = carry[k + c];
          px[i + c] = under + (held - under) * put;
          carry[k + c] = held + (under - held) * take;
        }
        if (put > 0.002) {
          _touched[y * w + x] = 1;
          if (x < _x0) _x0 = x;
          if (y < _y0) _y0 = y;
          if (x > _x1) _x1 = x;
          if (y > _y1) _y1 = y;
        }
      }
    }
  }

  /// What changed: the new pixels and the cut (white where they replace
  /// the old), both premultiplied RGBA over [rect] (drawing coordinates).
  ({Uint8List patch, Uint8List cut, int width, int height, ui.Rect rect})? result() {
    if (!touched) return null;
    final rw = _x1 - _x0 + 1, rh = _y1 - _y0 + 1;
    final patch = Uint8List(rw * rh * 4), cut = Uint8List(rw * rh * 4);
    for (var y = 0; y < rh; y++) {
      for (var x = 0; x < rw; x++) {
        final s = (y + _y0) * w + (x + _x0);
        if (_touched[s] == 0) continue;
        final o = (y * rw + x) * 4;
        for (var c = 0; c < 4; c++) {
          patch[o + c] = (px[s * 4 + c] * 255).round().clamp(0, 255);
          cut[o + c] = 255;
        }
      }
    }
    final rect = ui.Rect.fromLTWH(frame.left + _x0 / scale, frame.top + _y0 / scale, rw / scale, rh / scale);
    return (patch: patch, cut: cut, width: rw, height: rh, rect: rect);
  }
}

/// A premultiplied RGBA buffer as an image.
Future<ui.Image> imageFromRgba(Uint8List rgba, int w, int h) {
  final done = Completer<ui.Image>();
  ui.decodeImageFromPixels(rgba, w, h, ui.PixelFormat.rgba8888, done.complete);
  return done.future;
}
