import 'dart:async';

import 'package:flutter/material.dart';
import 'package:glasses_kit/glasses_kit.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../glasses/air_of.dart';
import '../glasses/breath_follower.dart';
import '../glasses/fine_follower.dart';
import '../config/flavor.dart';
import '../config/theme.dart';
import '../glasses/glasses.dart';
import '../services/settings_service.dart';
import '../widgets/paper_backdrop.dart';
import 'audio_service.dart';

/// The glasses for this build (Inner Lands). With
/// --dart-define=GLASSES_SIM=true, a stand-in answers instead of the real
/// ones (the emulator has no Bluetooth).
const _pretend = bool.fromEnvironment('GLASSES_SIM');

///
/// All code that uses Bluetooth is behind here, in the glasses_kit package:
/// Inner Beasties is built without either (tool/kids_build).
Future<Glasses> startGlasses() async {
  GlassesKit.options = GlassesKitOptions(
    appName: Flavor.appName,
    title: (_) => const Text('Live readings'),
    style: _style,
    theme: _theme,
    ringBell: AudioService.playBell,
  );
  final g = KitGlasses();
  await g._load();
  return g;
}

/// The glasses, through the shared glasses_kit package. Nothing touches Bluetooth (or asks to
/// use it) until the person turns the glasses on in Settings.
class KitGlasses extends Glasses {
  static const _key = 'glasses_enabled';
  BleService? _ble;
  TherapyService? _therapy;
  bool _enabled = false;

  @override
  bool get enabled => _enabled;

  Future<void> _load() async {
    final p = await SharedPreferences.getInstance();
    _enabled = p.getBool(_key) ?? false;
    _fineOn = p.getBool(_fineKey) ?? true;
    _gain = p.getDouble(_gainKey) ?? 1;
    final kept = p.getStringList(_breathKey)?.map(double.tryParse).toList();
    if (kept != null && kept.length >= 4 && !kept.contains(null)) {
      _fine.use(FineProfile(kept[0]!, kept[1]!, kept[2]!, kept[3]!, kept.length > 4 ? kept[4]! : 0));
      _breathKept = true;
    }
    if (_enabled) await _start();
  }

  /// Tests: the real thing over a stand-in link.
  @visibleForTesting
  Future<void> debugStart(BleService ble) => _start(ble);

  Future<void> _start([BleService? link]) async {
    if (_ble != null) return;
    await Profiles.instance.load();
    final ble = link ?? (_pretend ? BleService.pretend() : BleService());
    _ble = ble;
    _therapy = TherapyService(ble);
    ble.addListener(_changed);
    _therapy!.addListener(_changed);
    ble.lineListeners.add(_line);
  }

  @override
  Future<void> setEnabled(bool on) async {
    if (on == _enabled) return;
    _enabled = on;
    await (await SharedPreferences.getInstance()).setBool(_key, on);
    if (on) {
      await _start();
    } else {
      _ble?.removeListener(_changed);
      _therapy?.removeListener(_changed);
      _therapy?.dispose();
      _ble?.dispose();
      _ble = null;
      _therapy = null;
    }
    updatePresence();
    notifyListeners();
  }

  // told only when something the app shows has changed (not at every beat)
  Object? _last;
  void _changed() {
    _readyChanged();
    final now = (connected, status, heartSensed, breathSensed, nosePieceOff, _faint);
    if (now == _last) return;
    _last = now;
    updatePresence();
    notifyListeners();
  }

  @override
  bool get connected => _ble?.connectionState == BleConnectionState.connected;
  @override
  String get status => _ble?.statusMessage ?? 'Off';
  @override
  bool get heartSensed => _ble?.heartDetected ?? false;
  @override
  bool get breathSensed => (_ble?.breathActive ?? false) && !(_therapy?.tooWarm ?? false);
  bool get _faint => connected && (_therapy?.breathFaint ?? false);
  @override
  bool get nosePieceOff => _faint && _busy && _light != GlassesLights.heart;
  @override
  bool get nosePieceFaint => _faint;
  @override
  int get bpm => _ble?.liveBpm ?? 0;

