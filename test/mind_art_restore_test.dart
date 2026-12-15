// Mind Art, back as in its earlier builds: tabs Meditate, Journal, About,
// Settings (no Draw); Settings without Appearance (Paper only) or the
// Advanced drawing level; a saved Neon Glow or Advanced choice falls back.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:mindart_flutter/models/drawing_level.dart';
import 'package:mindart_flutter/models/visual_theme.dart';
import 'package:mindart_flutter/screens/home_screen.dart';
import 'package:mindart_flutter/screens/settings_screen.dart';
import 'package:mindart_flutter/services/settings_service.dart';

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({'visual_theme': 'blueNeon', 'drawing_level': 'advanced'});
    await SettingsService().init();
  });

  test('a saved Neon Glow or Advanced choice falls back to Paper and Standard', () {
    expect(SettingsService().getTheme(), AppVisualTheme.pencil);
    expect(SettingsService().getDrawingLevel(), DrawingLevel.standard);
  });

  testWidgets('tabs: Meditate, Journal, About, Settings', (tester) async {
    tester.view.physicalSize = const Size(1080, 2220);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const MaterialApp(home: HomeScreen()));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Draw'), findsNothing);
    final labels = ['Meditate', 'Journal', 'About', 'Settings'];
    final xs = [for (final l in labels) tester.getCenter(find.text(l).last).dx];
    expect(xs, [...xs]..sort(), reason: 'in this order');
    expect(find.text('Find out more'), findsNothing); // About has its tab
    await tester.tap(find.text('About').last);
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.textContaining('Transformative Mindfulness'), findsWidgets);
  });

  testWidgets('Settings: no Appearance, no Advanced', (tester) async {
    tester.view.physicalSize = const Size(1080, 2220);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const MaterialApp(home: Scaffold(body: SettingsScreen())));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('Appearance'), findsNothing);
    expect(find.text('Neon Glow'), findsNothing);
    expect(find.text('Basic'), findsOneWidget);
    expect(find.text('Standard'), findsOneWidget);
    expect(find.text('Advanced'), findsNothing);
  });
}
