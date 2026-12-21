// Inner Beasties' check-in: feeling to face (kept while scribbling),
// felt-tip scribbles placed by the child (nothing placed, coloured or named
// for them), the feeling asked only once, then drawing it.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mindart_flutter/config/flavor.dart';
import 'package:mindart_flutter/kids/beastie.dart';
import 'package:mindart_flutter/kids/checkin_screen.dart';
import 'package:mindart_flutter/kids/kids_widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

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
    SharedPreferences.setMockInitialValues({});
    const grit = Beastie('grit', 'Grit', Color(0xFF2E2B3A), Size(800, 1040));
    await tester.pumpWidget(const MaterialApp(home: CheckInScreen(beastie: grit)));
    await tester.pump();
    expect(find.text('How is your beastie feeling right now?'), findsOneWidget);
    expect(find.textContaining('Grit'), findsNothing, reason: 'beasties have no names');
    // the feelings are words only: no pen or colour is offered yet
    expect(find.bySemanticsLabel('Pen'), findsNothing);

    // picked: the face changes and it goes straight on to scribbling (no Next)
    await tester.tap(find.text('worried'));
    for (var i = 0; i < 8; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    // a moment to notice the feeling, then the pens come by themselves
    expect(find.text('Your beastie feels worried.'), findsOneWidget);
    for (var i = 0; i < 25; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.text('Next'), findsNothing);
    expect(find.textContaining('Scribble there, or anywhere'), findsOneWidget);
    // eight pens; one is already in hand (the last one chosen, else any), so
    // the first scribble always works; the canvas itself starts empty
    expect(find.bySemanticsLabel('Pen'), findsNWidgets(8));
    GestureDetector rubOut() => tester.widget<GestureDetector>(find.byKey(const ValueKey('rub-out')));
    expect(rubOut().onTap, isNull, reason: 'nothing placed for the child');

    final figure = tester.getCenter(find.byType(CustomPaint).first);
    await tester.dragFrom(figure, const Offset(40, 30));
    await tester.pump();
    expect(rubOut().onTap, isNotNull, reason: 'a scribble to rub out');

    // a new pen chosen is remembered for next time
    await tester.tap(find.bySemanticsLabel('Pen').at(3));
    await tester.pump(const Duration(milliseconds: 400));
    expect((await SharedPreferences.getInstance()).getInt('kids_pen'), kidsPens[3].toARGB32());

    // the feeling was asked once, and drawing it is the next step (no
    // "want to draw it?")
    expect(find.text('Draw it'), findsOneWidget);
    expect(find.textContaining('Want to draw'), findsNothing);
    expect(find.textContaining('Grit'), findsNothing);
    await tester.pumpWidget(const SizedBox());
    await settleFonts(tester);
  });
}
