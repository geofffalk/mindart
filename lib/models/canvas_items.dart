import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'stickers.dart';

/// Text and shapes placed on the drawing. Unlike strokes they stay editable:
/// they can be selected, moved and resized (and text retyped). Everything
/// is in the drawing's own coordinates, like strokes, so zoom, rotation,
/// saving and the fill tool treat them the same way.

// ---------------------------------------------------------------- fonts

enum TextFont { inter, outfit, caveat, serif }

extension TextFontInfo on TextFont {
  String get displayName => switch (this) {
        TextFont.inter => 'Clean',
        TextFont.outfit => 'Round',
        TextFont.caveat => 'Hand',
        TextFont.serif => 'Serif',
      };

  /// The font at a size and colour. Only the bundled weights are asked for
  /// (google_fonts may not fetch at runtime); italic is applied on top and
  /// slanted by the engine, as no italic files are bundled.
  TextStyle style({
    required double size,
    required Color color,
    bool bold = false,
    bool italic = false,
  }) {
    final weight = bold ? FontWeight.w700 : FontWeight.w400;
    final base = switch (this) {
      TextFont.inter => GoogleFonts.inter(fontWeight: weight),
      TextFont.outfit => GoogleFonts.outfit(fontWeight: weight),
      TextFont.caveat => GoogleFonts.caveat(fontWeight: weight),
      // the phone's own serif: Georgia on iPhone, Noto Serif on Android
      TextFont.serif => TextStyle(
          fontFamily: defaultTargetPlatform == TargetPlatform.iOS ? 'Georgia' : 'serif',
          fontWeight: weight),
    };
    return base.copyWith(
      fontSize: size,
      color: color,
      height: 1.2,
      fontStyle: italic ? FontStyle.italic : FontStyle.normal,
    );
  }
}

// ---------------------------------------------------------------- shapes

enum ShapeKind {
  circle, ellipse, square, rectangle, pill, triangle, star, heart, line, arrow,
  // Inner Beasties' stickers (lib/models/stickers.dart)
  eyesRound, eyesWide, eyeOne, eyesHappy, eyesSleepy, eyesCross,
  browsUp, browsCross, browsSad,
  mouthSmile, mouthGrin, mouthTongue, mouthFrown, mouthOpen, mouthWobbly,
  sun, cloud, drop, lightning, flower, moon, sparkle, speech, thought, music,
}

extension ShapeKindInfo on ShapeKind {
  String get displayName => switch (this) {
        ShapeKind.circle => 'Circle',
        ShapeKind.ellipse => 'Oval',
        ShapeKind.square => 'Square',
        ShapeKind.rectangle => 'Rectangle',
        ShapeKind.pill => 'Pill',
        ShapeKind.triangle => 'Triangle',
        ShapeKind.star => 'Star',
        ShapeKind.heart => 'Heart',
        ShapeKind.line => 'Line',
        ShapeKind.arrow => 'Arrow',
        ShapeKind.eyesRound => 'Round eyes',
        ShapeKind.eyesWide => 'Wide eyes',
        ShapeKind.eyeOne => 'One eye',
        ShapeKind.eyesHappy => 'Smiling eyes',
        ShapeKind.eyesSleepy => 'Sleepy eyes',
        ShapeKind.eyesCross => 'Cross eyes',
        ShapeKind.browsUp => 'Raised eyebrows',
        ShapeKind.browsCross => 'Cross eyebrows',
        ShapeKind.browsSad => 'Sad eyebrows',
        ShapeKind.mouthSmile => 'Smile',
        ShapeKind.mouthGrin => 'Grin',
        ShapeKind.mouthTongue => 'Tongue out',
        ShapeKind.mouthFrown => 'Frown',
        ShapeKind.mouthOpen => 'Open mouth',
        ShapeKind.mouthWobbly => 'Wobbly mouth',
        ShapeKind.sun => 'Sun',
        ShapeKind.cloud => 'Cloud',
        ShapeKind.drop => 'Drop',
        ShapeKind.lightning => 'Lightning',
        ShapeKind.flower => 'Flower',
        ShapeKind.moon => 'Moon',
        ShapeKind.sparkle => 'Sparkle',
        ShapeKind.speech => 'Speech bubble',
        ShapeKind.thought => 'Thought bubble',
        ShapeKind.music => 'Music',
      };

