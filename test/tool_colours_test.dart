// Tools start in their own default colour (never black). Black saved by
// older builds (the old default, written for every tool) is forgotten once;
// colours people chose are kept.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:mindart_flutter/screens/paint_screen.dart';
import 'package:mindart_flutter/widgets/paint_canvas.dart';

const _black = 0xFF000000;
const _red = 0xFFE53935;

Future<PaintCanvasState> _open(WidgetTester tester) async {
  tester.view.physicalSize = const Size(1080, 2220);
  tester.view.devicePixelRatio = 2.75;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(const MaterialApp(
    home: PaintScreen(meditationId: -1, meditationTitle: 'Drawing', sessionTime: 1, drawingIndex: 1),
  ));
  await tester.pumpAndSettle();
  return tester.state<PaintCanvasState>(find.byType(PaintCanvas));
}

void main() {
  testWidgets('black saved by older builds is forgotten once; chosen colours stay', (tester) async {
    SharedPreferences.setMockInitialValues({
      'brush_color': _black,
      'pen_color': _black,
      'fill_color': _black,
      'text_color': _black,
      'shape_color': _red,
      'recent_colors': ['$_black', '$_red'],
    });
    final st = await _open(tester);
    expect(st.brushSettings.color.toARGB32(), isNot(_black)); // the pen's default
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getInt('pen_color'), isNull);
    expect(prefs.getInt('fill_color'), isNull);
    expect(prefs.getInt('text_color'), isNull);
    expect(prefs.getInt('brush_color'), isNull);
    expect(prefs.getInt('shape_color'), _red);
    expect(prefs.getStringList('recent_colors'), ['$_red']);
    expect(prefs.getBool('tool_colours_v2'), isTrue);
  });

  testWidgets('after that, black chosen on purpose is kept', (tester) async {
    SharedPreferences.setMockInitialValues({'tool_colours_v2': true, 'pen_color': _black});
    final st = await _open(tester);
    expect(st.brushSettings.color.toARGB32(), _black);
  });

  testWidgets('an old shared colour that was really chosen goes to the pen and fill', (tester) async {
    SharedPreferences.setMockInitialValues({'brush_color': _red});
    final st = await _open(tester);
    expect(st.brushSettings.color.toARGB32(), _red);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getInt('fill_color'), _red);
    expect(prefs.getInt('brush_color'), isNull);
  });
}
