// Basic drawing tools: Draw, Fill, Eraser and one colour from a grid.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:mindart_flutter/models/brush_settings.dart';
import 'package:mindart_flutter/models/drawing_level.dart';
import 'package:mindart_flutter/config/flavor.dart';
import 'package:mindart_flutter/screens/paint_screen.dart';
import 'package:mindart_flutter/widgets/basic_colour_sheet.dart';
import 'package:mindart_flutter/widgets/paint_canvas.dart';

Future<PaintCanvasState> openBasic(WidgetTester tester) async {
  SharedPreferences.setMockInitialValues({});
  tester.view.physicalSize = const Size(1080, 2220);
  tester.view.devicePixelRatio = 2.75;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(const MaterialApp(
    home: PaintScreen(meditationId: 1, meditationTitle: 't', sessionTime: 1, drawingIndex: 0, level: DrawingLevel.basic),
  ));
  await tester.pumpAndSettle();
  return tester.state<PaintCanvasState>(find.byType(PaintCanvas));
}

void main() {
  testWidgets('Basic has Draw, Fill, Eraser and Colour, and no text or shapes', (tester) async {
    await openBasic(tester);
    for (final label in ['Draw', 'Fill', 'Eraser', 'Colour']) {
      expect(find.bySemanticsLabel(label), findsOneWidget, reason: label);
    }
    expect(find.byTooltip('Text'), findsNothing);
    expect(find.byTooltip('Shape'), findsNothing);
  });

  testWidgets('the colour grid sets the colour and size everything draws with', (tester) async {
    final st = await openBasic(tester);
    await tester.tap(find.bySemanticsLabel('Colour'));
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('Light blue'), findsOneWidget);
    await tester.tap(find.bySemanticsLabel('Teal'));
    await tester.tap(find.bySemanticsLabel('Thick'));
    await tester.pump();
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    expect(st.brushSettings.style, BrushStyle.pen);
    expect(st.brushSettings.color, const Color(0xFF00897B));
    expect(st.brushSettings.size, 18);
    expect(st.brushSettings.nib, BrushNib.pen);
    // fill uses the same colour
    await tester.tap(find.bySemanticsLabel('Fill'));
    await tester.pump();
    expect(st.brushSettings.color, const Color(0xFF00897B));
    expect(st.fillPhoto, isNull);
  });

  test('the Basic palette covers the spectrum', () {
    expect(kBasicColours.length, greaterThanOrEqualTo(36));
    final hues = {
      for (final (c, _) in kBasicColours)
        if (HSLColor.fromColor(c).saturation > 0.3) (HSLColor.fromColor(c).hue / 30).floor(),
    };
    expect(hues.length, greaterThanOrEqualTo(10)); // most of the 12 sectors of the colour wheel
  });

  test('Inner Lands offers every level; Mind Art only Basic and Standard', () {
    addTearDown(() => Flavor.debugOverride = null);
    Flavor.debugOverride = AppFlavor.innerlands;
    for (final l in DrawingLevel.values) {
      expect(l.available, isTrue);
    }
    Flavor.debugOverride = AppFlavor.mindart;
    expect(DrawingLevel.values.where((l) => l.available), [DrawingLevel.basic, DrawingLevel.standard]);
  });
}
