import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;
import 'dart:collection';
import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/material.dart';
import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/rendering.dart';
import 'dart:typed_data';
import 'package:perfect_freehand/perfect_freehand.dart';
import '../models/brush_settings.dart';
import '../models/canvas_items.dart';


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
      } else if (op.startsWith('item:')) {
        // which item: named in the op, so items can be put in front of or
        // behind other things
        final i = int.parse(op.substring(5));
        if (i < items.length && i != hiddenItem) items[i]?.paint(canvas);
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
  final List<CanvasItem?> items;
  final List<ItemChange> itemChanges;
  const CanvasSnapshot({
    required this.paths,
    required this.fills,
    required this.history,
    required this.worldSize,
    this.items = const [],
    this.itemChanges = const [],
  });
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
  const ItemChange(this.at, this.index, this.previous, {this.moveFrom, this.moveTo});
  bool get isReorder => moveFrom != null;
}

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
  /// Something was drawn, undone or redone (the undo / redo buttons).
  final VoidCallback? onHistoryChanged;

  const PaintCanvas({
    super.key,
    this.backgroundColor = Colors.transparent,
    this.onExport,
    this.initial,
    this.onTextStyle,
    this.onHistoryChanged,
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
  CanvasSnapshot? snapshot() {
    finishEditing();
    return _operationHistory.isEmpty || _worldSize == null
        ? null
        : CanvasSnapshot(
            paths: List.of(_paths),
            fills: List.of(_fills),
            history: List.of(_operationHistory),
            worldSize: _worldSize!,
            items: List.of(_items),
            itemChanges: List.of(_itemChanges),
          );
  }

  // ---------------------------------------------------------- text & shapes

  List<CanvasItem?> _items = [];
  final List<ItemChange> _itemChanges = [];
  /// A photo for the fill tool to fill with, instead of its colour.
  ui.Image? fillPhoto;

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
    return b.inflate(p.settings.size + 2); // a brush can be wider than its size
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
    if (row == null || _editing) return const [];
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
      final y = item.origin.dy * _scale + _offset.dy;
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
  Rect _toScreenRect(Rect r) => Rect.fromLTRB(
      r.left * _scale + _offset.dx, r.top * _scale + _offset.dy,
      r.right * _scale + _offset.dx, r.bottom * _scale + _offset.dy);
  Offset _toScreen(Offset p) => p * _scale + _offset;

  /// The selected item's handles on screen: shape corners (a line's two
  /// ends), or a text's bottom-right corner (it scales the text).
  List<Offset> _handles() {
    final item = selectedItem;
    if (item == null || _editing) return const [];
    if (item is ShapeItem) {
      if (item.kind.isLine) return [_toScreen(item.a), _toScreen(item.b)];
      final r = _toScreenRect(item.rect);
      return [r.topLeft, r.topRight, r.bottomRight, r.bottomLeft];
    }
    return [_toScreenRect(item.bounds).bottomRight];
  }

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
      if (item == null || (item is TextItem) != wantText) continue;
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
                fillPhoto: st.fillsWithPhoto ? st.photo : null));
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
        if (!_gestureMoved) deselect();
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
                italic: t.italic));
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
      final r = item.rect;
      final corners = [r.topLeft, r.topRight, r.bottomRight, r.bottomLeft];
      final fixed = corners[(h + 2) % 4];
      var d = w - fixed;
      if (item.kind.keepsSquare) {
        final side = math.max(d.dx.abs(), d.dy.abs());
        d = Offset(side * (d.dx < 0 ? -1 : 1), side * (d.dy < 0 ? -1 : 1));
      }
      return item.copyWith(a: fixed, b: fixed + d);
    }
    final t = item as TextItem;
    // the text scales about its top-left corner, following the handle
    final b = t.bounds;
    final was = (b.bottomRight - b.topLeft).distance;
    final now = (w - b.topLeft).distance;
    final size = (t.fontSize * now / math.max(1, was)).clamp(6.0, 400.0);
    return t.copyWith(fontSize: size);
  }

  /// The selection box, handles and delete button, and the text editor:
  /// over the canvas, outside what is saved or flood-filled.
  Widget _itemOverlay() {
    final item = selectedItem;
    if (item == null) return const SizedBox.shrink();
    final box = _toScreenRect(item.bounds).inflate(6);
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
        // wide enough never to wrap, like the drawn text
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
      _items = List.of(initial.items);
      _itemChanges.addAll(initial.itemChanges);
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

  set brushSettings(BrushSettings settings) {
    // another tool: finish with any selected text or shape
    if (settings.style != _brushSettings.style) deselect();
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
    _dotTimes.clear();
    setState(() {
      _paths.clear();
      _fills.clear();
      _operationHistory.clear();
      _items = [];
      _itemChanges.clear();
      _redo.clear();
      _selected = null;
      _editing = false;
      _currentPath = null;
      // a blank canvas starts a fresh drawing frame at the current size
      if (_canvasSize != null) _fitTo(_canvasSize!);
    });
  }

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
        if (c.isReorder) {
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
        items: _items,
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

  bool get _hasContent => _paths.isNotEmpty || _fills.isNotEmpty || _items.any((i) => i != null);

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
    // Don't draw with fill tool - it uses taps; text and shapes have their own
    if (_brushSettings.style == BrushStyle.fill || _itemTool) return;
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
    _changed();
  }

  /// Perform flood fill at the given point using scanline algorithm
  Future<void> _performFloodFill(Offset point) async {
    if (_canvasSize == null) return;
    
    final width = _canvasSize!.width.toInt();
    final height = _canvasSize!.height.toInt();
    final x = point.dx.toInt();
    final y = point.dy.toInt();
    
    if (x < 0 || x >= width || y < 0 || y >= height) return;
    
    // The lines that make the areas, as on screen: strokes, text, shape
    // outlines and solid shapes. Earlier fills and photos are left out, so
    // tapping a filled area refills the whole area (a photo's many colours
    // would otherwise break it into fragments).
    final rec = ui.PictureRecorder();
    PaintCanvasPainter(
      paths: _paths,
      fills: const [],
      operationHistory: [for (final op in _operationHistory) if (op != 'fill') op],
      items: [for (final i in _items) i is ShapeItem ? i.forBoundaries() : i],
      scale: _scale,
      offset: _offset,
    ).paint(Canvas(rec), _canvasSize!);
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
    final fillColor = _brushSettings.color.withValues(alpha: _brushSettings.opacity);
    final a = fillColor.a;
    final fillR = (fillColor.r * a * 255).round();
    final fillG = (fillColor.g * a * 255).round();
    final fillB = (fillColor.b * a * 255).round();
    final fillA = (a * 255).round();
    
    // Don't fill if clicking on same color
    if (fillPhoto == null && targetR == fillR && targetG == fillG && targetB == fillB && targetA == fillA) {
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
    final photo = fillPhoto;

    // Filling the inside of a shape: the fill becomes the shape's own, so it
    // moves, resizes and duplicates with it.
    final region = Rect.fromLTRB(
      (minFX - _offset.dx) / _scale,
      (minFY - _offset.dy) / _scale,
      (maxFX + 1 - _offset.dx) / _scale,
      (maxFY + 1 - _offset.dy) / _scale,
    );
    final si = _shapeFilledBy(_toCanvas(point), region);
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
      if (!shapePath(item.kind, item.rect).contains(tap)) continue;
      final outer = item.rect.inflate(item.strokeWidth + 2);
      final inner = item.rect.deflate(item.strokeWidth / 2);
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
              });
              _pinchStart();
            } else if (!_isScaling) {
              if (_itemTool) {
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
            } else if (_pointerCount == 1) {
              if (_itemTool) {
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
            if (_gesture != _ItemGesture.none) setState(_itemCancel);
            if (_pointerCount <= 1 && _isScaling) setState(() => _isScaling = false);
          },
          onPointerUp: (event) {
            _touches.remove(event.pointer);
            _pointerCount = (_pointerCount - 1).clamp(0, 10);
            if (_touches.length >= 2) _pinchStart(); // carry on with the remaining fingers
            if (_pointerCount == 0 && !_isScaling) {
              _itemTool ? _itemUp() : _strokeEnd();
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
            onDoubleTap: _itemTool ? null : _onDoubleTap,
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
                        ),
                        size: Size.infinite,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          // selection handles and the text editor: on top, never saved
          Positioned.fill(child: _itemOverlay()),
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
  final Rect box;
  final (Offset, Offset)? line;
  final List<Offset> handles;
  final Offset? delete;
  final Color colour;

  _SelectionPainter({
    required this.box,
    required this.line,
    required this.handles,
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
      final path = Path()..addRect(box);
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
      old.box != box || old.line != line || old.delete != delete || old.colour != colour ||
      !listEquals(old.handles, handles);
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
