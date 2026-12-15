// Inner Lands Plus: plans with store prices; buying; top-ups only for
// subscribers; restore; Mind Art has no purchases.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mindart_flutter/config/flavor.dart';
import 'package:mindart_flutter/screens/plus_screen.dart';
import 'package:mindart_flutter/services/ai_enhance_service.dart';
import 'package:mindart_flutter/services/purchases_service.dart';

Future<(FakePurchasesService, FakeAiEnhanceService)> _open(WidgetTester tester, {bool plus = false}) async {
  tester.view.physicalSize = const Size(1080, 2220);
  tester.view.devicePixelRatio = 2.75;
  addTearDown(tester.view.reset);
  final shop = FakePurchasesService(delay: Duration.zero);
  final ai = FakeAiEnhanceService(delay: Duration.zero, credits: 3)..plus = plus;
  await tester.pumpWidget(MaterialApp(
    home: Builder(
      builder: (context) => Scaffold(
        body: Center(
          child: TextButton(
            onPressed: () async {
              final done = await Navigator.of(context).push<bool>(
                  MaterialPageRoute(builder: (_) => PlusScreen(purchases: shop, ai: ai)));
              if (done == true && context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('came back done')));
              }
            },
            child: const Text('open'),
          ),
        ),
      ),
    ),
  ));
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
  return (shop, ai);
}

void main() {
  testWidgets('plans with their store prices; no top-ups without Plus', (tester) async {
    await _open(tester);
    expect(find.text('Monthly'), findsOneWidget);
    expect(find.text('Yearly'), findsOneWidget);
    expect(find.text('£3.99 / month'), findsOneWidget);
    expect(find.text('£34.99 / year'), findsOneWidget);
    expect(find.text('Top up'), findsNothing);
    expect(find.text('You have 3 images left.'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('Terms of Use'), 200);
    expect(find.text('Restore purchases'), findsOneWidget);
    expect(find.text('Terms of Use'), findsOneWidget);
  });

  testWidgets('buying a plan, then back to where it was opened from', (tester) async {
    final (shop, _) = await _open(tester);
    await tester.tap(find.text('Monthly'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 13)); // waits a little for the images
    await tester.pumpAndSettle();
    expect(shop.bought, ['plus_monthly']);
    expect(find.byType(PlusScreen), findsNothing, reason: 'closed after buying');
  });

  testWidgets('with Plus: "You have Plus", Manage, and the top-ups', (tester) async {
    final (shop, _) = await _open(tester, plus: true);
    expect(find.text('You have Plus'), findsOneWidget);
    expect(find.text('Manage'), findsOneWidget);
    expect(find.text('Monthly'), findsNothing);
    expect(find.text('20 images'), findsOneWidget);
    expect(find.text('60 images'), findsOneWidget);
    await tester.tap(find.text('60 images'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 13));
    await tester.pumpAndSettle();
    expect(shop.bought, ['topup_60']);
  });

  test('Mind Art has no purchases', () async {
    Flavor.debugOverride = AppFlavor.mindart;
    addTearDown(() => Flavor.debugOverride = null);
    await PurchasesService.init();
    expect(PurchasesService.instance, isNull);
  });
}