  /// One of Inner Beasties' stickers (not offered with the shapes elsewhere).
  bool get isSticker => index > ShapeKind.arrow.index;

  /// How wide it is for its height, when placed.
  double get aspect => switch (this) {
        ShapeKind.eyesRound || ShapeKind.eyesWide || ShapeKind.eyesHappy || ShapeKind.eyesSleepy || ShapeKind.eyesCross => 2,
        ShapeKind.browsUp || ShapeKind.browsCross || ShapeKind.browsSad => 2.8,
        ShapeKind.mouthSmile || ShapeKind.mouthFrown || ShapeKind.mouthGrin || ShapeKind.mouthWobbly => 2,
        ShapeKind.mouthTongue => 1.6,
        ShapeKind.ellipse || ShapeKind.rectangle => 1.5,
        ShapeKind.pill => 2,
        ShapeKind.cloud => 1.5,
        ShapeKind.speech || ShapeKind.thought => 1.3,
        ShapeKind.mouthOpen || ShapeKind.drop || ShapeKind.lightning || ShapeKind.music => 0.8,
        _ => 1,
      };

  /// Kept as wide as they are tall when drawn or resized.
  bool get keepsSquare => this == ShapeKind.circle || this == ShapeKind.square;

  /// Drawn from one end to the other (two end handles, no fill).
  bool get isLine => this == ShapeKind.line || this == ShapeKind.arrow;
}

/// The outline of a shape filling [r] (not for lines; see [ShapeItem]).
Path shapePath(ShapeKind kind, Rect r) {
  switch (kind) {
    case ShapeKind.circle:
    case ShapeKind.ellipse:
      return Path()..addOval(r);
    case ShapeKind.square:
    case ShapeKind.rectangle:
      return Path()..addRect(r);
    case ShapeKind.pill:
      return Path()
        ..addRRect(RRect.fromRectAndRadius(r, Radius.circular(math.min(r.width, r.height) / 2)));
    case ShapeKind.triangle:
      return Path()
        ..moveTo(r.center.dx, r.top)
        ..lineTo(r.right, r.bottom)
        ..lineTo(r.left, r.bottom)
        ..close();
    case ShapeKind.star:
      final path = Path();
      for (var i = 0; i < 10; i++) {
        final a = -math.pi / 2 + i * math.pi / 5;
        final k = i.isEven ? 1.0 : 0.42;
        final p = Offset(r.center.dx + math.cos(a) * r.width / 2 * k,
            r.center.dy + math.sin(a) * r.height / 2 * k * 1.05 + r.height * 0.03);
        i == 0 ? path.moveTo(p.dx, p.dy) : path.lineTo(p.dx, p.dy);
      }
      return path..close();
    case ShapeKind.heart:
      Offset u(double x, double y) => Offset(r.left + x * r.width, r.top + y * r.height);
      final a = u(0.5, 0.95);
      final path = Path()..moveTo(a.dx, a.dy);
      void c(double x1, double y1, double x2, double y2, double x3, double y3) {
        final p1 = u(x1, y1), p2 = u(x2, y2), p3 = u(x3, y3);
        path.cubicTo(p1.dx, p1.dy, p2.dx, p2.dy, p3.dx, p3.dy);
      }
      c(0.15, 0.68, 0.0, 0.48, 0.0, 0.29);
      c(0.0, 0.12, 0.12, 0.02, 0.27, 0.02);
      c(0.38, 0.02, 0.46, 0.08, 0.5, 0.19);
      c(0.54, 0.08, 0.62, 0.02, 0.73, 0.02);
      c(0.88, 0.02, 1.0, 0.12, 1.0, 0.29);
      c(1.0, 0.48, 0.85, 0.68, 0.5, 0.95);
      return path..close();
    case ShapeKind.line:
    case ShapeKind.arrow:
      return Path()
        ..moveTo(r.left, r.top)
        ..lineTo(r.right, r.bottom);
    default:
      // a sticker: its outline, if it has one
      return stickerParts(kind, r).outline ?? (Path()..addRect(r));
  }
}

// ---------------------------------------------------------------- items

/// Something placed on the drawing that stays editable.
sealed class CanvasItem {
  const CanvasItem();

  /// The layer it's on (Advanced; 0 otherwise).
  int get layer;

