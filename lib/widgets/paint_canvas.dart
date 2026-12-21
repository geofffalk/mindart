import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;
import 'dart:collection';
import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/material.dart';
import 'package:flutter/gestures.dart' show DragStartBehavior, PointerDeviceKind;
import 'package:flutter/rendering.dart';
import 'dart:typed_data';
import 'package:perfect_freehand/perfect_freehand.dart';
import '../utils/gap_fill.dart';
import '../models/brush_settings.dart';
import '../models/canvas_items.dart';
import 'smudge.dart';
import 'brush_styles.dart';
import '../models/paper.dart';


/// A single stroke/path drawn on the canvas
class DrawnPath {
  final List<Offset> points;
  final BrushSettings settings;
  /// When each point was made (ms): the speed sets the brush's and pencil's
  /// thickness (and the brush's opacity).
  final List<int> times;
  /// Real pressure (0-1) from a stylus that reports it; null for fingers.
  final List<double>? pressures;
  /// Finished strokes taper and are cached; the one being drawn is not.
  final bool complete;
  /// Advanced drawing: the stroke is repeated (mirrored or rotated) about
  /// [centre].
  final SymmetryMode symmetry;
  final Offset centre;
  /// The layer it's on (Advanced; 0 otherwise).
  final int layer;
  /// A mask stroke: it hides (pen) or brings back (eraser) parts of its
  /// layer, instead of drawing.
  final bool mask;

  DrawnPath({
    required this.points,
    required this.settings,
    List<int>? times,
    this.pressures,
    this.complete = false,
    this.symmetry = SymmetryMode.off,
    this.centre = Offset.zero,
    this.layer = 0,
    this.mask = false,
  }) : times = times ?? List.filled(points.length, 0);

  /// Removed (by the lasso): kept in its place, drawing nothing.
  bool get isEmpty => points.isEmpty;

  /// Moved and scaled by [m] (sizes scaled by [s]), e.g. by the lasso.
  DrawnPath transformed(Matrix4 m, double s) => DrawnPath(
        points: [for (final p in points) MatrixUtils.transformPoint(m, p)],
        settings: settings.copyWith(size: settings.size * s),
        times: times,
        pressures: pressures,
        complete: complete,
        symmetry: symmetry,
        centre: MatrixUtils.transformPoint(m, centre),
        layer: layer,
        mask: mask,
      );

  DrawnPath withSettings(BrushSettings s) => DrawnPath(
      points: points, settings: s, times: times, pressures: pressures, complete: complete,
      symmetry: symmetry, centre: centre, layer: layer, mask: mask);

  Paint get paint => settings.paint;

  DrawnPath finished() => DrawnPath(
      points: points,
      settings: settings,
      times: times,
      pressures: pressures,
      complete: true,
      symmetry: symmetry,
      centre: centre,
      layer: layer,
      mask: mask);

  // cached shapes of a finished stroke (they never change)
  Path? _outline;
  ui.Vertices? _ribbon;
  /// The expressive brushes' worked-out shapes, once the stroke is finished.
  Object? renderCache;
  double _dotAlpha = 1;
}

/// How hard the stroke is pressed at each point, 0-1: a stylus's own
/// pressure where it reports one, otherwise from the speed (slow = full,
/// fast = light), like a brush lifting off the paper as it speeds up.
List<double> strokePressures(DrawnPath p) {
  final n = p.points.length;
  final stylus = p.pressures != null && p.pressures!.length == n;
  final raw = List<double>.filled(n, 0.9);
  if (stylus) {
    for (var i = 0; i < n; i++) {
      raw[i] = p.pressures![i].clamp(0.05, 1.0);
    }
  } else if (n > 1) {
    // Touches arrive unevenly (some a millisecond apart, some much more),
    // so the speed is measured over the last ~80 ms of movement, not
    // between neighbouring touches, which would make it jump about.
    final along = List<double>.filled(n, 0);
    for (var i = 1; i < n; i++) {
      along[i] = along[i - 1] + (p.points[i] - p.points[i - 1]).distance;
    }
    var j = 0;
    for (var i = 1; i < n; i++) {
      while (j < i - 1 && p.times[i] - p.times[j + 1] >= 80) {
        j++;
      }
      final dt = math.max(8, p.times[i] - p.times[j]);
      final speed = (along[i] - along[j]) / dt; // px per ms
      raw[i] = 1 / (1 + math.pow(speed / 0.7, 2));
    }
    raw[0] = raw[1];
  }
  // the width may only change gradually along the stroke (over ~24 px,
  // less for a stylus), so its edges stay smooth instead of beaded
  final ease = stylus ? 4.0 : 24.0;
  final out = List<double>.filled(n, raw.isEmpty ? 0.9 : raw[0]);
  for (var i = 1; i < n; i++) {
    final d = (p.points[i] - p.points[i - 1]).distance;
    out[i] = out[i - 1] + (raw[i] - out[i - 1]) * math.min(1.0, d / ease);
  }
  return out;
}

/// Speed (px/ms) over the last (or first) ~50 ms of a stroke.
double _endSpeed(DrawnPath p, {required bool atEnd}) {
  final n = p.points.length;
  if (n < 3) return 0;
  final a = atEnd ? n - 1 : 0;
  var b = a;
  while (true) {
    final next = atEnd ? b - 1 : b + 1;
    if (next < 0 || next >= n) break;
    b = next;
    if ((p.times[a] - p.times[b]).abs() >= 50) break;
  }
  final dt = math.max(1, (p.times[a] - p.times[b]).abs());
  return (p.points[a] - p.points[b]).distance / dt;
}

double _strokeLength(List<Offset> pts) {
  var len = 0.0;
  for (var i = 1; i < pts.length; i++) {
    len += (pts[i] - pts[i - 1]).distance;
  }
  return len;
}

/// A flick (fast at the end, or the start) tapers to a point.
double _taper(DrawnPath p, double size, {required bool atEnd}) {
  if (!p.complete) return 0;
  final t = ((_endSpeed(p, atEnd: atEnd) - 0.6) / 1.2).clamp(0.0, 1.0);
  final taper = t * math.min(_strokeLength(p.points) * 0.4, size * 14);
  // a very short taper looks like a stubby, angled tip: keep the round end
  return taper < size * 2.5 ? 0 : taper;
}

StrokeOptions _nibOptions(DrawnPath p) {
  final size = p.settings.size;
  // watercolour is laid like the brush (width from speed, tapered ends),
  // wider, as a wash
  final water = p.settings.nib == BrushNib.watercolour;
  final brush = p.settings.nib == BrushNib.brush || water;
  return StrokeOptions(
    size: water ? size * 1.5 + 4 : (brush ? size * 0.75 : size * 0.7),
    thinning: water ? 0.7 : (brush ? 0.88 : 0.3),
    smoothing: 0.6,
    streamline: 0.25,
    simulatePressure: false,
    start: StrokeEndOptions.start(customTaper: brush ? _taper(p, size, atEnd: false) : 0),
    end: StrokeEndOptions.end(customTaper: brush ? _taper(p, size, atEnd: true) : 0),
    isComplete: p.complete,
  );
}

/// A flood fill: an image of just the pixels it painted, and where that
/// image sits in the drawing's own coordinates. Stored per fill (not as a
/// snapshot of the screen), so nothing outside the screen at the time is
/// lost, and undo removes only this fill.
class FillOperation {
  final ui.Image image;
  final Rect rect;
  /// The layer it's on (Advanced; 0 otherwise).
  final int layer;
  /// Part of its layer's mask: hides its area, instead of filling it.
  final bool mask;
  /// A smudge: where [image] replaces what was there (white = replaced),
  /// over the same [rect]. Null for an ordinary fill, laid over the top.
  final ui.Image? cut;

  FillOperation({required this.image, required this.rect, this.layer = 0, this.mask = false, this.cut});

  /// Removed (by the lasso): kept in its place, drawing nothing.
  bool get isEmpty => rect.isEmpty;
}

/// Custom painter for drawing on canvas
class PaintCanvasPainter extends CustomPainter {
  final List<DrawnPath> paths;
  final List<FillOperation> fills;
  final List<String> operationHistory;
  final DrawnPath? currentPath;
  /// Text and shapes (null: deleted), in the order they were added.
  final List<CanvasItem?> items;
  /// An item not to draw (the text being typed: its editor shows it).
  final int? hiddenItem;
  /// Drawing coordinates -> screen: scale, then offset.
  final double scale;
  final Offset offset;

  PaintCanvasPainter({
    required this.paths,
    required this.fills,
    required this.operationHistory,
    this.currentPath,
    this.items = const [],
    this.hiddenItem,
    this.scale = 1.0,
    this.offset = Offset.zero,
    this.rotation = 0,
    this.layers,
    this.maskLayer,
    this.maskOnly,
    this.base,
    this.ground = PaperGround.plain,
    this.crop,
  });

  /// The drawing cropped to this (drawing coordinates); null: all of it.
  final Rect? crop;

  /// Painted over this (under every layer; the eraser never reaches it).
  final BaseImage? base;
  /// The paper: its colour under everything, its grain over the paint.
  final PaperGround ground;

  /// Advanced: the paper turned by this angle (radians) on screen.
  final double rotation;

  /// Advanced: the layers, bottom to top (null: everything on one layer).
  final List<CanvasLayer>? layers;
  /// The layer whose mask is being edited: what it hides shows tinted.
  final int? maskLayer;
  /// Draw only this layer's mask: white, black where it hides (thumbnails).
  final int? maskOnly;

  @override
  void paint(Canvas canvas, Size size) {
    // Own layer: the eraser clears pixels to transparent within it.
    canvas.saveLayer(Offset.zero & size, Paint());
    // everything is stored in the drawing's own coordinates (fixed when it
    // was started) and fitted to the current screen, so rotating rescales it
    canvas.translate(offset.dx, offset.dy);
    if (rotation != 0) canvas.rotate(rotation);
    canvas.scale(scale);
    if (crop != null) canvas.clipRect(crop!);
    if (maskOnly != null) {
      // a mask's picture: white shows, black hides
      canvas.drawPaint(Paint()..color = const Color(0xFFFFFFFF));
      _drawMask(canvas, maskOnly!, const Color(0xFF000000), reveal: const Color(0xFFFFFFFF));
      canvas.restore();
      return;
    }
    final paper = ground.colour;
    if (paper != null) canvas.drawPaint(Paint()..color = paper);
    final b = base;
    if (b != null) {
      canvas.drawImageRect(b.image, Offset.zero & Size(b.image.width.toDouble(), b.image.height.toDouble()), b.rect,
          Paint()..filterQuality = FilterQuality.medium);
    }
    // layer by layer, bottom to top; each its own layer (its opacity
    // applies to it as a whole, and an eraser clears only within it)
    for (final layer in layers ?? const [CanvasLayer(id: 0, name: '')]) {
      if (!layer.visible) continue;
      final masked = paths.any((p) => p.mask && p.layer == layer.id) ||
          fills.any((f) => f.mask && f.layer == layer.id) ||
          items.any((i) => i != null && i.mask && i.layer == layer.id) ||
          (currentPath?.mask == true && currentPath!.layer == layer.id);
      canvas.saveLayer(null, Paint()
        ..color = Color.fromRGBO(0, 0, 0, layer.opacity)
        // combined with what's beneath: normally laid over it
        ..blendMode = layer.blend.mode);
      _drawContent(canvas, layer.id);
      if (masked) {
        // the mask cuts away what it hides (the strokes themselves stay)
        canvas.saveLayer(null, Paint()..blendMode = BlendMode.dstOut);
        _drawMask(canvas, layer.id, const Color(0xFF000000));
        canvas.restore();
      }
      canvas.restore();
      if (masked && maskLayer == layer.id) {
        // editing the mask: show what it hides, tinted
        canvas.saveLayer(null, Paint()..color = const Color.fromRGBO(0, 0, 0, 0.35));
        _drawMask(canvas, layer.id, const Color(0xFFE53935));
        canvas.restore();
      }
    }
    // the paper's grain, showing through everything on it
    final tile = ground.tile;
    if (tile != null) {
      canvas.drawPaint(Paint()
        ..shader = ground.grainShader()
        ..color = Color.fromRGBO(0, 0, 0, ground.grainStrength)
        ..blendMode = BlendMode.srcATop);
    }
    canvas.restore();
  }

  /// A layer's strokes, fills, text and shapes, in the order they were made
  /// (an eraser stroke clears only what came before it).
  void _drawContent(Canvas canvas, int layer) {
    var nextPath = 0, nextFill = 0;
    final fillPaint = Paint()..filterQuality = FilterQuality.medium;
    for (final op in operationHistory) {
      if (op == 'path' && nextPath < paths.length) {
        final p = paths[nextPath++];
        if (p.layer == layer && !p.mask && !p.isEmpty) _drawSymmetric(canvas, p);
      } else if (op == 'fill' && nextFill < fills.length) {
        final f = fills[nextFill++];
        if (f.layer != layer || f.isEmpty || f.mask) continue;
        final src = Rect.fromLTWH(0, 0, f.image.width.toDouble(), f.image.height.toDouble());
        final cut = f.cut;
        if (cut != null) {
          // a smudge: the old paint goes where the new replaces it
          canvas.drawImageRect(cut, Rect.fromLTWH(0, 0, cut.width.toDouble(), cut.height.toDouble()), f.rect,
              Paint()
                ..filterQuality = FilterQuality.medium
                ..blendMode = BlendMode.dstOut);
          // added, not laid over: where the cut is partial (its soft,
          // scaled edge) old and new make up exactly the whole, no ring
          canvas.drawImageRect(f.image, src, f.rect, Paint()
            ..filterQuality = FilterQuality.medium
            ..blendMode = BlendMode.plus);
          continue;
        }
        canvas.drawImageRect(f.image, src, f.rect, fillPaint);
      } else if (op.startsWith('item:')) {
        // which item: named in the op, so items can be put in front of or
        // behind other things
        final i = int.parse(op.substring(5));
        final item = i < items.length ? items[i] : null;
        if (item != null && i != hiddenItem && item.layer == layer && !item.mask) item.paint(canvas);
      }
    }
    // the stroke being drawn
    final c = currentPath;
    if (c != null && c.layer == layer && !c.mask) _drawSymmetric(canvas, c);
  }

  /// A layer's mask in [colour], in the order it was made: pen strokes,
  /// fills, shapes and text hide; eraser strokes bring back.
  void _drawMask(Canvas canvas, int layer, Color colour, {Color? reveal}) {
    void stroke(DrawnPath p) {
      if (p.isEmpty) return;
      final erase = p.settings.style == BrushStyle.eraser;
      _drawSymmetric(
          canvas,
          erase && reveal == null
              ? p // clears the mask: shows the layer again
              // solid, whatever the nib: a mask hides completely (a brush's
              // soft strength would leave the layer faintly showing)
              : p.withSettings(BrushSettings.forStyle(BrushStyle.pen)
                  .copyWith(color: erase ? reveal : colour, size: p.settings.size)));
    }
    var nextPath = 0, nextFill = 0;
    for (final op in operationHistory) {
      if (op == 'path' && nextPath < paths.length) {
        final p = paths[nextPath++];
        if (p.mask && p.layer == layer) stroke(p);
      } else if (op == 'fill' && nextFill < fills.length) {
        final f = fills[nextFill++];
        if (!f.mask || f.layer != layer || f.isEmpty) continue;
        // its area, in the mask's colour
        final src = Rect.fromLTWH(0, 0, f.image.width.toDouble(), f.image.height.toDouble());
        canvas.drawImageRect(f.image, src, f.rect, Paint()..colorFilter = ColorFilter.mode(colour, BlendMode.srcIn));
      } else if (op.startsWith('item:')) {
        final i = int.parse(op.substring(5));
        final item = i < items.length ? items[i] : null;
        if (item == null || !item.mask || item.layer != layer || i == hiddenItem) continue;
        switch (item) {
          case ShapeItem sh:
            sh.copyWith(color: colour, opacity: 1).forBoundaries().paint(canvas);
          case TextItem t:
            t.copyWith(color: colour, opacity: 1).paint(canvas);
        }
      }
    }
    final c = currentPath;
    if (c != null && c.mask && c.layer == layer) stroke(c);
  }


  /// A stroke and, with symmetry, its mirrored or rotated copies.
  void _drawSymmetric(Canvas canvas, DrawnPath p) {
    if (p.symmetry == SymmetryMode.off) {
      _drawPath(canvas, p);
      return;
    }
    for (final m in p.symmetry.transforms(p.centre)) {
      canvas.save();
      canvas.transform(m.storage);
      _drawPath(canvas, p);
      canvas.restore();
    }
  }

  void _drawPath(Canvas canvas, DrawnPath drawnPath) {
    if (drawnPath.points.isEmpty) return;
    final nib = drawnPath.settings.nib;
    if (drawnPath.settings.style == BrushStyle.pen && nib != BrushNib.pen && nib != BrushNib.smudge) {
      if (nib == BrushNib.watercolour) {
        _drawWatercolour(canvas, drawnPath);
        return;
      }
      if (drawExpressive(canvas, drawnPath, grain: pencilGrain)) return;
      nib == BrushNib.brush ? _drawBrush(canvas, drawnPath) : _drawPencil(canvas, drawnPath);
      return;
    }
    
    final path = Path();
    path.moveTo(drawnPath.points.first.dx, drawnPath.points.first.dy);
    
    for (int i = 1; i < drawnPath.points.length; i++) {
      path.lineTo(drawnPath.points[i].dx, drawnPath.points[i].dy);
    }
    // a tap: a dot (a zero-length line with the brush's round cap)
    if (drawnPath.points.length == 1) {
      path.lineTo(drawnPath.points.first.dx + 0.01, drawnPath.points.first.dy);
    }
    
    canvas.drawPath(path, drawnPath.paint);
  }

