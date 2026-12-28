// The glass body turns once all the way round and comes to rest facing south-east; it sets off again only for a place to
// be chosen on it, until it's touched (user, 28 Dec 2026).
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mindart_flutter/config/flavor.dart';
import 'package:mindart_flutter/widgets/glass_figure.dart';
import 'package:mindart_flutter/widgets/turn_hint.dart';

import 'support/player_harness.dart';

double turnOf(WidgetTester tester) => (tester.state(find.byType(GlassFigure)) as dynamic).debugTurn as double;

Future<double> turnedIn(WidgetTester tester, double seconds) async {
  final from = turnOf(tester);
  for (var t = 0.0; t < seconds; t += 0.1) {
    await tester.pump(const Duration(milliseconds: 100));
  }
  return turnOf(tester) - from;
}

/// Part of a turn past facing the viewer, 0 to 1: an eighth is south-east.
double facing(WidgetTester tester) => (turnOf(tester) / 240) % 1.0;

void main() {
  Widget body({Object? again, Object sitting = 'a'}) => MaterialApp(
      home: Center(child: GlassFigure(folder: 'assets/innerlands/figures/woman', turnAgain: again, sitting: sitting)));

  testWidgets('once round, then still, facing south-east; the same again in the next sitting', (tester) async {
    serveProjectAssets(tester);
    for (final sitting in ['one', 'two']) {
      await tester.pumpWidget(body(sitting: sitting));
      expect(facing(tester), lessThan(0.01), reason: 'it begins facing us');
      expect(await turnedIn(tester, 20), greaterThan(100));
      await turnedIn(tester, 35);
      expect(turnOf(tester) / 240, closeTo(1.125, 0.02), reason: 'once round and an eighth');
      expect((await turnedIn(tester, 30)).abs(), lessThan(2), reason: 'and there it stays');
      // built anew between steps: as it was
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(body(sitting: sitting));
      expect(facing(tester), closeTo(0.125, 0.02));
      expect((await turnedIn(tester, 5)).abs(), lessThan(2));
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('to choose a place it turns again, until a finger goes down, and stays where that was', (tester) async {
    serveProjectAssets(tester);
    await tester.pumpWidget(body(sitting: 'c'));
    await turnedIn(tester, 55);
    await tester.pumpWidget(body(sitting: 'c', again: 5));
    await turnedIn(tester, 2);
    expect(await turnedIn(tester, 40), greaterThan(200), reason: 'round and round');
    await tester.tapAt(tester.getCenter(find.byType(GlassFigure)));
    await turnedIn(tester, 3);
    expect((await turnedIn(tester, 5)).abs(), lessThan(0.5), reason: 'still, once touched');
    await tester.pumpWidget(body(sitting: 'c'));
    expect((await turnedIn(tester, 5)).abs(), lessThan(0.5), reason: 'the next step leaves it be');
    // by hand, at any time
    final was = turnOf(tester);
    await tester.dragFrom(tester.getCenter(find.byType(GlassFigure)), const Offset(80, 0));
    await tester.pump(const Duration(milliseconds: 100));
    expect((turnOf(tester) - was).abs(), greaterThan(3));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a place never chosen: it goes back to rest, south-east', (tester) async {
    serveProjectAssets(tester);
    await tester.pumpWidget(body(sitting: 'd', again: 5));
    await turnedIn(tester, 17);
    await tester.pumpWidget(body(sitting: 'd'));
    await turnedIn(tester, 60);
    expect(facing(tester), closeTo(0.125, 0.02));
    expect((await turnedIn(tester, 10)).abs(), lessThan(2));
    await tester.pumpWidget(const SizedBox());
  });

  for (final (id, name) in const [(33, 'Quick Body Scan'), (35, 'Transform Feelings'), (37, 'Breath Calming')]) {
    testWidgets('$name: a touch stops it, in later steps too', (tester) async {
      await openPlayer(tester, id, flavor: AppFlavor.innerlands);
      while (find.byType(GlassFigure).evaluate().isEmpty) {
        await tapIcon(tester, Icons.skip_next);
      }
      await turnedIn(tester, 7); // (its arrival)
      expect(await turnedIn(tester, 2), greaterThan(5), reason: 'turning by itself');
      expect(find.text('Swipe to turn the body'), findsNothing, reason: 'told once already');
      await tester.tapAt(tester.getCenter(find.byType(GlassFigure)));
      await turnedIn(tester, 4); // easing to a stop
      expect((await turnedIn(tester, 3)).abs(), lessThan(0.5), reason: 'still, once touched');
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 5));
    });
  }

  testWidgets('the hint: the very first time only, gone after a swipe', (tester) async {
    await openPlayer(tester, 33, flavor: AppFlavor.innerlands, hinted: false);
    while (find.byType(GlassFigure).evaluate().isEmpty) {
      await tapIcon(tester, Icons.skip_next);
    }
    await turnedIn(tester, 9);
    expect(find.text('Swipe to turn the body'), findsOneWidget);
    double seen() => tester.widget<AnimatedOpacity>(find.descendant(of: find.byType(TurnHint), matching: find.byType(AnimatedOpacity))).opacity;
    expect(seen(), 1);
    await tester.dragFrom(tester.getCenter(find.byType(GlassFigure)), const Offset(80, 0));
    await tester.pump(const Duration(milliseconds: 100));
    expect(seen(), 0);
    // never again
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpWidget(const MaterialApp(home: TurnHint(ink: Colors.white)));
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Swipe to turn the body'), findsNothing);
    await tester.pumpWidget(const SizedBox());
  });
}