  /// Part of its layer's mask (Advanced): it hides that much of the layer.
  bool get mask;

  /// The same item on another layer.
  CanvasItem onLayer(int layer);

  /// What it covers, in drawing coordinates.
  Rect get bounds;

  CanvasItem moved(Offset by);

  void paint(Canvas canvas);

  /// Whether a touch at [p] (drawing coordinates) picks it; [slop] is the
  /// touch tolerance in drawing units.
  bool hits(Offset p, double slop);
}

class TextItem extends CanvasItem {
  final String text;
  /// Top-left corner.
  final Offset origin;
  final double fontSize;
  final Color color;
  final double opacity;
  final TextFont font;
  final bool bold;
  final bool italic;
  @override
  final int layer;
  /// Part of its layer's mask: hides, instead of drawing (Advanced).
  @override
  final bool mask;

  const TextItem({
    required this.text,
    required this.origin,
    required this.fontSize,
    required this.color,
    this.opacity = 1,
    this.font = TextFont.inter,
    this.bold = false,
    this.italic = false,
    this.layer = 0,
    this.mask = false,
  });

  @override
  TextItem onLayer(int layer) => TextItem(
      text: text, origin: origin, fontSize: fontSize, color: color, opacity: opacity,
      font: font, bold: bold, italic: italic, layer: layer, mask: mask);

  TextStyle get style =>
      font.style(size: fontSize, color: color.withValues(alpha: opacity), bold: bold, italic: italic);

  TextPainter layout() => TextPainter(
        text: TextSpan(text: text.isEmpty ? ' ' : text, style: style),
        textDirection: TextDirection.ltr,
      )..layout();

  @override
  Rect get bounds {
    final size = layout().size;
    return origin & Size(math.max(size.width, fontSize * 0.6), size.height);
  }

  @override
  TextItem moved(Offset by) => copyWith(origin: origin + by);

  @override
  void paint(Canvas canvas) {
    if (text.isEmpty) return;
    layout().paint(canvas, origin);
  }

  @override
  bool hits(Offset p, double slop) => bounds.inflate(slop).contains(p);

  TextItem copyWith({
    String? text,
    Offset? origin,
    double? fontSize,
    Color? color,
    double? opacity,
    TextFont? font,
    bool? bold,
    bool? italic,
  }) =>
      TextItem(
        text: text ?? this.text,
        origin: origin ?? this.origin,
        fontSize: fontSize ?? this.fontSize,
        color: color ?? this.color,
        opacity: opacity ?? this.opacity,
        font: font ?? this.font,
        bold: bold ?? this.bold,
        italic: italic ?? this.italic,
        layer: layer,
        mask: mask,
      );
}

class ShapeItem extends CanvasItem {
  final ShapeKind kind;
  /// Opposite corners (for a line or arrow: its start and end).
  final Offset a, b;
  final Color color;
  final double opacity;
  final bool filled;
  final double strokeWidth;
  /// Filled in with the fill tool (an outline shape): a colour or a photo
  /// inside its outline, which moves and resizes with it.
  final Color? fillColor;
  final ui.Image? fillPhoto;
  final double fillOpacity;
  @override
  final int layer;
  /// Part of its layer's mask: hides, instead of drawing (Advanced).
  @override
  final bool mask;
  /// Slant (Advanced): [skewX] moves the top and bottom edges sideways
  /// (x += skewX * y), [skewY] the left and right edges up and down
  /// (y += skewY * x), both about the box's centre. 0 = none. Lines never.
  final double skewX, skewY;

  const ShapeItem({
    required this.kind,
    required this.a,
    required this.b,
    required this.color,
    this.opacity = 1,
    this.filled = false,
    this.strokeWidth = 4,
    this.fillColor,
    this.fillPhoto,
    this.fillOpacity = 1,
    this.layer = 0,
    this.mask = false,
    this.skewX = 0,
    this.skewY = 0,
  });

  @override
  ShapeItem onLayer(int layer) => ShapeItem(
      kind: kind, a: a, b: b, color: color, opacity: opacity, filled: filled, strokeWidth: strokeWidth,
      fillColor: fillColor, fillPhoto: fillPhoto, fillOpacity: fillOpacity, layer: layer, mask: mask,
      skewX: skewX, skewY: skewY);

