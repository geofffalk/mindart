import '../../config/flavor.dart';
import '../../models/drawing_level.dart';

/// Where the sheet's own buttons (Eyes closed, Paper) live.
enum SheetButtons {
  /// On the sheet, top left (Basic everywhere; Mind Art's Standard).
  sheet,

  /// Paper in the top bar, no Eyes closed (Inner Lands' Standard: user).
  topBar,

  /// In the overflow "More" menu (Advanced).
  overflow,
}

/// What the drawing screen offers, for the app in use and the drawing
/// level chosen: worked out once, so the screen asks this, not the app and
/// the level separately. How it looks is [PaintSkin].
class PaintFeatures {
  final DrawingLevel level;
  final SheetButtons sheetButtons;

  /// Drawing with eyes closed (not in Inner Beasties).
  final bool eyesClosed;

  /// Android's Back and edge swipes close the screen (Inner Beasties: only
  /// its ✕ does, user: a stroke from the screen's edge lost the drawing).
  final bool backGestureCloses;

  /// AI enhance is offered here (if the service is there): Inner Lands, and
  /// any free drawing.
  final bool enhance;

  /// The drawing keeps its sheet's colour, and replays of its making are
  /// saved (Inner Lands' story videos).
  final bool keepsSheetAndReplay;

  const PaintFeatures({
    required this.level,
    required this.sheetButtons,
    required this.eyesClosed,
    required this.backGestureCloses,
    required this.enhance,
    required this.keepsSheetAndReplay,
  });

  /// For the app in use, at [level]; [freeDrawing]: from the Draw tab or
  /// the Journal (not a meditation's).
  factory PaintFeatures.of(DrawingLevel level, {required bool freeDrawing}) => PaintFeatures(
        level: level,
        sheetButtons: level == DrawingLevel.advanced
            ? SheetButtons.overflow
            : level == DrawingLevel.standard && Flavor.isInnerLands
                ? SheetButtons.topBar
                : SheetButtons.sheet,
        eyesClosed: !Flavor.isKids,
        backGestureCloses: !Flavor.isKids,
        enhance: freeDrawing || Flavor.isInnerLands,
        keepsSheetAndReplay: Flavor.isInnerLands,
      );

  bool get basic => level == DrawingLevel.basic;

  /// Advanced's extras: two-finger rotation, slanted shapes, smoothing,
  /// symmetry, colour picking, Select, Layers, Crop and the More menu.
  bool get advanced => level == DrawingLevel.advanced;
}
