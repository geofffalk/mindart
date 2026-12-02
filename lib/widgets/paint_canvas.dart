import 'dart:ui' as ui;
import 'dart:collection';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'dart:typed_data';
import '../models/brush_settings.dart';


/// A single stroke/path drawn on the canvas
class DrawnPath {
  final List<Offset> points;
  final BrushSettings settings;

  DrawnPath({
    required this.points,
    required this.settings,
  });

  Paint get paint => settings.paint;
}

/// Represents a flood fill operation
class FillOperation {
  final Offset point;
  final Color color;
  final double opacity;
  
  FillOperation({
    required this.point,
    required this.color,
    required this.opacity,
  });
}

/// Custom painter for drawing on canvas
class PaintCanvasPainter extends CustomPainter {
  final List<DrawnPath> paths;
  final List<FillOperation> fills;
  final List<String> operationHistory;
  final DrawnPath? currentPath;
  final ui.Image? fillMask;
  /// Where [fillMask] sits in the drawing's own coordinates.
  final Rect? fillMaskRect;
  /// Drawing coordinates -> screen: scale, then offset.
  final double scale;
  final Offset offset;

  PaintCanvasPainter({
    required this.paths,
    required this.fills,
    required this.operationHistory,
    this.currentPath,
    this.fillMask,
    this.fillMaskRect,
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
    // Find the index of the last fill in history
    final lastFillIndex = operationHistory.lastIndexOf('fill');
    
    if (lastFillIndex != -1 && fillMask != null) {
      // Draw cumulative fill mask which includes all paths and fills up to that point
      final src = Rect.fromLTWH(0, 0, fillMask!.width.toDouble(), fillMask!.height.toDouble());
      canvas.drawImageRect(fillMask!, src, fillMaskRect ?? src, Paint()..filterQuality = FilterQuality.medium);
      
      // Calculate how many paths were captured in that fill mask
      int pathsInMask = 0;
      for (int i = 0; i <= lastFillIndex; i++) {
        if (operationHistory[i] == 'path') pathsInMask++;
      }
      
      // Draw only the paths that were created AFTER the last fill
      for (int i = pathsInMask; i < paths.length; i++) {
        _drawPath(canvas, paths[i]);
      }
    } else {
      // No fills or mask, draw all completed paths
      for (final path in paths) {
        _drawPath(canvas, path);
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
  @override
  bool shouldRepaint(covariant PaintCanvasPainter oldDelegate) {
    // Compare list identity (not just length) to detect undo operations
    return !identical(oldDelegate.paths, paths) || 
           oldDelegate.currentPath != currentPath ||
           !identical(oldDelegate.fills, fills) ||
           !identical(oldDelegate.operationHistory, operationHistory) ||
           oldDelegate.fillMask != fillMask ||
           oldDelegate.scale != scale ||
           oldDelegate.offset != offset;
  }
}

/// Interactive painting canvas widget
class PaintCanvas extends StatefulWidget {
  final Color backgroundColor;
  final void Function(Uint8List imageData)? onExport;

  const PaintCanvas({
    super.key,
    this.backgroundColor = Colors.transparent,
    this.onExport,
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
  ui.Image? _fillMask;
  Rect? _fillMaskRect; // where the mask sits, in drawing coordinates
  Rect? _fillMaskContent; // its painted part, in drawing coordinates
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
      _fillMask = null;
      _fillMaskRect = null;
      _fillMaskContent = null;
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
        _regenerateFillMask();
      }
      // undone back to nothing: a fresh drawing frame at the current size
      if (_operationHistory.isEmpty && _canvasSize != null) {
        _fillMask = null;
        _fillMaskRect = null;
        _fillMaskContent = null;
      _fillMaskContent = null;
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
        fillMask: _fillMask,
        fillMaskRect: _fillMaskRect,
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

  bool get _hasContent => _paths.isNotEmpty || _fillMask != null;

  /// Bounds of the strokes (drawing coordinates): what has to stay in view
  /// when the canvas changes shape. Fills are left out: a fill of an open
  /// area spreads to the edges of the screen it was made on, and counting it
  /// would shrink the drawing on every rotate-and-fill. (Zooming out is the
  /// pinch's job.)
  Rect? _contentBounds({bool withFills = false}) {
    Rect? r = withFills ? _fillMaskContent : null;
    for (final p in _paths) {
      if (p.points.isEmpty) continue;
      var b = Rect.fromPoints(p.points.first, p.points.first);
      for (final q in p.points) {
        b = b.expandToInclude(Rect.fromPoints(q, q));
      }
      b = b.inflate(p.settings.size / 2 + 1);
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

  void _strokeStart(Offset p) {
    _discardStroke = false;
    // Don't draw with fill tool - it uses taps
    if (_brushSettings.style == BrushStyle.fill) return;
    setState(() {
      _currentPath = DrawnPath(points: [p], settings: _brushSettings);
    });
  }

  void _strokeMove(Offset p) {
    if (_currentPath == null) return;
    setState(() {
      // Create a new DrawnPath with updated points to ensure repaint
      _currentPath = DrawnPath(
        points: [..._currentPath!.points, p],
        settings: _currentPath!.settings,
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
      _paths.add(_currentPath!);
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
    
    // Fill color with opacity
    final fillColor = _brushSettings.color.withValues(alpha: _brushSettings.opacity);
    final fillR = (fillColor.r * 255).round();
    final fillG = (fillColor.g * 255).round();
    final fillB = (fillColor.b * 255).round();
    final fillA = (fillColor.a * 255).round();
    
    // Don't fill if clicking on same color
    if (targetR == fillR && targetG == fillG && targetB == fillB && targetA == fillA) {
      return;
    }
    
    // Scanline flood fill algorithm
    final visited = List.filled(imgWidth * imgHeight, false);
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
      
      // Fill this pixel
      final i = idx * 4;
      pixels[i] = fillR;
      pixels[i + 1] = fillG;
      pixels[i + 2] = fillB;
      pixels[i + 3] = fillA;
      
      // Add neighbors
      if (px > 0) stack.add(idx - 1);
      if (px < imgWidth - 1) stack.add(idx + 1);
      if (py > 0) stack.add(idx - imgWidth);
      if (py < imgHeight - 1) stack.add(idx + imgWidth);
    }
    
    // Create new image from modified pixels
    final codec = await ui.instantiateImageCodec(
      await _createPngFromRgba(pixels, imgWidth, imgHeight),
    );
    final frame = await codec.getNextFrame();
    
    // the mask covers the screen as it is now: record where that is in the
    // drawing's coordinates, and which part of it is painted
    var minX = imgWidth, minY = imgHeight, maxX = -1, maxY = -1;
    for (var py = 0; py < imgHeight; py++) {
      for (var px = 0; px < imgWidth; px++) {
        if (pixels[(py * imgWidth + px) * 4 + 3] == 0) continue;
        if (px < minX) minX = px;
        if (px > maxX) maxX = px;
        if (py < minY) minY = py;
        if (py > maxY) maxY = py;
      }
    }
    Rect toWorld(Rect v) => Rect.fromLTRB(
          (v.left - _offset.dx) / _scale,
          (v.top - _offset.dy) / _scale,
          (v.right - _offset.dx) / _scale,
          (v.bottom - _offset.dy) / _scale,
        );
    setState(() {
      _fills.add(FillOperation(
        point: point,
        color: _brushSettings.color,
        opacity: _brushSettings.opacity,
      ));
      _operationHistory.add('fill'); // Track operation order
      _fillMask = frame.image;
      _fillMaskRect = toWorld(Rect.fromLTWH(0, 0, imgWidth.toDouble(), imgHeight.toDouble()));
      _fillMaskContent = maxX < 0
          ? null
          : toWorld(Rect.fromLTRB(minX.toDouble(), minY.toDouble(), maxX + 1.0, maxY + 1.0));
    });
  }
  
  Future<Uint8List> _createPngFromRgba(Uint8List rgba, int width, int height) async {
    // Convert RGBA to PNG using ui.Image
    final completer = ui.PictureRecorder();
    final canvas = Canvas(completer);
    
    // Create image descriptor
    final descriptor = ui.ImageDescriptor.raw(
      await ui.ImmutableBuffer.fromUint8List(rgba),
      width: width,
      height: height,
      pixelFormat: ui.PixelFormat.rgba8888,
    );
    final codec = await descriptor.instantiateCodec();
    final frame = await codec.getNextFrame();
    
    canvas.drawImage(frame.image, Offset.zero, Paint());
    final picture = completer.endRecording();
    final img = await picture.toImage(width, height);
    final data = await img.toByteData(format: ui.ImageByteFormat.png);
    return data!.buffer.asUint8List();
  }
  
  Future<void> _regenerateFillMask() async {
    if (_canvasSize == null) return;
    final lastFillIndex = _operationHistory.lastIndexOf('fill');
    if (lastFillIndex == -1) {
      setState(() {
        _fillMask = null;
        _fillMaskRect = null;
        _fillMaskContent = null;
      _fillMaskContent = null;
      });
      return;
    }

    // To regenerate properly, we need to re-run the fills in sequence
    // This is complex because each fill depends on the state of the canvas at that time.
    // For now, if we undo a fill, we clear the mask and we'll need a better strategy
    // for multiple fills if the user does them frequently.
    // However, the most important case is undoing the 'last' operation.
    
    setState(() {
      _fillMask = null;
      _fillMaskRect = null;
      _fillMaskContent = null;
    });
    
    // If there are still fills left, we should ideally re-apply them.
    // But since _fills doesn't store the resulting bitmap for each step, 
    // we just clear it for now to avoid showing an outdated mask.
    // In a future update, we could store a snapshot per fill operation.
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
              _strokeStart(_toCanvas(event.localPosition));
            }
          },
          onPointerMove: (event) {
            _touches[event.pointer] = event.localPosition;
            if (_isScaling) {
              _pinchUpdate();
            } else if (_pointerCount == 1) {
              _strokeMove(_toCanvas(event.localPosition));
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
                          fillMask: _fillMask,
                          fillMaskRect: _fillMaskRect,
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
