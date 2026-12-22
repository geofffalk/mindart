// CHARACTERISATION of the drawing screen (before refactoring it): for each
// app, drawing level, kind of drawing and orientation, what the screen shows
// at first, and after each of its tools is tapped once (chosen) and again
// (its panel), compared with test/goldens/paint_screen/.
//
// The goldens describe what the screen DOES today. After a change that is
// MEANT to alter it, rewrite them:
//   UPDATE_PAINT_SCREEN=1 flutter test test/paint_screen_steps_test.dart
// and read the diff.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mindart_flutter/config/flavor.dart';
import 'package:mindart_flutter/models/drawing_level.dart';
import 'package:mindart_flutter/screens/paint_screen.dart';
import 'package:mindart_flutter/services/ai_enhance_service.dart';
import 'package:mindart_flutter/services/settings_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fonts.dart';
import 'support/paint_describe.dart';
import 'support/player_harness.dart' show serveProjectAssets;

final _update = Platform.environment['UPDATE_PAINT_SCREEN'] == '1';

/// Taps that open dialogs, recorders or other screens: not followed here.
const _skip = {'Close', 'Save', 'Clear', 'Undo', 'Redo', 'Voice notes', 'AI enhance'};

/// Basic's tools, by their labels.
const _basicTools = ['Draw', 'Fill', 'Shapes', 'Eraser', 'Colour'];

void main() {
  final runs = <(String, AppFlavor, DrawingLevel, bool)>[
    for (final level in [DrawingLevel.basic, DrawingLevel.standard])
      for (final free in [false, true]) ('mindart', AppFlavor.mindart, level, free),
    for (final level in DrawingLevel.values)
      for (final free in [false, true]) ('innerlands', AppFlavor.innerlands, level, free),
    ('kids', AppFlavor.kids, DrawingLevel.basic, false),
  ];
  for (final (app, flavor, level, free) in runs) {
    for (final landscape in [false, true]) {
      final name = '${app}_${level.name}_${free ? 'free' : 'meditation'}_${landscape ? 'landscape' : 'portrait'}';
      testWidgets(name, (tester) async {
        final text = await _walk(tester, flavor, level, free, landscape);
        final file = File('test/goldens/paint_screen/$name.txt');
        if (_update || !file.existsSync()) {
          file
            ..createSync(recursive: true)
            ..writeAsStringSync(text);
          return;
        }
        if (text != file.readAsStringSync()) {
          File('${file.path}.actual').writeAsStringSync(text);
          fail('${file.path} differs: see ${file.path}.actual');
        }
      }, timeout: const Timeout(Duration(minutes: 3)));
    }
  }
}

Future<void> _open(WidgetTester tester, AppFlavor flavor, DrawingLevel level, bool free, bool landscape) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pumpWidget(MaterialApp(
    home: PaintScreen(
      // a meditation's drawing, a Draw-tab drawing, or Inner Beasties' check-in
      meditationId: flavor == AppFlavor.kids ? 1001 : (free ? -1 : 4),
      meditationTitle: free ? 'Drawing' : 'Transformation - Long',
      sessionTime: 1,
      drawingIndex: 1,
      drawingName: free ? null : 'Before',
      asksTitle: free,
      keepsDraft: free,
      level: level,
    ),
  ));
  await _settle(tester);
}

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 6; i++) {
    await tester.pump(const Duration(milliseconds: 150));
  }
  await settleFontsOnce(tester);
}

Future<String> _walk(WidgetTester tester, AppFlavor flavor, DrawingLevel level, bool free, bool landscape) async {
  SharedPreferences.setMockInitialValues({});
  await SettingsService().init();
  Flavor.debugOverride = flavor;
  AiEnhanceService.instance = flavor == AppFlavor.innerlands ? FakeAiEnhanceService() : null;
  addTearDown(() {
    Flavor.debugOverride = null;
    AiEnhanceService.instance = null;
  });
  serveProjectAssets(tester);
  tester.view.physicalSize = landscape ? const Size(2220, 1080) : const Size(1080, 2220);
  tester.view.devicePixelRatio = 2.75;
  addTearDown(tester.view.reset);

  final out = StringBuffer();
  await _open(tester, flavor, level, free, landscape);
  out.writeln('== at first\n${describePaint(tester)}');

  // every tool on the screen: each tapped on a fresh screen, then again
  final tools = <(String, Finder)>[
    for (final t in tester.widgetList<Tooltip>(find.byType(Tooltip)))
      if (t.message != null && !_skip.contains(t.message)) (t.message!, find.byTooltip(t.message!)),
    for (final label in _basicTools)
      if (find.bySemanticsLabel(label).evaluate().isNotEmpty && find.byTooltip(label).evaluate().isEmpty)
        (label, find.bySemanticsLabel(label)),
  ];
  final seen = <String>{};
  for (final (name, finder) in tools) {
    if (!seen.add(name)) continue;
    await _open(tester, flavor, level, free, landscape);
    if (finder.evaluate().isEmpty) {
      out.writeln('== $name: not there on a fresh screen');
      continue;
    }
    await tester.tap(finder.first, warnIfMissed: false);
    await _settle(tester);
    out.writeln('== $name, tapped\n${describePaint(tester)}');
    if (finder.evaluate().isNotEmpty) {
      await tester.tap(finder.first, warnIfMissed: false);
      await _settle(tester);
      out.writeln('== $name, tapped again\n${describePaint(tester)}');
    }
  }
  await tester.pumpWidget(const SizedBox());
  await settleFonts(tester);
  await tester.pump(const Duration(seconds: 2));
  return out.toString();
}
