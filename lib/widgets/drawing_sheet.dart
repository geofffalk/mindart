import 'package:flutter/material.dart';

import '../config/flavor.dart';
import '../config/theme.dart';
import '../models/saved_session.dart';

/// The Space look's drawing sheet: entries from before the sheet colour was
/// kept were all drawn on it (Inner Lands was Space only).
const kSpaceSheet = Color(0xFF0F1622);

/// The sheet to show behind an entry's drawings: the one they were made on,
/// when it isn't the sheet of the look now (pale strokes drawn on the dark
/// Space sheet would vanish on paper). Null: nothing needed. Mind Art: null.
Color? sheetBehind(SavedSession s) {
  if (!Flavor.isInnerLands || s.isAiImage || s.isStory) return null;
  final made = s.sheetColour == null ? kSpaceSheet : Color(s.sheetColour!);
  return made.toARGB32() == AppTheme.sheet.toARGB32() ? null : made;
}

/// [child] (a drawing) on [sheet], if there is one.
Widget onSheet(Color? sheet, Widget child, {double radius = 0}) {
  if (sheet == null) return child;
  return DecoratedBox(
    decoration: BoxDecoration(color: sheet, borderRadius: BorderRadius.circular(radius)),
    child: child,
  );
}
