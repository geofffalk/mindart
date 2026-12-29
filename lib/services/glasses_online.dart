import 'package:flutter/material.dart';
import 'package:glasses_kit/glasses_kit.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';

import '../config/flavor.dart';
import '../config/theme.dart';
import '../glasses/glasses.dart';
import '../services/settings_service.dart';
import '../widgets/paper_backdrop.dart';
import 'audio_service.dart';
import 'breath_glasses.dart';

/// The glasses for this build (Inner Lands; Inner Beasties' are the breath
/// alone, breath_glasses.dart). With
/// --dart-define=GLASSES_SIM=true, a stand-in answers instead of the real
/// ones (the emulator has no Bluetooth).
const _pretend = bool.fromEnvironment('GLASSES_SIM');

///
/// All code that uses Bluetooth is behind here, in the glasses_kit package:
/// Inner Beasties' build has only breath_glasses.dart (tool/kids_build).
Future<Glasses> startGlasses() async {
  if (Flavor.isKids) return kidsGlasses();
  GlassesKit.options = GlassesKitOptions(
    appName: Flavor.appName,
    title: (_) => const Text('Live readings'),
    style: _style,
    theme: _theme,
    ringBell: AudioService.playBell,
  );
  final g = KitGlasses();
  await g.load();
  return g;
}

/// Inner Lands' glasses: the breath, and the wearer's readings, records and
/// checks, through the shared glasses_kit package. Nothing touches Bluetooth (or asks to
/// use it) until the person turns the glasses on in Settings.
class KitGlasses extends BreathGlasses {
  TherapyService? _therapy;

  @override
  BleService makeLink() => _pretend ? BleService.pretend() : BleService();

  @override
  Future<void> prepare() => Profiles.instance.load();
  @override
  void linked(BleService ble) => _therapy = TherapyService(ble)..addListener(changed);

  @override
  void unlinking() {
    _therapy?.removeListener(changed);
    _therapy?.dispose();
    _therapy = null;
  }

  @override
  Future<void> giveWay() async {
    // (a calming session under way gives way)
    if (_therapy?.calmActive ?? false) await _therapy!.stopSession();
  }

  @override
  double get ownRate => _therapy?.diag?.resonance ?? 0;
  @override
  bool get pausedByWearer => _therapy?.paused ?? false;
  @override
  bool get tooWarm => _therapy?.tooWarm ?? false;
  @override
  bool get breathFaint => _therapy?.breathFaint ?? false;

  @visibleForTesting
  bool get therapyPaused => _therapy?.paused ?? false;

  // ---- the day
  @override
  Future<List<DayMoment>> today() async {
    if (_therapy == null) return const [];
    final now = DateTime.now();
    final rows = await RecordDb.minutes(DateTime(now.year, now.month, now.day), now);
    return [
      for (final m in rows)
        if (m.worn && m.time != null) DayMoment(m.time!.hour * 60 + m.time!.minute, stirOf(m)),
    ];
  }

  /// How stirred up a minute was. Walking stirs a body too, but says little
  /// about the day's feelings: those minutes are only "worn".
  static double? stirOf(MinuteRow m) {
    final s = m.stressOrNull;
    return s == null || m.has(MinuteRow.walking) ? null : (s / 100).clamp(0.0, 1.0);
  }

  @override
  Future<List<DateTime>> stirredToday() async {
    if (_therapy == null) return const [];
    final now = DateTime.now();
    final rows = await RecordDb.minutes(DateTime(now.year, now.month, now.day), now);
    return stirredTimes(rows);
  }

