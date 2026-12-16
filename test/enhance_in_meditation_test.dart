// AI enhance is always on the sheet in Inner Lands: on a meditation's
// drawing too, and whichever tool is in use. Mind Art never has it.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mindart_flutter/config/flavor.dart';
import 'package:mindart_flutter/models/brush_settings.dart';
import 'package:mindart_flutter/screens/paint_screen.dart';
import 'package:mindart_flutter/services/ai_enhance_service.dart';
import 'package:mindart_flutter/widgets/paint_canvas.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> _open(WidgetTester tester) async {
  SharedPreferences.setMockInitialValues({});
  tester.view.physicalSize = const Size(1080, 2220);
  tester.view.devicePixelRatio = 2.75;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(const MaterialApp(
    // a meditation's drawing (no title asked)
    home: PaintScreen(meditationId: 4, meditationTitle: 'Transformation - Long', sessionTime: 1, drawingIndex: 1),
  ));
  await tester.pumpAndSettle();
}

void main() {
  tearDown(() {
    Flavor.debugOverride = null;
    AiEnhanceService.instance = null;
  });

  testWidgets('Inner Lands: AI enhance on a meditation drawing, with every tool', (tester) async {
    Flavor.debugOverride = AppFlavor.innerlands;
    AiEnhanceService.instance = FakeAiEnhanceService();
    await _open(tester);
    expect(find.text('AI enhance'), findsOneWidget);
    final canvas = tester.state<PaintCanvasState>(find.byType(PaintCanvas));
    for (final tool in [BrushStyle.select, BrushStyle.text, BrushStyle.shape]) {
      canvas.brushSettings = BrushSettings.forStyle(tool);
      tester.state(find.byType(PaintScreen)).setState(() {});
      await tester.pump();
    }
    expect(find.text('AI enhance'), findsOneWidget);
  });

  testWidgets('Mind Art: no AI enhance', (tester) async {
    Flavor.debugOverride = AppFlavor.mindart;
    await _open(tester);
    expect(find.text('AI enhance'), findsNothing);
  });
}