  bool get skewed => !kind.isLine && (skewX != 0 || skewY != 0);

  /// The slant as a change of position: the offset a point [v] from the
  /// centre gets.
  Offset shearOf(Offset v) => Offset(skewX * v.dy, skewY * v.dx);

  /// A point of the unslanted box -> where it is drawn.
  Offset slant(Offset p) {
    if (!skewed) return p;
    final c = rect.center;
    return p + shearOf(p - c);
  }

  /// Where a drawn point is in the unslanted box (undoes [slant]).
  Offset unslant(Offset p) {
    if (!skewed) return p;
    final c = rect.center;
    final d = p - c;
    final det = 1 - skewX * skewY;
    return c + Offset((d.dx - skewX * d.dy) / det, (d.dy - skewY * d.dx) / det);
  }

  /// The slant about the centre, as a matrix (drawing coordinates).
  Matrix4 get _slantMatrix {
    final c = rect.center;
    final m = Matrix4.identity()
      ..setEntry(0, 1, skewX)
      ..setEntry(1, 0, skewY);
    return Matrix4.translationValues(c.dx, c.dy, 0)..multiply(m)..multiply(Matrix4.translationValues(-c.dx, -c.dy, 0));
  }

  /// The box's corners as drawn: top-left, top-right, bottom-right,
  /// bottom-left.
  List<Offset> get corners {
    final r = rect;
    return [slant(r.topLeft), slant(r.topRight), slant(r.bottomRight), slant(r.bottomLeft)];
  }

  /// The middle of each edge as drawn: top, right, bottom, left.
  List<Offset> get edgeMiddles {
    final r = rect;
    return [
      slant(r.topCenter),
      slant(r.centerRight),
      slant(r.bottomCenter),
      slant(r.centerLeft),
    ];
  }

  /// The box as drawn (the slanted box's bounds).
  Rect get drawnBox {
    if (!skewed) return rect;
    final c = corners;
    var r = Rect.fromPoints(c[0], c[1]);
    for (final p in c.skip(2)) {
      r = r.expandToInclude(Rect.fromPoints(p, p));
    }
    return r;
  }

  /// The shape's outline as drawn (not a line).
  Path get outline {
    final o = kind.isSticker ? (stickerParts(kind, rect).outline ?? Path()) : shapePath(kind, rect);
    return skewed ? o.transform(_slantMatrix.storage) : o;
  }

  bool get hasInsideFill => !filled && !kind.isLine && (fillColor != null || fillPhoto != null);

  /// As the fill tool sees it when finding areas: outlines and solid
  /// colour only (no photo or fill inside).
  ShapeItem forBoundaries() => ShapeItem(
      kind: kind, a: a, b: b, color: color, opacity: opacity, filled: filled, strokeWidth: strokeWidth,
      layer: layer, mask: mask, skewX: skewX, skewY: skewY);

  Rect get rect => Rect.fromPoints(a, b);

  double get _arrowHead => math.max(10, strokeWidth * 4);

  @override
  Rect get bounds => drawnBox.inflate(strokeWidth / 2 + (kind == ShapeKind.arrow ? _arrowHead : 1));

  @override
  ShapeItem moved(Offset by) => copyWith(a: a + by, b: b + by);

