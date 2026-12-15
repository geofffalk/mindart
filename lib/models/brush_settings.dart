import 'package:flutter/material.dart';

/// Types of brushes available in the paint canvas
enum BrushStyle {
  pen,
  neon,
  fill,
  eraser,
  /// places text boxes (see canvas_items.dart)
  text,
  /// draws shapes (see canvas_items.dart)
  shape,
  /// Advanced: the lasso, to select part of the drawing
  select,
}

/// What the pen draws like. Chosen in the pen's colour palette (so the
/// toolbar stays uncluttered).
enum BrushNib {
  /// an even line, the same width all along
  pen,
  /// thin graphite with a grain; a little thinner when moved fast
  pencil,
  /// a paintbrush: full when slow, thin and tapering when flicked
  brush,
  /// flat, see-through felt-tip ink, darker where strokes cross
  marker,
  /// a soft cloud of fine dots that builds up where it lingers
  spray,
  /// soft, wide and grainy
  charcoal,
  /// see-through washes with bleeding edges and darker rims
  watercolour,
  /// thick opaque paint with bristle streaks
  oil,
  /// a finger through wet paint: drags and blends what's there (draws
  /// nothing of its own)
  smudge,
}

extension BrushNibInfo on BrushNib {
  String get displayName => switch (this) {
        BrushNib.pen => 'Pen',
        BrushNib.pencil => 'Pencil',
        BrushNib.brush => 'Brush',
        BrushNib.marker => 'Marker',
        BrushNib.spray => 'Spray',
        BrushNib.charcoal => 'Charcoal',
        BrushNib.watercolour => 'Watercolour',
        BrushNib.oil => 'Oils',
        BrushNib.smudge => 'Smudge',
      };

  IconData get icon => switch (this) {
        BrushNib.pen => Icons.draw,
        BrushNib.pencil => Icons.edit,
        BrushNib.brush => Icons.brush,
        BrushNib.marker => Icons.border_color,
        BrushNib.spray => Icons.grain,
        BrushNib.charcoal => Icons.texture,
        BrushNib.watercolour => Icons.water_drop_outlined,
        BrushNib.oil => Icons.format_paint_outlined,
        BrushNib.smudge => Icons.blur_on,
      };
}

/// Display information for brush styles
extension BrushStyleInfo on BrushStyle {
  String get displayName {
    switch (this) {
      case BrushStyle.pen:
        return 'Pen';
      case BrushStyle.neon:
        return 'Neon';
      case BrushStyle.fill:
        return 'Fill';
      case BrushStyle.eraser:
        return 'Eraser';
      case BrushStyle.text:
        return 'Text';
      case BrushStyle.shape:
        return 'Shape';
      case BrushStyle.select:
        return 'Select';
    }
  }

  IconData get icon {
    switch (this) {
      case BrushStyle.pen:
        return Icons.edit;
      case BrushStyle.neon:
        return Icons.auto_awesome;
      case BrushStyle.fill:
        return Icons.format_color_fill;
      case BrushStyle.eraser:
        return Icons.square;
      case BrushStyle.text:
        return Icons.title;
      case BrushStyle.shape:
        return Icons.category_outlined;
      case BrushStyle.select:
        return Icons.gesture;
    }
  }
  
  /// Default stroke width for this brush type
  double get defaultSize {
    switch (this) {
      case BrushStyle.pen:
        return 5.0;
      case BrushStyle.neon:
        return 6.0;
      case BrushStyle.fill:
        return 1.0; // Not used for fill
      case BrushStyle.eraser:
        return 20.0;
      case BrushStyle.text:
      case BrushStyle.shape:
      case BrushStyle.select:
        return 4.0; // their own settings live in canvas_items.dart
    }
  }
  
  /// Default opacity for this brush type
  double get defaultOpacity {
    switch (this) {
      case BrushStyle.pen:
        return 1.0;
      case BrushStyle.neon:
        return 1.0;
      case BrushStyle.fill:
        return 1.0;
      case BrushStyle.eraser:
        return 1.0;
      case BrushStyle.text:
      case BrushStyle.shape:
      case BrushStyle.select:
        return 1.0;
    }
  }
  
  /// Whether this tool supports drawing strokes
  bool get isStrokeTool {
    switch (this) {
      case BrushStyle.pen:
      case BrushStyle.neon:
      case BrushStyle.eraser:
        return true;
      case BrushStyle.fill:
      case BrushStyle.text:
      case BrushStyle.shape:
      case BrushStyle.select:
        return false;
    }
  }
  
  /// Get paint style configuration for this brush
  Paint getPaint(Color color, double size, double opacity) {
    final paint = Paint()
      ..color = color.withAlpha((opacity * 255).round())
      ..strokeWidth = size
      ..style = PaintingStyle.stroke;
    
    switch (this) {
      case BrushStyle.pen:
        paint.strokeCap = StrokeCap.round;
        paint.strokeJoin = StrokeJoin.round;
        break;
      case BrushStyle.neon:
        // Neon uses MaskFilter for glow effect
        paint.strokeCap = StrokeCap.round;
        paint.maskFilter = const MaskFilter.blur(BlurStyle.outer, 4);
        break;
      case BrushStyle.fill:
        // Fill uses fill style instead of stroke
        paint.style = PaintingStyle.fill;
        break;
      case BrushStyle.eraser:
        paint.strokeCap = StrokeCap.round;
        // Use white color to 'erase' on white background
        // erase to transparent (the sheet and anything under it show through)
        paint.color = const Color(0xFF000000);
        paint.blendMode = BlendMode.clear;
        break;
      case BrushStyle.text:
      case BrushStyle.shape:
      case BrushStyle.select:
        break; // drawn by their items (or nothing), not as strokes
    }
    
    return paint;
  }
}

/// Immutable brush settings snapshot
class BrushSettings {
  final BrushStyle style;
  final Color color;
  final double size; // 1.0 - 100.0
  final double opacity; // 0.0 - 1.0
  /// how the pen draws (pen tool only)
  final BrushNib nib;
  
  const BrushSettings({
    required this.style,
    required this.color,
    required this.size,
    required this.opacity,
    this.nib = BrushNib.pen,
  });
  
  /// Create settings with defaults for a brush style
  factory BrushSettings.forStyle(BrushStyle style, {Color color = Colors.black}) {
    return BrushSettings(
      style: style,
      color: color,
      size: style.defaultSize,
      opacity: style.defaultOpacity,
    );
  }
  
  /// Get the configured paint for rendering
  Paint get paint => style.getPaint(color, size, opacity);
  
  BrushSettings copyWith({
    BrushStyle? style,
    Color? color,
    double? size,
    double? opacity,
    BrushNib? nib,
  }) {
    return BrushSettings(
      style: style ?? this.style,
      color: color ?? this.color,
      size: size ?? this.size,
      opacity: opacity ?? this.opacity,
      nib: nib ?? this.nib,
    );
  }
}
