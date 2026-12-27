import 'package:mindart_flutter/screens/plus_screen.dart';
import 'package:mindart_flutter/services/purchases_service.dart';
import 'support/fonts.dart';
import 'package:mindart_flutter/widgets/sign_in_sheet.dart';
import 'package:mindart_flutter/widgets/voice_notes_sheet.dart';
import 'package:mindart_flutter/screens/enhance_screen.dart';
import 'package:mindart_flutter/services/ai_enhance_service.dart';
import 'package:mindart_flutter/models/saved_session.dart';
import 'package:image/image.dart' as img;
import 'dart:typed_data';
import 'dart:io';
// Every main screen and panel must lay out without overflow, and without
// breaking a word across lines, in portrait and landscape, on small and
// large devices, in both styles. Text is measured with the app's real fonts.
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:mindart_flutter/config/theme.dart';
import 'package:mindart_flutter/models/visual_theme.dart';
import 'package:mindart_flutter/screens/about_screen.dart';
import 'package:mindart_flutter/screens/home_screen.dart';
import 'package:mindart_flutter/screens/meditation_choice_screen.dart';
import 'package:mindart_flutter/screens/paint_screen.dart';
import 'package:mindart_flutter/models/drawing_level.dart';
import 'package:mindart_flutter/widgets/basic_colour_sheet.dart';
import 'package:mindart_flutter/screens/draw_screen.dart';
import 'package:mindart_flutter/services/drawing_store.dart';
import 'package:mindart_flutter/screens/settings_screen.dart';
import 'package:mindart_flutter/services/meditation_service.dart';
import 'package:mindart_flutter/services/settings_service.dart';
import 'package:mindart_flutter/widgets/audio_record_dialog.dart';
import 'package:mindart_flutter/widgets/hsl_color_picker.dart';
import 'package:mindart_flutter/widgets/meditation_icon.dart';

/// Logical sizes: small phones (iPhone SE, small Android), iPhone 17,
/// small landscape, iPad.
const sizes = {
  'small portrait': Size(360, 640),
  'iPhone SE portrait': Size(375, 667),
  'iPhone SE landscape': Size(667, 375),
  'phone portrait': Size(402, 874),
  'phone landscape': Size(874, 402),
  'small landscape': Size(640, 360),
  'iPad landscape': Size(1194, 834),
};

/// The app's bundled fonts, under the family names google_fonts uses.
const _fonts = {
  'Inter': {'regular': 'Regular', '500': 'Medium', '600': 'SemiBold', '700': 'Bold'},
  'Outfit': {'regular': 'Regular', '500': 'Medium', '600': 'SemiBold', '700': 'Bold'},
  'Caveat': {'regular': 'Regular', '500': 'Medium', '600': 'SemiBold', '700': 'Bold'},
};

Future<void> _loadFonts() async {
  for (final MapEntry(key: family, value: weights) in _fonts.entries) {
    for (final MapEntry(key: w, value: file) in weights.entries) {
      final loader = FontLoader('${family}_$w')
        ..addFont(rootBundle.load('assets/google_fonts/$family-$file.ttf'));
      await loader.load();
    }
  }
  // text without a google font (Material defaults) measured with Inter,
  // close to the system fonts on iOS and Android
  for (final w in ['Roboto', '.SF UI Text', '.SF UI Display']) {
    await (FontLoader(w)..addFont(rootBundle.load('assets/google_fonts/Inter-Regular.ttf'))).load();
  }
}

/// Fails if any word on screen is split across two lines (e.g. "Don / e").
void expectNoBrokenWords(WidgetTester tester) {
  for (final e in find.byType(RichText).evaluate()) {
    final r = e.renderObject;
    if (r is! RenderParagraph || !r.hasSize) continue;
    final text = r.text.toPlainText();
    // a line may break after a hyphen ("self-/healing"), never inside a word
    for (final m in RegExp(r'[^\s\-–—/]+').allMatches(text)) {
      final boxes = r.getBoxesForSelection(TextSelection(baseOffset: m.start, extentOffset: m.end));
      final tops = boxes.map((b) => b.top.round()).toSet();
      expect(tops.length <= 1, isTrue, reason: 'word "${m.group(0)}" is broken across lines in "$text"');
    }
  }
}