  /// The stroke's shape, with its width following the pressure (or speed).
  /// For the brush, also a band under it whose transparency follows the
  /// pressure too, so a fast flick is light as well as thin.
  (Path, ui.Vertices?, double) _nibShapes(DrawnPath p, {required bool ribbon}) {
    if (p.complete && p._outline != null) return (p._outline!, p._ribbon, p._dotAlpha);
    final pressure = strokePressures(p);
    // a fast finger leaves big gaps between touches: fill them in, so
    // curves and tapering tips stay smooth instead of faceted
    final input = <PointVector>[];
    for (var i = 0; i < p.points.length; i++) {
      if (i > 0) {
        final a = p.points[i - 1], b = p.points[i];
        final steps = ((b - a).distance / 2).floor();
        for (var k = 1; k < steps; k++) {
          final t = k / steps;
          final q = Offset.lerp(a, b, t)!;
          input.add(PointVector(q.dx, q.dy, pressure[i - 1] + (pressure[i] - pressure[i - 1]) * t));
        }
      }
      input.add(PointVector(p.points[i].dx, p.points[i].dy, pressure[i]));
    }
    final options = _nibOptions(p);
    final strokePts = getStrokePoints(input, options: options);
    final outline = getStrokeOutlinePoints(strokePts, options: options);
    final path = Path()..addPolygon(outline, true);
    ui.Vertices? band;
    final dotAlpha = 0.25 + 0.75 * pressure.first;
    if (ribbon && strokePts.length >= 2) {
      final pos = <Offset>[], cols = <Color>[];
      void pair(Offset c, Offset normal, double r, double a) {
        // the stroke's own colour, as strong as the stroke is there (a
        // stroke's colour and opacity never change, so this is cached too)
        final col = p.settings.color.withValues(alpha: a * p.settings.opacity);
        pos..add(c + normal * r)..add(c - normal * r);
        cols..add(col)..add(col);
      }
      final cs = [for (final sp in strokePts) Offset(sp.point.dx, sp.point.dy)];
      for (var i = 0; i < strokePts.length; i++) {
        final sp = strokePts[i];
        final c = cs[i];
        // the direction from points a few pixels either side: neighbouring
        // points can be a fraction of a pixel apart, and their direction
        // flips about, twisting the band and leaving gaps in it
        var back = i, ahead = i;
        while (back > 0 && (cs[back] - c).distance < 4) {
          back--;
        }
        while (ahead < cs.length - 1 && (cs[ahead] - c).distance < 4) {
          ahead++;
        }
        var dir = cs[ahead] - cs[back];
        dir = dir.distance < 0.01 ? const Offset(1, 0) : dir / dir.distance;
        final normal = Offset(-dir.dy, dir.dx);
        // a little wider than the stroke ever gets (half its size), but no
        // wider: a wide band folds over itself on tight curves
        final r = options.size * 0.6 + 2;
        final a = 0.25 + 0.75 * sp.pressure.clamp(0.0, 1.0);
        if (i == 0) pair(c - dir * r, normal, r, a); // covers the start cap
        pair(c, normal, r, a);
        if (i == strokePts.length - 1) pair(c + dir * r, normal, r, a); // and the end cap
      }
      band = ui.Vertices(ui.VertexMode.triangleStrip, pos, colors: cols);
    }
    if (p.complete) {
      p._outline = path;
      p._ribbon = band;
      p._dotAlpha = dotAlpha;
    }
    return (path, band, dotAlpha);
  }

  void _drawBrush(Canvas canvas, DrawnPath p) {
    final (path, band, dotAlpha) = _nibShapes(p, ribbon: true);
    final colour = p.settings.color;
    if (band == null) {
      canvas.drawPath(path,
          Paint()..color = colour.withValues(alpha: p.settings.opacity * dotAlpha)..isAntiAlias = true);
      return;
    }
    // The stroke's outline, filled with colour whose strength follows the
    // band (light where it was flicked). Drawn straight on, over what is
    // there: no private layer and no blend that reads what's underneath.
    // (Thinning a layer with BlendMode.dstIn also thinned earlier strokes on
    // the phone's graphics engine, leaving pale patches where strokes cross.)
    canvas.save();
    canvas.clipPath(path);
    // (with no shader, the vertices' own colours are used)
    canvas.drawVertices(band, BlendMode.dst, Paint());
    canvas.restore();
  }

  /// Watercolour: the brush's shape (width and strength following the
  /// speed, tapered ends), as a see-through, softly bleeding wash with a
  /// darker rim where the paint pools; washes laid over each other deepen.
  void _drawWatercolour(Canvas canvas, DrawnPath p) {
    final (path, band, dotAlpha) = _nibShapes(p, ribbon: true);
    final colour = p.settings.color;
    final bounds = path.getBounds().inflate(6);
    canvas.saveLayer(
        bounds,
        Paint()
          ..color = const Color.fromRGBO(0, 0, 0, 0.4)
          ..imageFilter = ui.ImageFilter.blur(sigmaX: 1.3, sigmaY: 1.3));
    if (band == null) {
      canvas.drawPath(path, Paint()..color = colour.withValues(alpha: p.settings.opacity * dotAlpha));
    } else {
      canvas.clipPath(path);
      canvas.drawVertices(band, BlendMode.dst, Paint());
    }
    canvas.restore();
    // the rim: one shape (a curving outline overlaps itself)
    final rim = p.complete && p.renderCache is Path
        ? p.renderCache as Path
        : Path.combine(PathOperation.union, path, Path()..addRect(Rect.fromCircle(center: p.points.first, radius: 0.01)));
    if (p.complete) p.renderCache = rim;
    final hsl = HSLColor.fromColor(colour);
    canvas.drawPath(
        rim,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = math.max(1.0, p.settings.size * 0.08)
          ..color = hsl.withLightness((hsl.lightness - 0.12).clamp(0.0, 1.0)).toColor().withValues(alpha: 0.3 * p.settings.opacity)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 0.8));
  }

  void _drawPencil(Canvas canvas, DrawnPath p) {
    final (path, _, _) = _nibShapes(p, ribbon: false);
    final colour = p.settings.color.withValues(alpha: p.settings.opacity * 0.92);
    final paint = Paint()..isAntiAlias = true;
    final grain = pencilGrain;
    if (grain != null) {
      // graphite: the colour shows through a fine paper grain
      paint
        // fine: a grain pixel is a third of a drawing pixel
        ..shader = ImageShader(grain, TileMode.repeated, TileMode.repeated,
            (Matrix4.identity()..scaleByDouble(1 / 3, 1 / 3, 1, 1)).storage)
        ..colorFilter = ColorFilter.mode(colour, BlendMode.srcIn);
    } else {
      paint.color = colour;
    }
    canvas.drawPath(path, paint);
  }

  /// A small tile of paper grain for the pencil, made once.
  static ui.Image? pencilGrain;
  static Future<void> ensurePencilGrain() async {
    if (pencilGrain != null) return;
    const n = 96;
    final rnd = math.Random(7);
    final px = Uint8List(n * n * 4);
    for (var i = 0; i < n * n; i++) {
      final g = rnd.nextDouble();
      px[i * 4] = 255;
      px[i * 4 + 1] = 255;
      px[i * 4 + 2] = 255;
      px[i * 4 + 3] = (255 * (0.5 + 0.5 * math.pow(g, 0.35))).round();
    }
    final done = Completer<ui.Image>();
    ui.decodeImageFromPixels(px, n, n, ui.PixelFormat.rgba8888, done.complete);
    pencilGrain = await done.future;
  }

  @override
  bool shouldRepaint(covariant PaintCanvasPainter oldDelegate) {
    // Compare list identity (not just length) to detect undo operations
    return !identical(oldDelegate.paths, paths) || 
           oldDelegate.currentPath != currentPath ||
           !identical(oldDelegate.fills, fills) ||
           !identical(oldDelegate.operationHistory, operationHistory) ||
           !identical(oldDelegate.items, items) ||
           oldDelegate.hiddenItem != hiddenItem ||
           oldDelegate.scale != scale ||
           oldDelegate.rotation != rotation ||
           !identical(oldDelegate.layers, layers) ||
           oldDelegate.maskLayer != maskLayer ||
           oldDelegate.base != base ||
           oldDelegate.ground != ground ||
           oldDelegate.offset != offset;
  }
}

/// Everything needed to reopen a drawing for editing (kept in memory while
/// a meditation is open): its strokes, fills, their order and its frame.
/// A picture the drawing is painted over: an AI image made from it, brought
/// back to keep painting on. Drawn under every layer (never erased), in the
/// drawing's coordinates.
class BaseImage {
  final ui.Image image;
  final Uint8List png;
  final Rect rect;
  const BaseImage(this.image, this.png, this.rect);

  static Future<BaseImage> decode(Uint8List png, Rect rect) async {
    final codec = await ui.instantiateImageCodec(png);
    return BaseImage((await codec.getNextFrame()).image, png, rect);
  }

  /// [png] (w x h) fitted inside [area], centred, keeping its shape.
  static Rect fitted(Size image, Rect area) {
    final k = math.min(area.width / image.width, area.height / image.height);
    return Rect.fromCenter(center: area.center, width: image.width * k, height: image.height * k);
  }
}

class CanvasSnapshot {
  final List<DrawnPath> paths;
  final List<FillOperation> fills;
  final List<String> history;
  final Size worldSize;
  final List<CanvasItem?> items;
  final List<ItemChange> itemChanges;
  /// Advanced: its layers, bottom to top (null: one layer).
  final List<CanvasLayer>? layers;
  final int activeLayer;
  /// What it's painted over (an AI image), if anything.
  final BaseImage? base;
  /// Painted over an AI image: the original drawing (entry, 1-based
  /// drawing) whose AI entry later images join.
  final (int, int)? enhanceOf;
  /// The paper it's on.
  final PaperGround ground;
  const CanvasSnapshot({
    required this.paths,
    required this.fills,
    required this.history,
    required this.worldSize,
    this.items = const [],
    this.itemChanges = const [],
    this.layers,
    this.activeLayer = 0,
    this.base,
    this.enhanceOf,
    this.ground = PaperGround.plain,
    this.crop,
  });

  /// Cropped to this (drawing coordinates); null: not cropped.
  final Rect? crop;

  CanvasSnapshot withEnhanceOf((int, int)? link) => CanvasSnapshot(
        paths: paths,
        fills: fills,
        history: history,
        worldSize: worldSize,
        items: items,
        itemChanges: itemChanges,
        layers: layers,
        activeLayer: activeLayer,
        base: base,
        enhanceOf: link,
        ground: ground,
        crop: crop,
      );
}

/// An edit to a text or shape (moved, resized, retyped, restyled, deleted,
/// or put in front of / behind other things), kept for undo: the item as it
/// was before (or, for a reordering, where its step moved from and to), and
/// how long the history was when the edit was made (edits and additions are
/// undone newest first).
class ItemChange {
  final int at;
  final int index;
  final CanvasItem? previous;
  final int? moveFrom, moveTo;
  /// A lasso edit (moved, resized, recoloured or removed): the strokes,
  /// fills and items it changed, as they were before.
  final Map<int, DrawnPath>? groupPaths;
  final Map<int, FillOperation>? groupFills;
  final Map<int, CanvasItem?>? groupItems;
  /// A lasso reorder or duplicate: everything as it was before.
  final Arrangement? arrangement;
  const ItemChange(this.at, this.index, this.previous,
      {this.moveFrom, this.moveTo, this.groupPaths, this.groupFills, this.groupItems, this.arrangement});
  bool get isReorder => moveFrom != null;
  bool get isArrangement => arrangement != null;
  bool get isGroup => groupPaths != null;
}

/// Redo of a lasso edit: what it changed things to.
/// The whole drawing's steps, strokes, fills and items as they stood: what
/// undo goes back to (and redo forward to) after the lasso reorders or
/// duplicates a selection (one step, however much it changed).
typedef Arrangement = ({List<String> history, List<DrawnPath> paths, List<FillOperation> fills, List<CanvasItem?> items});

class _ArrangementRedo {
  final Arrangement to;
  const _ArrangementRedo(this.to);
}

class _GroupRedo {
  final Map<int, DrawnPath> paths;
  final Map<int, FillOperation> fills;
  final Map<int, CanvasItem?> items;
  const _GroupRedo(this.paths, this.fills, this.items);
}

/// What a single-finger gesture with the lasso is doing.
enum _LassoGesture { none, draw, move, scale, action }

/// The buttons above a lasso selection.
enum LassoAction { forward, back, duplicate, recolour, delete, done }

/// What a single-finger gesture on the text or shape tool is doing.
enum _ItemGesture { none, move, resize, create, tapEmpty, action }

/// The buttons above a selected text or shape.
enum ItemAction { forward, back, duplicate, delete }

/// Interactive painting canvas widget
class PaintCanvas extends StatefulWidget {
  final Color backgroundColor;
  final void Function(Uint8List imageData)? onExport;
  /// A drawing to carry on editing.
  final CanvasSnapshot? initial;
  /// The "Aa" button on a text being typed: opens the text panel (the
  /// keyboard covers the toolbar).
  final VoidCallback? onTextStyle;
  /// The lasso's Recolour: asks which colour (null: cancelled). Without it,
  /// Recolour uses [PaintCanvasState.lassoColour].
  final Future<Color?> Function()? onPickRecolour;
  /// Something was drawn, undone or redone (the undo / redo buttons).
  final VoidCallback? onHistoryChanged;
  /// Advanced: two fingers also turn the paper.
  final bool allowRotation;
  /// Advanced: a selected shape can be slanted by handles midway along its
  /// edges.
  final bool allowSkew;
  /// The buttons above a selected text or shape (forward, back, duplicate,
  /// delete); Basic has none (user).
  final bool itemActions;
  /// A tap on empty paper puts the shape down at a ready size (Inner
  /// Beasties' stickers), as well as dragging one out.
  final bool placeOnTap;

  const PaintCanvas({
    super.key,
    this.backgroundColor = Colors.transparent,
    this.onExport,
    this.initial,
    this.onTextStyle,
    this.onPickRecolour,
    this.onHistoryChanged,
    this.allowRotation = false,
    this.allowSkew = false,
    this.itemActions = true,
    this.placeOnTap = false,
  });

  @override
  State<PaintCanvas> createState() => PaintCanvasState();
}

class PaintCanvasState extends State<PaintCanvas> {
  List<DrawnPath> _paths = [];
  @visibleForTesting
  int get debugHistoryLength => _paths.length;
  /// Where the drawing currently appears on screen (tests).
  @visibleForTesting
  Rect? get debugScreenBounds {
    final b = _contentBounds();
    if (b == null) return null;
    return _toScreenRect(b);
  }
  @visibleForTesting
  Size? get debugCanvasSize => _canvasSize;
  @visibleForTesting
  double get debugScale => _scale;
  List<FillOperation> _fills = [];
  final List<String> _operationHistory = []; // 'path' or 'fill' to track order
  DrawnPath? _currentPath;
  BrushSettings _brushSettings = BrushSettings.forStyle(BrushStyle.pen);
  final GlobalKey _canvasKey = GlobalKey();
  Size? _canvasSize;

  // The drawing's own coordinate frame: the canvas size when it was started.
  // Strokes are stored in it and never rewritten; each screen size gets a
  // fresh fit (computed from the frame and the content, never from the
  // previous fit), so rotating back and forth doesn't shrink the drawing.
  Size? _worldSize;
  /// What the drawing is painted over (an AI image), if anything.
  BaseImage? _base;
  /// The paper (chosen per drawing).
  PaperGround _ground = PaperGround.plain;
  PaperGround get ground => _ground;
  set ground(PaperGround g) {
    if (g == _ground) return;
    setState(() => _ground = g);
    widget.onHistoryChanged?.call(); // (a change to save)
  }
  /// The area (drawing coordinates) the last export showed: where an AI
  /// image made from it goes.
  Rect? _lastExport;
  double _scale = 1.0;
  Offset _offset = Offset.zero;
  /// How far the paper is turned (radians); Advanced only. Screen =
  /// rotate(drawing * scale) + offset.
  double _rotation = 0;
  @visibleForTesting
  double get debugRotation => _rotation;

  static Offset _turn(Offset p, double a) {
    if (a == 0) return p;
    final c = math.cos(a), s = math.sin(a);
    return Offset(p.dx * c - p.dy * s, p.dx * s + p.dy * c);
  }
  
  // Two-finger pinch: zoom out for more paper, in for detail, and move it.
  final Map<int, Offset> _touches = {};
  double _pinchScale0 = 1, _pinchDist0 = 1;
  Offset _pinchOffset0 = Offset.zero, _pinchFocus0 = Offset.zero;

  /// Currently selected brush settings
  BrushSettings get brushSettings => _brushSettings;
  /// The drawing as it stands, to reopen later; null when blank.
  CanvasSnapshot? snapshot() {
    finishEditing();
    return (_operationHistory.isEmpty && _base == null) || _worldSize == null
        ? null
        : CanvasSnapshot(
            base: _base,
            ground: _ground,
            crop: _crop,
            paths: List.of(_paths),
            fills: List.of(_fills),
            history: List.of(_operationHistory),
            worldSize: _worldSize!,
            items: List.of(_items),
            itemChanges: List.of(_itemChanges),
            layers: List.of(_layers),
            activeLayer: _activeLayer,
          );
  }

  // ---------------------------------------------------------- text & shapes

