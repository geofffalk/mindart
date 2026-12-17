import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

/// A paper's surface: its grain, which also shows through the paint (so
/// watercolour and charcoal look different on each).
enum PaperTexture {
  plain,
  watercolour,
  canvas,
  sketchbook,
  kraft;

  String get displayName => switch (this) {
        PaperTexture.plain => 'Smooth',
        PaperTexture.watercolour => 'Watercolour',
        PaperTexture.canvas => 'Canvas',
        PaperTexture.sketchbook => 'Sketchbook',
        PaperTexture.kraft => 'Kraft',
      };

  /// The colour it comes in when no other is chosen (null: the app's sheet).
  Color? get natural => switch (this) {
        PaperTexture.plain => null,
        PaperTexture.watercolour => const Color(0xFFF7F4EC),
        PaperTexture.canvas => const Color(0xFFEDE6D6),
        PaperTexture.sketchbook => const Color(0xFFF3E9D2),
        PaperTexture.kraft => const Color(0xFFB9926A),
      };

  /// How strongly its grain shows.
  double get strength => switch (this) {
        PaperTexture.plain => 0,
        PaperTexture.watercolour => 0.08,
        PaperTexture.canvas => 0.5,
        PaperTexture.sketchbook => 0.3,
        PaperTexture.kraft => 0.3,
      };
}

/// A paper colour, for any texture.
enum PaperTone {
  white(0xFFF8F6F1, 'White'),
  ivory(0xFFF4EEDD, 'Ivory'),
  cream(0xFFF1E4C4, 'Cream'),
  sand(0xFFE6D6B8, 'Sand'),
  peach(0xFFF3D9C4, 'Peach'),
  rose(0xFFEFD3D2, 'Rose'),
  lavender(0xFFDCD6EA, 'Lavender'),
  sky(0xFFD3E3EE, 'Sky'),
  blueGrey(0xFFCFD8DF, 'Blue-grey'),
  sage(0xFFD8E1CF, 'Sage'),
  mint(0xFFD3EAE0, 'Mint'),
  stone(0xFFD9D4CB, 'Stone'),
  kraft(0xFFB9926A, 'Brown'),
  slate(0xFF8E9AA6, 'Slate'),
  black(0xFF161616, 'Black');

  const PaperTone(this.argb, this.displayName);
  final int argb;
  final String displayName;
  Color get colour => Color(argb);
}

/// The paper a drawing is made on: a texture in a colour. Smooth with no
/// colour is the app's own sheet, as before (nothing drawn, nothing saved).
/// Chosen per drawing.
@immutable
class PaperGround {
  final PaperTexture texture;

  /// Its colour (null: the texture's natural one).
  final PaperTone? tone;

  const PaperGround(this.texture, [this.tone]);

  static const plain = PaperGround(PaperTexture.plain);
  static const watercolour = PaperGround(PaperTexture.watercolour);
  static const kraft = PaperGround(PaperTexture.kraft);

  PaperGround withTexture(PaperTexture t) => PaperGround(t, tone);
  PaperGround withTone(PaperTone? t) => PaperGround(texture, t);

  /// As saved with a drawing: `texture` or `texture:tone`.
  String get name => tone == null ? texture.name : '${texture.name}:${tone!.name}';

  /// From [name]; also reads the papers saved before colours were separate
  /// (`cream`, `black`, `wcRose`...).
  static PaperGround fromName(Object? s) {
    if (s is! String) return plain;
    final parts = s.split(':');
    final t = PaperTexture.values.asNameMap()[parts[0]];
    if (t != null) return PaperGround(t, parts.length > 1 ? PaperTone.values.asNameMap()[parts[1]] : null);
    if (s == 'cream') return const PaperGround(PaperTexture.sketchbook);
    if (s == 'black') return const PaperGround(PaperTexture.plain, PaperTone.black);
    if (s.startsWith('wc') && s.length > 2) {
      final tone = PaperTone.values.asNameMap()[s[2].toLowerCase() + s.substring(3)];
      if (tone != null) return PaperGround(PaperTexture.watercolour, tone);
    }
    return plain;
  }

  String get displayName => tone == null ? texture.displayName : '${texture.displayName}, ${tone!.displayName}';

  /// The paper's colour (null: the app's sheet, unchanged).
  Color? get colour => tone?.colour ?? texture.natural;

  /// How strongly its grain shows over the paint.
  double get grainStrength => texture.strength;

  @override
  bool operator ==(Object other) => other is PaperGround && other.texture == texture && other.tone == tone;
  @override
  int get hashCode => Object.hash(texture, tone);
  @override
  String toString() => 'PaperGround($name)';

  static final Map<PaperTexture, ui.Image> _tiles = {};

  /// The grain as a paint shader: half a drawing unit per texture pixel
  /// (finer than the screen's pixels), smoothed.
  Shader? grainShader() {
    final t = tile;
    if (t == null) return null;
    return ImageShader(t, TileMode.repeated, TileMode.repeated, (Matrix4.identity()..scaleByDouble(0.5, 0.5, 1, 1)).storage,
        filterQuality: FilterQuality.medium);
  }

  /// The texture's tile (grain on transparent), once made.
  ui.Image? get tile => _tiles[texture];

  /// Makes every texture's tile (once).
  static Future<void> ensureTiles() async {
    for (final t in PaperTexture.values) {
      if (t == PaperTexture.plain || _tiles.containsKey(t)) continue;
      _tiles[t] = await _makeTile(t);
    }
  }

