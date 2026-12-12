import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;
import 'dart:collection';
import 'package:flutter/material.dart';
import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/rendering.dart';
import 'dart:typed_data';
import 'package:perfect_freehand/perfect_freehand.dart';
import '../models/brush_settings.dart';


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

  DrawnPath({
    required this.points,
    required this.settings,
    List<int>? times,
    this.pressures,
    this.complete = false,
  }) : times = times ?? List.filled(points.length, 0);

  Paint get paint => settings.paint;

  DrawnPath finished() =>
      DrawnPath(points: points, settings: settings, times: times, pressures: pressures, complete: true);

  // cached shapes of a finished stroke (they never change)
  Path? _outline;
  ui.Vertices? _ribbon;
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
  final brush = p.settings.nib == BrushNib.brush;
  return StrokeOptions(
    size: brush ? size * 0.75 : size * 0.7,
    thinning: brush ? 0.88 : 0.3,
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

  FillOperation({required this.image, required this.rect});
}

/// Custom painter for drawing on canvas
class PaintCanvasPainter extends CustomPainter {
  final List<DrawnPath> paths;
  final List<FillOperation> fills;
  final List<String> operationHistory;
  final DrawnPath? currentPath;
  /// Drawing coordinates -> screen: scale, then offset.
  final double scale;
  final Offset offset;

  PaintCanvasPainter({
    required this.paths,
    required this.fills,
    required this.operationHistory,
    this.currentPath,
    this.scale = 1.0,
    this.offset = Offset.zero,
  });

  @override
  void paint(Canvas canvas, Size size) {
    // Own layer: the eraser clears pixels to transparent within it.
    canvas.saveLayer(Offset.zero & size, Paint());
    // everything is stored in the drawing's own coordinates (fixed when it
    // was started) and fitted to the current screen, so rotating rescales it
    canvas.translate(offset.dx, offset.dy);
    canvas.scale(scale);
    // strokes and fills in the order they were made (an eraser stroke
    // clears only what came before it)
    var nextPath = 0, nextFill = 0;
    final fillPaint = Paint()..filterQuality = FilterQuality.medium;
    for (final op in operationHistory) {
      if (op == 'path' && nextPath < paths.length) {
        _drawPath(canvas, paths[nextPath++]);
      } else if (op == 'fill' && nextFill < fills.length) {
        final f = fills[nextFill++];
        final src = Rect.fromLTWH(0, 0, f.image.width.toDouble(), f.image.height.toDouble());
        canvas.drawImageRect(f.image, src, f.rect, fillPaint);
      }
    }
    
    // Always draw current path being drawn
    if (currentPath != null) {
      _drawPath(canvas, currentPath!);
    }
    canvas.restore();
  }

  void _drawPath(Canvas canvas, DrawnPath drawnPath) {
    if (drawnPath.points.isEmpty) return;
    final nib = drawnPath.settings.nib;
    if (drawnPath.settings.style == BrushStyle.pen && nib != BrushNib.pen) {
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
        final col = Color.fromRGBO(0, 0, 0, a);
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
        final r = options.size * 1.2 + 3; // wider than the stroke ever gets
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
    final opacity = p.settings.opacity * (band == null ? dotAlpha : 1.0);
    canvas.saveLayer(path.getBounds().inflate(p.settings.size * 2 + 4),
        Paint()..color = Color.fromRGBO(0, 0, 0, opacity));
    canvas.drawPath(path, Paint()..color = colour.withAlpha(255)..isAntiAlias = true);
    if (band != null) {
      // keeps the stroke only as strongly as the band is opaque there
      canvas.drawVertices(band, BlendMode.dst, Paint()..blendMode = BlendMode.dstIn);
    }
    canvas.restore();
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
           oldDelegate.scale != scale ||
           oldDelegate.offset != offset;
  }
}

/// Everything needed to reopen a drawing for editing (kept in memory while
/// a meditation is open): its strokes, fills, their order and its frame.
class CanvasSnapshot {
  final List<DrawnPath> paths;
  final List<FillOperation> fills;
  final List<String> history;
  final Size worldSize;
  const CanvasSnapshot({required this.paths, required this.fills, required this.history, required this.worldSize});
}

/// Interactive painting canvas widget
class PaintCanvas extends StatefulWidget {
  final Color backgroundColor;
  final void Function(Uint8List imageData)? onExport;
  /// A drawing to carry on editing.
  final CanvasSnapshot? initial;

