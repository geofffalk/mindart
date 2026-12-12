// Moving the hue bar from black (or white, or grey) brings in a colour,
// instead of leaving it black with the marker stuck in the corner.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mindart_flutter/widgets/hsl_color_picker.dart';

void main() {
  for (final (name, start) in [('black', Colors.black), ('white', Colors.white), ('grey', const Color(0xFF808080))]) {
    testWidgets('choosing a hue from $name gives a colour', (tester) async {
      Color? got;
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: HSLColorPicker(
              initialColor: start,
              onColorChanged: (c) => got = c,
              onOpacityChanged: (_) {},
              onThicknessChanged: (_) {},
            ),
          ),
        ),
      ));
      // the hue bar sits just under its "Hue" label; tap a third of the way (green)
      final label = tester.getRect(find.text('Hue'));
      final bar = tester.getRect(find.byType(HSLColorPicker));
      await tester.tapAt(Offset(bar.left + 16 + (bar.width - 32) / 3, label.bottom + 14));
      await tester.pump();
      expect(got, isNotNull);
      final hsl = HSLColor.fromColor(got!);
      expect(hsl.saturation, greaterThan(0.5));
      expect(hsl.lightness, inInclusiveRange(0.2, 0.8));
      expect(hsl.hue, inInclusiveRange(90, 150));
    });
  }

  testWidgets('a dark colour keeps its lightness when the hue changes', (tester) async {
    Color? got;
    const navy = Color(0xFF1E3A5F);
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: HSLColorPicker(
            initialColor: navy,
            onColorChanged: (c) => got = c,
            onOpacityChanged: (_) {},
            onThicknessChanged: (_) {},
          ),
        ),
      ),
    ));
    final label = tester.getRect(find.text('Hue'));
    final bar = tester.getRect(find.byType(HSLColorPicker));
    await tester.tapAt(Offset(bar.left + 16 + (bar.width - 32) / 3, label.bottom + 14));
    await tester.pump();
    expect(HSLColor.fromColor(got!).lightness, closeTo(HSLColor.fromColor(navy).lightness, 0.02));
  });
}
