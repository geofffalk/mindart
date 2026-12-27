// Inner Lands Plus as a content subscription: what it opens, that nothing
// is locked where it can't be bought, and that buying opens it at once.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mindart_flutter/config/flavor.dart';
import 'package:mindart_flutter/config/plus_access.dart';
import 'package:mindart_flutter/models/drawing_level.dart';
import 'package:mindart_flutter/screens/meditation_choice_screen.dart';
import 'package:mindart_flutter/screens/plus_screen.dart';
import 'package:mindart_flutter/services/meditation_service.dart';
import 'package:mindart_flutter/services/purchases_service.dart';
import 'package:mindart_flutter/services/settings_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> _card(WidgetTester tester, int id) async {
  final info = MeditationService.loaded!.byId(id)!;
  await tester.pumpWidget(MaterialApp(
    home: Scaffold(body: MeditationOptionCard(label: 'Option', info: info, allLabels: const ['Option'])),
  ));
  await tester.pump();
}

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await SettingsService().init();
    Flavor.debugOverride = AppFlavor.innerlands;
  });
  tearDown(() {
    Flavor.debugOverride = null;
    PlusAccess.debugReset();
    PurchasesService.instance = null;
  });

  test('Explore and Envision (9-32) are Plus; the originals and Inner Lands\' own three (33-35) are free', () {
    final index = MeditationService.loaded!;
    for (final m in index.meditations) {
      expect(index.isPlus(m.id), m.id >= 9 && m.id <= 32, reason: m.title);
    }
  });

  testWidgets('for sale, not subscribed: Plus cards say so and open Plus', (tester) async {
    PurchasesService.instance = FakePurchasesService(delay: Duration.zero);
    PlusAccess.sellable = true;
    await _card(tester, 0);
    expect(find.byKey(const ValueKey('plus-tag')), findsNothing);
    expect(find.byIcon(Icons.play_circle_outline), findsOneWidget);
    await _card(tester, 9);
    expect(find.byKey(const ValueKey('plus-tag')), findsOneWidget);
    await tester.tap(find.byType(MeditationOptionCard));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(PlusScreen), findsOneWidget);
  });

  testWidgets('subscribed, or nothing to buy, or Mind Art: nothing locked', (tester) async {
    PlusAccess.sellable = true;
    PlusAccess.subscribed.value = true;
    await _card(tester, 9);
    expect(find.byKey(const ValueKey('plus-tag')), findsNothing);

    PlusAccess.debugReset(); // a build that can't sell Plus (no store keys)
    await _card(tester, 28);
    expect(find.byKey(const ValueKey('plus-tag')), findsNothing);

    Flavor.debugOverride = AppFlavor.mindart;
    PlusAccess.sellable = true;
    await _card(tester, 9);
    expect(find.byKey(const ValueKey('plus-tag')), findsNothing);
  });

  testWidgets('the card follows Plus starting', (tester) async {
    PlusAccess.sellable = true;
    await _card(tester, 9);
    expect(find.byKey(const ValueKey('plus-tag')), findsOneWidget);
    PlusAccess.subscribed.value = true;
    await tester.pump();
    expect(find.byKey(const ValueKey('plus-tag')), findsNothing);
  });

  test('Paper and Deep Blue need Plus; the choice is kept', () async {
    await SettingsService().setLook(InnerLandsLook.paper);
    PlusAccess.sellable = true;
    expect(SettingsService().getLook(), InnerLandsLook.space);
    PlusAccess.subscribed.value = true;
    expect(SettingsService().getLook(), InnerLandsLook.paper);
  });

  test('Advanced drawing needs Plus (offered all the same); Mind Art never has it', () async {
    await SettingsService().setDrawingLevel(DrawingLevel.advanced);
    PlusAccess.sellable = true;
    expect(DrawingLevel.advanced.available, isFalse);
    expect(DrawingLevel.advanced.offered, isTrue);
    expect(SettingsService().getDrawingLevel(), DrawingLevel.standard);
    PlusAccess.subscribed.value = true;
    expect(SettingsService().getDrawingLevel(), DrawingLevel.advanced);
    Flavor.debugOverride = AppFlavor.mindart;
    expect(DrawingLevel.advanced.offered, isFalse);
  });

  test('buying Plus opens it, and the answer is remembered for next time', () async {
    final shop = FakePurchasesService(delay: Duration.zero);
    PurchasesService.instance = shop;
    PlusAccess.sellable = true;
    expect(PlusAccess.open, isFalse);
    await shop.buy(const PlusProduct(id: 'plus_monthly', title: 'Plus monthly', price: '£3.99'));
    await PurchasesService.refreshPlus();
    expect(PlusAccess.open, isTrue);
    expect((await SharedPreferences.getInstance()).getBool('plus_active'), isTrue);
  });
}
