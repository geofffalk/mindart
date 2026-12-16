// Drawings are shown on the sheet they were made on when the look's sheet
// differs (pale strokes on the dark Space sheet vanish on paper).
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mindart_flutter/config/flavor.dart';
import 'package:mindart_flutter/config/theme.dart';
import 'package:mindart_flutter/models/saved_session.dart';
import 'package:mindart_flutter/models/visual_theme.dart';
import 'package:mindart_flutter/widgets/drawing_sheet.dart';

void main() {
  tearDown(() {
    Flavor.debugOverride = null;
    AppTheme.current = AppVisualTheme.pencil;
  });

  SavedSession entry({int? sheet, int id = 4}) => SavedSession(
      meditationId: id, meditationTitle: 'x', sessionTime: 1, drawings: [Uint8List(1)], sheetColour: sheet);

  test('Inner Lands on Paper: old entries (no colour kept) show on the dark Space sheet', () {
    Flavor.debugOverride = AppFlavor.innerlands;
    AppTheme.current = AppVisualTheme.pencil;
    expect(sheetBehind(entry()), kSpaceSheet);
    // made on paper: nothing behind it
    expect(sheetBehind(entry(sheet: AppTheme.sheet.toARGB32())), isNull);
  });

  test('Inner Lands in Space: a drawing made on paper shows on its paper', () {
    Flavor.debugOverride = AppFlavor.innerlands;
    AppTheme.current = AppVisualTheme.blueNeon;
    expect(sheetBehind(entry()), isNull, reason: 'made in Space');
    expect(sheetBehind(entry(sheet: 0xFFFFFDF8)), const Color(0xFFFFFDF8));
  });

  test('AI images and stories are pictures of their own: nothing behind', () {
    Flavor.debugOverride = AppFlavor.innerlands;
    AppTheme.current = AppVisualTheme.pencil;
    expect(sheetBehind(entry(id: SavedSession.aiImageId)), isNull);
    expect(sheetBehind(entry(id: SavedSession.storyId)), isNull);
  });

  test('Mind Art: never', () {
    expect(sheetBehind(entry()), isNull);
  });
}
