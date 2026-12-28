// The glass body turns by itself until it's first touched; then it stays
// where the person leaves it, through every step after.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mindart_flutter/config/flavor.dart';
import 'package:mindart_flutter/widgets/glass_figure.dart';

import 'support/player_harness.dart';

double turnOf(WidgetTester tester) => (tester.state(find.byType(GlassFigure)) as dynamic).debugTurn as double;

Future<double> turnedIn(WidgetTester tester, double seconds) async {
  final from = turnOf(tester);
  for (var t = 0.0; t < seconds; t += 0.1) {
    await tester.pump(const Duration(milliseconds: 100));
  }
  return (turnOf(tester) - from).abs();
}

void main() {
  for (final (id, name) in const [(33, 'Quick Body Scan'), (35, 'Transform Feelings'), (37, 'Breath Calming')]) {
    testWidgets('$name: the first touch stops it, in later steps too; it can still be turned by hand', (tester) async {
      await openPlayer(tester, id, flavor: AppFlavor.innerlands);
      while (find.byType(GlassFigure).evaluate().isEmpty) {
        await tapIcon(tester, Icons.skip_next);
      }
      await turnedIn(tester, 7); // (its arrival)
      expect(await turnedIn(tester, 2), greaterThan(5), reason: 'turning by itself');
      final middle = tester.getCenter(find.byType(GlassFigure));
      await tester.tapAt(middle);
      await turnedIn(tester, 4); // easing to a stop
      expect(await turnedIn(tester, 3), lessThan(0.5), reason: 'still, once touched');
      await tapIcon(tester, Icons.skip_next);
      if (find.byType(GlassFigure).evaluate().isNotEmpty) {
        expect(await turnedIn(tester, 3), lessThan(0.5), reason: 'the next step leaves it be');
        final was = turnOf(tester);
        await tester.dragFrom(middle, const Offset(80, 0));
        await tester.pump(const Duration(milliseconds: 100));
        expect((turnOf(tester) - was).abs(), greaterThan(3), reason: 'by hand');
        await turnedIn(tester, 4);
        expect(await turnedIn(tester, 3), lessThan(0.5));
      }
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 5));
    });
  }

  testWidgets('a step that asks for it sets it turning again', (tester) async {
    serveProjectAssets(tester);
    Widget body(Object? again) => MaterialApp(
        home: Center(child: GlassFigure(folder: 'assets/innerlands/figures/woman', turnAgain: again)));
    await tester.pumpWidget(body(null));
    await turnedIn(tester, 1);
    await tester.tapAt(tester.getCenter(find.byType(GlassFigure)));
    await turnedIn(tester, 4);
    expect(await turnedIn(tester, 2), lessThan(0.5));
    await tester.pumpWidget(body(7));
    await turnedIn(tester, 2);
    expect(await turnedIn(tester, 2), greaterThan(5));
    await tester.pumpWidget(const SizedBox());
  });
}
