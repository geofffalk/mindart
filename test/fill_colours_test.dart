// A shape closes whatever colours its lines are drawn in.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:mindart_flutter/models/brush_settings.dart';
import 'package:mindart_flutter/models/drawing_level.dart';
import 'package:mindart_flutter/screens/paint_screen.dart';
import 'package:mindart_flutter/widgets/basic_colour_sheet.dart';
import 'package:mindart_flutter/widgets/paint_canvas.dart';

const _red = Color(0xFFE53935), _blue = Color(0xFF1E88E5), _pale = Color(0xFFFFF59D), _green = Color(0xFF43A047);

Future<(PaintCanvasState, Rect)> _open(WidgetTester tester, DrawingLevel level) async {
  SharedPreferences.setMockInitialValues({});
  tester.view.physicalSize = const Size(1080, 2220);
  tester.view.devicePixelRatio = 2.75;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(
      home: PaintScreen(meditationId: 1001, meditationTitle: 't', sessionTime: 1, drawingIndex: 1, level: level)));
  await tester.pumpAndSettle();
  return (tester.state<PaintCanvasState>(find.byType(PaintCanvas)), tester.getRect(find.byType(PaintCanvas)));
}

/// A box about the middle, each side its own colour, [short] of the corners.
Future<void> _box(WidgetTester tester, PaintCanvasState st, Offset c, List<Color> colours, {double short = 0, double opacity = 1}) async {
  const corners = [Offset(-90, -90), Offset(90, -90), Offset(90, 90), Offset(-90, 90)];
  for (var i = 0; i < 4; i++) {
    st.brushSettings = BrushSettings.forStyle(BrushStyle.pen).copyWith(color: colours[i], opacity: opacity, size: 4, nib: BrushNib.pen);
    await tester.pump();
    final a = corners[i], b = corners[(i + 1) % 4], dir = (b - a) / (b - a).distance;
    await tester.dragFrom(c + a + dir * short, b - a - dir * short * 2);
    await tester.pump(const Duration(milliseconds: 500));
  }
}

Future<void> _fill(WidgetTester tester, PaintCanvasState st, Offset at, Color colour) async {
  st.brushSettings = BrushSettings.forStyle(BrushStyle.fill).copyWith(color: colour, opacity: 1);
  await tester.pump();
  await tester.runAsync(() async {
    await tester.tapAt(at);
    await Future<void>.delayed(const Duration(milliseconds: 900));
  });
  await tester.pumpAndSettle();
}

void main() {
  for (final level in [DrawingLevel.basic, DrawingLevel.standard]) {
    for (final short in [0.0, 8.0]) {
      testWidgets('$level: four colours, corners $short short: only the inside fills', (tester) async {
        final (st, r) = await _open(tester, level);
        await _box(tester, st, r.center, const [_red, _blue, _pale, _green], short: short);
        await _fill(tester, st, r.center, const Color(0xFF8E24AA));
        final mid = r.size.center(Offset.zero);
        expect(await tester.runAsync(() => st.debugColourAt(mid)), isNotNull);
        expect(await tester.runAsync(() => st.debugColourAt(mid + const Offset(0, 140))), isNull);
      });
    }
  }

  testWidgets('the palest and darkest Basic colours make lines that hold a fill', (tester) async {
    for (final (colour, name) in kBasicColours.where((c) => c.$1.computeLuminance() > 0.75 || c.$1.computeLuminance() < 0.03)) {
      final (st, r) = await _open(tester, DrawingLevel.basic);
      await _box(tester, st, r.center, [_red, colour, _blue, colour]);
      await _fill(tester, st, r.center, const Color(0xFF8E24AA));
      final mid = r.size.center(Offset.zero);
      expect(await tester.runAsync(() => st.debugColourAt(mid + const Offset(0, 140))), isNull, reason: name);
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('a see-through line of another colour holds a fill too', (tester) async {
    for (final o in [0.5, 0.25, 0.15]) {
      final (st, r) = await _open(tester, DrawingLevel.standard);
      await _box(tester, st, r.center, const [_red, _blue, _pale, _green], opacity: o);
      await _fill(tester, st, r.center, const Color(0xFF8E24AA));
      final mid = r.size.center(Offset.zero);
      expect(await tester.runAsync(() => st.debugColourAt(mid + const Offset(0, 140))), isNull, reason: 'opacity $o');
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('a filled area is an edge too: a line of another colour from it closes a shape', (tester) async {
    final (st, r) = await _open(tester, DrawingLevel.basic);
    await _box(tester, st, r.center, const [_red, _red, _red, _red]);
    await _fill(tester, st, r.center, _pale);
    // a new shape drawn off its right side in blue
    st.brushSettings = BrushSettings.forStyle(BrushStyle.pen).copyWith(color: _blue, opacity: 1, size: 4, nib: BrushNib.pen);
    await tester.pump();
    final g = await tester.startGesture(r.center + const Offset(90, -60));
    for (final step in const [Offset(60, 0), Offset(0, 120), Offset(-60, 0)]) {
      for (var i = 0; i < 6; i++) {
        await g.moveBy(step / 6);
      }
    }
    await g.up();
    await tester.pump(const Duration(milliseconds: 600));
    await _fill(tester, st, r.center + const Offset(120, 0), _green);
    final mid = r.size.center(Offset.zero);
    expect(await tester.runAsync(() => st.debugColourAt(mid + const Offset(120, 0))), isNotNull);
    expect(await tester.runAsync(() => st.debugColourAt(mid + const Offset(0, 140))), isNull);
  });

  for (final (name, from, to) in [('stopping just short of both sides', 8.0, 8.0), ('running off the right', 5.0, -9.0), ('right to the sides', 0.0, 0.0)]) {
    testWidgets('a horizon across the paper, $name: fills only the side tapped', (tester) async {
      for (final below in [true, false]) {
        final (st, r) = await _open(tester, DrawingLevel.basic);
        st.brushSettings = BrushSettings.forStyle(BrushStyle.pen).copyWith(color: _blue, opacity: 1, size: 4, nib: BrushNib.pen);
        await tester.pump();
        final a = Offset(r.left + from, r.center.dy + 60), b = Offset(r.right - to, r.center.dy + 30);
        final g = await tester.startGesture(a);
        for (var i = 1; i <= 20; i++) {
          await g.moveTo(Offset.lerp(a, b, i / 20)! + Offset(0, i % 4 * 4.0));
        }
        await g.up();
        await tester.pump(const Duration(milliseconds: 600));
        await _fill(tester, st, r.center + Offset(0, below ? 150 : -100), _green);
        final mid = r.size.center(Offset.zero);
        final under = await tester.runAsync(() => st.debugColourAt(mid + const Offset(0, 150)));
        final over = await tester.runAsync(() => st.debugColourAt(mid - const Offset(0, 100)));
        expect(under, below ? isNotNull : isNull);
        expect(over, below ? isNull : isNotNull);
        await tester.pumpWidget(const SizedBox());
      }
    });
  }
}