  final _followers = <BreathFollower>{};
  @override
  VoidCallback follow(BreathFollower follower) {
    if (follower is FineFollower) follower.gain = _gain;
    _followers.add(follower);
    return () => _followers.remove(follower);
  }

  void _line(String line) {
    if (_followers.isEmpty) return;
    if (line.startsWith('X,')) return _raw(line);
    if (!line.startsWith('B,')) return;
    final p = line.split(',');
    if (p.length < 4) return;
    final phase = int.tryParse(p[2]), flow = double.tryParse(p[3]);
    if (phase == null || flow == null) return;
    final gate = p.length >= 16 ? int.tryParse(p[14]) : null;
    for (final f in _followers) {
      if (gate != null && f is FineFollower) f.gate(gate);
      f.line(phase: phase, flow: flow, unworn: p.length > 12 && p[12] == '1');
    }
  }

  // ---- fine control: the raw bead, 25 a second, only while a game or a
  // drawing is open (the glasses' own detection goes on beside it, untouched)
  static const _fineKey = 'fine_control', _gainKey = 'fine_gain', _breathKey = 'fine_breath';
  final _fine = FineBreath();
  bool _fineOn = true, _breathKept = false;
  double _gain = 1;

  void _raw(String line) {
    final p = line.split(',');
    final ms = p.length > 2 ? int.tryParse(p[1]) : null, c = p.length > 2 ? int.tryParse(p[2]) : null;
    if (ms == null || c == null) return;
    if (c < 0) return _fine.reset(); // the nose piece is out
    final turned = _fine.add(ms / 1000, c / 100);
    final now = airOf(_fine, turned: turned);
    for (final f in _followers) {
      if (f is FineFollower) f.air(now);
    }
  }

  // (the service says so to the glasses, and again when they reconnect; the live graph may want it too)
  Future<void> _stream(bool on) async => on ? await _ble?.wantRaw(this) : await _ble?.releaseRaw(this);

  @override
  bool get fineControl => _fineOn;
  @override
  Future<void> setFineControl(bool on) async {
    _fineOn = on;
    await (await SharedPreferences.getInstance()).setBool(_fineKey, on);
    if (_busy) await _stream(on && _followers.any((f) => f is FineFollower));
    notifyListeners();
  }

  @override
  double get fineGain => _gain;
  @override
  Future<void> setFineGain(double v) async {
    _gain = v.clamp(0.5, 2.0);
    for (final f in _followers) {
      if (f is FineFollower) f.gain = _gain;
    }
    notifyListeners();
    await (await SharedPreferences.getInstance()).setDouble(_gainKey, _gain);
  }

  @override
  bool get breathKept => _breathKept;
  @override
  void learnBreath() {
    _was = _breathKept ? _fine.profile : null;
    _fine.learn();
  }

  FineProfile? _was;
  /// Left before it was done: as it was.
  @override
  void stopLearning() {
    if (_was case final p?) _fine.use(p);
    _was = null;
  }
  @override
  Future<bool> keepBreath() async {
    if (!_fine.clear) return false;
    final p = _fine.profile;
    _fine.use(p);
    _breathKept = true;
    await (await SharedPreferences.getInstance())
        .setStringList(_breathKey, ['${p.strongIn}', '${p.strongOut}', '${p.sizeIn}', '${p.sizeOut}', '${p.swing}']);
    notifyListeners();
    return true;
  }

  @override
  Future<void> forgetBreath() async {
    _breathKept = false;
    _fine.learn();
    await (await SharedPreferences.getInstance()).remove(_breathKey);
    notifyListeners();
  }

  @override
  List<(DateTime, int)> get beats => [for (final b in _ble?.beats ?? const <BeatEvent>[]) (b.at, b.ibiMs)];

  // ---- an activity: the glasses follow the breath (or do as its step asks),
  // and go back to the mode they were in when it closes
  static const _beforeKey = 'glasses_mode_before';
  bool _busy = false;
  bool _quieted = false;
  bool _guiding = false;
  int _minutes = 45;
  int _seconds = 60;
  GlassesLights _light = GlassesLights.breath;

