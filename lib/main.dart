import 'config/plus_access.dart';
import 'config/flavor.dart';
import 'package:flutter/services.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'config/theme.dart';
import 'models/visual_theme.dart';
import 'screens/home_screen.dart';
import 'services/meditation_service.dart';
import 'services/audio_recording_service.dart';
import 'services/settings_service.dart';
import 'kids/kids_voice.dart';
import 'kids/kids_app.dart';
import 'services/ai_enhance_service.dart';
import 'services/purchases_service.dart';
import 'services/glasses_online.dart';
import 'glasses/glasses.dart';
import 'widgets/nose_piece_hint.dart';

/// The app style; changing it restyles the whole app.
final ValueNotifier<AppVisualTheme> appStyle = ValueNotifier(AppVisualTheme.pencil);

/// Counts restyles, so one that keeps the style (a different paper, on
/// Paper) still rebuilds the app.
final ValueNotifier<int> appRestyle = ValueNotifier(0);

void applyStyle(AppVisualTheme theme) {
  Look.current = SettingsService().getLook();
  AppTheme.current = theme;
  // Solid status bar, matching the bottom navigation bar
  SystemChrome.setSystemUIOverlayStyle(AppTheme.statusBarStyle);
  appStyle.value = theme;
  appRestyle.value++;
}

/// The look in use follows Plus (Paper and Deep Blue are part of it).
void _followPlus() {
  if (SettingsService().getLook() != Look.current) applyStyle(SettingsService().getTheme());
}

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Fonts are bundled in assets/google_fonts; never download them.
  GoogleFonts.config.allowRuntimeFetching = false;
  // never hold up the first frame on the audio system
  await AudioRecordingService.usePlaybackAudio()
      .timeout(const Duration(seconds: 2), onTimeout: () {});

  // the meditations and how the Meditate screen groups them
  // Inner Beasties is an app of its own: its own home, nothing else starts
  if (Flavor.isKids) {
    await SettingsService().init();
    await KidsVoice.prepare(); // its spoken lines
    // the breathing glasses, for its games: silent until turned on there
    try {
      Glasses.instance = await startGlasses();
    } catch (e) {
      debugPrint('Glasses unavailable: $e');
    }
    runApp(const KidsApp());
    return;
  }
  await MeditationService.loadIndex();
  // Initialize settings service for user preferences
  await SettingsService().init();
  applyStyle(SettingsService().getTheme());
  // AI enhance (Firebase when configured); never holds up startup for long
  await AiEnhanceService.init();
  await PurchasesService.init(); // Inner Lands Plus (after AI: purchases follow its account)
  // Plus's looks come and go with it
  PlusAccess.subscribed.addListener(_followPlus);
  _followPlus();

  // the glasses (Inner Lands): silent until turned on in Settings
  if (Flavor.isInnerLands) {
    try {
      Glasses.instance = await startGlasses();
    } catch (e) {
      debugPrint('Glasses unavailable: $e'); // never holds up the app
    }
  }

  runApp(const MindArtApp());
}

class MindArtApp extends StatelessWidget {
  const MindArtApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([appStyle, appRestyle]),
      builder: (context, _) {
        final theme = appStyle.value;
        return MaterialApp(
        key: ValueKey((theme, appRestyle.value)), // rebuild everything in the new style
        title: Flavor.appName,
        // no Android stretch/glow overscroll: lists stop firmly at their ends
        scrollBehavior: const _FirmScroll(),
        debugShowCheckedModeBanner: false,
        theme: AppTheme.getThemeData(theme),
        // (Inner Lands with its glasses; nothing in the other apps)
        builder: Glasses.instance == null ? null : (context, child) => NosePieceHint(child: child!),
        home: HomeScreen(initialTab: theme == AppTheme.current && _styleJustChanged ? 3 : 0),
        );
      },
    );
  }
}

/// True after a style change, so the app reopens on the Settings tab.
bool _styleJustChanged = false;
void markStyleChanged() => _styleJustChanged = true;


/// Scrolling that stops at the ends on every platform (Android's default
/// overscroll stretches the content).
class _FirmScroll extends MaterialScrollBehavior {
  const _FirmScroll();

  @override
  Widget buildOverscrollIndicator(BuildContext context, Widget child, ScrollableDetails details) =>
      child;

  @override
  ScrollPhysics getScrollPhysics(BuildContext context) => const ClampingScrollPhysics();
}
