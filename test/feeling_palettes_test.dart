// Feeling palettes: mood chips in the colour panel; a mood shows its six
// colours; picking one sets the tool's colour.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:mindart_flutter/models/feeling_palettes.dart';
import 'package:mindart_flutter/screens/paint_screen.dart';
import 'package:mindart_flutter/widgets/paint_canvas.dart';

void main() {
  test('eight moods of six colours each', () {
    expect(FeelingPalette.all.map((p) => p.name),
        ['Calm', 'Joy', 'Anger', 'Sadness', 'Fear', 'Love', 'Energy', 'Grief']);
    expect(FeelingPalette.all.every((p) => p.colours.length == 6), isTrue);
  });

  testWidgets('tap a mood for its colours; pick one for the pen', (tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(1080, 2220);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const MaterialApp(
      home: PaintScreen(meditationId: 1, meditationTitle: 't', sessionTime: 1, drawingIndex: 0),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Pen colour'));
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('Joy colour'), findsNothing);
    await tester.ensureVisible(find.text('Joy'));
    await tester.tap(find.text('Joy'));
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('Joy colour'), findsNWidgets(6));
    await tester.tap(find.bySemanticsLabel('Joy colour').first);
    await tester.pumpAndSettle();
    // tapped again, the mood closes
    await tester.tap(find.text('Joy'));
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel('Joy colour'), findsNothing);
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    final st = tester.state<PaintCanvasState>(find.byType(PaintCanvas));
    expect(st.brushSettings.color.toARGB32(), FeelingPalette.all[1].colours.first.toARGB32());
  });
}
