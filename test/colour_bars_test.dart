// The pen's and fill's colour panel: three bars (hue, light to dark, soft to
// vivid). A tap or a sideways drag changes the colour; a swipe up or down
// that starts on a bar moves the sheet and never changes it.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mindart_flutter/widgets/hsl_color_picker.dart';

const _start = Color(0xFF2F5DA8);
const _bars = ['Hue', 'Light / dark', 'Soft / vivid'];
Finder _bar(String label) => find.byKey(ValueKey('bar-$label'));

/// Opens the panel on a screen too short for it (it scrolls); the result
/// arrives in the list when it closes.
Future<List<Color>> _open(WidgetTester tester) async {
  tester.view.physicalSize = const Size(400, 480);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final got = <Color>[];
  await tester.pumpWidget(MaterialApp(
    home: Builder(
      builder: (context) => TextButton(
        onPressed: () async => got.add((await showAdvancedColorPicker(context, currentColor: _start))!.$1),
        child: const Text('open'),
      ),
    ),
  ));
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
  return got;
}

Future<Color> _done(WidgetTester tester, List<Color> got) async {
  await tester.tap(find.text('Done'));
  await tester.pumpAndSettle();
  return got.single;
}

double _scrolled(WidgetTester tester) =>
    tester.state<ScrollableState>(find.ancestor(of: _bar('Hue'), matching: find.byType(Scrollable)).first).position.pixels;

/// A finger's swipe: many small moves, 16 ms apart.
Future<void> _swipe(WidgetTester tester, Offset from, Offset by) async {
  final g = await tester.startGesture(from);
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 16));
    await g.moveBy(by / 10);
  }
  await g.up();
  await tester.pumpAndSettle();
}

void main() {
  for (final label in _bars) {
    testWidgets('$label: a swipe down from it scrolls the sheet, the colour stays', (tester) async {
      final got = await _open(tester);
      await tester.ensureVisible(_bar(label)); // (scrolls the sheet up to it)
      await tester.pumpAndSettle();
      final before = _scrolled(tester);
      expect(before, greaterThan(0));
      await _swipe(tester, tester.getCenter(_bar(label)), const Offset(4, 120));
      expect(_scrolled(tester), lessThan(before));
      expect(await _done(tester, got), _start);
    });
  }

  testWidgets('Light / dark: only the lightness changes', (tester) async {
    final got = await _open(tester);
    await tester.ensureVisible(_bar('Light / dark'));
    await tester.pumpAndSettle();
    final r = tester.getRect(_bar('Light / dark'));
    await tester.tapAt(Offset(r.left + r.width * 0.2, r.center.dy));
    await tester.pumpAndSettle();
    final c = HSLColor.fromColor(await _done(tester, got)), was = HSLColor.fromColor(_start);
    expect(c.lightness, closeTo(0.8, 0.02));
    expect(c.hue, closeTo(was.hue, 3));
    expect(c.saturation, closeTo(was.saturation, 0.03));
  });

  testWidgets('Soft / vivid: slid to soft it is grey, and slid back the hue returns', (tester) async {
    final got = await _open(tester);
    await tester.ensureVisible(_bar('Soft / vivid'));
    await tester.pumpAndSettle();
    final r = tester.getRect(_bar('Soft / vivid'));
    await _swipe(tester, r.center, Offset(-r.width, 0));
    await _swipe(tester, r.center, Offset(r.width, 0));
    final c = HSLColor.fromColor(await _done(tester, got)), was = HSLColor.fromColor(_start);
    expect(c.saturation, closeTo(1, 0.02));
    expect(c.hue, closeTo(was.hue, 3));
    expect(c.lightness, closeTo(was.lightness, 0.02));
  });
}
