// What was made with the breathing glasses (they moved to an app of their own, 31 Dec 2026; the last version here that
// had them is at tag with-breathing-glasses) stays in the Journal and in My book: it opens, under its own name.
// Their numbers are in people's saved entries and must NEVER be used again: 36 to 45, and 1012 (Inner Beasties' games).
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mindart_flutter/config/flavor.dart';
import 'package:mindart_flutter/models/saved_session.dart';
import 'package:mindart_flutter/models/visual_theme.dart';
import 'package:mindart_flutter/screens/gallery_screen.dart';
import 'package:mindart_flutter/screens/paint_screen.dart';
import 'package:mindart_flutter/screens/story_editor_screen.dart';
import 'package:mindart_flutter/services/meditation_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

const retired = {
  36: 'Breath Practice', 37: 'Breath Calming', 38: 'Breathe into It', 39: 'Ridge Line', 40: 'Finding the Pulse', //
  41: 'Long Shore', 42: 'Two Tides', 43: 'Lantern Walk', 44: "The Day's Sky", 45: 'Back to That Moment',
};

Future<Uint8List> _png() async {
  final rec = ui.PictureRecorder();
  Canvas(rec).drawRect(const Rect.fromLTWH(0, 0, 40, 40), Paint()..color = const Color(0xFF7060C0));
  final img = await rec.endRecording().toImage(40, 40);
  return (await img.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List();
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    Flavor.debugOverride = AppFlavor.innerlands;
  });
  tearDown(() => Flavor.debugOverride = null);

  test('their numbers are not used again', () {
    for (final id in retired.keys) {
      expect(MeditationService.loaded!.byId(id), isNull, reason: '$id');
    }
    final kids = [for (final f in Directory('lib/kids').listSync().whereType<File>()) f.readAsStringSync()].join();
    expect(kids, isNot(contains('1012')));
  });

  for (final MapEntry(key: id, value: name) in retired.entries) {
    testWidgets('an entry from $name still opens in the Journal, by its name, and can be drawn on', (tester) async {
      tester.view.physicalSize = const Size(1080, 2220);
      tester.view.devicePixelRatio = 2.75;
      addTearDown(tester.view.reset);
      final png = (await tester.runAsync(_png))!;
      final s = SavedSession(meditationId: id, meditationTitle: name, sessionTime: 5, drawings: [png], drawingLabels: const ['My drawing']);
      expect(s.displayTitle, name);
      expect((await StoryEditorScreen.linesFor(s)).$2, isNull, reason: 'a story of it has no words of its own now, and no trouble');
      await tester.pumpWidget(MaterialApp(home: SessionDetailScreen(session: s, visualTheme: AppVisualTheme.blueNeon)));
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text(name), findsWidgets);
      expect(tester.takeException(), isNull);
      await tester.tap(find.byTooltip('Edit'));
      for (var i = 0; i < 10; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 40)));
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(find.byType(PaintScreen), findsOneWidget);
    });
  }
}
