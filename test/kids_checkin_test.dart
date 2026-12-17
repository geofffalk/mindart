// Inner Beasties' check-in: feeling to face (kept while scribbling),
// felt-tip scribbles placed by the child (nothing placed, coloured or named
// for them), the feeling asked only once, then drawing it.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mindart_flutter/config/flavor.dart';
import 'package:mindart_flutter/kids/beastie.dart';
import 'package:mindart_flutter/kids/checkin_screen.dart';

import 'support/fonts.dart';

void main() {
  tearDown(() => Flavor.debugOverride = null);

  test('the kids flavour is its own app', () {
    Flavor.debugOverride = AppFlavor.kids;
    expect((Flavor.isKids, Flavor.isInnerLands, Flavor.aiEnhance), (true, false, false));
    expect(Flavor.appName, 'Inner Beasties');
    Flavor.debugOverride = AppFlavor.mindart;
    expect(Flavor.isKids, isFalse);
  });

  testWidgets('feeling, face, empty canvas, scribble, feel now', (tester) async {
    Flavor.debugOverride = AppFlavor.kids;
    const grit = Beastie('grit', 'Grit', Color(0xFF2E2B3A), Size(800, 1040));
    await tester.pumpWidget(const MaterialApp(home: CheckInScreen(beastie: grit)));
    await tester.pump();
    expect(find.text('How is your beastie feeling right now?'), findsOneWidget);
    expect(find.textContaining('Grit'), findsNothing, reason: 'beasties have no names');
    // the feelings are words only: no pen or colour is offered yet
    expect(find.bySemanticsLabel('Pen'), findsNothing);

    await tester.tap(find.text('worried'));
    await tester.pump(const Duration(milliseconds: 800));
    expect(find.text('Your beastie feels worried.'), findsOneWidget);

    await tester.tap(find.text('Next'));
    await tester.pump(const Duration(seconds: 2));
    expect(find.textContaining('Anywhere, or nowhere'), findsOneWidget);
    // eight pens, none chosen: scribbling before choosing draws nothing
    expect(find.bySemanticsLabel('Pen'), findsNWidgets(8));
    final rubOut = find.widgetWithText(FilledButton, 'Rub out');
    expect(tester.widget<FilledButton>(rubOut).onPressed, isNull);

    final figure = tester.getCenter(find.byType(CustomPaint).first);
    await tester.dragFrom(figure, const Offset(40, 30));
    await tester.pump();
    expect(tester.widget<FilledButton>(rubOut).onPressed, isNull, reason: 'no pen, no scribble');

    await tester.tap(find.bySemanticsLabel('Pen').first);
    await tester.pump();
    await tester.dragFrom(figure, const Offset(40, 30));
    await tester.pump();
    expect(tester.widget<FilledButton>(rubOut).onPressed, isNotNull, reason: 'a scribble to rub out');

    // the feeling was asked once: Done goes straight on to drawing
    await tester.tap(find.text('Done'));
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Want to draw it?'), findsOneWidget);
    expect(find.textContaining('feel now'), findsNothing);
    await tester.tap(find.text('Not now'));
    await tester.pump();
    expect(find.text('All done. Nice work.'), findsOneWidget);
    expect(find.textContaining('Grit'), findsNothing);
    await tester.pumpWidget(const SizedBox());
    await settleFonts(tester);
  });
}