  const PaintCanvas({
    super.key,
    this.backgroundColor = Colors.transparent,
    this.onExport,
    this.initial,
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
    return Rect.fromLTRB(b.left * _scale + _offset.dx, b.top * _scale + _offset.dy,
        b.right * _scale + _offset.dx, b.bottom * _scale + _offset.dy);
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
  double _scale = 1.0;
  Offset _offset = Offset.zero;
  
  // Two-finger pinch: zoom out for more paper, in for detail, and move it.
  final Map<int, Offset> _touches = {};
  double _pinchScale0 = 1, _pinchDist0 = 1;
  Offset _pinchOffset0 = Offset.zero, _pinchFocus0 = Offset.zero;

  /// Currently selected brush settings
  BrushSettings get brushSettings => _brushSettings;
  /// The drawing as it stands, to reopen later; null when blank.
  CanvasSnapshot? snapshot() => _operationHistory.isEmpty || _worldSize == null
      ? null
      : CanvasSnapshot(
          paths: List.of(_paths),
          fills: List.of(_fills),
          history: List.of(_operationHistory),
          worldSize: _worldSize!,
        );

  @override
  void initState() {
    super.initState();
    final initial = widget.initial;
    if (initial != null) {
      // carry on an earlier drawing: same strokes, fills and frame; the
      // first layout fits it to this screen
      _paths = List.of(initial.paths);
      _fills = List.of(initial.fills);
      _operationHistory.addAll(initial.history);
      _worldSize = initial.worldSize;
    }
    PaintCanvasPainter.ensurePencilGrain().then((_) {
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

  set brushSettings(BrushSettings settings) => setState(() => _brushSettings = settings);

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
    _dotTimes.clear();
    setState(() {
      _paths.clear();
      _fills.clear();
      _operationHistory.clear();
      _currentPath = null;
      // a blank canvas starts a fresh drawing frame at the current size
      if (_canvasSize != null) _fitTo(_canvasSize!);
    });
  }

  /// Undo last stroke or fill (in order of creation)
  void undo() {
    if (_operationHistory.isEmpty) return;
    _dotTimes.clear();
    
    setState(() {
      final lastOp = _operationHistory.removeLast();
      if (lastOp == 'path' && _paths.isNotEmpty) {
        // Create new list to force repaint (list identity change)
        _paths.removeLast();
        _paths = List.from(_paths);
      } else if (lastOp == 'fill' && _fills.isNotEmpty) {
        _fills.removeLast();
        _fills = List.from(_fills);
      }
      // undone back to nothing: a fresh drawing frame at the current size
      if (_operationHistory.isEmpty && _canvasSize != null) {
        _fitTo(_canvasSize!);
      }
    });
  }

  /// Export canvas as PNG bytes
  Future<Uint8List?> export() async {
    // The whole drawing, not just what's on screen (parts may be zoomed or
    // panned out of view). Cropped to the marks afterwards.
    try {
      final bounds = (_contentBounds(withFills: true) ??
              (_worldSize == null ? null : Offset.zero & _worldSize!))
          ?.inflate(4);
      if (bounds == null || bounds.isEmpty) return null;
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
  Offset _toCanvas(Offset viewportPoint) => (viewportPoint - _offset) / _scale;

  void _pinchStart() {
    if (_touches.length < 2) return;
    final pts = _touches.values.take(2).toList();
    _pinchFocus0 = (pts[0] + pts[1]) / 2;
    _pinchDist0 = (pts[0] - pts[1]).distance.clamp(1.0, double.infinity);
    _pinchScale0 = _scale;
    _pinchOffset0 = _offset;
  }

  void _pinchUpdate() {
    if (_touches.length < 2) return;
    final pts = _touches.values.take(2).toList();
    final focus = (pts[0] + pts[1]) / 2;
    final dist = (pts[0] - pts[1]).distance;
    final s = (_pinchScale0 * dist / _pinchDist0).clamp(kMinDrawingScale, kMaxDrawingScale);
    // keep the point of the drawing that was under the fingers under them
    final anchor = (_pinchFocus0 - _pinchOffset0) / _pinchScale0;
    setState(() {
      _scale = s;
      _offset = focus - anchor * s;
    });
  }

  bool get _hasContent => _paths.isNotEmpty || _fills.isNotEmpty;

  /// Bounds of the strokes (drawing coordinates): what has to stay in view
  /// when the canvas changes shape. Fills are left out: a fill of an open
  /// area spreads to the edges of the screen it was made on, and counting it
  /// would shrink the drawing on every rotate-and-fill. (Zooming out is the
  /// pinch's job.)
  Rect? _contentBounds({bool withFills = false}) {
    Rect? r;
    if (withFills) {
      for (final f in _fills) {
        r = r == null ? f.rect : r.expandToInclude(f.rect);
      }
    }
    for (final p in _paths) {
      if (p.points.isEmpty) continue;
      var b = Rect.fromPoints(p.points.first, p.points.first);
      for (final q in p.points) {
        b = b.expandToInclude(Rect.fromPoints(q, q));
      }
      b = b.inflate(p.settings.size + 2); // a brush can be wider than its size
      r = r == null ? b : r.expandToInclude(b);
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
      return;
    }
    final fit = fitDrawing(Offset.zero & _worldSize!, _contentBounds(), view);
    _scale = fit.$1;
    _offset = fit.$2;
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
    // Don't draw with fill tool - it uses taps
    if (_brushSettings.style == BrushStyle.fill) return;
    final pressure = _stylusPressure(e);
    setState(() {
      _currentPath = DrawnPath(
        points: [p],
        settings: _brushSettings,
        times: [e.timeStamp.inMilliseconds],
        pressures: pressure == null ? null : [pressure],
      );
    });
  }

  void _strokeMove(Offset p, PointerEvent e) {
    if (_currentPath == null) return;
    final c = _currentPath!;
    final pressure = _stylusPressure(e);
    setState(() {
      // Create a new DrawnPath with updated points to ensure repaint
      _currentPath = DrawnPath(
        points: [...c.points, p],
        settings: c.settings,
        times: [...c.times, e.timeStamp.inMilliseconds],
        pressures: c.pressures == null || pressure == null ? null : [...c.pressures!, pressure],
      );
    });
  }

  void _strokeEnd() {
    if (_currentPath == null) return;
    if (_discardStroke) {
      // the second tap of a double-tap
      _discardStroke = false;
      setState(() => _currentPath = null);
      return;
    }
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
  }

  /// Perform flood fill at the given point using scanline algorithm
  Future<void> _performFloodFill(Offset point) async {
    if (_canvasSize == null) return;
    
    final width = _canvasSize!.width.toInt();
    final height = _canvasSize!.height.toInt();
    final x = point.dx.toInt();
    final y = point.dy.toInt();
    
    if (x < 0 || x >= width || y < 0 || y >= height) return;
    
    // Capture current canvas state
    final boundary = _canvasKey.currentContext?.findRenderObject() 
        as RenderRepaintBoundary?;
    if (boundary == null) return;
    
    final image = await boundary.toImage(pixelRatio: 1.0);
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
    final fillColor = _brushSettings.color.withValues(alpha: _brushSettings.opacity);
    final a = fillColor.a;
    final fillR = (fillColor.r * a * 255).round();
    final fillG = (fillColor.g * a * 255).round();
    final fillB = (fillColor.b * a * 255).round();
    final fillA = (a * 255).round();
    
    // Don't fill if clicking on same color
    if (targetR == fillR && targetG == fillG && targetB == fillB && targetA == fillA) {
      return;
    }
    
    // Scanline flood fill algorithm
    final visited = List.filled(imgWidth * imgHeight, false);
    var minFX = imgWidth, minFY = imgHeight, maxFX = -1, maxFY = -1;
    final stack = Queue<int>();
    stack.add(y * imgWidth + x);
    
    bool matchesTarget(int idx) {
      if (idx < 0 || idx >= pixels.length ~/ 4) return false;
      final i = idx * 4;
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
      if (!matchesTarget(idx)) continue;
      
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
    
    // an image of only the pixels this fill painted, cropped to them
    if (minFX > maxFX) return; // nothing painted
    final w = maxFX - minFX + 1, h = maxFY - minFY + 1;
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
    final fillImage = await completer.future;

    // screen -> the drawing's own coordinates
    Rect toWorld(Rect v) => Rect.fromLTRB(
          (v.left - _offset.dx) / _scale,
          (v.top - _offset.dy) / _scale,
          (v.right - _offset.dx) / _scale,
          (v.bottom - _offset.dy) / _scale,
        );
    if (!mounted) return;
    setState(() {
      _fills = [
        ..._fills,
        FillOperation(
          image: fillImage,
          rect: toWorld(Rect.fromLTRB(minFX.toDouble(), minFY.toDouble(), maxFX + 1.0, maxFY + 1.0)),
        ),
      ];
      _operationHistory.add('fill'); // Track operation order
    });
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
              });
              _pinchStart();
            } else if (!_isScaling) {
              _strokeStart(_toCanvas(event.localPosition), event);
            }
          },
          onPointerMove: (event) {
            _touches[event.pointer] = event.localPosition;
            if (_isScaling) {
              _pinchUpdate();
            } else if (_pointerCount == 1) {
              _strokeMove(_toCanvas(event.localPosition), event);
            }
          },
          onPointerCancel: (event) {
            _touches.remove(event.pointer);
            // a cancelled touch must not leave the finger count stuck, or
            // single-finger strokes get treated as a pinch and ignored
            _pointerCount = (_pointerCount - 1).clamp(0, 10);
            if (_currentPath != null) setState(() => _currentPath = null);
            if (_pointerCount <= 1 && _isScaling) setState(() => _isScaling = false);
          },
          onPointerUp: (event) {
            _touches.remove(event.pointer);
            _pointerCount = (_pointerCount - 1).clamp(0, 10);
            if (_touches.length >= 2) _pinchStart(); // carry on with the remaining fingers
            if (_pointerCount == 0 && !_isScaling) _strokeEnd();
            if (_pointerCount <= 1 && _isScaling) {
              // a stroke may only start once every finger has lifted
              Future.delayed(const Duration(milliseconds: 100), () {
                if (mounted && _pointerCount == 0) setState(() => _isScaling = false);
              });
            }
          },
          child: GestureDetector(
            // double-tap: back to the fitted view
            onDoubleTap: _onDoubleTap,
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
                          scale: _scale,
                          offset: _offset,
                        ),
                        size: Size.infinite,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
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
