// Drawing with eyes closed: the button beside AI enhance; the sheet covered,
// the tools away, strokes still drawn; "Open your eyes" brings it all back.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:mindart_flutter/screens/paint/paint_skin.dart';
import 'package:mindart_flutter/screens/paint_screen.dart';
import 'package:mindart_flutter/services/ai_enhance_service.dart';
import 'package:mindart_flutter/widgets/paint_canvas.dart';

Future<PaintCanvasState> _open(WidgetTester tester, {bool free = false}) async {
  SharedPreferences.setMockInitialValues({});
  // (wide: the test font's square letters make the pills wider than real ones)
  tester.view.physicalSize = const Size(1600, 2220);
  tester.view.devicePixelRatio = 2.75;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(
    home: free
        ? const PaintScreen(meditationId: -1, meditationTitle: 'My Drawing', sessionTime: 1, drawingIndex: 1,
            drawingName: 'My Drawing', asksTitle: true, keepsDraft: true)
        : const PaintScreen(meditationId: 2, meditationTitle: 'Body Scan', sessionTime: 1, drawingIndex: 1, drawingName: 'Feet'),
  ));
  await tester.pumpAndSettle();
  return tester.state<PaintCanvasState>(find.byType(PaintCanvas));
}

void main() {
  testWidgets('on a free drawing it sits in a row with AI enhance', (tester) async {
    AiEnhanceService.instance = FakeAiEnhanceService(delay: Duration.zero);
    addTearDown(() => AiEnhanceService.instance = null);
    await _open(tester, free: true);
    final ai = tester.getRect(find.text('AI enhance'));
    final eyes = tester.getRect(find.text('Eyes closed'));
    expect((eyes.center.dy - ai.center.dy).abs(), lessThan(2)); // same row
    expect(eyes.left, greaterThan(ai.right)); // to its right
  });

  testWidgets('eyes closed: tools away, strokes still drawn; open your eyes brings them back', (tester) async {
    final st = await _open(tester);
    expect(find.text('AI enhance'), findsNothing); // a meditation drawing: just Eyes closed
    await tester.tap(find.text('Eyes closed'));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byTooltip('Pen'), findsNothing);
    expect(find.byTooltip('Undo'), findsNothing);
    expect(find.byTooltip('Close'), findsNothing);
    expect(find.text('Open your eyes'), findsOneWidget);
    // readable on the pale frame it lies on (it was white on cream)
    final ink = tester.widget<Text>(find.text('Open your eyes')).style!.color!;
    final frame = PaintSkin.current.frame;
    expect((frame.computeLuminance() + 0.05) / (ink.computeLuminance() + 0.05), greaterThan(4.5));
    expect(find.text('Close your eyes and let your hand draw what you feel'), findsOneWidget);

    final r = tester.getRect(find.byType(PaintCanvas));
    await tester.dragFrom(r.center - const Offset(80, 0), const Offset(160, 40));
    await tester.pump(const Duration(milliseconds: 700));
    expect(st.snapshot()!.paths, hasLength(1), reason: 'drawn, though unseen');

    await tester.pump(const Duration(seconds: 5)); // the words fade
    await tester.tap(find.text('Open your eyes'));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Pen'), findsOneWidget);
    expect(find.text('Open your eyes'), findsNothing);
    expect(find.text('Eyes closed'), findsOneWidget);
  });

  testWidgets('landscape: the bar lies on the dark sheet, so its words are white', (tester) async {
    await _open(tester);
    tester.view.physicalSize = const Size(2220, 1600);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Eyes closed'));
    await tester.pump(const Duration(milliseconds: 500));
    final bar = tester.getRect(find.text('Open your eyes'));
    final sheet = tester.getRect(find.byType(PaintCanvas));
    expect(sheet.contains(bar.topLeft) && sheet.contains(bar.bottomRight), isTrue);
    expect(tester.widget<Text>(find.text('Open your eyes')).style!.color, Colors.white);
    await tester.pump(const Duration(seconds: 5));
  });
}
