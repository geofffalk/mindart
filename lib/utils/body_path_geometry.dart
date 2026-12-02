import 'dart:ui';

/// Shared geometry for the body-scan figure paths (580 x 756 source frame).
///
/// Path CSVs may hold several sub-paths (e.g. two feet) separated by a
/// `break` line; the loader turns that into a NaN offset ([kPathBreak]).
const Size kBodyFrame = Size(580, 756);
const Rect kBodyFrameRect = Rect.fromLTWH(0, 0, 580, 756);
const Offset kPathBreak = Offset(double.nan, double.nan);

bool isPathBreak(Offset p) => p.dx.isNaN || p.dy.isNaN;

/// Splits a point list on [kPathBreak] markers.
List<List<Offset>> splitSubpaths(List<Offset> points) {
  final result = <List<Offset>>[];
  var current = <Offset>[];
  for (final p in points) {
    if (isPathBreak(p)) {
      if (current.isNotEmpty) result.add(current);
      current = <Offset>[];
    } else {
      current.add(p);
    }
  }
  if (current.isNotEmpty) result.add(current);
  return result;
}

/// Number of real (non-break) points.
int countPoints(List<Offset> points) {
  var n = 0;
  for (final p in points) {
    if (!isPathBreak(p)) n++;
  }
  return n;
}

/// Bounding box of the real points, or null if there are none.
Rect? boundsOf(List<Offset> points) {
  double? l, t, r, b;
  for (final p in points) {
    if (isPathBreak(p)) continue;
    l = l == null || p.dx < l ? p.dx : l;
    t = t == null || p.dy < t ? p.dy : t;
    r = r == null || p.dx > r ? p.dx : r;
    b = b == null || p.dy > b ? p.dy : b;
  }
  if (l == null) return null;
  return Rect.fromLTRB(l, t!, r!, b!);
}

bool isClosedLoop(List<Offset> pts) =>
    pts.length > 3 && (pts.first - pts.last).distance < 2.0;

/// Smooth path through [pts] (Catmull-Rom converted to cubic Béziers).
/// Closed loops are closed seamlessly.
Path smoothPath(List<Offset> pts, {bool? closed, Path? into}) {
  final path = into ?? Path();
  if (pts.isEmpty) return path;
  if (pts.length < 3) {
    path.moveTo(pts.first.dx, pts.first.dy);
    for (final p in pts.skip(1)) {
      path.lineTo(p.dx, p.dy);
    }
    return path;
  }
  final isClosed = closed ?? isClosedLoop(pts);
  final p = isClosed ? pts.sublist(0, pts.length - 1) : pts;
  final n = p.length;
  Offset at(int i) {
    if (isClosed) return p[(i % n + n) % n];
    return p[i.clamp(0, n - 1)];
  }

  path.moveTo(p[0].dx, p[0].dy);
  final segments = isClosed ? n : n - 1;
  for (var i = 0; i < segments; i++) {
    final p0 = at(i - 1), p1 = at(i), p2 = at(i + 1), p3 = at(i + 2);
    final c1 = p1 + (p2 - p0) / 6.0;
    final c2 = p2 - (p3 - p1) / 6.0;
    path.cubicTo(c1.dx, c1.dy, c2.dx, c2.dy, p2.dx, p2.dy);
  }
  if (isClosed) path.close();
  return path;
}

/// Maps the [viewport] (source coordinates) into a canvas of [size],
/// preserving aspect ratio and centring it.
class FrameMapping {
  final double scale;
  final Offset offset;
  const FrameMapping(this.scale, this.offset);

  factory FrameMapping.fit(Size size, Rect viewport) {
    final s = (size.width / viewport.width) < (size.height / viewport.height)
        ? size.width / viewport.width
        : size.height / viewport.height;
    final dx = (size.width - viewport.width * s) / 2 - viewport.left * s;
    final dy = (size.height - viewport.height * s) / 2 - viewport.top * s;
    return FrameMapping(s, Offset(dx, dy));
  }

  Offset map(Offset p) => isPathBreak(p) ? p : Offset(offset.dx + p.dx * scale, offset.dy + p.dy * scale);
}

/// A viewport around [region] (source coordinates) with breathing room, sized
/// to the canvas aspect ratio and kept inside the frame where possible.
Rect focusViewport(Rect region, Size canvas,
    {double padding = 0.12, double minHeight = 70}) =>
    aspectViewport(focusRect(region, padding: padding, minHeight: minHeight), canvas);

/// [region] with breathing room around it (source coordinates), independent
/// of the screen.
Rect focusRect(Rect region, {double padding = 0.12, double minHeight = 70}) {
  var w = region.width * (1 + padding * 2);
  var h = region.height * (1 + padding * 2);
  if (h < minHeight) {
    w *= minHeight / h;
    h = minHeight;
  }
  return Rect.fromCenter(center: region.center, width: w, height: h);
}

/// [focus] widened or heightened (about its centre) to the canvas's shape.
Rect aspectViewport(Rect focus, Size canvas) {
  if (canvas.isEmpty) return focus;
  var w = focus.width, h = focus.height;
  final aspect = canvas.width / canvas.height;
  if (w / h < aspect) {
    w = h * aspect;
  } else {
    h = w / aspect;
  }
  return Rect.fromCenter(center: focus.center, width: w, height: h);
}

/// Drawn length of a path (sub-path jumps excluded). Tracing speed is based
/// on this: the original hand-traced paths had about one point per unit of
/// length, so this keeps the original timings regardless of sampling.
double pathLength(List<Offset> points) {
  var total = 0.0;
  for (var i = 1; i < points.length; i++) {
    final a = points[i - 1], b = points[i];
    if (isPathBreak(a) || isPathBreak(b)) continue;
    total += (b - a).distance;
  }
  return total;
}