  @override
  void paint(Canvas canvas) {
    final paint = Paint()
      ..color = color.withValues(alpha: opacity)
      ..isAntiAlias = true
      ..strokeWidth = strokeWidth
      ..strokeJoin = StrokeJoin.round
      ..strokeCap = StrokeCap.round
      ..style = filled && !kind.isLine ? PaintingStyle.fill : PaintingStyle.stroke;
    if (kind.isLine) {
      final path = Path()
        ..moveTo(a.dx, a.dy)
        ..lineTo(b.dx, b.dy);
      final d = b - a;
      if (kind == ShapeKind.arrow && d.distance > 0.5) {
        final dir = d / d.distance;
        for (final turn in [0.5, -0.5]) {
          final c = math.cos(turn), s = math.sin(turn);
          final back = Offset(dir.dx * c - dir.dy * s, dir.dx * s + dir.dy * c) * _arrowHead;
          path
            ..moveTo(b.dx, b.dy)
            ..lineTo(b.dx - back.dx, b.dy - back.dy);
        }
      }
      canvas.drawPath(path, paint);
      return;
    }
    final outline = this.outline;
    if (kind.isSticker) {
      if (hasInsideFill) {
        canvas.drawPath(
            outline,
            fillPhoto != null
                ? _photoPaint(fillPhoto!, fillOpacity)
                : (Paint()
                  ..isAntiAlias = true
                  ..color = fillColor!.withValues(alpha: fillOpacity)));
      }
      final parts = stickerParts(kind, rect);
      Path at(Path p) => skewed ? p.transform(_slantMatrix.storage) : p;
      for (final p in parts.lines) {
        canvas.drawPath(at(p), paint..style = PaintingStyle.stroke);
      }
      for (final p in parts.solids) {
        canvas.drawPath(at(p), paint..style = PaintingStyle.fill);
      }
      return;
    }
    if (filled && fillPhoto != null) {
      // a solid shape filled with a photo: the photo, no outline
      canvas.drawPath(outline, _photoPaint(fillPhoto!, opacity));
      return;
    }
    if (hasInsideFill) {
      final photo = fillPhoto;
      canvas.drawPath(
          outline,
          photo != null
              ? _photoPaint(photo, fillOpacity)
              : (Paint()
                ..isAntiAlias = true
                ..color = fillColor!.withValues(alpha: fillOpacity)));
    }
    canvas.drawPath(outline, paint);
  }

  /// [photo] covering the shape's box, centred, at [alpha].
  Paint _photoPaint(ui.Image photo, double alpha) {
    final r = rect;
    final scale = math.max(r.width / photo.width, r.height / photo.height);
    final m = (skewed ? _slantMatrix : Matrix4.identity()) // slanted with the shape
      ..translateByDouble(r.center.dx - photo.width * scale / 2, r.center.dy - photo.height * scale / 2, 0, 1)
      ..scaleByDouble(scale, scale, 1, 1);
    return Paint()
      ..isAntiAlias = true
      ..shader = ImageShader(photo, TileMode.clamp, TileMode.clamp, m.storage, filterQuality: FilterQuality.medium)
      ..color = Color.fromRGBO(0, 0, 0, alpha);
  }

  @override
  bool hits(Offset p, double slop) {
    if (!kind.isLine) return rect.inflate(slop + strokeWidth / 2).contains(unslant(p));
    // near the line itself
    final d = b - a;
    final len2 = d.dx * d.dx + d.dy * d.dy;
    final t = len2 == 0 ? 0.0 : (((p - a).dx * d.dx + (p - a).dy * d.dy) / len2).clamp(0.0, 1.0);
    return (p - (a + d * t)).distance <= slop + strokeWidth / 2;
  }

  ShapeItem copyWith({
    ShapeKind? kind,
    Offset? a,
    Offset? b,
    Color? color,
    double? opacity,
    bool? filled,
    double? strokeWidth,
    double? skewX,
    double? skewY,
  }) =>
      ShapeItem(
        kind: kind ?? this.kind,
        a: a ?? this.a,
        b: b ?? this.b,
        color: color ?? this.color,
        opacity: opacity ?? this.opacity,
        filled: filled ?? this.filled,
        strokeWidth: strokeWidth ?? this.strokeWidth,
        fillColor: fillColor,
        fillPhoto: fillPhoto,
        fillOpacity: fillOpacity,
        layer: layer,
        mask: mask,
        skewX: skewX ?? this.skewX,
        skewY: skewY ?? this.skewY,
      );

  /// Filled in with the fill tool: [colour], or [photo] if given. A solid
  /// shape stays solid: a colour becomes its colour, a photo its fill (no
  /// outline appears); an outline shape gets the colour or photo inside.
  ShapeItem withInsideFill({required Color colour, ui.Image? photo, required double opacity}) => filled
      ? ShapeItem(
          kind: kind,
          a: a,
          b: b,
          color: photo == null ? colour : color,
          opacity: opacity,
          filled: true,
          strokeWidth: strokeWidth,
          fillPhoto: photo,
          layer: layer,
          mask: mask,
          skewX: skewX,
          skewY: skewY,
        )
      : ShapeItem(
          kind: kind,
          a: a,
          b: b,
          color: color,
          opacity: this.opacity,
          filled: false,
          strokeWidth: strokeWidth,
          fillColor: photo == null ? colour : null,
          fillPhoto: photo,
          fillOpacity: opacity,
          layer: layer,
          mask: mask,
          skewX: skewX,
          skewY: skewY,
        );
}

