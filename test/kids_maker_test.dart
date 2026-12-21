// Inner Beasties: making your own beastie from parts. Kept on the device,
// shown with the cast, changeable, and never named.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mindart_flutter/config/flavor.dart';
import 'package:mindart_flutter/kids/beastie.dart';
import 'package:mindart_flutter/kids/beastie_arms.dart';
import 'package:mindart_flutter/kids/beastie_parts.dart';
import 'package:mindart_flutter/kids/beastie_figure.dart';
import 'package:mindart_flutter/kids/maker_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fonts.dart';

void main() {
  setUp(() {
    BodyShape.all = BodyShape.parse(jsonDecode(File('assets/kids/maker/maker.json').readAsStringSync()));
    SharedPreferences.setMockInitialValues({});
    Flavor.debugOverride = AppFlavor.kids;
  });
  tearDown(() => Flavor.debugOverride = null);

  test('a recipe survives being kept, and changes replace it', () async {
    const r = BeastieRecipe(id: 'm1', body: 'pear', edge: 'sides', top: 'ears', eyes: 1, arms: 'up', legs: 'tentacles', tail: 'curly');
    expect(BeastieRecipe.fromJson(r.toJson()), r);
    await Beastie.keepMade(r);
    await Beastie.keepMade(r.copyWith(top: 'horns'));
    final kept = await Beastie.madeRecipes();
    expect(kept, [r.copyWith(top: 'horns')]);
    await Beastie.keepMade(kept.single, remove: true);
    expect(await Beastie.madeRecipes(), isEmpty);
  });

  test('every body has a mouth for one eye and two; random ones are always valid', () {
    for (final name in BeastieRecipe.bodies) {
      final s = BodyShape.all[name]!;
      expect(s.mouth[1]!.dy, greaterThan(0));
      expect(s.mouth[2]!.dy, greaterThan(0));
    }
    for (var i = 0; i < 50; i++) {
      final r = BeastieRecipe.random('x');
      expect(BeastieRecipe.bodies, contains(r.body));
      expect(BeastieRecipe.colours, contains(r.colour));
    }
  });

  test('a beastie made before the new style still opens', () {
    final old = BeastieRecipe.fromJson({'id': 'm0', 'shape': 'pear', 'top': 'cat', 'arms': 'dangle', 'legs': 'wide', 'tail': 'curly', 'colour': 1});
    expect((old.body, old.top, old.arms, old.legs, old.tail), ('round', 'curly', 'wave', 'stubby', 'curly'));
  });

  test('the arms are held as the feeling is; no arms, nothing to hold', () {
    final s = BodyShape.all['round']!;
    final arms = BeastieParts.arms(const BeastieRecipe(id: 'a'), s);
    double top(Feeling f) => BeastieArms.bounds(arms, ArmsPose.of(f))!.top;
    double low(Feeling f) => BeastieArms.bounds(arms, ArmsPose.of(f))!.bottom;
    expect(top(Feeling.excited), lessThan(top(Feeling.happy) - 30), reason: 'flung up; happy only opens wide');
    expect(low(Feeling.sad), greaterThan(arms.first.at.dy + 80), reason: 'drooping');
    expect(BeastieParts.arms(const BeastieRecipe(id: 'a', arms: 'none'), s), isEmpty);
    // scared: hands to the sides of the head, not thrown up as happy
    for (final body in BeastieRecipe.bodies) {
      final b = Beastie.made(BeastieRecipe(id: 'a', body: body), BodyShape.all[body]!);
      final held = ArmsPose.held(b, Feeling.scared);
      final reach = BeastieArms.bounds(b.arms, held)!;
      expect(held.front, isNotNull);
      final hug = ArmsPose.held(b, Feeling.lonely);
      expect(hug.front, isNotNull);
      expect(b.arms.last.at.dx + hug.right.end.dx * b.arms.last.length, lessThan(b.mouth.dx / 2), reason: '$body: round to the other side');
      expect(reach.top, greaterThan(BeastieArms.bounds(b.arms, ArmsPose.held(b, Feeling.excited))!.top), reason: body);
      final hand = b.arms.last.at + held.right.end * b.arms.last.length;
      expect(hand.dx, lessThan(b.arms.last.at.dx), reason: '$body: in on the head');
      expect(hand.dy, lessThan(b.arms.last.at.dy), reason: '$body: up at the brows');
    }
  });

  testWidgets('a picture asked for twice at once arrives for both (or is missing for both)', (tester) async {
    final both = await tester.runAsync(() =>
        Future.wait([BeastieImages.load('nowhere.png'), BeastieImages.load('nowhere.png')]).timeout(const Duration(seconds: 5)));
    expect(both, [null, null]);
  });

  testWidgets('make one: choose parts, Done keeps it', (tester) async {
    tester.view.physicalSize = const Size(1080, 2220);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);
    Beastie? made;
    await tester.pumpWidget(MaterialApp(
      home: Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () async =>
                made = await Navigator.of(context).push<Beastie>(MaterialPageRoute(builder: (_) => const MakerScreen())),
            child: const Text('go'),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('go'));
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    await _settle(tester);
    expect(find.text('Make a beastie'), findsOneWidget);
    expect(find.byType(TextField), findsNothing, reason: 'no name is asked for');

    await tester.tap(find.byKey(const ValueKey('part-arms')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('choice-arms-1')));
    await _settle(tester);
    await tester.tap(find.byKey(const ValueKey('part-colour')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('choice-colour-3')));
    await _settle(tester);
    expect(find.byType(BeastieFigure), findsOneWidget);
    await tester.tap(find.text('Done'));
    await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 300)));
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));

    expect(made, isNotNull);
    expect(made!.recipe!.arms, BeastieRecipe.armsOptions[1]);
    expect(made!.recipe!.colour, BeastieRecipe.colours[3]);
    expect(made!.name, isEmpty);
    final kept = await tester.runAsync(Beastie.madeRecipes);
    expect(kept, [made!.recipe]);
    await tester.pumpWidget(const SizedBox());
    await settleFonts(tester);
  });
}

/// Lets real image work (drawing, reading pixels, decoding) run, step by step.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 8; i++) {
    await tester.runAsync(() => Future.delayed(const Duration(milliseconds: 60)));
    await tester.pump();
  }
}