  /// The mode to go back to. Kept on the phone too, so it's put back even if
  /// the link drops or the app is closed part-way.
  BreathingMode? _before;

  @override
  Future<void> beginActivity(int minutes) async {
    _busy = true;
    _fine.holdSensitivity = 0;
    _minutes = minutes.clamp(1, 120);
    _light = GlassesLights.breath;
    _changed();
    await _apply();
  }

  @override
  Future<void> lights(GlassesLights mode, {int seconds = 60}) async {
    if (!_busy) return;
    if (mode == _light && mode != GlassesLights.guide) return;
    _light = mode;
    _seconds = seconds;
    _changed();
    await _apply();
  }

  @override
  set holdSensitivity(double v) => _fine.holdSensitivity = v.clamp(0.0, FineBreath.quick);

  @override
  Future<void> endActivity() async {
    _fine.holdSensitivity = 0;
    if (!_busy) return;
    _busy = false;
    _changed();
    await _goBack();
  }

  Future<void> _apply() async {
    final t = _therapy, ble = _ble;
    if (t == null || ble == null || !connected || !ble.modeKnown) return;
    if (_before == null) {
      _before = ble.currentMode;
      await (await SharedPreferences.getInstance()).setString(_beforeKey, _before!.name);
    }
    if (!_busy) return;
    await _stream(_fineOn && _followers.any((f) => f is FineFollower));
    if (t.calmActive) await t.stopSession(); // (a calming session under way gives way)
    if (_guiding && _light != GlassesLights.guide) {
      _guiding = false;
      await ble.send('C,0');
    }
    Future<void> mode(BreathingMode m) async {
      if (ble.currentMode != m) await ble.setMode(m);
    }

    switch (_light) {
      case GlassesLights.breath:
        await _wake(ble);
        await mode(BreathingMode.open);
      case GlassesLights.heart:
        await _wake(ble);
        await mode(BreathingMode.heart);
      case GlassesLights.guide:
        await _wake(ble);
        await mode(BreathingMode.open); // (sensing, and none of their own signals over the guide)
        _guiding = true;
        // the wearer's own slow rate where the glasses know it, else six
        final rate = t.diag?.resonance ?? 0;
        await ble.send('C,G,${((rate >= 3 && rate <= 12 ? rate : 6.0) * 10).round()},$_seconds');
      case GlassesLights.dark:
        await mode(BreathingMode.open);
        // dark by the glasses' own timer, sensing on; a pause the person set
        // themselves is left alone
        if (!_quieted && !t.paused) {
          _quieted = true;
          await ble.send('S,P,$_minutes');
        }
    }
  }

  @visibleForTesting
  bool get therapyPaused => _therapy?.paused ?? false;

  Future<void> _wake(BleService ble) async {
    if (!_quieted) return;
    _quieted = false;
    await ble.send('S,P,0');
  }

  Future<void> _goBack() async {
    final ble = _ble;
    // (not here now: when they next connect)
    if (ble == null || !connected || !ble.modeKnown) {
      _quieted = _guiding = false;
      return;
    }
    if (_guiding) {
      _guiding = false;
      await ble.send('C,0');
    }
    await _stream(false);
    await _wake(ble);
    final p = await SharedPreferences.getInstance();
    final kept = _before?.name ?? p.getString(_beforeKey);
    _before = null;
    await p.remove(_beforeKey);
    for (final m in BreathingMode.values) {
      if (m.name == kept && ble.currentMode != m) await ble.setMode(m);
    }
  }

  // The glasses have (re)connected and said what mode they're in: carry on
  // with the activity, or put back what an unfinished one left.
  bool _wasReady = false;
  void _readyChanged() {
    final ready = connected && (_ble?.modeKnown ?? false);
    if (ready == _wasReady) return;
    _wasReady = ready;
    if (!ready) return;
    if (_busy) {
      _quieted = _guiding = false;
      _apply();
    } else {
      SharedPreferences.getInstance().then((p) {
        if (!_busy && p.getString(_beforeKey) != null) _goBack();
      });
    }
  }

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
    final ble = _ble, t = _therapy;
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