// ---------------------------------------------------------------- tool settings

/// What the text tool puts down next (and its panel shows).
class TextToolSettings {
  final Color color;
  final double opacity;
  final double size;
  final TextFont font;
  final bool bold;
  final bool italic;

  const TextToolSettings({
    this.color = Colors.black,
    this.opacity = 1,
    this.size = 32,
    this.font = TextFont.inter,
    this.bold = false,
    this.italic = false,
  });

  TextToolSettings copyWith({
    Color? color,
    double? opacity,
    double? size,
    TextFont? font,
    bool? bold,
    bool? italic,
  }) =>
      TextToolSettings(
        color: color ?? this.color,
        opacity: opacity ?? this.opacity,
        size: size ?? this.size,
        font: font ?? this.font,
        bold: bold ?? this.bold,
        italic: italic ?? this.italic,
      );

  /// A text's own settings, e.g. to show them in the panel.
  factory TextToolSettings.of(TextItem t) => TextToolSettings(
      color: t.color, opacity: t.opacity, size: t.fontSize, font: t.font, bold: t.bold, italic: t.italic);

  TextItem applyTo(TextItem t) =>
      t.copyWith(color: color, opacity: opacity, fontSize: size, font: font, bold: bold, italic: italic);
}

/// What the shape tool draws next (and its panel shows).
class ShapeToolSettings {
  final ShapeKind kind;
  final Color color;
  final double opacity;
  final bool filled;
  final double strokeWidth;
  /// Filled shapes: a photo instead of the colour (and its file, for the
  /// toolbar and panel).
  final ui.Image? photo;
  final Uint8List? photoBytes;

  const ShapeToolSettings({
    this.kind = ShapeKind.circle,
    this.color = Colors.black,
    this.opacity = 1,
    this.filled = false,
    this.strokeWidth = 4,
    this.photo,
    this.photoBytes,
  });

  /// Filled with a photo (or, with null, with the colour).
  bool get fillsWithPhoto => filled && photo != null;

  ShapeToolSettings withPhoto(ui.Image? photo, Uint8List? bytes) => ShapeToolSettings(
      kind: kind, color: color, opacity: opacity, filled: filled, strokeWidth: strokeWidth,
      photo: photo, photoBytes: bytes);

  ShapeToolSettings copyWith({
    ShapeKind? kind,
    Color? color,
    double? opacity,
    bool? filled,
    double? strokeWidth,
  }) =>
      ShapeToolSettings(
        kind: kind ?? this.kind,
        color: color ?? this.color,
        opacity: opacity ?? this.opacity,
        filled: filled ?? this.filled,
        strokeWidth: strokeWidth ?? this.strokeWidth,
        photo: photo,
        photoBytes: photoBytes,
      );

  factory ShapeToolSettings.of(ShapeItem s) => ShapeToolSettings(
      kind: s.kind,
      color: s.color,
      opacity: s.opacity,
      filled: s.filled,
      strokeWidth: s.strokeWidth,
      photo: s.filled ? s.fillPhoto : null);

  ShapeItem applyTo(ShapeItem s) {
    var b = s.b;
    // turning a shape into a circle or square: make it as wide as it is tall
    if (kind.keepsSquare && !s.kind.keepsSquare) {
      final side = math.max((s.b - s.a).dx.abs(), (s.b - s.a).dy.abs());
      b = s.a + Offset(side * ((s.b - s.a).dx < 0 ? -1 : 1), side * ((s.b - s.a).dy < 0 ? -1 : 1));
    }
    final shaped = s.copyWith(kind: kind, b: b, color: color, opacity: opacity, filled: filled, strokeWidth: strokeWidth);
    if (!filled) return shaped; // an outline keeps any fill put inside it
    // solid: its colour, or the photo
    return ShapeItem(
      kind: kind,
      a: shaped.a,
      b: shaped.b,
      color: color,
      opacity: opacity,
      filled: true,
      strokeWidth: strokeWidth,
      fillPhoto: photo,
      layer: s.layer,
      mask: s.mask,
      skewX: s.skewX,
      skewY: s.skewY,
    );
  }
}

// ---------------------------------------------------------------- symmetry

