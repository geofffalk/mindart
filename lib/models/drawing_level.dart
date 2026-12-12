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
        DrawingLevel.advanced => 'Layers, selection and more. Coming soon',
      };

  /// Advanced isn't built yet: shown, but can't be chosen.
  bool get available => this != DrawingLevel.advanced;
}