  List<CanvasItem?> _items = [];
  final List<ItemChange> _itemChanges = [];
  /// A photo for the fill tool to fill with, instead of its colour.
  ui.Image? fillPhoto;

  /// Advanced drawing: pen strokes repeated about the drawing's centre, and
  /// how much the line is steadied (0 none, 1 most).
  SymmetryMode symmetry = SymmetryMode.off;
  double smoothing = 0;
  Offset? _lastRaw; // where the finger is (smoothing trails behind it)

  // ---------------------------------------------------------- layers

  List<CanvasLayer> _layers = const [CanvasLayer(id: 0, name: 'Layer 1')];
  int _activeLayer = 0;
  bool _maskMode = false;

  /// Bottom to top.
  List<CanvasLayer> get layers => _layers;
  int get activeLayer => _activeLayer;
  /// The pen and eraser edit the current layer's mask (hide / bring back).
  bool get maskMode => _maskMode;
  set maskMode(bool on) {
    deselect();
    setState(() => _maskMode = on);
  }

  void setActiveLayer(int id) {
    deselect();
    setState(() {
      _activeLayer = id;
      _maskMode = false;
    });
  }

  /// A new layer above the current one, which it becomes.
  void addLayer() {
    final id = _layers.map((l) => l.id).reduce(math.max) + 1;
    var n = _layers.length + 1;
    while (_layers.any((l) => l.name == 'Layer $n')) {
      n++;
    }
    final at = _layers.indexWhere((l) => l.id == _activeLayer) + 1;
    deselect();
    setState(() {
      _layers = [..._layers]..insert(at, CanvasLayer(id: id, name: 'Layer $n'));
      _activeLayer = id;
      _maskMode = false;
    });
  }

  /// Removes a layer and everything on it (not the last one).
  void deleteLayer(int id) {
    if (_layers.length < 2) return;
    deselect();
    final at = _layers.indexWhere((l) => l.id == id);
    setState(() {
      _layers = [..._layers]..removeAt(at);
      if (_activeLayer == id) _activeLayer = _layers[math.max(0, at - 1)].id;
      _maskMode = false;
    });
  }

  /// Moves a layer up (+1) or down (-1).
  void moveLayer(int id, int by) {
    final at = _layers.indexWhere((l) => l.id == id);
    final to = (at + by).clamp(0, _layers.length - 1);
    if (to == at) return;
    setState(() => _layers = [..._layers]..removeAt(at)..insert(to, _layers[at]));
  }

  /// Whether a layer has a mask (anything drawn on it).
  bool hasMask(int id) =>
      _paths.any((p) => p.mask && p.layer == id && !p.isEmpty) ||
      _fills.any((f) => f.mask && f.layer == id && !f.isEmpty) ||
      _items.any((i) => i != null && i.mask && i.layer == id);

  /// Removes a layer's mask (undoable): all of the layer shows again.
  void deleteMask(int id) {
    final masks = [for (var i = 0; i < _paths.length; i++) if (_paths[i].mask && _paths[i].layer == id && !_paths[i].isEmpty) i];
    final fills = [for (var i = 0; i < _fills.length; i++) if (_fills[i].mask && _fills[i].layer == id && !_fills[i].isEmpty) i];
    final items = [for (var i = 0; i < _items.length; i++) if (_items[i] case final it? when it.mask && it.layer == id) i];
    if (masks.isEmpty && fills.isEmpty && items.isEmpty) return;
    setState(() {
      _recordGroup(masks, fills, items);
      _applyGroup(
          {for (final i in masks) i: DrawnPath(points: const [], settings: _paths[i].settings, layer: id, mask: true)},
          {for (final i in fills) i: FillOperation(image: _fills[i].image, rect: Rect.zero, layer: id, mask: true)},
          {for (final i in items) i: null});
      if (_activeLayer == id) _maskMode = false;
    });
  }

  /// A small picture of a layer (or of its mask), fitting [size].
  Future<ui.Image?> layerThumbnail(int id, Size size, {bool mask = false}) async {
    final world = _worldSize;
    if (world == null || world.isEmpty) return null;
    final s = math.min(size.width / world.width, size.height / world.height);
    final rec = ui.PictureRecorder();
    final canvas = Canvas(rec);
    if (!mask) canvas.drawPaint(Paint()..color = const Color(0xFFFFFFFF));
    PaintCanvasPainter(
      paths: _paths,
      fills: _fills,
      operationHistory: List.of(_operationHistory),
      items: _items,
      scale: s,
      offset: Offset((size.width - world.width * s) / 2, (size.height - world.height * s) / 2),
      layers: [for (final l in _layers) if (l.id == id) l.copyWith(visible: true, opacity: 1)],
      maskOnly: mask ? id : null,
    ).paint(canvas, size);
    return rec.endRecording().toImage(size.width.ceil(), size.height.ceil());
  }

  void updateLayer(int id, {String? name, bool? visible, double? opacity, LayerBlend? blend}) {
    setState(() => _layers = [
          for (final l in _layers)
            l.id == id ? l.copyWith(name: name, visible: visible, opacity: opacity, blend: blend) : l,
        ]);
  }

  // ---------------------------------------------------------- lasso

  /// What Recolour turns the selection to (the pen's colour).
  Color lassoColour = Colors.black;
  List<Offset>? _lassoLine; // screen points, while drawing the loop
  Set<int> _selPaths = {}, _selFills = {}, _selItems = {};
  Rect? _selBox; // drawing coordinates
  _LassoGesture _lassoGesture = _LassoGesture.none;
  Offset _lassoDownAt = Offset.zero;
  bool _lassoMoved = false;
  LassoAction? _lassoPending;
  int _selHandle = 0;
  Rect? _selBox0;
  Map<int, DrawnPath> _origPaths = {};
  Map<int, FillOperation> _origFills = {};
  Map<int, CanvasItem?> _origItems = {};

  bool get _lassoTool => _brushSettings.style == BrushStyle.select;
  bool get _hasSelection => _selBox != null;
  @visibleForTesting
  ({int paths, int fills, int items}) get debugSelection =>
      (paths: _selPaths.length, fills: _selFills.length, items: _selItems.length);
  @visibleForTesting
  Offset? debugLassoAction(LassoAction a) {
    for (final (pos, action) in _lassoButtons()) {
      if (action == a) return _globalOf(pos);
    }
    return null;
  }
  @visibleForTesting
  Rect? get debugSelectionBox => _selBox;

  void _clearLasso() {
    _lassoLine = null;
    _selPaths = {};
    _selFills = {};
    _selItems = {};
    _selBox = null;
  }

  /// The current versions of what a group edit touches.
  _GroupRedo _currentOf(Map<int, DrawnPath> paths, Map<int, FillOperation> fills, Map<int, CanvasItem?> items) =>
      _GroupRedo({for (final i in paths.keys) i: _paths[i]}, {for (final i in fills.keys) i: _fills[i]},
          {for (final i in items.keys) i: _items[i]});

  void _applyGroup(Map<int, DrawnPath> paths, Map<int, FillOperation> fills, Map<int, CanvasItem?> items) {
    if (paths.isNotEmpty) _paths = List.of(_paths)..setAll(0, [for (var i = 0; i < _paths.length; i++) paths[i] ?? _paths[i]]);
    if (fills.isNotEmpty) _fills = List.of(_fills)..setAll(0, [for (var i = 0; i < _fills.length; i++) fills[i] ?? _fills[i]]);
    if (items.isNotEmpty) {
      _items = [for (var i = 0; i < _items.length; i++) items.containsKey(i) ? items[i] : _items[i]];
    }
  }

  /// Records (for undo) the strokes, fills and items about to change.
  void _recordGroup(Iterable<int> paths, Iterable<int> fills, Iterable<int> items) {
    _itemChanges.add(ItemChange(_operationHistory.length, -1, null,
        groupPaths: {for (final i in paths) i: _paths[i]},
        groupFills: {for (final i in fills) i: _fills[i]},
        groupItems: {for (final i in items) i: _items[i]}));
    _changed();
  }

  static bool _inside(Offset p, List<Offset> poly) {
    var inside = false;
    for (var i = 0, j = poly.length - 1; i < poly.length; j = i++) {
      final a = poly[i], b = poly[j];
      if ((a.dy > p.dy) != (b.dy > p.dy) && p.dx < (b.dx - a.dx) * (p.dy - a.dy) / (b.dy - a.dy) + a.dx) {
        inside = !inside;
      }
    }
    return inside;
  }

  /// Selects what's mostly inside the loop, on the current layer.
  void _selectInside(List<Offset> screenLoop) {
    final poly = screenLoop.map(_toCanvas).toList();
    final paths = <int>{}, fills = <int>{}, items = <int>{};
    Rect? box;
    void grow(Rect r) => box = box == null ? r : box!.expandToInclude(r);
    for (var i = 0; i < _paths.length; i++) {
      final p = _paths[i];
      if (p.isEmpty || p.mask != _maskMode || p.layer != _activeLayer) continue;
      final inCount = p.points.where((q) => _inside(q, poly)).length;
      if (inCount >= p.points.length * 0.6) {
        paths.add(i);
        grow(_pathBounds(p));
      }
    }
    for (var i = 0; i < _fills.length; i++) {
      final f = _fills[i];
      if (f.isEmpty || f.mask != _maskMode || f.layer != _activeLayer || !_inside(f.rect.center, poly)) continue;
      fills.add(i);
      grow(f.rect);
    }
    for (var i = 0; i < _items.length; i++) {
      final it = _items[i];
      if (it == null || it.mask != _maskMode || it.layer != _activeLayer || !_inside(it.bounds.center, poly)) continue;
      items.add(i);
      grow(it.bounds);
    }
    _selPaths = paths;
    _selFills = fills;
    _selItems = items;
    _selBox = box;
  }

  /// [item] moved and scaled by [m] (sizes by [s]).
  static CanvasItem _mapItem(CanvasItem item, Matrix4 m, double s) => switch (item) {
        TextItem t => t.copyWith(origin: MatrixUtils.transformPoint(m, t.origin), fontSize: t.fontSize * s),
        ShapeItem sh => sh.copyWith(
            a: MatrixUtils.transformPoint(m, sh.a), b: MatrixUtils.transformPoint(m, sh.b), strokeWidth: sh.strokeWidth * s),
      };

  /// Applies [m] (scale [s]) to the selection, from how it was when the
  /// gesture began.
  void _transformSelection(Matrix4 m, double s) {
    _applyGroup(
      {for (final e in _origPaths.entries) e.key: e.value.transformed(m, s)},
      {
        for (final e in _origFills.entries)
          e.key: FillOperation(
              image: e.value.image, rect: MatrixUtils.transformRect(m, e.value.rect), layer: e.value.layer, mask: e.value.mask,
              cut: e.value.cut),
      },
      {for (final e in _origItems.entries) e.key: e.value == null ? null : _mapItem(e.value!, m, s)},
    );
    _selBox = MatrixUtils.transformRect(m, _selBox0!);
  }

  /// The drawing's steps, strokes, fills and items as they stand.
  Arrangement _arrangement() =>
      (history: List.of(_operationHistory), paths: List.of(_paths), fills: List.of(_fills), items: List.of(_items));

  void _arrange(Arrangement a) {
    _operationHistory
      ..clear()
      ..addAll(a.history);
    _paths = List.of(a.paths);
    _fills = List.of(a.fills);
    _items = List.of(a.items);
    _dotTimes.clear();
  }

  /// Each history step as (kind, index): 'path' / 'fill' with its index in
  /// the strokes or fills (the n-th such step is the n-th one), 'item' with
  /// the item's index.
  List<(String, int)> _steps() {
    var pi = 0, fi = 0;
    return [
      for (final op in _operationHistory)
        if (op == 'path')
          ('path', pi++)
        else if (op == 'fill')
          ('fill', fi++)
        else if (op.startsWith('item:'))
          ('item', int.parse(op.substring(5)))
        else
          (op, -1),
    ];
  }

  bool _stepSelectedByLasso((String, int) t) => switch (t.$1) {
        'path' => _selPaths.contains(t.$2),
        'fill' => _selFills.contains(t.$2),
        'item' => _selItems.contains(t.$2),
        _ => false,
      };

  /// What a step covers on the current layer (null: nothing, or another
  /// layer, whose order doesn't matter here).
  Rect? _stepArea((String, int) t) {
    switch (t.$1) {
      case 'path':
        final p = _paths[t.$2];
        return p.points.isEmpty || p.layer != _activeLayer ? null : _pathBounds(p);
      case 'fill':
        final f = _fills[t.$2];
        return f.isEmpty || f.layer != _activeLayer ? null : f.rect;
      case 'item':
        final it = _items[t.$2];
        return it == null || it.layer != _activeLayer ? null : it.bounds;
    }
    return null;
  }

  /// Puts the lassoed selection, as one block (its own order kept), in
  /// front of (or behind) the next thing it overlaps. One undo step.
  void _stepGroup({required bool forward}) {
    final box = _selBox;
    if (box == null) return;
    final steps = _steps();
    final sel = [for (final t in steps) if (_stepSelectedByLasso(t)) t];
    final rest = [for (final t in steps) if (!_stepSelectedByLasso(t)) t];
    if (sel.isEmpty) return;
    int restBefore(int pos) => steps.take(pos).where((t) => !_stepSelectedByLasso(t)).length;
    bool overlaps((String, int) t) => _stepArea(t)?.overlaps(box) ?? false;
    int? at;
    if (forward) {
      for (var k = restBefore(steps.lastIndexWhere(_stepSelectedByLasso)); k < rest.length; k++) {
        if (overlaps(rest[k])) {
          at = k + 1;
          break;
        }
      }
    } else {
      for (var k = restBefore(steps.indexWhere(_stepSelectedByLasso)) - 1; k >= 0; k--) {
        if (overlaps(rest[k])) {
          at = k;
          break;
        }
      }
    }
    if (at == null) return; // already in front of (or behind) all it overlaps
    final order = [...rest.take(at), ...sel, ...rest.skip(at)];
    final before = _arrangement();
    final history = <String>[], paths = <DrawnPath>[], fills = <FillOperation>[];
    final selPaths = <int>{}, selFills = <int>{};
    for (final t in order) {
      switch (t.$1) {
        case 'path':
          if (_selPaths.contains(t.$2)) selPaths.add(paths.length);
          paths.add(_paths[t.$2]);
          history.add('path');
        case 'fill':
          if (_selFills.contains(t.$2)) selFills.add(fills.length);
          fills.add(_fills[t.$2]);
          history.add('fill');
        case 'item':
          history.add('item:${t.$2}');
        default:
          history.add(t.$1);
      }
    }
    setState(() {
      _arrange((history: history, paths: paths, fills: fills, items: _items));
      _selPaths = selPaths;
      _selFills = selFills;
      _itemChanges.add(ItemChange(_operationHistory.length, -1, null, arrangement: before));
      _changed();
    });
  }

  /// A copy of the lassoed selection, a little down and to the right, on
  /// top; the copy becomes the selection. One undo step.
  void _duplicateGroup() {
    final box = _selBox;
    if (box == null) return;
    final d = const Offset(18, 18) / _scale;
    final m = Matrix4.translationValues(d.dx, d.dy, 0);
    final before = _arrangement();
    final selPaths = <int>{}, selFills = <int>{}, selItems = <int>{};
    setState(() {
      for (final t in _steps()) {
        if (!_stepSelectedByLasso(t)) continue;
        switch (t.$1) {
          case 'path':
            selPaths.add(_paths.length);
            _paths = [..._paths, _paths[t.$2].transformed(m, 1)];
            _operationHistory.add('path');
          case 'fill':
            final f = _fills[t.$2];
            selFills.add(_fills.length);
            _fills = [..._fills, FillOperation(image: f.image, rect: f.rect.shift(d), layer: f.layer, mask: f.mask, cut: f.cut)];
            _operationHistory.add('fill');
          case 'item':
            final it = _items[t.$2];
            if (it == null) continue;
            selItems.add(_items.length);
            _items = [..._items, it.moved(d)];
            _operationHistory.add('item:${_items.length - 1}');
        }
      }
      _selPaths = selPaths;
      _selFills = selFills;
      _selItems = selItems;
      _selBox = box.shift(d);
      _itemChanges.add(ItemChange(_operationHistory.length, -1, null, arrangement: before));
      _changed();
    });
  }

  /// The buttons above a selection: forward, back, duplicate, Recolour,
  /// Delete, Done.
  List<(Offset, LassoAction)> _lassoButtons() {
    final box = _selBox;
    if (box == null || _lassoGesture == _LassoGesture.draw) return const [];
    final r = _toScreenRect(box);
    const gap = 44.0;
    final w = _canvasSize?.width ?? double.infinity;
    final n = LassoAction.values.length;
    final left = (r.center.dx - gap * (n - 1) / 2).clamp(22.0, math.max(22.0, w - 22 - gap * (n - 1)));
    final y = math.max(18.0, r.top - 28);
    return [for (var k = 0; k < n; k++) (Offset(left + gap * k, y), LassoAction.values[k])];
  }

  void _lassoDown(Offset screen) {
    _lassoDownAt = screen;
    _lassoMoved = false;
    if (_hasSelection) {
      for (final (pos, action) in _lassoButtons()) {
        if ((screen - pos).distance <= 20) {
          _lassoGesture = _LassoGesture.action;
          _lassoPending = action;
          return;
        }
      }
      final corners = _toScreenCorners(_selBox!);
      for (var h = 0; h < 4; h++) {
        if ((screen - corners[h]).distance <= 24) {
          _lassoGesture = _LassoGesture.scale;
          _selHandle = h;
          _beginSelectionEdit();
          return;
        }
      }
      if (_selBox!.contains(_toCanvas(screen))) {
        _lassoGesture = _LassoGesture.move;
        _beginSelectionEdit();
        return;
      }
    }
    // a new loop
    setState(() {
      _clearLasso();
      _lassoLine = [screen];
    });
    _lassoGesture = _LassoGesture.draw;
  }

