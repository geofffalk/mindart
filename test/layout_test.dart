// Every main screen must lay out without overflow in portrait and landscape,
// on small and large devices, in both styles.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:mindart_flutter/config/theme.dart';
import 'package:mindart_flutter/models/visual_theme.dart';
import 'package:mindart_flutter/screens/about_screen.dart';
import 'package:mindart_flutter/screens/home_screen.dart';
import 'package:mindart_flutter/screens/meditation_choice_screen.dart';
import 'package:mindart_flutter/screens/paint_screen.dart';
import 'package:mindart_flutter/screens/settings_screen.dart';
import 'package:mindart_flutter/services/meditation_service.dart';
import 'package:mindart_flutter/services/settings_service.dart';
import 'package:mindart_flutter/widgets/audio_record_dialog.dart';

/// Logical sizes: phone portrait/landscape, small Android landscape, iPad.
const sizes = {
  'phone portrait': Size(402, 874),
  'phone landscape': Size(874, 402),
  'small landscape': Size(640, 360),
  'iPad landscape': Size(1194, 834),
};

void main() {
  setUpAll(() async {
    GoogleFonts.config.allowRuntimeFetching = false;
    SharedPreferences.setMockInitialValues({});
    TestWidgetsFlutterBinding.ensureInitialized();
    await SettingsService().init();
  });

  Future<void> pumpAt(WidgetTester tester, Size size, Widget screen) async {
    tester.view.devicePixelRatio = 3;
    tester.view.physicalSize = size * 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(theme: AppTheme.getThemeData(AppTheme.current), home: screen));
    await tester.pump(const Duration(milliseconds: 500));
  }

  final infos = MeditationService().availableMeditations;
  MeditationInfo info(String t) => infos.firstWhere((m) => m.title == t);

  final screens = <String, Widget Function()>{
    'home': () => const HomeScreen(),
    'about': () => const Scaffold(body: AboutScreen()),
    'settings': () => const Scaffold(body: SettingsScreen()),
    'choice': () => MeditationChoiceScreen(
          title: 'Body Scan',
          icon: Icons.accessibility_new_outlined,
          options: [('Beginner', info('Body Scan - Long')), ('Advanced', info('Body Scan - Short'))],
        ),
    'paint': () => const PaintScreen(meditationId: 1, meditationTitle: 't', sessionTime: 1, drawingIndex: 0),
    'voice note': () => const Scaffold(body: Align(alignment: Alignment.bottomCenter, child: AudioRecordDialog())),
  };

  for (final style in [AppVisualTheme.pencil, AppVisualTheme.blueNeon]) {
    for (final MapEntry(key: name, value: build) in screens.entries) {
      for (final MapEntry(key: sizeName, value: size) in sizes.entries) {
        testWidgets('$name, $sizeName, ${style.name}: no overflow', (tester) async {
          AppTheme.current = style;
          await pumpAt(tester, size, build());
          expect(tester.takeException(), isNull);
        });
      }
    }
  }
}
