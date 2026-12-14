import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui' show Offset;

/// A point in body space: metres, z up from the soles, turning about z.
class Vec3 {
  final double x, y, z;
  const Vec3(this.x, this.y, this.z);
  Vec3 operator +(Vec3 o) => Vec3(x + o.x, y + o.y, z + o.z);
  Vec3 operator -(Vec3 o) => Vec3(x - o.x, y - o.y, z - o.z);
  Vec3 operator *(double s) => Vec3(x * s, y * s, z * s);
  double dot(Vec3 o) => x * o.x + y * o.y + z * o.z;
  Vec3 cross(Vec3 o) => Vec3(y * o.z - z * o.y, z * o.x - x * o.z, x * o.y - y * o.x);
  @override
  String toString() => 'Vec3(${x.toStringAsFixed(3)}, ${y.toStringAsFixed(3)}, ${z.toStringAsFixed(3)})';
}

/// Where a body point lands on a frame.
class Projected {
  /// Position in frame pixels (the rendered image, e.g. 600 x 1100).
  final Offset at;

  /// Pixels per metre at that depth (to size things placed there).
  final double scale;

  /// How far toward the back of the body it is: -1 nearest the camera,
  /// +1 the far side (seen through the glass).
  final double back;
  const Projected(this.at, this.scale, this.back);
}

/// A light copy of a glass figure's body (about 1000 triangles, exported
/// with its frames by tool/blender/render_glass_figure.py, `body.json`)
/// with the render camera, so a spot tapped on any frame can be found
/// inside the body, and a body point drawn on any frame as it turns.
///
/// Frame i shows the body turned by 2*pi*i/frames about z; the camera
/// looks along +y from [camera], focal length [focal] pixels, centred.
class BodyModel {
  final double width, height, focal;
  final Vec3 camera;
  final int frames;
  final List<Vec3> vertices;
  final List<List<int>> triangles;

  /// The top of the head (metres above the soles).
  late final double top = vertices.fold<double>(0, (m, v) => v.z > m ? v.z : m);

  /// Half the body's depth from front to back, for [Projected.back].
  late final double _halfDepth = () {
    var r = 0.0;
    for (final v in vertices) {
      r = math.max(r, math.sqrt(v.x * v.x + v.y * v.y));
    }
    return math.max(0.05, r * 0.5);
  }();

  BodyModel({
    required this.width,
    required this.height,
    required this.focal,
    required this.camera,
    required this.frames,
    required this.vertices,
    required this.triangles,
  });

  factory BodyModel.fromJson(String source) {
    final j = jsonDecode(source) as Map<String, dynamic>;
    Vec3 v(List<dynamic> c) => Vec3((c[0] as num).toDouble(), (c[1] as num).toDouble(), (c[2] as num).toDouble());
    return BodyModel(
      width: (j['width'] as num).toDouble(),
      height: (j['height'] as num).toDouble(),
      focal: (j['focal'] as num).toDouble(),
      camera: v(j['camera'] as List<dynamic>),
      frames: j['frames'] as int,
      vertices: [for (final c in j['vertices'] as List<dynamic>) v(c as List<dynamic>)],
      triangles: [
        for (final t in j['triangles'] as List<dynamic>) [for (final i in t as List<dynamic>) i as int]
      ],
    );
  }

  /// The body's turn (radians) at a frame position (fractional frames).
  double angleAt(double frame) => 2 * math.pi * frame / frames;

  static Vec3 _turn(Vec3 p, double a) {
    final c = math.cos(a), s = math.sin(a);
    return Vec3(p.x * c - p.y * s, p.x * s + p.y * c, p.z);
  }

  /// Where body point [p] appears with the body turned by [angle].
  Projected project(Vec3 p, double angle) {
    final w = _turn(p, angle);
    final d = w.y - camera.y;
    final at = Offset(width / 2 + focal * (w.x - camera.x) / d, height / 2 - focal * (w.z - camera.z) / d);
    return Projected(at, focal / d, (w.y / _halfDepth).clamp(-1.0, 1.0));
  }

  /// The point inside the body under frame pixel [at], with the body turned
  /// by [angle]: [depth] of the way from where a ray through that pixel
  /// enters the body to where it leaves (0.5 = midway; the first part it
  /// passes through, so an arm in front of the chest gives a point in the
  /// arm). Null off the body.
  Vec3? inside(Offset at, double angle, {double depth = 0.5}) {
    // the ray in the turned (world) frame, then turned back into body space
    final dir = Vec3((at.dx - width / 2) / focal, 1, -(at.dy - height / 2) / focal);
    final o = _turn(camera, -angle);
    final d = _turn(dir, -angle);
    final hits = <double>[];
    for (final t in triangles) {
      final h = _hit(o, d, vertices[t[0]], vertices[t[1]], vertices[t[2]]);
      if (h != null) hits.add(h);
    }
    if (hits.isEmpty) return null;
    hits.sort();
    final enter = hits.first;
    // the exit: the next surface beyond this one (a lone hit, at a seam,
    // means a sliver: stay just inside)
    final exit = hits.length > 1 ? hits[1] : enter + 0.02;
    return o + d * (enter + (exit - enter) * depth);
  }

  /// The point on the skin under frame pixel [at], with the body turned by
  /// [angle] (where the ray through that pixel first meets the body).
  /// Null off the body.
  Vec3? surface(Offset at, double angle) {
    final dir = Vec3((at.dx - width / 2) / focal, 1, -(at.dy - height / 2) / focal);
    final o = _turn(camera, -angle);
    final d = _turn(dir, -angle);
    double? nearest;
    for (final t in triangles) {
      final h = _hit(o, d, vertices[t[0]], vertices[t[1]], vertices[t[2]]);
      if (h != null && (nearest == null || h < nearest)) nearest = h;
    }
    return nearest == null ? null : o + d * nearest;
  }

  /// Ray/triangle intersection (Moller-Trumbore): distance along [d], or null.
  static double? _hit(Vec3 o, Vec3 d, Vec3 a, Vec3 b, Vec3 c) {
    const eps = 1e-9;
    final e1 = b - a, e2 = c - a;
    final p = d.cross(e2);
    final det = e1.dot(p);
    if (det.abs() < eps) return null;
    final inv = 1 / det;
    final s = o - a;
    final u = s.dot(p) * inv;
    if (u < 0 || u > 1) return null;
    final q = s.cross(e1);
    final v = d.dot(q) * inv;
    if (v < 0 || u + v > 1) return null;
    final t = e2.dot(q) * inv;
    return t > eps ? t : null;
  }
}