  static Future<ui.Image> _makeTile(PaperTexture g) {
    const n = 192;
    final rnd = math.Random(g.index * 101 + 7);
    final lattice = List.generate(33 * 33, (_) => rnd.nextDouble());
    // smooth value noise, tiling every [n] pixels
    double noise(double x, double y, int cells) {
      final fx = x / n * cells, fy = y / n * cells;
      final x0 = fx.floor(), y0 = fy.floor();
      final tx = fx - x0, ty = fy - y0;
      double v(int i, int j) => lattice[(j % cells) * 33 + (i % cells)];
      final sx = tx * tx * (3 - 2 * tx), sy = ty * ty * (3 - 2 * ty);
      final a = v(x0, y0) + (v(x0 + 1, y0) - v(x0, y0)) * sx;
      final b = v(x0, y0 + 1) + (v(x0 + 1, y0 + 1) - v(x0, y0 + 1)) * sx;
      return a + (b - a) * sy;
    }

    // fine tooth: pixel noise softened over its neighbours (tiling)
    final white = List.generate(n * n, (_) => rnd.nextDouble());
    double tooth(int x, int y) {
      var t = 0.0;
      for (var j = -1; j <= 1; j++) {
        for (var i = -1; i <= 1; i++) {
          t += white[((y + j) % n) * n + (x + i) % n];
        }
      }
      return t / 9;
    }

    final px = Uint8List(n * n * 4);
    if (g == PaperTexture.watercolour) {
      _coldPress(px, n, rnd);
    } else {
      for (var y = 0; y < n; y++) {
        for (var x = 0; x < n; x++) {
          double a; // how dark the grain is here (0..1)
          switch (g) {
            case PaperTexture.canvas:
              // the weave: threads over and under, with a little unevenness
              final wx = (math.sin(x * math.pi / 3) * 0.5 + 0.5), wy = (math.sin(y * math.pi / 3) * 0.5 + 0.5);
              final over = ((x ~/ 3 + y ~/ 3) % 2 == 0) ? wx : wy;
              a = 0.15 + 0.55 * (1 - over) + (noise(x.toDouble(), y.toDouble(), 16) - 0.5) * 0.3;
            case PaperTexture.kraft:
              // fibres: streaky noise stretched along the paper
              final fibre = noise(x * 0.25, y * 3.0, 16) * 0.6 + tooth(x, y) * 0.4;
              a = ((fibre - 0.42) * 1.8).clamp(0.0, 1.0);
            case PaperTexture.sketchbook:
            case PaperTexture.plain:
            case PaperTexture.watercolour:
              // a fine tooth
              a = ((tooth(x, y) - 0.48) * 2.2).clamp(0.0, 1.0);
          }
          // premultiplied black at this strength
          px[(y * n + x) * 4 + 3] = (a.clamp(0.0, 1.0) * 120).round();
        }
      }
    }
    final done = Completer<ui.Image>();
    ui.decodeImageFromPixels(px, n, n, ui.PixelFormat.rgba8888, done.complete);
    return done.future;
  }

  /// Cold-pressed watercolour paper: soft rounded bumps of a few sizes, lit
  /// from the top left: light on the sides facing it (white), shade on the
  /// others (black); premultiplied.
  static void _coldPress(Uint8List px, int n, math.Random rnd) {
    List<double> blurred(double sigma) {
      var a = List.generate(n * n, (_) => rnd.nextDouble());
      // three box blurs ≈ a gaussian; wrapping, so the tile repeats
      final r = math.max(1, ((math.sqrt(4 * sigma * sigma + 1) - 1) / 2).round());
      for (var pass = 0; pass < 3; pass++) {
        for (final horizontal in [true, false]) {
          final b = List<double>.filled(n * n, 0);
          for (var y = 0; y < n; y++) {
            for (var x = 0; x < n; x++) {
              var s = 0.0;
              for (var k = -r; k <= r; k++) {
                s += horizontal ? a[y * n + (x + k) % n] : a[((y + k) % n) * n + x];
              }
              b[y * n + x] = s / (2 * r + 1);
            }
          }
          a = b;
        }
      }
      return a;
    }

    final fine = blurred(1.2), mid = blurred(2.2), broad = blurred(6);
    final h = List.generate(n * n, (i) => mid[i] + fine[i] * 0.5 + broad[i] * 0.8);
    final shade = List<double>.filled(n * n, 0);
    var sq = 0.0;
    for (var y = 0; y < n; y++) {
      for (var x = 0; x < n; x++) {
        final gx = h[y * n + (x + 1) % n] - h[y * n + (x - 1) % n];
        final gy = h[((y + 1) % n) * n + x] - h[((y - 1) % n) * n + x];
        final s = -(gx + gy);
        shade[y * n + x] = s;
        sq += s * s;
      }
    }
    final sd = math.sqrt(sq / (n * n));
    for (var i = 0; i < n * n; i++) {
      final s = (shade[i] / (sd * 2.5)).clamp(-1.0, 1.0);
      final a = (s.abs() * 255).round();
      final o = i * 4;
      final c = s > 0 ? a : 0; // premultiplied white, or black
      px[o] = c;
      px[o + 1] = c;
      px[o + 2] = c;
      px[o + 3] = a;
    }
  }
}