  void _beginSelectionEdit() {
    _origPaths = {for (final i in _selPaths) i: _paths[i]};
    _origFills = {for (final i in _selFills) i: _fills[i]};
    _origItems = {for (final i in _selItems) i: _items[i]};
    _selBox0 = _selBox;
  }

  void _lassoMove(Offset screen) {
    if (!_lassoMoved && (screen - _lassoDownAt).distance < 6) return;
    _lassoMoved = true;
    switch (_lassoGesture) {
      case _LassoGesture.draw:
        setState(() => _lassoLine = [...?_lassoLine, screen]);
      case _LassoGesture.move:
        final d = _toCanvas(screen) - _toCanvas(_lassoDownAt);
        setState(() => _transformSelection(Matrix4.translationValues(d.dx, d.dy, 0), 1));
      case _LassoGesture.scale:
        final b = _selBox0!;
        final corners = [b.topLeft, b.topRight, b.bottomRight, b.bottomLeft];
        final fixed = corners[(_selHandle + 2) % 4];
        final was = (corners[_selHandle] - fixed).distance;
        final s = ((_toCanvas(screen) - fixed).distance / math.max(1, was)).clamp(0.1, 10.0);
        final m = Matrix4.identity()
          ..translateByDouble(fixed.dx, fixed.dy, 0, 1)
          ..scaleByDouble(s, s, 1, 1)
          ..translateByDouble(-fixed.dx, -fixed.dy, 0, 1);
        setState(() => _transformSelection(m, s));
      default:
        break;
    }
  }

  /// A second finger: the lasso gesture becomes a pinch; undo what it did.
  void _lassoCancel() {
    if (_lassoGesture == _LassoGesture.draw) _lassoLine = null;
    if ((_lassoGesture == _LassoGesture.move || _lassoGesture == _LassoGesture.scale) && _lassoMoved) {
      _applyGroup(_origPaths, _origFills, _origItems);
      _selBox = _selBox0;
    }
    _lassoGesture = _LassoGesture.none;
  }

