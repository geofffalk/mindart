enum AppVisualTheme {
  blueNeon,
  sketchbook,
  pencil,
  childlike;

  String get displayName {
    switch (this) {
      case AppVisualTheme.blueNeon:
        return 'Neon Glow';
      case AppVisualTheme.sketchbook:
        return 'Sketchbook';
      case AppVisualTheme.pencil:
        return 'Paper';
      case AppVisualTheme.childlike:
        return 'Childlike';
    }
  }
}