  /// When each stretch of raised minutes began (at most three, the longest).
  static List<DateTime> stirredTimes(List<MinuteRow> rows) {
    final runs = <(DateTime, int)>[];
    DateTime? last;
    for (final m in rows) {
      final at = m.time;
      if (at == null || !m.has(MinuteRow.episode)) continue;
      if (last != null && at.difference(last).inMinutes <= 3) {
        runs[runs.length - 1] = (runs.last.$1, runs.last.$2 + 1);
      } else {
        runs.add((at, 1));
      }
      last = at;
    }
    runs.sort((a, b) => b.$2.compareTo(a.$2));
    return [for (final r in runs.take(3)) r.$1]..sort();
  }

  @override
  Widget monitor() {
    final ble = this.ble, t = _therapy;
    if (ble == null || t == null) return const SizedBox.shrink();
    return MultiProvider(providers: glassesProviders(ble, t), child: const GlassesHost());
  }
}

/// The glasses' pages in Inner Lands' own colours, for the look in use.
GlassesStyle _style() {
  final ink = AppTheme.inkText;
  if (Look.paper) {
    return GlassesStyle(
      brightness: Brightness.light,
      bg: Colors.transparent, // (the page's own paper: see _theme)
      card: AppTheme.surface,
      cardHi: const Color(0xFFF1EADC),
      tile: ink.withValues(alpha: 0.045),
      border: ink.withValues(alpha: 0.18),
      text: ink,
      strong: ink,
      muted: AppTheme.inkTextSoft,
      faint: AppTheme.inkTextMuted,
      accent: AppTheme.primary,
      onAccent: Colors.white,
      info: const Color(0xFF2F6F9F),
      infoBg: const Color(0x142F6F9F),
      warn: const Color(0xFFA85F00),
      warnText: const Color(0xFF8A4E00),
      warnBg: const Color(0x14A85F00),
      good: AppTheme.success,
      bad: AppTheme.error,
      graph: const Color(0xFFF8F3E7),
      graphBorder: ink.withValues(alpha: 0.18),
      graphGrid: ink.withValues(alpha: 0.22),
      graphOff: AppTheme.inkTextMuted,
    );
  }
  final light = AppTheme.primary;
  return GlassesStyle(
    bg: Colors.transparent, // (space or deep water shows through)
    card: const Color(0x8C0B1426),
    cardHi: const Color(0x33FFFFFF),
    tile: const Color(0x12FFFFFF),
    border: light.withValues(alpha: 0.3),
    text: ink,
    muted: AppTheme.inkTextSoft,
    faint: AppTheme.inkTextMuted,
    accent: light,
    onAccent: const Color(0xFF06202B),
    info: light,
    infoBg: light.withValues(alpha: 0.1),
    graph: const Color(0x660A1424),
    graphBorder: light.withValues(alpha: 0.3),
    graphGrid: const Color(0x4DFFFFFF),
    graphOff: AppTheme.inkTextMuted,
  );
}

/// Inner Lands' fonts, page backgrounds and transitions, with the package's
/// own sliders and switches in the colours above.
ThemeData _theme(ThemeData kit) {
  final ours = AppTheme.getThemeData(SettingsService().getTheme());
  final solid = AppTheme.surface; // (what floats over a page isn't see-through)
  return kit.copyWith(
    scaffoldBackgroundColor: Colors.transparent,
    canvasColor: solid,
    textTheme: GoogleFonts.interTextTheme(kit.textTheme),
    // (no tint as a page scrolls under it)
    appBarTheme: ours.appBarTheme.copyWith(
        scrolledUnderElevation: 0, surfaceTintColor: Colors.transparent, systemOverlayStyle: AppTheme.statusBarStyle),
    pageTransitionsTheme: Look.paper ? paperPageTransitions : ours.pageTransitionsTheme,
    dialogTheme: DialogThemeData(
        backgroundColor: solid, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20))),
    bottomSheetTheme: BottomSheetThemeData(backgroundColor: solid),
    popupMenuTheme: PopupMenuThemeData(color: solid),
    snackBarTheme: SnackBarThemeData(backgroundColor: solid, contentTextStyle: TextStyle(color: AppTheme.inkText)),
  );
}