  /// The loop being drawn, or the selection: its box, corner handles and
  /// buttons (over the canvas, never saved).
  Widget _lassoOverlay() {
    final colour = Theme.of(context).colorScheme.primary;
    final children = <Widget>[];
    final line = _lassoLine;
    if (line != null && line.length > 1) {
      children.add(Positioned.fill(
        child: IgnorePointer(child: CustomPaint(painter: _GuidePainter([
          for (var i = 1; i < line.length; i++) (line[i - 1], line[i]),
        ], colour, solid: true))),
      ));
    }
    final box = _selBox;
    if (box != null) {
      children.add(Positioned.fill(
        child: IgnorePointer(
          child: CustomPaint(
            painter: _SelectionPainter(
              box: _toScreenCorners(box.inflate(4 / _scale)),
              line: null,
              handles: _toScreenCorners(box),
              delete: null,
              colour: colour,
            ),
          ),
        ),
      ));
      const icons = {
        LassoAction.forward: (Icons.flip_to_front, 'Bring forward'),
        LassoAction.back: (Icons.flip_to_back, 'Send back'),
        LassoAction.duplicate: (Icons.content_copy, 'Duplicate selection'),
        LassoAction.recolour: (Icons.format_paint_outlined, 'Recolour'),
        LassoAction.delete: (Icons.delete_outline, 'Delete selection'),
        LassoAction.done: (Icons.check, 'Done'),
      };
      for (final (pos, action) in _lassoButtons()) {
        final (icon, label) = icons[action]!;
        children.add(Positioned(
          left: pos.dx - 17,
          top: pos.dy - 17,
          child: IgnorePointer(
            child: Semantics(
              button: true,
              label: label,
              child: Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: action == LassoAction.recolour && widget.onPickRecolour == null ? lassoColour : colour,
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white, width: 2),
                  boxShadow: const [BoxShadow(color: Colors.black26, blurRadius: 4, offset: Offset(0, 1))],
                ),
                child: Icon(icon, size: 17, color: Colors.white),
              ),
            ),
          ),
        ));
      }
    }
    return Stack(clipBehavior: Clip.hardEdge, children: children);
  }

  void _lassoUp() {
    switch (_lassoGesture) {
      case _LassoGesture.draw:
        final line = _lassoLine;
        setState(() {
          _lassoLine = null;
          if (line != null && line.length > 2) _selectInside(line);
        });
      case _LassoGesture.move:
      case _LassoGesture.scale:
        if (_lassoMoved) {
          // one undo step: back to how it was before this gesture
          _itemChanges.add(ItemChange(_operationHistory.length, -1, null,
              groupPaths: _origPaths, groupFills: _origFills, groupItems: _origItems));
          _changed();
        }
      case _LassoGesture.action:
        if (!_lassoMoved) _lassoAction(_lassoPending!);
      case _LassoGesture.none:
        break;
    }
    _lassoGesture = _LassoGesture.none;
  }

  void _lassoAction(LassoAction a) {
    switch (a) {
      case LassoAction.forward:
        _stepGroup(forward: true);
      case LassoAction.back:
        _stepGroup(forward: false);
      case LassoAction.duplicate:
        _duplicateGroup();
      case LassoAction.done:
        setState(_clearLasso);
      case LassoAction.delete:
        setState(() {
          _recordGroup(_selPaths, _selFills, _selItems);
          _applyGroup(
            {
              for (final i in _selPaths)
                i: DrawnPath(points: const [], settings: _paths[i].settings, layer: _paths[i].layer),
            },
            {
              for (final i in _selFills)
                i: FillOperation(image: _fills[i].image, rect: Rect.zero, layer: _fills[i].layer, mask: _fills[i].mask),
            },
            {for (final i in _selItems) i: null},
          );
          _clearLasso();
        });
      case LassoAction.recolour:
        _recolourSelection();
    }
  }

  /// Recolour: asks for a colour, then repaints the selection in it:
  /// strokes, text, shapes and fills (a fill keeps its shape and
  /// see-through edges; smudges are left as they are).
  Future<void> _recolourSelection() async {
    final pick = widget.onPickRecolour;
    final colour = pick == null ? lassoColour : await pick();
    if (colour == null || !mounted || _selBox == null) return;
    final fills = [for (final i in _selFills) if (_fills[i].cut == null && !_fills[i].isEmpty) i];
    final tinted = <int, FillOperation>{};
    for (final i in fills) {
      final f = _fills[i];
      final rec = ui.PictureRecorder();
      Canvas(rec).drawImage(f.image, Offset.zero, Paint()..colorFilter = ColorFilter.mode(colour, BlendMode.srcIn));
      final img = await rec.endRecording().toImage(f.image.width, f.image.height);
      tinted[i] = FillOperation(image: img, rect: f.rect, layer: f.layer, mask: f.mask);
    }
    if (!mounted) return;
    {
      final lassoColour = colour;
        setState(() {
          _recordGroup(_selPaths, tinted.keys, _selItems);
          _applyGroup(
            {for (final i in _selPaths) i: _paths[i].withSettings(_paths[i].settings.copyWith(color: lassoColour))},
            tinted,
            {
              for (final i in _selItems)
                i: switch (_items[i]) {
                  TextItem t => t.copyWith(color: lassoColour),
                  ShapeItem sh => sh.copyWith(color: lassoColour),
                  null => null,
                },
            },
          );
        });
    }
  }

  // ---------------------------------------------------------- eyedropper

  Completer<Color?>? _picking;
  Offset? _pickDown;
  bool _pickMissed = false; // the last tap found nothing drawn

  /// Waits for a tap on the drawing and returns the colour there: null if
  /// there's nothing drawn there, or it was cancelled.
  Future<Color?> pickColour() {
    _picking?.complete(null);
    final c = Completer<Color?>();
    setState(() {
      _picking = c;
      _pickMissed = false;
    });
    return c.future;
  }

  void cancelPick() {
    _picking?.complete(null);
    if (mounted) setState(() => _picking = null);
  }

  /// What's drawn at a point on the canvas (tests); null if nothing.
  @visibleForTesting
  Future<Color?> debugColourAt(Offset local) => _sampleAt(local);

  /// The drawing's colour at a screen point (as drawn, without the sheet).
  Future<Color?> _sampleAt(Offset screen) async {
    final size = _canvasSize;
    if (size == null) return null;
    final rec = ui.PictureRecorder();
    PaintCanvasPainter(
      paths: _paths,
      fills: _fills,
      operationHistory: List.of(_operationHistory),
      items: _items,
      scale: _scale,
      offset: _offset,
      rotation: _rotation,
      layers: _layers,
      base: _base,
      ground: _ground, // what shows there, paper and its grain included
    ).paint(Canvas(rec), size);
    final w = size.width.ceil(), h = size.height.ceil();
    final image = await rec.endRecording().toImage(w, h);
    final data = await image.toByteData(format: ui.ImageByteFormat.rawStraightRgba);
    final x = screen.dx.round().clamp(0, w - 1), y = screen.dy.round().clamp(0, h - 1);
    if (data == null) return null;
    final i = (y * w + x) * 4;
    if (data.getUint8(i + 3) < 16) return null; // nothing drawn here
    return Color.fromARGB(255, data.getUint8(i), data.getUint8(i + 1), data.getUint8(i + 2));
  }

  Future<void> _finishPick(Offset at) async {
    final c = _picking;
    if (c == null) return;
    final colour = await _sampleAt(at);
    if (!mounted) return;
    if (colour == null) {
      // bare paper: stay ready, and say so
      setState(() => _pickMissed = true);
      return;
    }
    setState(() => _picking = null);
    if (!c.isCompleted) c.complete(colour);
  }

  /// What the text and shape tools put down next.
  TextToolSettings textSettings = const TextToolSettings();
  ShapeToolSettings shapeSettings = const ShapeToolSettings();
  int? _selected;
  bool _editing = false; // the selected text is being typed
  bool _editingIsNew = false;
  CanvasItem? _editStart;
  final TextEditingController _textCtl = TextEditingController();
  final FocusNode _textFocus = FocusNode();

  _ItemGesture _gesture = _ItemGesture.none;
  Offset _downScreen = Offset.zero;
  bool _gestureMoved = false;
  int? _gestureItem;
  CanvasItem? _gestureOrig;
  int _gestureHandle = 0;
  ItemAction? _pendingAction;

  /// The selected text or shape, if any.
  CanvasItem? get selectedItem => _selected == null ? null : _items[_selected!];
  @visibleForTesting
  List<CanvasItem?> get debugItems => _items;
  @visibleForTesting
  bool get debugEditing => _editing;
  /// A drawing point on screen, relative to the canvas, made global (tests).
  @visibleForTesting
  Offset debugToScreen(Offset world) => _globalOf(_toScreen(world));
  @visibleForTesting
  Offset? get debugDeleteButton => debugActionButton(ItemAction.delete);
  @visibleForTesting
  Offset? debugActionButton(ItemAction a) {
    for (final (pos, action) in _actionButtons()) {
      if (action == a) return _globalOf(pos);
    }
    return null;
  }
  @visibleForTesting
  List<String> get debugHistory => List.unmodifiable(_operationHistory);
  // ---------------------------------------------------------- crop

  /// Advanced: the drawing cropped to this (drawing coordinates). Shown and
  /// saved cropped; choosing it again shows the whole drawing.
  Rect? _crop;
  Rect? get crop => _crop;
  bool _cropping = false;
  bool get cropping => _cropping;
  Rect? _cropDraft;
  @visibleForTesting
  Rect? get debugCropDraft => _cropDraft;
  int _cropHandle = -1; // what's being dragged: 0-3 corners, 4-7 edges, 8 the frame

  /// Starts choosing the crop: the frame where it was, or round the marks.
  void startCrop() {
    finishEditing();
    deselect();
    final world = _worldSize == null ? null : Offset.zero & _worldSize!;
    setState(() {
      _cropping = true;
      final draft = _crop ?? _contentBounds(withFills: true)?.inflate(12) ?? world;
      // (kept within the sheet, so every edge can be reached)
      _cropDraft = draft != null && world != null && draft.overlaps(world) ? draft.intersect(world) : draft;
    });
  }

  /// Ends choosing: keep the frame ([apply]), or leave things as they were.
  void finishCrop({required bool apply}) {
    setState(() {
      if (apply && _cropDraft != null) _crop = _cropDraft;
      _cropping = false;
      _cropDraft = null;
    });
  }

  /// No crop: the whole drawing again.
  void removeCrop() {
    setState(() {
      _crop = null;
      _cropping = false;
      _cropDraft = null;
    });
  }

  Widget _cropEditor() {
    final r = _cropDraft!;
    final screen = Rect.fromPoints(_toScreen(r.topLeft), _toScreen(r.bottomRight));
    final colour = Theme.of(context).colorScheme.primary;
    int handleAt(Offset p) {
      final corners = [screen.topLeft, screen.topRight, screen.bottomRight, screen.bottomLeft];
      for (var i = 0; i < 4; i++) {
        if ((p - corners[i]).distance < 36) return i;
      }
      if ((p.dy - screen.top).abs() < 24 && p.dx > screen.left && p.dx < screen.right) return 4;
      if ((p.dx - screen.right).abs() < 24 && p.dy > screen.top && p.dy < screen.bottom) return 5;
      if ((p.dy - screen.bottom).abs() < 24 && p.dx > screen.left && p.dx < screen.right) return 6;
      if ((p.dx - screen.left).abs() < 24 && p.dy > screen.top && p.dy < screen.bottom) return 7;
      return screen.contains(p) ? 8 : -1;
    }

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      // (where the finger went down picks the handle, not where the drag
      // was recognised a little way on)
      dragStartBehavior: DragStartBehavior.down,
      onPanStart: (d) => _cropHandle = handleAt(d.localPosition),
      onPanEnd: (_) => _cropHandle = -1,
      onPanUpdate: (d) {
        if (_cropHandle < 0) return;
        final w = _turn(d.delta, -_rotation) / _scale; // in drawing units
        final c = _cropDraft!;
        var l = c.left, t = c.top, rr = c.right, bb = c.bottom;
        final h = _cropHandle;
        if (h == 8) {
          l += w.dx;
          rr += w.dx;
          t += w.dy;
          bb += w.dy;
        } else {
          if (h == 0 || h == 3 || h == 7) l += w.dx;
          if (h == 1 || h == 2 || h == 5) rr += w.dx;
          if (h == 0 || h == 1 || h == 4) t += w.dy;
          if (h == 2 || h == 3 || h == 6) bb += w.dy;
        }
        const least = 40.0;
        if (rr - l < least || bb - t < least) return;
        setState(() => _cropDraft = Rect.fromLTRB(l, t, rr, bb));
      },
      child: CustomPaint(size: Size.infinite, painter: _CropPainter(screen, colour)),
    );
  }

  /// While text is being typed: its box on screen (global; the lines so far,
  /// and a line to come), so the page can lift the sheet clear of the
  /// keyboard. Null when not typing.
  Rect? get typingRect {
    final item = selectedItem;
    if (!_editing || item is! TextItem) return null;
    final o = _globalOf(_toScreen(item.origin));
    final lines = '\n'.allMatches(_textCtl.text).length + 2;
    final h = item.fontSize * _scale * 1.35 * lines;
    return Rect.fromLTWH(o.dx, o.dy, 1, h);
  }

  Offset _globalOf(Offset local) {
    final box = context.findRenderObject() as RenderBox?;
    return box == null ? local : box.localToGlobal(local);
  }

  bool get _itemTool =>
      _brushSettings.style == BrushStyle.text || _brushSettings.style == BrushStyle.shape;

  /// Replaces the selected item (e.g. restyled from its panel), for undo.
  void updateSelected(CanvasItem Function(CanvasItem) change) {
    final i = _selected;
    final item = i == null ? null : _items[i];
    if (i == null || item == null) return;
    final next = change(item);
    setState(() {
      if (!(_editing && _editingIsNew)) _record(i, item);
      _items = List.of(_items)..[i] = next;
    });
  }

  void _record(int index, CanvasItem? previous) {
    _itemChanges.add(ItemChange(_operationHistory.length, index, previous));
    _changed();
  }

  void _setItem(int index, CanvasItem? item) => _items = List.of(_items)..[index] = item;

  /// Adds an item (an undoable step) and returns its index.
  int _addItem(CanvasItem item) {
    _items = [..._items, item];
    _operationHistory.add('item:${_items.length - 1}');
    _changed();
    return _items.length - 1;
  }

  // ---------------------------------------------------------- redo

  /// What undo took away, newest last, so redo can put it back: a stroke,
  /// a fill, an item, an item's content, or an item's move in the order.
  final List<Object> _redo = [];
  bool _redoing = false;

  bool get canUndo => _operationHistory.isNotEmpty;
  bool get canRedo => _redo.isNotEmpty;

  /// Something new was done: what was undone can no longer be redone.
  void _changed() {
    if (!_redoing) _redo.clear();
    widget.onHistoryChanged?.call();
  }

  void redo() {
    finishEditing();
    if (_redo.isEmpty) return;
    _dotTimes.clear();
    setState(() {
      _selected = null;
      _redoing = true;
      final r = _redo.removeLast();
      switch (r) {
        case DrawnPath p:
          _paths = [..._paths, p];
          _operationHistory.add('path');
        case FillOperation f:
          _fills = [..._fills, f];
          _operationHistory.add('fill');
        case CanvasItem item:
          _addItem(item);
        case (int index, CanvasItem? value):
          _record(index, _items[index]);
          _setItem(index, value);
        case (int from, int to, int index):
          _reorder(index, from, to);
        case _ArrangementRedo a:
          final before = _arrangement();
          _arrange(a.to);
          _itemChanges.add(ItemChange(_operationHistory.length, -1, null, arrangement: before));
          _changed();
          _clearLasso();
        case _GroupRedo g:
          _recordGroup(g.paths.keys, g.fills.keys, g.items.keys);
          _applyGroup(g.paths, g.fills, g.items);
      }
      _redoing = false;
    });
    widget.onHistoryChanged?.call();
  }

  // ---------------------------------------------------------- order

  /// Moves an item's step in the history from [from] to [to] (undoable).
  void _reorder(int index, int from, int to) {
    final op = _operationHistory.removeAt(from);
    _operationHistory.insert(to, op);
    _itemChanges.add(ItemChange(_operationHistory.length, index, null, moveFrom: from, moveTo: to));
    _changed();
  }

  Rect _pathBounds(DrawnPath p) {
    var b = Rect.fromPoints(p.points.first, p.points.first);
    for (final q in p.points) {
      b = b.expandToInclude(Rect.fromPoints(q, q));
    }
    b = b.inflate(math.max(p.settings.size + 2, nibReach(p.settings))); // a brush can be wider than its size
    if (p.symmetry == SymmetryMode.off) return b;
    // and its mirrored / rotated copies
    var all = b;
    for (final m in p.symmetry.transforms(p.centre)) {
      for (final corner in [b.topLeft, b.topRight, b.bottomLeft, b.bottomRight]) {
        final t = MatrixUtils.transformPoint(m, corner);
        all = all.expandToInclude(Rect.fromPoints(t, t));
      }
    }
    return all;
  }

  /// What the history step at [pos] covers (drawing coordinates).
  Rect? _stepBounds(int pos) {
    final op = _operationHistory[pos];
    if (op.startsWith('item:')) return _items[int.parse(op.substring(5))]?.bounds;
    var n = 0;
    for (var i = 0; i < pos; i++) {
      if (_operationHistory[i] == op) n++;
    }
    if (op == 'path') return n < _paths.length && _paths[n].points.isNotEmpty ? _pathBounds(_paths[n]) : null;
    if (op == 'fill') return n < _fills.length ? _fills[n].rect : null;
    return null;
  }

  /// Puts the selected item in front of (or behind) the next thing it
  /// overlaps, so each tap visibly changes something.
  void _stepSelected({required bool forward}) {
    final i = _selected;
    final item = i == null ? null : _items[i];
    if (i == null || item == null) return;
    final pos = _operationHistory.indexOf('item:$i');
    if (pos < 0) return;
    final b = item.bounds;
    int? target;
    if (forward) {
      for (var q = pos + 1; q < _operationHistory.length; q++) {
        final o = _stepBounds(q);
        if (o != null && o.overlaps(b)) {
          target = q;
          break;
        }
      }
    } else {
      for (var q = pos - 1; q >= 0; q--) {
        final o = _stepBounds(q);
        if (o != null && o.overlaps(b)) {
          target = q;
          break;
        }
      }
    }
    if (target == null) return; // already in front (or behind) of all it overlaps
    setState(() => _reorder(i, pos, target!));
  }

  void _duplicateSelected() {
    final item = selectedItem;
    if (item == null) return;
    setState(() => _selected = _addItem(item.moved(Offset(18, 18) / _scale)));
  }

  void _deleteSelected() {
    final i = _selected;
    if (i == null || _items[i] == null) return;
    setState(() {
      _record(i, _items[i]);
      _setItem(i, null);
      _selected = null;
    });
  }

  /// The buttons above the selected item: forward, back, duplicate, delete
  /// (none while a text is being typed: its "Aa" button sits there).
  List<(Offset, ItemAction)> _actionButtons() {
    final row = _deleteButtonAt();
    if (row == null || _editing || !widget.itemActions) return const [];
    const gap = 40.0;
    final w = _canvasSize?.width ?? double.infinity;
    final n = ItemAction.values.length;
    var left = row.dx - gap * (n - 1) / 2;
    // keep the row on screen
    left = left.clamp(20.0, math.max(20.0, w - 20 - gap * (n - 1)));
    return [for (var k = 0; k < n; k++) (Offset(left + gap * k, row.dy), ItemAction.values[k])];
  }

  /// Ends typing: an empty text is removed, a changed one recorded.
  void finishEditing() {
    if (!_editing) return;
    final i = _selected!;
    final item = _items[i] as TextItem;
    final empty = item.text.trim().isEmpty;
    setState(() {
      if (_editingIsNew) {
        if (empty) {
          // nothing typed: as if it was never added
          _items = List.of(_items)..removeLast();
          _operationHistory.removeLast();
          _selected = null;
        }
      } else if (empty) {
        _setItem(i, null);
        _record(i, _editStart);
        _selected = null;
      } else if ((_editStart as TextItem).text != item.text) {
        _record(i, _editStart);
      }
      _editing = false;
      _editingIsNew = false;
    });
    _textFocus.unfocus();
  }

  void deselect() {
    finishEditing();
    if (_selected != null) setState(() => _selected = null);
  }

  void _startEditing(int index, {required bool isNew}) {
    final item = _items[index] as TextItem;
    _selected = index;
    _editing = true;
    _editingIsNew = isNew;
    _editStart = item;
    _textCtl.text = item.text;
    _textCtl.selection = TextSelection.collapsed(offset: item.text.length);
    // keep the text clear of the keyboard: move the paper so it sits in
    // the top third of the canvas
    final view = _canvasSize;
    if (view != null) {
      final y = _toScreen(item.origin).dy;
      if (y > view.height * 0.35) _offset -= Offset(0, y - view.height * 0.25);
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _editing) _textFocus.requestFocus();
    });
  }

  void _onTextChanged() {
    if (!_editing || _selected == null) return;
    final item = _items[_selected!];
    if (item is TextItem && item.text != _textCtl.text) {
      setState(() => _setItem(_selected!, item.copyWith(text: _textCtl.text)));
    }
  }

  /// Screen rectangle of a drawing-coordinates rectangle.
  /// The screen box around a drawing rectangle (turned with the paper).
  Rect _toScreenRect(Rect r) {
    final cs = _toScreenCorners(r);
    var b = Rect.fromPoints(cs[0], cs[0]);
    for (final c in cs) {
      b = b.expandToInclude(Rect.fromPoints(c, c));
    }
    return b;
  }

  /// A drawing rectangle's corners on screen: top-left, top-right,
  /// bottom-right, bottom-left.
  List<Offset> _toScreenCorners(Rect r) =>
      [r.topLeft, r.topRight, r.bottomRight, r.bottomLeft].map(_toScreen).toList();
  Offset _toScreen(Offset p) => _turn(p * _scale, _rotation) + _offset;

  /// The selected item's handles on screen: shape corners (a line's two
  /// ends), or a text's bottom-right corner (it scales the text).
  List<Offset> _handles() {
    final item = selectedItem;
    if (item == null || _editing) return const [];
    if (item is ShapeItem) {
      if (item.kind.isLine) return [_toScreen(item.a), _toScreen(item.b)];
      return item.corners.map(_toScreen).toList();
    }
    return [_toScreenCorners(item.bounds)[2]]; // the text's bottom-right corner
  }

  /// Advanced: the selected shape's slant handles on screen, midway along
  /// its edges (top, right, bottom, left); none for a line, or when the
  /// shape is too small on screen to tell them from the corners.
  List<Offset> _skewHandles() {
    final item = selectedItem;
    if (!widget.allowSkew || _editing || item is! ShapeItem || item.kind.isLine) return const [];
    final r = item.rect;
    if (r.width * _scale < 72 || r.height * _scale < 72) return const [];
    return item.edgeMiddles.map(_toScreen).toList();
  }

  /// Handle numbers from here on are slant handles (top, right, bottom, left).
  static const _skewHandle0 = 10;

  /// Carries on typing after the text panel closes.
  void resumeEditing() {
    if (_editing) _textFocus.requestFocus();
  }

  /// Where the "Aa" button sits on a text being typed (screen): where the
  /// delete button goes otherwise.
  Offset? _styleButton() => _editing && widget.onTextStyle != null ? _deleteButtonAt() : null;

  Offset? _deleteButtonAt() {
    final item = selectedItem;
    if (item == null) return null;
    final r = _toScreenRect(item.bounds);
    // above the item's middle, kept on screen (a long line runs off it)
    final w = _canvasSize?.width ?? r.right;
    return Offset(r.center.dx.clamp(22.0, math.max(22.0, w - 22)), math.max(16, r.top - 26));
  }


  /// The topmost item of the current tool's kind under a screen point.
  int? _itemAt(Offset screen) {
    final w = _toCanvas(screen);
    final wantText = _brushSettings.style == BrushStyle.text;
    final order = <int>[
      for (final op in _operationHistory)
        if (op.startsWith('item:')) int.parse(op.substring(5)),
    ];
    for (final i in order.reversed) {
      final item = _items[i];
      if (item == null || (item is TextItem) != wantText || item.layer != _activeLayer || item.mask != _maskMode) continue;
      if (item.hits(w, 14 / _scale)) return i;
    }
    return null;
  }

  void _itemDown(Offset screen) {
    _downScreen = screen;
    _gestureMoved = false;
    _gestureItem = null;
    _gestureOrig = null;
    final style = _styleButton();
    if (style != null && (screen - style).distance <= 22) {
      _gesture = _ItemGesture.none; // the button handles it
      return;
    }
    if (_selected != null && !_editing) {
      for (final (pos, action) in _actionButtons()) {
        if ((screen - pos).distance <= 19) {
          _gesture = _ItemGesture.action;
          _pendingAction = action;
          return;
        }
      }
      final hs = _handles();
      for (var h = 0; h < hs.length; h++) {
        if ((screen - hs[h]).distance <= 24) {
          _gesture = _ItemGesture.resize;
          _gestureItem = _selected;
          _gestureOrig = _items[_selected!];
          _gestureHandle = h;
          return;
        }
      }
      final ks = _skewHandles();
      for (var h = 0; h < ks.length; h++) {
        if ((screen - ks[h]).distance <= 22) {
          _gesture = _ItemGesture.resize;
          _gestureItem = _selected;
          _gestureOrig = _items[_selected!];
          _gestureHandle = _skewHandle0 + h;
          return;
        }
      }
    }
    final hit = _itemAt(screen);
    if (hit != null) {
      if (_editing && hit == _selected) {
        _gesture = _ItemGesture.none; // the editor places the cursor
        return;
      }
      _gesture = _ItemGesture.move;
      _gestureItem = hit;
      _gestureOrig = _items[hit];
      return;
    }
    _gesture = _brushSettings.style == BrushStyle.shape ? _ItemGesture.create : _ItemGesture.tapEmpty;
  }

  void _itemMove(Offset screen) {
    if (!_gestureMoved && (screen - _downScreen).distance < 6) return;
    final firstMove = !_gestureMoved;
    _gestureMoved = true;
    final w = _toCanvas(screen);
    final w0 = _toCanvas(_downScreen);
    switch (_gesture) {
      case _ItemGesture.move:
        if (firstMove) {
          finishEditing();
          if (_items[_gestureItem!] == null) return; // an emptied text went away
          _selected = _gestureItem;
        }
        setState(() => _setItem(_gestureItem!, _gestureOrig!.moved(w - w0)));
      case _ItemGesture.resize:
        setState(() => _setItem(_gestureItem!, _resized(_gestureOrig!, _gestureHandle, w)));
      case _ItemGesture.create:
        if (firstMove) {
          finishEditing();
          final st = shapeSettings;
          setState(() {
            _gestureItem = _addItem(ShapeItem(
                kind: st.kind, a: w0, b: w0, color: st.color, opacity: st.opacity,
                filled: st.filled, strokeWidth: st.strokeWidth,
                fillPhoto: st.fillsWithPhoto && !_maskMode ? st.photo : null, layer: _activeLayer, mask: _maskMode));
            _selected = _gestureItem;
          });
          _gestureOrig = _items[_gestureItem!];
          _gestureHandle = 2; // drawn by its far corner (the end, for a line)
        }
        setState(() => _setItem(_gestureItem!, _resized(_gestureOrig!, _gestureHandle, w)));
      default:
        break;
    }
  }

  void _itemUp() {
    switch (_gesture) {
      case _ItemGesture.action:
        if (!_gestureMoved) {
          switch (_pendingAction) {
            case ItemAction.forward:
              _stepSelected(forward: true);
            case ItemAction.back:
              _stepSelected(forward: false);
            case ItemAction.duplicate:
              _duplicateSelected();
            case ItemAction.delete:
              _deleteSelected();
            case null:
              break;
          }
        }
      case _ItemGesture.move:
        if (_gestureMoved) {
          setState(() => _record(_gestureItem!, _gestureOrig));
        } else {
          // a tap on an item: select it; a text opens for typing
          finishEditing();
          final i = _gestureItem!;
          if (_items[i] == null) break;
          setState(() {
            _selected = i;
            if (_items[i] is TextItem) _startEditing(i, isNew: false);
          });
        }
      case _ItemGesture.resize:
        if (_gestureMoved) setState(() => _record(_gestureItem!, _gestureOrig));
      case _ItemGesture.create:
        if (_gestureMoved) break;
        if (_selected != null || !widget.placeOnTap) {
          deselect(); // a tap off the selection just ends it
          break;
        }
        // a sticker, about a thumb's width, where the finger was
        final st = shapeSettings;
        final side = 120 / _scale, k = st.kind.aspect;
        final size = k >= 1 ? Size(side * math.min(k, 1.6), side * math.min(k, 1.6) / k) : Size(side * k, side);
        final at = Rect.fromCenter(center: _toCanvas(_downScreen), width: size.width, height: size.height);
        setState(() => _selected = _addItem(ShapeItem(
            kind: st.kind, a: at.topLeft, b: at.bottomRight, color: st.color, opacity: st.opacity,
            filled: st.filled, strokeWidth: st.strokeWidth, layer: _activeLayer, mask: _maskMode)));
      case _ItemGesture.tapEmpty:
        if (_selected != null || _editing) {
          deselect(); // a tap off the selection just ends it
        } else {
          final t = textSettings;
          final w = _toCanvas(_downScreen);
          setState(() {
            final i = _addItem(TextItem(
                text: '',
                origin: w - Offset(0, t.size * 0.6),
                fontSize: t.size,
                color: t.color,
                opacity: t.opacity,
                font: t.font,
                bold: t.bold,
                italic: t.italic,
                layer: _activeLayer,
                mask: _maskMode));
            _startEditing(i, isNew: true);
          });
        }
      case _ItemGesture.none:
        break;
    }
    _gesture = _ItemGesture.none;
  }

  /// A second finger: the item gesture becomes a pinch; undo what it did.
  void _itemCancel() {
    if (_gesture == _ItemGesture.create && _gestureMoved && _gestureItem != null) {
      _items = List.of(_items)..removeLast();
      _operationHistory.removeLast();
      _selected = null;
    } else if ((_gesture == _ItemGesture.move || _gesture == _ItemGesture.resize) &&
        _gestureMoved && _gestureItem != null) {
      _setItem(_gestureItem!, _gestureOrig);
    }
    _gesture = _ItemGesture.none;
  }

  /// [item] with handle [h] dragged to [w] (drawing coordinates).
  CanvasItem _resized(CanvasItem item, int h, Offset w) {
    if (item is ShapeItem) {
      if (item.kind.isLine) return h == 0 ? item.copyWith(a: w) : item.copyWith(b: w);
      if (h >= _skewHandle0) return _slanted(item, h - _skewHandle0, w);
      // resized in the shape's own (unslanted) box: the opposite corner
      // stays put on the paper
      final r = item.rect;
      final corners = [r.topLeft, r.topRight, r.bottomRight, r.bottomLeft];
      final fixed = corners[(h + 2) % 4];
      var d = item.unslant(w) - fixed;
      if (item.kind.keepsSquare) {
        final side = math.max(d.dx.abs(), d.dy.abs());
        d = Offset(side * (d.dx < 0 ? -1 : 1), side * (d.dy < 0 ? -1 : 1));
      }
      // the slant is about the centre, which moved: shift so the fixed
      // corner is drawn where it was
      final shift = item.shearOf(Rect.fromPoints(fixed, fixed + d).center - r.center);
      return item.copyWith(a: fixed + shift, b: fixed + d + shift);
    }
    final t = item as TextItem;
    // the text scales about its top-left corner, following the handle
    final b = t.bounds;
    final was = (b.bottomRight - b.topLeft).distance;
    final now = (w - b.topLeft).distance;
    final size = (t.fontSize * now / math.max(1, was)).clamp(6.0, 400.0);
    return t.copyWith(fontSize: size);
  }

  /// [item] slanted by its edge handle [edge] (0 top, 1 right, 2 bottom,
  /// 3 left) dragged to [w]: that edge slides along itself, following the
  /// finger, and the opposite edge stays put.
  static ShapeItem _slanted(ShapeItem item, int edge, Offset w) {
    final r = item.rect;
    final c = r.center;
    double k;
    Offset shift;
    if (edge == 0 || edge == 2) {
      if (r.height < 1) return item;
      final h = r.height;
      // x of the opposite edge's middle (fixed), and of the finger
      final opp = edge == 0 ? c.dx + item.skewX * h / 2 : c.dx - item.skewX * h / 2;
      k = edge == 0 ? (opp - w.dx) / h : (w.dx - opp) / h;
      shift = Offset((w.dx + opp) / 2 - c.dx, 0);
      if (!_slantOk(k, item.skewY)) return item;
      return item.copyWith(a: item.a + shift, b: item.b + shift, skewX: k);
    }
    if (r.width < 1) return item;
    final wd = r.width;
    final opp = edge == 1 ? c.dy - item.skewY * wd / 2 : c.dy + item.skewY * wd / 2;
    k = edge == 1 ? (w.dy - opp) / wd : (opp - w.dy) / wd;
    shift = Offset(0, (w.dy + opp) / 2 - c.dy);
    if (!_slantOk(item.skewX, k)) return item;
    return item.copyWith(a: item.a + shift, b: item.b + shift, skewY: k);
  }

  /// A slant that keeps the shape a shape (not folded flat): at most 3 to 1
  /// each way.
  static bool _slantOk(double kx, double ky) => kx.abs() <= 3 && ky.abs() <= 3 && 1 - kx * ky >= 0.2;

  /// The selection box, handles and delete button, and the text editor:
  /// over the canvas, outside what is saved or flood-filled.
  Widget _itemOverlay() {
    final item = selectedItem;
    if (item == null) return const SizedBox.shrink();
    // the item's box, turned with the paper (a slanted shape: slanted too)
    final box = item is ShapeItem && item.skewed
        ? ShapeItem(kind: item.kind, a: item.rect.topLeft, b: item.rect.bottomRight, color: item.color,
                skewX: item.skewX, skewY: item.skewY)
            .corners
            .map(_toScreen)
            .toList()
        : _toScreenCorners(item.bounds.inflate(6 / _scale));
    final children = <Widget>[
      Positioned.fill(
        child: IgnorePointer(
          child: CustomPaint(
            painter: _SelectionPainter(
              box: box,
              line: item is ShapeItem && item.kind.isLine
                  ? (_toScreen(item.a), _toScreen(item.b))
                  : null,
              handles: _handles(),
              skewHandles: _skewHandles(),
              delete: null,
              colour: Theme.of(context).colorScheme.primary,
            ),
          ),
        ),
      ),
    ];
    // forward, back, duplicate, delete (the canvas's touch handling acts on
    // them; these only show them)
    const icons = {
      ItemAction.forward: (Icons.flip_to_front, 'Bring forward'),
      ItemAction.back: (Icons.flip_to_back, 'Send back'),
      ItemAction.duplicate: (Icons.content_copy, 'Duplicate'),
      ItemAction.delete: (Icons.close, 'Delete'),
    };
    final colour = Theme.of(context).colorScheme.primary;
    for (final (pos, action) in _actionButtons()) {
      final (icon, label) = icons[action]!;
      children.add(Positioned(
        left: pos.dx - 16,
        top: pos.dy - 16,
        child: IgnorePointer(
          child: Semantics(
            button: true,
            label: label,
            child: Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(
                color: colour,
                shape: BoxShape.circle,
                boxShadow: const [BoxShadow(color: Colors.black26, blurRadius: 4, offset: Offset(0, 1))],
              ),
              child: Icon(icon, size: 17, color: Colors.white),
            ),
          ),
        ),
      ));
    }
    final style = _styleButton();
    if (style != null) {
      children.add(Positioned(
        left: style.dx - 18,
        top: style.dy - 18,
        child: Semantics(
          button: true,
          label: 'Text style',
          child: GestureDetector(
            onTap: widget.onTextStyle,
            child: Container(
              width: 36,
              height: 36,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.primary,
                shape: BoxShape.circle,
              ),
              child: const Text('Aa',
                  style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 14)),
            ),
          ),
        ),
      ));
    }
    if (_editing && item is TextItem) {
      final o = _toScreen(item.origin);
      children.add(Positioned(
        left: o.dx,
        top: o.dy,
        // turned with the paper; wide enough never to wrap, like the drawn text
        child: Transform.rotate(
          angle: _rotation,
          alignment: Alignment.topLeft,
          child: SizedBox(
          width: 4000,
          child: EditableText(
            controller: _textCtl,
            focusNode: _textFocus,
            style: item.style.copyWith(fontSize: item.fontSize * _scale),
            cursorColor: item.color,
            backgroundCursorColor: Colors.grey,
            selectionColor: item.color.withValues(alpha: 0.25),
            maxLines: null,
            keyboardType: TextInputType.multiline,
            textCapitalization: TextCapitalization.sentences,
            textScaler: TextScaler.noScaling, // as drawn
            autocorrect: true,
          ),
        ),
        ),
      ));
    }
    return Stack(clipBehavior: Clip.hardEdge, children: children);
  }

  @override
  void initState() {
    super.initState();
    _textCtl.addListener(_onTextChanged);
    final initial = widget.initial;
    if (initial != null) {
      // carry on an earlier drawing: same strokes, fills, text, shapes and
      // frame; the first layout fits it to this screen
      _paths = List.of(initial.paths);
      _fills = List.of(initial.fills);
      _operationHistory.addAll(initial.history);
      _worldSize = initial.worldSize;
      _base = initial.base;
      _ground = initial.ground;
      _crop = initial.crop;
      _items = List.of(initial.items);
      _itemChanges.addAll(initial.itemChanges);
      if (initial.layers != null && initial.layers!.isNotEmpty) {
        _layers = List.of(initial.layers!);
        _activeLayer = _layers.any((l) => l.id == initial.activeLayer) ? initial.activeLayer : _layers.last.id;
      }
    }
    PaintCanvasPainter.ensurePencilGrain().then((_) {
      if (mounted) setState(() {});
    });
    PaperGround.ensureTiles().then((_) {
      if (mounted) setState(() {});
    });
  }

  /// A stylus's real pressure (0-1), or null where there's none to measure
  /// (fingers on phones report a fixed value).
  static double? _stylusPressure(PointerEvent e) {
    final stylus = e.kind == PointerDeviceKind.stylus || e.kind == PointerDeviceKind.invertedStylus;
    if (!stylus || e.pressureMax <= e.pressureMin) return null;
    return ((e.pressure - e.pressureMin) / (e.pressureMax - e.pressureMin)).clamp(0.0, 1.0);
  }

  set brushSettings(BrushSettings settings) {
    // another tool: finish with any selected text or shape, or lasso selection
    if (settings.style != _brushSettings.style) {
      deselect();
      _clearLasso();
    }
    setState(() => _brushSettings = settings);
  }

  @override
  void dispose() {
    _textCtl.dispose();
    _textFocus.dispose();
    super.dispose();
  }

  /// Currently selected color (convenience accessor)
  Color get currentColor => _brushSettings.color;
  set currentColor(Color color) => setState(() {
    _brushSettings = _brushSettings.copyWith(color: color);
  });

  /// Currently selected brush style (convenience accessor)
  BrushStyle get currentBrushStyle => _brushSettings.style;
  set currentBrushStyle(BrushStyle style) => setState(() {
    _brushSettings = _brushSettings.copyWith(style: style, size: style.defaultSize);
  });

  /// Clear the canvas
  void clear() {
    // started again: the replay starts again too
    rounds.clear();
    _dotTimes.clear();
    setState(() {
      _paths.clear();
      _fills.clear();
      _operationHistory.clear();
      _items = [];
      _itemChanges.clear();
      _redo.clear();
      _base = null;
      _layers = const [CanvasLayer(id: 0, name: 'Layer 1')];
      _activeLayer = 0;
      _maskMode = false;
      _selected = null;
      _editing = false;
      _currentPath = null;
      // a blank canvas starts a fresh drawing frame at the current size
      if (_canvasSize != null) _fitTo(_canvasSize!);
    });
  }

  /// Paint over [png] from now on (an AI image made from this drawing): it
  /// takes the place of everything drawn, laid where the drawing was when
  /// it was last exported, and the drawing carries on from there.
  /// The drawing as it was each time it was painted over an AI image
  /// (this visit), oldest first: with the final drawing, they replay how
  /// it was made, the AI images in between (shared story videos).
  final List<CanvasSnapshot> rounds = [];

  Future<void> paintOver(Uint8List png) async {
    finishEditing();
    final before = snapshot();
    if (before != null) rounds.add(before);
    final area = _lastExport ?? _contentBounds(withFills: true) ?? (_worldSize == null ? null : Offset.zero & _worldSize!);
    if (area == null) return;
    final decoded = await BaseImage.decode(png, area);
    final img = decoded.image;
    final base = BaseImage(img, png, BaseImage.fitted(Size(img.width.toDouble(), img.height.toDouble()), area));
    if (!mounted) return;
    _dotTimes.clear();
    setState(() {
      _paths.clear();
      _fills.clear();
      _operationHistory.clear();
      _items = [];
      _itemChanges.clear();
      _redo.clear();
      _layers = const [CanvasLayer(id: 0, name: 'Layer 1')];
      _activeLayer = 0;
      _maskMode = false;
      _selected = null;
      _editing = false;
      _currentPath = null;
      _base = base;
      if (_canvasSize != null) _fitTo(_canvasSize!);
    });
    widget.onHistoryChanged?.call();
  }

  /// Painted over an AI image.
  bool get hasBase => _base != null;

  /// Undo last stroke or fill (in order of creation)
  void undo() {
    finishEditing();
    if (_operationHistory.isEmpty) return;
    _dotTimes.clear();
    
    setState(() {
      _selected = null;
      // the latest edit to a text or shape, if nothing was added since
      if (_itemChanges.isNotEmpty && _itemChanges.last.at == _operationHistory.length) {
        final c = _itemChanges.removeLast();
        if (c.isArrangement) {
          _redo.add(_ArrangementRedo(_arrangement()));
          _arrange(c.arrangement!);
          _clearLasso();
        } else if (c.isGroup) {
          _redo.add(_currentOf(c.groupPaths!, c.groupFills!, c.groupItems!));
          _applyGroup(c.groupPaths!, c.groupFills!, c.groupItems!);
          _clearLasso();
        } else if (c.isReorder) {
          final op = _operationHistory.removeAt(c.moveTo!);
          _operationHistory.insert(c.moveFrom!, op);
          _redo.add((c.moveFrom!, c.moveTo!, c.index));
        } else {
          _redo.add((c.index, _items[c.index]));
          _setItem(c.index, c.previous);
        }
        return;
      }
      final lastOp = _operationHistory.removeLast();
      if (lastOp.startsWith('item:') && _items.isNotEmpty) {
        _redo.add(_items.last!);
        _items = List.of(_items)..removeLast();
      } else if (lastOp == 'path' && _paths.isNotEmpty) {
        // Create new list to force repaint (list identity change)
        _redo.add(_paths.last);
        _paths.removeLast();
        _paths = List.from(_paths);
      } else if (lastOp == 'fill' && _fills.isNotEmpty) {
        _redo.add(_fills.last);
        _fills.removeLast();
        _fills = List.from(_fills);
      }
      // undone back to nothing: a fresh drawing frame at the current size
      if (_operationHistory.isEmpty && _canvasSize != null) {
        _fitTo(_canvasSize!);
      }
    });
    widget.onHistoryChanged?.call();
  }

  /// Export canvas as PNG bytes
  Future<Uint8List?> export() async {
    finishEditing();
    // The whole drawing, not just what's on screen (parts may be zoomed or
    // panned out of view). Cropped to the marks afterwards.
    try {
      final bounds = _crop ??
          (_contentBounds(withFills: true) ?? (_worldSize == null ? null : Offset.zero & _worldSize!))?.inflate(4);
      if (bounds == null || bounds.isEmpty) return null;
      _lastExport = bounds;
      // about twice the on-screen resolution, capped for very large drawings
      var ratio = 2.0 * _scale.clamp(0.5, 1.0);
      final longest = bounds.longestSide * ratio;
      if (longest > 4096) ratio *= 4096 / longest;
      final size = Size((bounds.width * ratio).ceilToDouble(), (bounds.height * ratio).ceilToDouble());
      final recorder = ui.PictureRecorder();
      PaintCanvasPainter(
        paths: _paths,
        fills: _fills,
        operationHistory: List.from(_operationHistory),
        items: _items,
        layers: _layers,
        base: _base,
        ground: _ground,
        crop: _crop,
        scale: ratio,
        offset: -bounds.topLeft * ratio,
      ).paint(Canvas(recorder), size);
      final image = await recorder.endRecording().toImage(size.width.toInt(), size.height.toInt());
      final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
      return byteData?.buffer.asUint8List();
    } catch (e) {
      debugPrint('Error exporting canvas: $e');
      return null;
    }
  }

  void _onTapUp(TapUpDetails details) {
    // Handle fill tool taps
    if (_brushSettings.style == BrushStyle.fill) {
      _performFloodFill(details.localPosition);
    }
  }

  /// Screen point -> drawing coordinates (undoing zoom, then the fit).
  Offset _toCanvas(Offset viewportPoint) => _turn(viewportPoint - _offset, -_rotation) / _scale;

  double _pinchAngle0 = 0, _pinchRotation0 = 0;

  void _pinchStart() {
    if (_touches.length < 2) return;
    final pts = _touches.values.take(2).toList();
    _pinchFocus0 = (pts[0] + pts[1]) / 2;
    _pinchDist0 = (pts[0] - pts[1]).distance.clamp(1.0, double.infinity);
    _pinchScale0 = _scale;
    _pinchOffset0 = _offset;
    _pinchAngle0 = (pts[1] - pts[0]).direction;
    _pinchRotation0 = _rotation;
  }

  /// A turn close to straight (0, 90, 180, 270 degrees) snaps to it.
  static double _snapTurn(double a) {
    const quarter = math.pi / 2, near = 4 * math.pi / 180;
    final nearest = (a / quarter).round() * quarter;
    final snapped = (a - nearest).abs() < near ? nearest : a;
    // kept within -180..180 degrees
    return math.atan2(math.sin(snapped), math.cos(snapped));
  }

  void _pinchUpdate() {
    if (_touches.length < 2) return;
    final pts = _touches.values.take(2).toList();
    final focus = (pts[0] + pts[1]) / 2;
    final dist = (pts[0] - pts[1]).distance;
    final s = (_pinchScale0 * dist / _pinchDist0).clamp(kMinDrawingScale, kMaxDrawingScale);
    final turn = widget.allowRotation
        ? _snapTurn(_pinchRotation0 + (pts[1] - pts[0]).direction - _pinchAngle0)
        : 0.0;
    // keep the point of the drawing that was under the fingers under them
    final anchor = _turn(_pinchFocus0 - _pinchOffset0, -_pinchRotation0) / _pinchScale0;
    setState(() {
      _scale = s;
      _rotation = turn;
      _offset = focus - _turn(anchor * s, turn);
    });
  }

  bool get _hasContent => _base != null || _paths.isNotEmpty || _fills.isNotEmpty || _items.any((i) => i != null);

  /// Bounds of the strokes (drawing coordinates): what has to stay in view
  /// when the canvas changes shape. Fills are left out: a fill of an open
  /// area spreads to the edges of the screen it was made on, and counting it
  /// would shrink the drawing on every rotate-and-fill. (Zooming out is the
  /// pinch's job.)
  Rect? _contentBounds({bool withFills = false}) {
    Rect? r = _base?.rect;
    if (withFills) {
      for (final f in _fills) {
        if (f.isEmpty) continue;
        r = r == null ? f.rect : r.expandToInclude(f.rect);
      }
    }
    for (final p in _paths) {
      if (p.points.isEmpty) continue;
      final b = _pathBounds(p);
      r = r == null ? b : r.expandToInclude(b);
    }
    for (final item in _items) {
      if (item == null) continue;
      r = r == null ? item.bounds : r.expandToInclude(item.bounds);
    }
    return r;
  }

  /// Fit the drawing to a (new) canvas size.
  void _fitTo(Size view) {
    if (!_hasContent || _worldSize == null) {
      // nothing drawn yet: the drawing's frame is simply this canvas
      _worldSize = view;
      _scale = 1.0;
      _offset = Offset.zero;
      _rotation = 0;
      return;
    }
    final fit = fitDrawing(Offset.zero & _worldSize!, _contentBounds(), view);
    _scale = fit.$1;
    _offset = fit.$2;
    _rotation = 0; // a fresh fit is straight
  }

  // Dots left by the taps of a double-tap are removed again (double-tap
  // resets the zoom; it shouldn't also mark the drawing).
  final List<DateTime> _dotTimes = []; // when each trailing dot was made
  bool _discardStroke = false;
  static const _doubleTapWindow = Duration(milliseconds: 600);

  bool _isDot(DrawnPath p) =>
      p.points.every((q) => (q - p.points.first).distance <= 6);

  void _strokeStart(Offset p, PointerEvent e) {
    _discardStroke = false;
    // Don't draw with fill tool - it uses taps; text and shapes have their own
    if (_brushSettings.style == BrushStyle.fill || _itemTool || _lassoTool) return;
    if (_smudgeTool) {
      _smudgeBegin(p);
      return;
    }
    final pressure = _stylusPressure(e);
    _lastRaw = p;
    final mirrored = _brushSettings.style == BrushStyle.pen && symmetry != SymmetryMode.off;
    setState(() {
      _currentPath = DrawnPath(
        points: [p],
        settings: _brushSettings,
        times: [e.timeStamp.inMilliseconds],
        pressures: pressure == null ? null : [pressure],
        symmetry: mirrored ? symmetry : SymmetryMode.off,
        centre: (Offset.zero & (_worldSize ?? Size.zero)).center,
        layer: _activeLayer,
        mask: _maskMode,
      );
    });
  }

  void _strokeMove(Offset p, PointerEvent e) {
    if (_smudgeOn) {
      _smudgeTo(p);
      return;
    }
    if (_currentPath == null) return;
    final c = _currentPath!;
    final pressure = _stylusPressure(e);
    _lastRaw = p;
    // smoothing: the line trails the finger, easing out its wobbles
    final k = smoothing.clamp(0.0, 1.0) * 0.85;
    final q = k == 0 ? p : c.points.last + (p - c.points.last) * (1 - k);
    setState(() {
      // Create a new DrawnPath with updated points to ensure repaint
      _currentPath = DrawnPath(
        points: [...c.points, q],
        settings: c.settings,
        times: [...c.times, e.timeStamp.inMilliseconds],
        pressures: c.pressures == null || pressure == null ? null : [...c.pressures!, pressure],
        symmetry: c.symmetry,
        centre: c.centre,
        layer: c.layer,
        mask: c.mask,
      );
    });
  }

  /// Smoothing leaves the line short of where the finger lifted: finish it
  /// there, in a few eased steps.
  void _catchUp() {
    final c = _currentPath, end = _lastRaw;
    if (c == null || end == null || smoothing <= 0 || (c.points.last - end).distance < 0.5) return;
    final pts = [...c.points], times = [...c.times];
    for (var i = 1; i <= 4; i++) {
      pts.add(Offset.lerp(c.points.last, end, i / 4)!);
      times.add(times.last + 8);
    }
    _currentPath = DrawnPath(
        points: pts, settings: c.settings, times: times, symmetry: c.symmetry, centre: c.centre,
        layer: c.layer, mask: c.mask);
  }

  void _strokeEnd() {
    if (_smudgeOn) {
      _smudgeEnd();
      return;
    }
    if (_currentPath == null) return;
    if (_discardStroke) {
      // the second tap of a double-tap
      _discardStroke = false;
      setState(() => _currentPath = null);
      return;
    }
    _catchUp();
    if (_isDot(_currentPath!)) {
      _dotTimes.add(DateTime.now());
    } else {
      _dotTimes.clear();
    }
    setState(() {
      _paths.add(_currentPath!.finished()); // tapers a flick's end
      _operationHistory.add('path'); // Track operation order
      _currentPath = null;
    });
    _changed();
  }

  // ---------------------------------------------------------- smudge

  /// The pen with the Smudge nib (not while editing a mask: mask strokes
  /// are solid).
  bool get _smudgeTool =>
      _brushSettings.style == BrushStyle.pen && _brushSettings.nib == BrushNib.smudge && !_maskMode;

  Smudge? _smudge;
  bool _smudgeOn = false; // a smudge stroke is under way
  final List<Offset> _smudgeWaiting = []; // points before the picture was ready
  int? _smudgeFill; // its fill, once it has changed something
  bool _smudgeBusy = false, _smudgeDirty = false;
  Future<void>? _smudgeReady;
  int _smudgeRun = 0; // which stroke (a cancelled one's late results are dropped)

  double get _smudgeRadius => 8 + _brushSettings.size * 1.5;

  void _smudgeBegin(Offset p) {
    final size = _canvasSize;
    if (size == null) return;
    _smudgeOn = true;
    _smudge = null;
    _smudgeFill = null;
    _smudgeWaiting
      ..clear()
      ..add(p);
    final run = ++_smudgeRun;
    // a picture of the current layer (and, on the bottom layer, the image
    // it's painted over), as on screen
    final view = Offset.zero & size;
    final c0 = _toCanvas(view.topLeft);
    var frame = Rect.fromPoints(c0, c0);
    for (final c in [view.topRight, view.bottomLeft, view.bottomRight]) {
      final w = _toCanvas(c);
      frame = frame.expandToInclude(Rect.fromPoints(w, w));
    }
    final dpr = MediaQuery.maybeDevicePixelRatioOf(context) ?? 1.0;
    final k = math.min(_scale * dpr.clamp(1.0, 2.0), 2048 / math.max(1, frame.longestSide));
    final w = (frame.width * k).ceil().clamp(1, 2048), h = (frame.height * k).ceil().clamp(1, 2048);
    final layer = _layers.firstWhere((l) => l.id == _activeLayer, orElse: () => _layers.first);
    final bottom = _layers.isEmpty || _layers.first.id == _activeLayer;
    final rec = ui.PictureRecorder();
    PaintCanvasPainter(
      paths: _paths,
      fills: _fills,
      operationHistory: List.of(_operationHistory),
      items: _items,
      layers: [layer.copyWith(visible: true, opacity: 1)],
      base: bottom ? _base : null,
      scale: k,
      offset: -frame.topLeft * k,
    ).paint(Canvas(rec), Size(w.toDouble(), h.toDouble()));
    _smudgeReady = () async {
      final img = await rec.endRecording().toImage(w, h);
      final data = await img.toByteData(format: ui.ImageByteFormat.rawRgba);
      if (data == null || run != _smudgeRun || !_smudgeOn) return;
      final s = Smudge.fromRgba(data.buffer.asUint8List(), w, h, frame, k);
      for (final q in _smudgeWaiting) {
        s.to(q, _smudgeRadius);
      }
      _smudgeWaiting.clear();
      _smudge = s;
      _smudgeShow();
    }();
  }

  void _smudgeTo(Offset p) {
    final s = _smudge;
    if (s == null) {
      _smudgeWaiting.add(p);
      return;
    }
    s.to(p, _smudgeRadius);
    _smudgeShow();
  }

  /// Shows what the smudge has done so far (one update at a time).
  Future<void> _smudgeShow() async {
    if (_smudgeBusy) {
      _smudgeDirty = true;
      return;
    }
    final s = _smudge, run = _smudgeRun;
    final res = s?.result();
    if (res == null) return;
    _smudgeBusy = true;
    _smudgeDirty = false;
    try {
      final image = await imageFromRgba(res.patch, res.width, res.height);
      final cut = await imageFromRgba(res.cut, res.width, res.height);
      if (!mounted || run != _smudgeRun) return;
      final f = FillOperation(image: image, rect: res.rect, layer: _activeLayer, cut: cut);
      setState(() {
        if (_smudgeFill == null) {
          _fills = [..._fills, f];
          _operationHistory.add('fill');
          _smudgeFill = _fills.length - 1;
        } else {
          _fills = List.of(_fills)..[_smudgeFill!] = f;
        }
      });
    } finally {
      _smudgeBusy = false;
    }
    if (_smudgeDirty && run == _smudgeRun) await _smudgeShow();
  }

  Future<void> _smudgeEnd() async {
    final run = _smudgeRun;
    await _smudgeReady;
    if (run != _smudgeRun) return;
    // the last of it shown, then it's one step (undo removes it)
    while (_smudgeBusy) {
      await Future<void>.delayed(const Duration(milliseconds: 8));
    }
    await _smudgeShow();
    if (run != _smudgeRun) return;
    _smudgeOn = false;
    _smudge = null;
    if (_smudgeFill != null) _changed();
    _smudgeFill = null;
  }

  /// A second finger: the smudge so far is taken away.
  void _smudgeCancel() {
    if (!_smudgeOn) return;
    _smudgeRun++;
    _smudgeOn = false;
    _smudge = null;
    _smudgeWaiting.clear();
    final i = _smudgeFill;
    if (i != null && i == _fills.length - 1) {
      _fills = List.of(_fills)..removeLast();
      _operationHistory.removeLast();
    }
    _smudgeFill = null;
  }

  /// Where the lines on show start and finish (drawing coordinates).
  Iterable<Offset> _lineEnds() sync* {
    final shown = {for (final l in _layers) if (l.visible) l.id};
    for (final p in _paths) {
      if (p.mask || p.points.isEmpty || p.settings.style == BrushStyle.eraser || !shown.contains(p.layer)) continue;
      yield p.points.first;
      yield p.points.last;
    }
    for (final i in _items) {
      if (i is! ShapeItem || !i.kind.isLine || i.mask || !shown.contains(i.layer)) continue;
      yield i.a;
      yield i.b;
    }
  }

  /// Perform flood fill at the given point using scanline algorithm
  Future<void> _performFloodFill(Offset point) async {
    if (_canvasSize == null) return;
    
    // The areas are found on an image in the drawing's own orientation (so
    // a turned paper fills properly), covering the WHOLE drawing: what's on
    // screen, the whole sheet and anything drawn beyond it. (Only the part on
    // screen, when zoomed in, left a fill stopping at the screen's edge.)
    final view = Offset.zero & _canvasSize!;
    final firstCorner = _toCanvas(view.topLeft);
    var frame = Rect.fromPoints(firstCorner, firstCorner);
    for (final c in [view.topRight, view.bottomLeft, view.bottomRight]) {
      final w = _toCanvas(c);
      frame = frame.expandToInclude(Rect.fromPoints(w, w));
    }
    if (_worldSize != null) frame = frame.expandToInclude(Offset.zero & _worldSize!);
    final drawn = _contentBounds(withFills: true);
    if (drawn != null) frame = frame.expandToInclude(drawn);
    // at the screen's scale, but at most 4096 px on the longest side (the
    // scale shrinks to fit rather than the image being cut off)
    final s = math.min(_scale, 4096 / math.max(frame.longestSide, 1));
    final width = (frame.width * s).ceil().clamp(1, 4096);
    final height = (frame.height * s).ceil().clamp(1, 4096);
    final tapPx = (_toCanvas(point) - frame.topLeft) * s;
    final x = tapPx.dx.toInt();
    final y = tapPx.dy.toInt();
    if (x < 0 || x >= width || y < 0 || y >= height) return;
    /// image pixels -> the drawing's own coordinates
    Rect toWorld(Rect v) =>
        Rect.fromLTRB(frame.left + v.left / s, frame.top + v.top / s, frame.left + v.right / s, frame.top + v.bottom / s);

    // The lines that make the areas: strokes, text, shape outlines and solid
    // shapes. Earlier fills and photos are left out, so tapping a filled
    // area refills the whole area (a photo's many colours would otherwise
    // break it into fragments).
    final rec = ui.PictureRecorder();
    PaintCanvasPainter(
      paths: _paths,
      fills: const [],
      operationHistory: [for (final op in _operationHistory) if (op != 'fill') op],
      items: [for (final i in _items) i is ShapeItem ? i.forBoundaries() : i],
      scale: s,
      offset: -frame.topLeft * s,
      layers: _layers, // lines on any visible layer
    ).paint(Canvas(rec), Size(width.toDouble(), height.toDouble()));
    final image = await rec.endRecording().toImage(width, height);
    final byteData = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
    if (byteData == null) return;
    
    final pixels = byteData.buffer.asUint8List();
    final imgWidth = image.width;
    final imgHeight = image.height;
    
    // Get target color at tap point
    final startIdx = (y * imgWidth + x) * 4;
    if (startIdx < 0 || startIdx >= pixels.length - 3) return;
    
    final targetR = pixels[startIdx];
    final targetG = pixels[startIdx + 1];
    final targetB = pixels[startIdx + 2];
    final targetA = pixels[startIdx + 3];
    
    // Fill color with opacity, PREMULTIPLIED: the image below is made with
    // PixelFormat.rgba8888, which Flutter reads as premultiplied (and the
    // screen capture above is premultiplied too). Straight colour here made
    // see-through fills show far too strong on screen and save as a
    // different colour.
    // a mask fill hides completely, like a mask stroke
    final fillColor = _brushSettings.color.withValues(alpha: _maskMode ? 1 : _brushSettings.opacity);
    final a = fillColor.a;
    final fillR = (fillColor.r * a * 255).round();
    final fillG = (fillColor.g * a * 255).round();
    final fillB = (fillColor.b * a * 255).round();
    final fillA = (a * 255).round();
    
    // Don't fill if clicking on same color
    if (fillPhoto == null && !_maskMode && targetR == fillR && targetG == fillG && targetB == fillB && targetA == fillA) {
      return;
    }
    
    // a line that ends near the paper's edge reaches it (user: a horizon
    // drawn from side to side fills below it): an unseen line on to the edge
    final unseen = <int>{};
    final near = 26 * s / _scale;
    for (final end in _lineEnds()) {
      final p = (end - frame.topLeft) * s;
      final gaps = [p.dx, imgWidth - p.dx, p.dy, imgHeight - p.dy];
      var side = 0;
      for (var k = 1; k < 4; k++) {
        if (gaps[k] < gaps[side]) side = k;
      }
      if (gaps[side] > near) continue;
      final ex = p.dx.floor().clamp(0, imgWidth - 1), ey = p.dy.floor().clamp(0, imgHeight - 1);
      switch (side) {
        case 0:
          for (var i = 0; i <= ex; i++) {
            unseen.add(ey * imgWidth + i);
          }
        case 1:
          for (var i = ex; i < imgWidth; i++) {
            unseen.add(ey * imgWidth + i);
          }
        case 2:
          for (var i = 0; i <= ey; i++) {
            unseen.add(i * imgWidth + ex);
          }
        default:
          for (var i = ey; i < imgHeight; i++) {
            unseen.add(i * imgWidth + ex);
          }
      }
    }
    unseen.remove(y * imgWidth + x); // (tapped right on it)

    // Scanline flood fill algorithm
    var visited = List.filled(imgWidth * imgHeight, false);
    var minFX = imgWidth, minFY = imgHeight, maxFX = -1, maxFY = -1;
    final stack = Queue<int>();
    stack.add(y * imgWidth + x);
    
    // on bare paper, any mark at all is an edge, however faint or whatever
    // its colour
    final bare = targetA < 8;
    bool matchesTarget(int idx) {
      if (idx < 0 || idx >= pixels.length ~/ 4) return false;
      final i = idx * 4;
      if (bare) return pixels[i + 3] < 24;
      // Allow tolerance for antialiased edges
      final dr = (pixels[i] - targetR).abs();
      final dg = (pixels[i + 1] - targetG).abs();
      final db = (pixels[i + 2] - targetB).abs();
      final da = (pixels[i + 3] - targetA).abs();
      return dr < 30 && dg < 30 && db < 30 && da < 50;
    }
    
    while (stack.isNotEmpty) {
      final idx = stack.removeFirst();
      if (idx < 0 || idx >= imgWidth * imgHeight) continue;
      if (visited[idx]) continue;
      if (!matchesTarget(idx) || unseen.contains(idx)) continue;
      
      visited[idx] = true;
      final py = idx ~/ imgWidth;
      final px = idx % imgWidth;
      if (px < minFX) minFX = px;
      if (px > maxFX) maxFX = px;
      if (py < minFY) minFY = py;
      if (py > maxFY) maxFY = py;
      
      // Add neighbors
      if (px > 0) stack.add(idx - 1);
      if (px < imgWidth - 1) stack.add(idx + 1);
      if (py > 0) stack.add(idx - imgWidth);
      if (py < imgHeight - 1) stack.add(idx + imgWidth);
    }
    
    // a line that doesn't quite meet: filled as if it did (user). Measured on
    // the screen, so zooming in fills more exactly
    final closed = closeGaps(visited, imgWidth, imgHeight, y * imgWidth + x, reach: 22 * s / _scale, crossReach: 8 * s / _scale);
    if (closed != null) {
      visited = closed;
      minFX = imgWidth;
      minFY = imgHeight;
      maxFX = maxFY = -1;
      for (var i = 0; i < visited.length; i++) {
        if (!visited[i]) continue;
        final px = i % imgWidth, py = i ~/ imgWidth;
        if (px < minFX) minFX = px;
        if (px > maxFX) maxFX = px;
        if (py < minFY) minFY = py;
        if (py > maxFY) maxFY = py;
      }
    }

    // an image of only the pixels this fill painted, cropped to them
    if (minFX > maxFX) return; // nothing painted
    final w = maxFX - minFX + 1, h = maxFY - minFY + 1;
    final photo = _maskMode ? null : fillPhoto; // a mask fill just hides

    // Filling the inside of a shape: the fill becomes the shape's own, so it
    // moves, resizes and duplicates with it.
    final region = toWorld(Rect.fromLTRB(minFX.toDouble(), minFY.toDouble(), maxFX + 1.0, maxFY + 1.0));
    final si = _maskMode ? null : _shapeFilledBy(_toCanvas(point), region);
    if (si != null) {
      final shape = _items[si] as ShapeItem;
      final next =
          shape.withInsideFill(colour: _brushSettings.color, photo: photo, opacity: _brushSettings.opacity);
      if (!mounted) return;
      setState(() {
        _record(si, shape);
        _setItem(si, next);
      });
      return;
    }
    // (filled up to the unseen line, itself included: nothing's there)
    for (final i in unseen) {
      if (visited[i] || !matchesTarget(i)) continue;
      final px = i % imgWidth, py = i ~/ imgWidth;
      if (px < minFX || px > maxFX || py < minFY || py > maxFY) continue;
      if ((py > 0 && visited[i - imgWidth]) ||
          (py < imgHeight - 1 && visited[i + imgWidth]) ||
          (px > 0 && visited[i - 1]) ||
          (px < imgWidth - 1 && visited[i + 1])) {
        visited[i] = true;
      }
    }

    if (bare) {
      // a pixel further, under the line's soft edge (no pale rim between)
      final edge = <int>[];
      for (var i = 0; i < visited.length; i++) {
        if (visited[i] || pixels[i * 4 + 3] < 24 || pixels[i * 4 + 3] > 140) continue;
        final px = i % imgWidth;
        // (within the fill's own box: its picture is cut to that)
        if (px < minFX || px > maxFX || i ~/ imgWidth < minFY || i ~/ imgWidth > maxFY) continue;
        if ((px > 0 && visited[i - 1]) ||
            (px < imgWidth - 1 && visited[i + 1]) ||
            (i >= imgWidth && visited[i - imgWidth]) ||
            (i < visited.length - imgWidth && visited[i + imgWidth])) {
          edge.add(i);
        }
      }
      for (final i in edge) {
        visited[i] = true;
      }
    }

    final ui.Image fillImage;
    if (photo != null) {
      fillImage = await _photoFill(photo, visited, imgWidth, minFX, minFY, w, h, a);
    } else {
      final out = Uint8List(w * h * 4); // transparent
      for (var py = minFY; py <= maxFY; py++) {
        for (var px = minFX; px <= maxFX; px++) {
          if (!visited[py * imgWidth + px]) continue;
          final o = ((py - minFY) * w + (px - minFX)) * 4;
          out[o] = fillR;
          out[o + 1] = fillG;
          out[o + 2] = fillB;
          out[o + 3] = fillA;
        }
      }
      final completer = Completer<ui.Image>();
      ui.decodeImageFromPixels(out, w, h, ui.PixelFormat.rgba8888, completer.complete);
      fillImage = await completer.future;
    }

    if (!mounted) return;
    setState(() {
      _fills = [
        ..._fills,
        FillOperation(
          image: fillImage,
          rect: toWorld(Rect.fromLTRB(minFX.toDouble(), minFY.toDouble(), maxFX + 1.0, maxFY + 1.0)),
          layer: _activeLayer,
          mask: _maskMode,
        ),
      ];
      _operationHistory.add('fill'); // Track operation order
    });
    _changed();
  }

  /// The shape (not a line) a fill at [tap] fills the inside of: the topmost
  /// one under the tap whose inside the filled [region] (drawing
  /// coordinates) essentially is. Null when a stroke divides it, or there's
  /// no shape there: then it's an ordinary fill.
  int? _shapeFilledBy(Offset tap, Rect region) {
    final order = <int>[
      for (final op in _operationHistory)
        if (op.startsWith('item:')) int.parse(op.substring(5)),
    ];
    for (final i in order.reversed) {
      final item = _items[i];
      if (item is! ShapeItem || item.kind.isLine) continue;
      if (!item.outline.contains(tap)) continue;
      final outer = item.drawnBox.inflate(item.strokeWidth + 2);
      final inner = item.drawnBox.deflate(item.strokeWidth / 2);
      final within = outer.contains(region.topLeft) && outer.contains(region.bottomRight);
      final whole = region.width >= inner.width * 0.85 && region.height >= inner.height * 0.85;
      return within && whole ? i : null; // only the topmost shape counts
    }
    return null;
  }

  /// The area found by the flood fill ([visited], [w] x [h] screen pixels
  /// from ([x0], [y0])), filled with [photo] scaled to cover it and centred,
  /// at the screen's own sharpness (the area is found at one pixel per point;
  /// the photo is drawn at up to three, so it isn't blurry).
  Future<ui.Image> _photoFill(ui.Image photo, List<bool> visited, int stride, int x0, int y0,
      int w, int h, double opacity) async {
    final k = MediaQuery.devicePixelRatioOf(context).clamp(1.0, 3.0).round();
    final bw = w * k, bh = h * k;
    // the photo, covering the area's box
    final rec = ui.PictureRecorder();
    final c = Canvas(rec);
    final pw = photo.width.toDouble(), ph = photo.height.toDouble();
    final scale = math.max(bw / pw, bh / ph);
    final src = Rect.fromCenter(center: Offset(pw / 2, ph / 2), width: bw / scale, height: bh / scale);
    c.drawImageRect(photo, src, Rect.fromLTWH(0, 0, bw.toDouble(), bh.toDouble()),
        Paint()..filterQuality = FilterQuality.high);
    final covered = await rec.endRecording().toImage(bw, bh);
    final px = (await covered.toByteData(format: ui.ImageByteFormat.rawRgba))!.buffer.asUint8List();
    // keep it only inside the area, at the fill's opacity (premultiplied:
    // every channel scales)
    final keep = (opacity * 256).round();
    for (var y = 0; y < bh; y++) {
      final row = (y0 + y ~/ k) * stride + x0;
      for (var x = 0; x < bw; x++) {
        final o = (y * bw + x) * 4;
        if (!visited[row + x ~/ k]) {
          px[o] = px[o + 1] = px[o + 2] = px[o + 3] = 0;
        } else if (keep < 256) {
          px[o] = px[o] * keep >> 8;
          px[o + 1] = px[o + 1] * keep >> 8;
          px[o + 2] = px[o + 2] * keep >> 8;
          px[o + 3] = px[o + 3] * keep >> 8;
        }
      }
    }
    final done = Completer<ui.Image>();
    ui.decodeImageFromPixels(px, bw, bh, ui.PixelFormat.rgba8888, done.complete);
    return done.future;
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final size = Size(constraints.maxWidth, constraints.maxHeight);
        if (size != _canvasSize && size.width > 0 && size.height > 0) {
          // new canvas size (first layout or rotation): refit the drawing,
          // drop any half-finished stroke and reset zoom
          _canvasSize = size;
          _currentPath = null;
          _fitTo(size);
        }
        
        // Strokes come straight from raw touches, so they start exactly where
        // the finger lands (a drag recogniser only starts after ~18 px of
        // movement, losing the start of every stroke).
        return Listener(
          onPointerDown: (event) {
            _pointerCount++;
            _touches[event.pointer] = event.localPosition;
            if (_pointerCount > 1) {
              // a second finger: this is a pinch (zoom/move the paper), not a stroke
              setState(() {
                _isScaling = true;
                _currentPath = null;
                _itemCancel();
                _lassoCancel();
                _smudgeCancel();
              });
              _pinchStart();
            } else if (_picking != null) {
              _pickDown = event.localPosition; // the eyedropper's tap
            } else if (!_isScaling) {
              if (_lassoTool) {
                _lassoDown(event.localPosition);
              } else if (_itemTool) {
                _itemDown(event.localPosition);
              } else {
                _strokeStart(_toCanvas(event.localPosition), event);
              }
            }
          },
          onPointerMove: (event) {
            _touches[event.pointer] = event.localPosition;
            if (_isScaling) {
              _pinchUpdate();
            } else if (_picking != null) {
              // picking: no drawing
            } else if (_pointerCount == 1) {
              if (_lassoTool) {
                _lassoMove(event.localPosition);
              } else if (_itemTool) {
                _itemMove(event.localPosition);
              } else {
                _strokeMove(_toCanvas(event.localPosition), event);
              }
            }
          },
          onPointerCancel: (event) {
            _touches.remove(event.pointer);
            // a cancelled touch must not leave the finger count stuck, or
            // single-finger strokes get treated as a pinch and ignored
            _pointerCount = (_pointerCount - 1).clamp(0, 10);
            if (_currentPath != null) setState(() => _currentPath = null);
            if (_smudgeOn) setState(_smudgeCancel);
            if (_gesture != _ItemGesture.none) setState(_itemCancel);
            if (_pointerCount <= 1 && _isScaling) setState(() => _isScaling = false);
          },
          onPointerUp: (event) {
            _touches.remove(event.pointer);
            _pointerCount = (_pointerCount - 1).clamp(0, 10);
            if (_touches.length >= 2) _pinchStart(); // carry on with the remaining fingers
            if (_picking != null) {
              if (_pointerCount == 0 && !_isScaling && _pickDown != null) _finishPick(_pickDown!);
              _pickDown = null;
            } else if (_pointerCount == 0 && !_isScaling) {
              if (_lassoTool) {
                _lassoUp();
              } else {
                _itemTool ? _itemUp() : _strokeEnd();
              }
            }
            if (_pointerCount <= 1 && _isScaling) {
              // a stroke may only start once every finger has lifted
              Future.delayed(const Duration(milliseconds: 100), () {
                if (mounted && _pointerCount == 0) setState(() => _isScaling = false);
              });
            }
          },
          child: Stack(children: [
          GestureDetector(
            // double-tap: back to the fitted view (not with text and shapes,
            // where a quick second tap is part of placing or editing them)
            onDoubleTap: _itemTool || _lassoTool ? null : _onDoubleTap,
            child: Builder(
              builder: (context) => RepaintBoundary(
                key: _canvasKey,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTapUp: _isScaling ? null : _onTapUp,
                  child: Container(
                    decoration: BoxDecoration(
                      color: widget.backgroundColor,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: CustomPaint(
                        painter: PaintCanvasPainter(
                          paths: _paths,
                          fills: _fills,
                          operationHistory: List.from(_operationHistory),
                          currentPath: _currentPath,
                          items: _items,
                          hiddenItem: _editing ? _selected : null,
                          scale: _scale,
                          offset: _offset,
                          rotation: _rotation,
                          layers: _layers,
                          maskLayer: _maskMode ? _activeLayer : null,
                          base: _base,
                          ground: _ground,
                          crop: _cropping ? null : _crop,
                        ),
                        size: Size.infinite,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          // choosing the crop: the frame and its handles, over everything
          if (_cropping && _cropDraft != null) Positioned.fill(child: _cropEditor()),
          // symmetry: its axes, faintly (never saved)
          if (symmetry != SymmetryMode.off && _brushSettings.style == BrushStyle.pen && _worldSize != null)
            Positioned.fill(
              child: IgnorePointer(
                child: CustomPaint(
                  painter: _GuidePainter([
                    for (final (a, b) in symmetry.guides(
                        (Offset.zero & _worldSize!).center, _worldSize!.longestSide * 3))
                      (_toScreen(a), _toScreen(b)),
                  ], Theme.of(context).colorScheme.primary),
                ),
              ),
            ),
          // selection handles and the text editor: on top, never saved
          Positioned.fill(child: _itemOverlay()),
          // the lasso's loop and selection
          if (_lassoTool) Positioned.fill(child: _lassoOverlay()),
          // eyedropper: what to do
          if (_picking != null)
            Positioned(
              left: 12,
              right: 12,
              top: 12,
              child: Material(
                color: Theme.of(context).colorScheme.primary,
                borderRadius: BorderRadius.circular(14),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 6, 6, 6),
                  child: Row(
                    children: [
                      const Icon(Icons.colorize, color: Colors.white, size: 20),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                            _pickMissed
                                ? 'Nothing there. Tap a colour in your drawing'
                                : 'Tap your drawing to pick a colour',
                            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600)),
                      ),
                      TextButton(
                        onPressed: cancelPick,
                        child: const Text('Cancel', style: TextStyle(color: Colors.white)),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ]),
        );
      },
    );
  }
  
  // Scale/zoom state
  bool _isScaling = false;
  int _pointerCount = 0;
  
  void _onDoubleTap() {
    // back to the fitted view
    setState(() {
      if (_canvasSize != null) _fitTo(_canvasSize!);
      // remove the dots this double-tap drew: the one in progress, and any
      // just finished (at most both taps)
      if (_currentPath != null) {
        _currentPath = null;
        _discardStroke = true;
      }
      final now = DateTime.now();
      var removed = 0;
      while (removed < 2 &&
          _dotTimes.isNotEmpty &&
          now.difference(_dotTimes.last) <= _doubleTapWindow &&
          _paths.isNotEmpty &&
          _operationHistory.isNotEmpty &&
          _operationHistory.last == 'path' &&
          _isDot(_paths.last)) {
        _dotTimes.removeLast();
        _operationHistory.removeLast();
        _paths.removeLast();
        removed++;
      }
      if (removed > 0) _paths = List.from(_paths);
    });
  }
}


/// The selected text or shape: a dashed box (or, for a line, the line
/// itself), round handles to resize it, and a delete button above it.
class _SelectionPainter extends CustomPainter {
  /// The box's corners on screen (turned with the paper).
  final List<Offset> box;
  final (Offset, Offset)? line;
  final List<Offset> handles;
  /// Slant handles (Advanced): small bars midway along the edges.
  final List<Offset> skewHandles;
  final Offset? delete;
  final Color colour;

  _SelectionPainter({
    required this.box,
    required this.line,
    required this.handles,
    this.skewHandles = const [],
    required this.delete,
    required this.colour,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final pen = Paint()
      ..color = colour.withValues(alpha: 0.8)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    if (line == null) {
      // dashed box
      final path = Path()..addPolygon(box, true);
      for (final m in path.computeMetrics()) {
        for (var d = 0.0; d < m.length; d += 10) {
          canvas.drawPath(m.extractPath(d, math.min(d + 6, m.length)), pen);
        }
      }
    }
    for (final h in handles) {
      canvas.drawCircle(h, 9, Paint()..color = Colors.white);
      canvas.drawCircle(h, 9, pen..strokeWidth = 2);
    }
    // slant handles: a short bar along the edge (so they read as "slide
    // this edge"), told apart from the round corners
    for (var i = 0; i < skewHandles.length && box.length == 4; i++) {
      final h = skewHandles[i];
      final along = box[(i + 1) % 4] - box[i]; // this edge's direction
      final dir = along.distance == 0 ? const Offset(1, 0) : along / along.distance;
      final bar = RRect.fromRectAndRadius(Rect.fromCenter(center: Offset.zero, width: 22, height: 9), const Radius.circular(4.5));
      canvas.save();
      canvas.translate(h.dx, h.dy);
      canvas.rotate(math.atan2(dir.dy, dir.dx));
      canvas.drawRRect(bar, Paint()..color = Colors.white);
      canvas.drawRRect(bar, pen..strokeWidth = 2);
      canvas.restore();
    }
    if (delete != null) {
      final c = delete!;
      canvas.drawCircle(c, 13, Paint()..color = colour);
      final x = Paint()
        ..color = Colors.white
        ..strokeWidth = 2.2
        ..strokeCap = StrokeCap.round;
      canvas.drawLine(c + const Offset(-4.5, -4.5), c + const Offset(4.5, 4.5), x);
      canvas.drawLine(c + const Offset(4.5, -4.5), c + const Offset(-4.5, 4.5), x);
    }
  }

  @override
  bool shouldRepaint(covariant _SelectionPainter old) =>
      !listEquals(old.box, box) || old.line != line || old.delete != delete || old.colour != colour ||
      !listEquals(old.handles, handles) || !listEquals(old.skewHandles, skewHandles);
}

/// Symmetry axes: faint dashed lines.
class _GuidePainter extends CustomPainter {
  final List<(Offset, Offset)> lines;
  final Color colour;
  /// A solid line (the lasso loop) rather than dashed.
  final bool solid;
  _GuidePainter(this.lines, this.colour, {this.solid = false});

  @override
  void paint(Canvas canvas, Size size) {
    final pen = Paint()
      ..color = colour.withValues(alpha: 0.35)
      ..strokeWidth = 1.2;
    if (solid) {
      pen
        ..color = colour.withValues(alpha: 0.85)
        ..strokeWidth = 2
        ..strokeCap = StrokeCap.round;
      for (final (a, b) in lines) {
        canvas.drawLine(a, b, pen);
      }
      return;
    }
    for (final (a, b) in lines) {
      final d = b - a;
      final len = d.distance;
      if (len == 0) continue;
      final step = d / len;
      for (var t = 0.0; t < len; t += 14) {
        canvas.drawLine(a + step * t, a + step * math.min(t + 7, len), pen);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _GuidePainter old) => !listEquals(old.lines, lines) || old.colour != colour;
}

/// How far the drawing can be zoomed out (more paper) and in (detail).
const double kMinDrawingScale = 0.2;
const double kMaxDrawingScale = 5.0;

/// Fits a drawing to a canvas: its frame ([world], the canvas it was started
/// on) plus anything drawn outside it ([content]) is scaled to fit [view]
/// (never enlarged) and centred. Returns (scale, offset) for
/// screen = drawing * scale + offset.
(double, Offset) fitDrawing(Rect world, Rect? content, Size view) {
  final bounds = content == null ? world : world.expandToInclude(content);
  if (bounds.isEmpty || view.isEmpty) return (1.0, Offset.zero);
  final s = [1.0, view.width / bounds.width, view.height / bounds.height]
      .reduce((a, b) => a < b ? a : b)
      .clamp(kMinDrawingScale, 1.0);
  final offset = Offset(view.width / 2, view.height / 2) - bounds.center * s;
  return (s, offset);
}

/// The crop being chosen: the rest dimmed, the frame, thirds, corner marks.
class _CropPainter extends CustomPainter {
  final Rect r;
  final Color colour;
  _CropPainter(this.r, this.colour);

  @override
  void paint(Canvas canvas, Size size) {
    final outside = Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(Offset.zero & size)
      ..addRect(r);
    canvas.drawPath(outside, Paint()..color = const Color(0x99000000));
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5
      ..color = Colors.white.withValues(alpha: 0.9);
    canvas.drawRect(r, line);
    final third = Paint()
      ..strokeWidth = 1
      ..color = Colors.white.withValues(alpha: 0.35);
    for (var i = 1; i < 3; i++) {
      canvas.drawLine(Offset(r.left + r.width * i / 3, r.top), Offset(r.left + r.width * i / 3, r.bottom), third);
      canvas.drawLine(Offset(r.left, r.top + r.height * i / 3), Offset(r.right, r.top + r.height * i / 3), third);
    }
    final mark = Paint()
      ..strokeWidth = 4
      ..strokeCap = StrokeCap.round
      ..color = colour;
    const k = 22.0;
    for (final (c, dx, dy) in [
      (r.topLeft, 1.0, 1.0),
      (r.topRight, -1.0, 1.0),
      (r.bottomRight, -1.0, -1.0),
      (r.bottomLeft, 1.0, -1.0),
    ]) {
      canvas.drawLine(c, c + Offset(k * dx, 0), mark);
      canvas.drawLine(c, c + Offset(0, k * dy), mark);
    }
  }

  @override
  bool shouldRepaint(covariant _CropPainter o) => o.r != r || o.colour != colour;
}