/// A small drawing for the enhance screen.
final _enhancePng = Uint8List.fromList(img.encodePng(img.Image(width: 60, height: 80, numChannels: 4)));

void main() {
  setUpAll(() async {
    await _loadFonts();
    GoogleFonts.config.allowRuntimeFetching = false;
    SharedPreferences.setMockInitialValues({});
    TestWidgetsFlutterBinding.ensureInitialized();
    await SettingsService().init();
  });

  Future<void> pumpAt(WidgetTester tester, Size size, Widget screen, {double textScale = 1}) async {
    tester.view.devicePixelRatio = 3;
    tester.view.physicalSize = size * 3;
    tester.platformDispatcher.textScaleFactorTestValue = textScale;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(MaterialApp(theme: AppTheme.getThemeData(AppTheme.current), home: screen));
    await settleFontsOnce(tester);
    await tester.pump(const Duration(milliseconds: 500));
  }

  final infos = MeditationService().availableMeditations;
  MeditationInfo info(String t) => infos.firstWhere((m) => m.title == t);

  final screens = <String, Widget Function()>{
    'home': () => const HomeScreen(),
    // Inner Lands' Meditate: every meditation in one flat list
    'home list': () => const HomeScreen(showExplore: true, inlineList: true),
    'plus': () => PlusScreen(
        purchases: FakePurchasesService(delay: Duration.zero),
        ai: FakeAiEnhanceService(delay: Duration.zero, credits: 3)),
    'plus active': () => PlusScreen(
        purchases: FakePurchasesService(delay: Duration.zero),
        ai: FakeAiEnhanceService(delay: Duration.zero, credits: 30)..plus = true),
    'about': () => const Scaffold(body: AboutScreen()),
    'settings': () => const Scaffold(body: SettingsScreen()),
    'choice': () => MeditationChoiceScreen(
          title: 'Body Scan',
          icon: quickScanIcon,
          options: [('Beginner', info('Body Scan - Long')), ('Advanced', info('Body Scan - Short'))],
        ),
    'choice explore': () => MeditationChoiceScreen(
          title: 'Explore',
          icon: quickScanIcon,
          options: MeditationService.loaded!.groups.firstWhere((g) => g.title == 'Explore').options,
        ),
    'paint': () => const PaintScreen(meditationId: 1, meditationTitle: 't', sessionTime: 1, drawingIndex: 0),
    'paint basic': () => const PaintScreen(meditationId: 1, meditationTitle: 't', sessionTime: 1, drawingIndex: 0, level: DrawingLevel.basic),
    'paint advanced': () => const PaintScreen(meditationId: 1, meditationTitle: 't', sessionTime: 1, drawingIndex: 0, level: DrawingLevel.advanced),
    // a free drawing with AI enhance: seven buttons (✨ beside the tick)
    'paint free enhance': () {
      AiEnhanceService.instance = FakeAiEnhanceService(delay: Duration.zero);
      addTearDown(() => AiEnhanceService.instance = null);
      return const PaintScreen(meditationId: -1, meditationTitle: 'My Drawing', sessionTime: 1, drawingIndex: 1,
          drawingName: 'My Drawing', asksTitle: true, keepsDraft: true);
    },
    'draw': () => Scaffold(body: DrawScreen(store: DrawingStore(base: () async => Directory.systemTemp))),
    'voice note': () => const Scaffold(body: Align(alignment: Alignment.bottomCenter, child: AudioRecordDialog())),
    'sign in': () => Scaffold(
        body: Align(
            alignment: Alignment.bottomCenter,
            child: SignInSheet(ai: FakeAiEnhanceService(delay: Duration.zero, signedIn: false)))),
    'voice notes': () => Scaffold(
        body: Align(
            alignment: Alignment.bottomCenter,
            child: VoiceNotesSheet(notes: [Uint8List.fromList([1]), Uint8List.fromList([2]), Uint8List.fromList([3])]))),
    'enhance': () => EnhanceScreen(
          service: FakeAiEnhanceService(delay: Duration.zero),
          index: 0,
          source: SavedSession(meditationId: 2, meditationTitle: 'Body Scan - Long', sessionTime: 1,
              drawingLabels: const ['Feet'], drawings: [_enhancePng], voiceNotes: [[Uint8List.fromList([1]), Uint8List.fromList([2])]]),
          offered: true,
          moreToCome: true,
        ),
  };

  /// Panels opened from the paint screen.
  final panels = <String, void Function(BuildContext)>{
    'pen panel': (c) => showAdvancedColorPicker(c, title: 'Pen', currentColor: Colors.red,
        recentColors: const [Colors.red, Colors.blue, Colors.green]),
    'fill panel': (c) => showAdvancedColorPicker(c, title: 'Fill', currentColor: Colors.blue, showThickness: false),
    'eraser sheet': (c) => showSizeSheet(c, title: 'Eraser size', value: 20),
    'basic colours': (c) => showBasicColourSheet(c, colour: Colors.black, size: 8),
  };

  // Android at standard text size, and iPhone with Larger Text (1.3x,
  // about iOS's largest non-accessibility size)
  const variants = {'': (TargetPlatform.android, 1.0), ', iOS larger text': (TargetPlatform.iOS, 1.3)};
  for (final MapEntry(key: variantName, value: (platform, textScale)) in variants.entries) {
  for (final style in [AppVisualTheme.pencil, AppVisualTheme.blueNeon]) {
    for (final MapEntry(key: name, value: build) in screens.entries) {
      for (final MapEntry(key: sizeName, value: size) in sizes.entries) {
        testWidgets('$name, $sizeName, ${style.name}$variantName: no overflow', (tester) async {
          AppTheme.current = style;
          await pumpAt(tester, size, build(), textScale: textScale);
          expect(tester.takeException(), isNull);
          expectNoBrokenWords(tester);
          if (name == 'home') expect(find.text('Explore'), findsNothing); // Mind Art: four tiles
          if (name == 'home list') {
            // a grid of cards, no group headings; every card's title drawn at one size
            expect(find.text('Explore'), findsNothing);
            expect(find.text('Envision'), findsNothing);
            expect(find.byType(MeditationGridCard), findsWidgets);
            final sizes = {
              for (final e in tester.widgetList<Text>(find.descendant(
                  of: find.byType(MeditationGridCard), matching: find.byType(Text))))
                if ((e.maxLines ?? 0) >= 2) e.style?.fontSize,
            };
            expect(sizes, hasLength(1), reason: 'sibling titles share one size');
            // two across on a phone, three or four on a tablet (fewer only when
            // the titles couldn't fit: very narrow with very large text)
            final grid = find.byType(GridView);
            final across = (tester.widget<GridView>(grid).gridDelegate as SliverGridDelegateWithFixedCrossAxisCount)
                .crossAxisCount;
            final w = tester.getSize(grid).width;
            expect(across, w >= 900 ? 4 : (w >= 560 ? inInclusiveRange(2, 3) : inInclusiveRange(1, 2)));
            if (sizeName == 'iPad landscape' && textScale == 1.0) expect(across, greaterThanOrEqualTo(3));
            // (Android's run: iOS's system font isn't in the test, its stand-in is wider)
            if (sizeName.contains('portrait') && platform == TargetPlatform.android) {
              expect(across, 2, reason: 'two across on a phone');
            }
          }
        }, variant: TargetPlatformVariant.only(platform));
      }
    }
    for (final MapEntry(key: name, value: open) in panels.entries) {
      for (final MapEntry(key: sizeName, value: size) in sizes.entries) {
        testWidgets('$name, $sizeName, ${style.name}$variantName: no overflow', (tester) async {
          AppTheme.current = style;
          await pumpAt(tester, size, Scaffold(body: Builder(
            builder: (c) => Center(child: TextButton(onPressed: () => open(c), child: const Text('open'))),
          )), textScale: textScale);
          await tester.tap(find.text('open'));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          expectNoBrokenWords(tester);
        }, variant: TargetPlatformVariant.only(platform));
      }
    }
  }
  }
}
