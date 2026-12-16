import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

/// The paper a drawing is made on: its colour and its texture, whose grain
/// also shows through the paint (so watercolour and charcoal look different
/// on each). Plain is the app's own sheet, as before (nothing drawn, nothing
/// saved). Chosen per drawing.
enum PaperGround {
  plain,
  watercolour,
  canvas,
  cream,
  kraft,
  black,
  // watercolour paper in colours (the same grain as Watercolour)
  wcIvory,
  wcCream,
  wcSand,
  wcPeach,
  wcRose,
  wcLavender,
  wcSky,
  wcBlueGrey,
  wcSage,
  wcMint,
  wcStone,
  wcSlate;

  /// Watercolour paper in a colour (shown together in the paper picker).
  bool get isColouredWatercolour => name.startsWith('wc');

  /// The papers apart from the coloured watercolour ones.
  static List<PaperGround> get kinds => [for (final g in values) if (!g.isColouredWatercolour) g];

  /// The coloured watercolour papers.
  static List<PaperGround> get watercolours => [for (final g in values) if (g.isColouredWatercolour) g];

  String get displayName => switch (this) {
        PaperGround.plain => 'Plain',
        PaperGround.watercolour => 'Watercolour',
        PaperGround.canvas => 'Canvas',
        PaperGround.cream => 'Sketchbook',
        PaperGround.kraft => 'Kraft',
        PaperGround.black => 'Black',
        PaperGround.wcIvory => 'Ivory',
        PaperGround.wcCream => 'Cream',
        PaperGround.wcSand => 'Sand',
        PaperGround.wcPeach => 'Peach',
        PaperGround.wcRose => 'Rose',
        PaperGround.wcLavender => 'Lavender',
        PaperGround.wcSky => 'Sky',
        PaperGround.wcBlueGrey => 'Blue-grey',
        PaperGround.wcSage => 'Sage',
        PaperGround.wcMint => 'Mint',
        PaperGround.wcStone => 'Stone',
        PaperGround.wcSlate => 'Slate',
      };

  /// The paper's colour (null: the app's sheet, unchanged).
  Color? get colour => switch (this) {
        PaperGround.plain => null,
        PaperGround.watercolour => const Color(0xFFF7F4EC),
        PaperGround.canvas => const Color(0xFFEDE6D6),
        PaperGround.cream => const Color(0xFFF3E9D2),
        PaperGround.kraft => const Color(0xFFB9926A),
        PaperGround.black => const Color(0xFF161616),
        PaperGround.wcIvory => const Color(0xFFF4EEDD),
        PaperGround.wcCream => const Color(0xFFF1E4C4),
        PaperGround.wcSand => const Color(0xFFE6D6B8),
        PaperGround.wcPeach => const Color(0xFFF3D9C4),
        PaperGround.wcRose => const Color(0xFFEFD3D2),
        PaperGround.wcLavender => const Color(0xFFDCD6EA),
        PaperGround.wcSky => const Color(0xFFD3E3EE),
        PaperGround.wcBlueGrey => const Color(0xFFCFD8DF),
        PaperGround.wcSage => const Color(0xFFD8E1CF),
        PaperGround.wcMint => const Color(0xFFD3EAE0),
        PaperGround.wcStone => const Color(0xFFD9D4CB),
        PaperGround.wcSlate => const Color(0xFF8E9AA6),
      };

  /// How strongly its grain shows over the paint.
  double get grainStrength => switch (this) {
        PaperGround.plain => 0,
        PaperGround.watercolour => 0.45,
        PaperGround.canvas => 0.5,
        PaperGround.cream => 0.3,
        PaperGround.kraft => 0.3,
        PaperGround.black => 0.35,
        _ => 0.45, // the watercolour colours: as Watercolour
      };

  static final Map<PaperGround, ui.Image> _tiles = {};

  /// The grain as a paint shader: half a drawing unit per texture pixel
  /// (finer than the screen's pixels), smoothed.
  Shader? grainShader() {
    final t = tile;
    if (t == null) return null;
    return ImageShader(t, TileMode.repeated, TileMode.repeated, (Matrix4.identity()..scaleByDouble(0.5, 0.5, 1, 1)).storage,
        filterQuality: FilterQuality.medium);
  }

  /// The paper's texture tile (dark grain on transparent), once made.
  ui.Image? get tile => _tiles[this];

  /// Makes every paper's texture tile (once).
  static Future<void> ensureTiles() async {
    for (final g in values) {
      if (g == plain || _tiles.containsKey(g)) continue;
      _tiles[g] = await _makeTile(g);
    }
  }

  static Future<ui.Image> _makeTile(PaperGround g) {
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
    for (var y = 0; y < n; y++) {
      for (var x = 0; x < n; x++) {
        double a; // how dark the grain is here (0..1)
        switch (g) {
          case PaperGround.watercolour:
          case PaperGround.wcIvory:
          case PaperGround.wcCream:
          case PaperGround.wcSand:
          case PaperGround.wcPeach:
          case PaperGround.wcRose:
          case PaperGround.wcLavender:
          case PaperGround.wcSky:
          case PaperGround.wcBlueGrey:
          case PaperGround.wcSage:
          case PaperGround.wcMint:
          case PaperGround.wcStone:
          case PaperGround.wcSlate:
            // cold-press: a fine tooth, a little uneven over larger patches
            a = ((tooth(x, y) * 0.75 + noise(x.toDouble(), y.toDouble(), 32) * 0.25 - 0.47) * 2.4).clamp(0.0, 1.0);
          case PaperGround.canvas:
            // the weave: threads over and under, with a little unevenness
            final wx = (math.sin(x * math.pi / 3) * 0.5 + 0.5), wy = (math.sin(y * math.pi / 3) * 0.5 + 0.5);
            final over = ((x ~/ 3 + y ~/ 3) % 2 == 0) ? wx : wy;
            a = 0.15 + 0.55 * (1 - over) + (noise(x.toDouble(), y.toDouble(), 16) - 0.5) * 0.3;
          case PaperGround.kraft:
            // fibres: streaky noise stretched along the paper
            final fibre = noise(x * 0.25, y * 3.0, 16) * 0.6 + tooth(x, y) * 0.4;
            a = ((fibre - 0.42) * 1.8).clamp(0.0, 1.0);
          case PaperGround.cream:
          case PaperGround.black:
          case PaperGround.plain:
            // a fine tooth
            a = ((tooth(x, y) - 0.48) * 2.2).clamp(0.0, 1.0);
        }
        final o = (y * n + x) * 4;
        // premultiplied black at this strength
        px[o + 3] = (a.clamp(0.0, 1.0) * 120).round();
      }
    }
    final done = Completer<ui.Image>();
    ui.decodeImageFromPixels(px, n, n, ui.PixelFormat.rgba8888, done.complete);
    return done.future;
  }
}
