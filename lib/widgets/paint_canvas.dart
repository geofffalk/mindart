import '../utils/drawing_image.dart';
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

  PaintCanvasPainter({
    required this.paths,
    required this.fills,
    required this.operationHistory,
    this.currentPath,
    this.fillMask,
  });

  @override
  void paint(Canvas canvas, Size size) {
    // Own layer: the eraser clears pixels to transparent within it.
    canvas.saveLayer(Offset.zero & size, Paint());
    // Find the index of the last fill in history
    final lastFillIndex = operationHistory.lastIndexOf('fill');
    
    if (lastFillIndex != -1 && fillMask != null) {
      // Draw cumulative fill mask which includes all paths and fills up to that point
      canvas.drawImage(fillMask!, Offset.zero, Paint());
      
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
           oldDelegate.fillMask != fillMask;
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
  List<FillOperation> _fills = [];
  final List<String> _operationHistory = []; // 'path' or 'fill' to track order
  DrawnPath? _currentPath;
  BrushSettings _brushSettings = BrushSettings.forStyle(BrushStyle.pen);
  final GlobalKey _canvasKey = GlobalKey();
  ui.Image? _fillMask;
  Size? _canvasSize;
  
  // Zoom/pan state
  final TransformationController _transformationController = TransformationController();
  static const double _minScale = 1.0;
  static const double _maxScale = 5.0;
  bool _isZoomed = false;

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
    });
  }

  /// Export canvas as PNG bytes
  Future<Uint8List?> export() async {
    try {
      final boundary = _canvasKey.currentContext?.findRenderObject() 
          as RenderRepaintBoundary?;
      if (boundary == null) return null;

      final image = await boundary.toImage(pixelRatio: 2.0);
      final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
      return byteData?.buffer.asUint8List();
    } catch (e) {
      print('Error exporting canvas: $e');
      return null;
    }
  }

  void _onTapUp(TapUpDetails details) {
    // Handle fill tool taps
    if (_brushSettings.style == BrushStyle.fill) {
      _performFloodFill(details.localPosition);
    }
  }

  Offset _toCanvas(Offset viewportPoint) =>
      _transformationController.toScene(viewportPoint);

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
    
    setState(() {
      _fills.add(FillOperation(
        point: point,
        color: _brushSettings.color,
        opacity: _brushSettings.opacity,
      ));
      _operationHistory.add('fill'); // Track operation order
      _fillMask = frame.image;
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
      setState(() => _fillMask = null);
      return;
    }

    // To regenerate properly, we need to re-run the fills in sequence
    // This is complex because each fill depends on the state of the canvas at that time.
    // For now, if we undo a fill, we clear the mask and we'll need a better strategy
    // for multiple fills if the user does them frequently.
    // However, the most important case is undoing the 'last' operation.
    
    setState(() => _fillMask = null);
    
    // If there are still fills left, we should ideally re-apply them.
    // But since _fills doesn't store the resulting bitmap for each step, 
    // we just clear it for now to avoid showing an outdated mask.
    // In a future update, we could store a snapshot per fill operation.
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        _canvasSize = Size(constraints.maxWidth, constraints.maxHeight);
        
        // Strokes come straight from raw touches, so they start exactly where
        // the finger lands (a drag recogniser only starts after ~18 px of
        // movement, losing the start of every stroke).
        return Listener(
          onPointerDown: (event) {
            _pointerCount++;
            if (_pointerCount > 1) {
              // a second finger: this is a pinch, not a stroke
              setState(() {
                _isScaling = true;
                _currentPath = null;
              });
            } else if (!_isScaling) {
              _strokeStart(_toCanvas(event.localPosition));
            }
          },
          onPointerMove: (event) {
            if (_pointerCount == 1 && !_isScaling) _strokeMove(_toCanvas(event.localPosition));
          },
          onPointerCancel: (event) {
            // a cancelled touch must not leave the finger count stuck, or
            // single-finger strokes get treated as a pinch and ignored
            _pointerCount = (_pointerCount - 1).clamp(0, 10);
            if (_currentPath != null) setState(() => _currentPath = null);
            if (_pointerCount <= 1 && _isScaling) setState(() => _isScaling = false);
          },
          onPointerUp: (event) {
            _pointerCount = (_pointerCount - 1).clamp(0, 10);
            if (_pointerCount == 0 && !_isScaling) _strokeEnd();
            if (_pointerCount <= 1 && _isScaling) {
              // Delay to let InteractiveViewer finish
              Future.delayed(const Duration(milliseconds: 100), () {
                if (mounted && _pointerCount == 0) setState(() => _isScaling = false);
              });
            }
          },
          child: GestureDetector(
            // Double-tap to reset zoom
            onDoubleTap: _onDoubleTap,
            child: InteractiveViewer(
              transformationController: _transformationController,
              minScale: _minScale,
              maxScale: _maxScale,
              panEnabled: false, // one finger draws; move the view with two
              scaleEnabled: true,
              onInteractionEnd: (details) {
                final scale = _transformationController.value.getMaxScaleOnAxis();
                setState(() {
                  _isZoomed = scale > 1.05;
                });
              },
              child: RepaintBoundary(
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
    // Reset zoom to 1.0
    _transformationController.value = Matrix4.identity();
    setState(() {
      _isZoomed = false;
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
