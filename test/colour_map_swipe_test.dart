// The pen's and fill's colour panel: a swipe up or down that starts on the
// colour map (or the hue bar) moves the sheet and never changes the colour;
// a tap, a sideways drag and a short hold still pick.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mindart_flutter/widgets/hsl_color_picker.dart';

const _start = Color(0xFF2F5DA8);
final _map = find.byKey(const ValueKey('colour-map'));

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
    tester.state<ScrollableState>(find.ancestor(of: _map, matching: find.byType(Scrollable)).first).position.pixels;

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
  testWidgets('a swipe up from the colour map scrolls the sheet, the colour stays', (tester) async {
    final got = await _open(tester);
    await _swipe(tester, tester.getCenter(_map), const Offset(6, -120));
    expect(_scrolled(tester), greaterThan(40));
    expect(await _done(tester, got), _start);
  });

  testWidgets('a swipe down from the hue bar scrolls the sheet, the colour stays', (tester) async {
    final got = await _open(tester);
    await tester.ensureVisible(find.text('Hue'));
    await tester.pumpAndSettle();
    final before = _scrolled(tester);
    await _swipe(tester, tester.getRect(find.text('Hue')).bottomLeft + const Offset(200, 14), const Offset(4, 120));
    expect(_scrolled(tester), lessThan(before)); // (it was scrolled down to the bar)
    expect(await _done(tester, got), _start);
  });

  testWidgets('a tap on the colour map picks', (tester) async {
    final got = await _open(tester);
    await tester.tapAt(tester.getRect(_map).topLeft + const Offset(20, 75));
    await tester.pumpAndSettle();
    final c = HSLColor.fromColor(await _done(tester, got));
    expect(c.lightness, closeTo(0.5, 0.02));
    expect(c.saturation, lessThan(0.1));
  });

  testWidgets('a drag begun sideways picks, then follows up and down', (tester) async {
    final got = await _open(tester);
    final r = tester.getRect(_map);
    final g = await tester.startGesture(r.center);
    for (var i = 0; i < 5; i++) {
      await g.moveBy(const Offset(10, 0));
    }
    await g.moveTo(Offset(r.center.dx + 50, r.top + 15));
    await g.up();
    await tester.pumpAndSettle();
    expect(_scrolled(tester), 0);
    expect(HSLColor.fromColor(await _done(tester, got)).lightness, closeTo(0.9, 0.02));
  });

  testWidgets('after a short hold a drag up picks and the sheet stays', (tester) async {
    final got = await _open(tester);
    final r = tester.getRect(_map);
    final g = await tester.startGesture(r.center);
    await tester.pump(const Duration(milliseconds: 300));
    await g.moveTo(Offset(r.center.dx, r.top + 30));
    await g.up();
    await tester.pumpAndSettle();
    expect(_scrolled(tester), 0);
    expect(HSLColor.fromColor(await _done(tester, got)).lightness, closeTo(0.8, 0.02));
  });
}