/// Advanced drawing: each pen stroke is repeated, mirrored or rotated about
/// the centre of the drawing.
enum SymmetryMode { off, mirror, quad, radial6, radial8 }

extension SymmetryModeInfo on SymmetryMode {
  String get displayName => switch (this) {
        SymmetryMode.off => 'Off',
        SymmetryMode.mirror => 'Mirror',
        SymmetryMode.quad => 'Four-way',
        SymmetryMode.radial6 => 'Radial 6',
        SymmetryMode.radial8 => 'Radial 8',
      };

  /// The copies of a stroke (the first is the stroke itself), each a
  /// transform about [centre].
  List<Matrix4> transforms(Offset centre) {
    Matrix4 about(Matrix4 m) => Matrix4.identity()
      ..translateByDouble(centre.dx, centre.dy, 0, 1)
      ..multiply(m)
      ..translateByDouble(-centre.dx, -centre.dy, 0, 1);
    Matrix4 scale(double x, double y) => Matrix4.diagonal3Values(x, y, 1);
    Matrix4 turn(int k, int n) => Matrix4.rotationZ(2 * math.pi * k / n);
    return switch (this) {
      SymmetryMode.off => [Matrix4.identity()],
      SymmetryMode.mirror => [Matrix4.identity(), about(scale(-1, 1))],
      SymmetryMode.quad => [
          Matrix4.identity(),
          about(scale(-1, 1)),
          about(scale(1, -1)),
          about(scale(-1, -1)),
        ],
      SymmetryMode.radial6 => [for (var k = 0; k < 6; k++) about(turn(k, 6))],
      SymmetryMode.radial8 => [for (var k = 0; k < 8; k++) about(turn(k, 8))],
    };
  }

  /// The lines to show as guides while drawing (drawing coordinates), long
  /// enough to cross any drawing frame.
  List<(Offset, Offset)> guides(Offset centre, double reach) {
    (Offset, Offset) line(double angle) {
      final d = Offset(math.cos(angle), math.sin(angle)) * reach;
      return (centre - d, centre + d);
    }
    return switch (this) {
      SymmetryMode.off => const [],
      SymmetryMode.mirror => [line(math.pi / 2)],
      SymmetryMode.quad => [line(math.pi / 2), line(0)],
      SymmetryMode.radial6 => [for (var k = 0; k < 3; k++) line(math.pi / 2 + k * math.pi / 3)],
      SymmetryMode.radial8 => [for (var k = 0; k < 4; k++) line(math.pi / 2 + k * math.pi / 4)],
    };
  }
}

// ---------------------------------------------------------------- layers

/// Advanced drawing: a layer. Everything drawn is on one; they're drawn
/// bottom to top, each with its own opacity, and can be hidden. A layer's
/// mask hides parts of it without erasing them.
/// How a layer combines with what's beneath it (Advanced).
enum LayerBlend {
  normal,
  multiply,
  screen,
  overlay,
  softLight,
  lighten;

  String get displayName => switch (this) {
        LayerBlend.normal => 'Normal',
        LayerBlend.multiply => 'Multiply',
        LayerBlend.screen => 'Screen',
        LayerBlend.overlay => 'Overlay',
        LayerBlend.softLight => 'Soft light',
        LayerBlend.lighten => 'Lighten',
      };

  BlendMode get mode => switch (this) {
        LayerBlend.normal => BlendMode.srcOver,
        LayerBlend.multiply => BlendMode.multiply,
        LayerBlend.screen => BlendMode.screen,
        LayerBlend.overlay => BlendMode.overlay,
        LayerBlend.softLight => BlendMode.softLight,
        LayerBlend.lighten => BlendMode.lighten,
      };
}

class CanvasLayer {
  final int id;
  final String name;
  final bool visible;
  final double opacity;
  /// How it combines with the layers (and paper) beneath it.
  final LayerBlend blend;

  const CanvasLayer(
      {required this.id, required this.name, this.visible = true, this.opacity = 1, this.blend = LayerBlend.normal});

  CanvasLayer copyWith({String? name, bool? visible, double? opacity, LayerBlend? blend}) => CanvasLayer(
      id: id,
      name: name ?? this.name,
      visible: visible ?? this.visible,
      opacity: opacity ?? this.opacity,
      blend: blend ?? this.blend);
}
