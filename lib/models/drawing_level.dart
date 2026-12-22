import '../config/plus_access.dart';
import '../config/flavor.dart';
/// How much the drawing tools offer (Settings → Drawing tools).
enum DrawingLevel {
  /// Draw, Fill and Eraser, one colour from a grid, three sizes.
  basic,

  /// Pen / pencil / brush, fill (colour or photo), text, shapes, full colour.
  standard,

  /// Standard plus layers, selection and more (coming).
  advanced,
}

extension DrawingLevelInfo on DrawingLevel {
  String get displayName => switch (this) {
        DrawingLevel.basic => 'Basic',
        DrawingLevel.standard => 'Standard',
        DrawingLevel.advanced => 'Advanced',
      };

  String get blurb => switch (this) {
        DrawingLevel.basic => 'Draw, fill and erase, with a simple choice of colours',
        DrawingLevel.standard => 'Pens, fills and photos, text and shapes',
        DrawingLevel.advanced => 'Standard, plus canvas rotation, colour picking, smoothing and symmetry',
      };

  /// Whether it can be chosen: Advanced is Inner Lands only (Mind Art went
  /// back to Basic and Standard; anyone on Advanced there gets Standard),
  /// and part of Plus (without it, Standard; the choice is kept).
  bool get available => this != DrawingLevel.advanced || (Flavor.isInnerLands && PlusAccess.open);

  /// Offered in Settings (Advanced shown in Inner Lands even when it needs Plus).
  bool get offered => this != DrawingLevel.advanced || Flavor.isInnerLands;
}
