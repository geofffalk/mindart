import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../breathsense/host.dart';
import '../breathsense/models/minute.dart';
import '../breathsense/models/settings.dart' show BreathingMode;
import '../breathsense/services/ble_service.dart';
import '../breathsense/services/profiles.dart';
import '../breathsense/services/record_db.dart';
import '../breathsense/services/therapy_service.dart';
import '../glasses/breath_follower.dart';
import '../glasses/glasses.dart';

/// The glasses for this build (Inner Lands). With
/// --dart-define=GLASSES_SIM=true, a stand-in answers instead of the real
/// ones (the emulator has no Bluetooth).
const _pretend = bool.fromEnvironment('GLASSES_SIM');

///
/// All code that uses Bluetooth is here and in lib/breathsense/: Inner
/// Beasties is built without either (tool/kids_build).
Future<Glasses> startGlasses() async {
  final g = BreathSenseGlasses();
  await g._load();
  return g;
}

/// BreathSense, living in Inner Lands. Nothing touches Bluetooth (or asks to
/// use it) until the person turns the glasses on in Settings.
class BreathSenseGlasses extends Glasses {
  static const _key = 'glasses_enabled';
  BleService? _ble;
  TherapyService? _therapy;
  bool _enabled = false;

  @override
  bool get enabled => _enabled;

  Future<void> _load() async {
    _enabled = (await SharedPreferences.getInstance()).getBool(_key) ?? false;
    if (_enabled) await _start();
  }

  Future<void> _start() async {
    if (_ble != null) return;
    await Profiles.instance.load();
    final ble = _pretend ? BleService.pretend() : BleService();
    _ble = ble;
    _therapy = TherapyService(ble);
    ble.addListener(_changed);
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
    final now = (connected, status, heartSensed, breathSensed);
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
  @override
  int get bpm => _ble?.liveBpm ?? 0;

  final _followers = <BreathFollower>{};
  @override
  VoidCallback follow(BreathFollower follower) {
    _followers.add(follower);
    return () => _followers.remove(follower);
  }

  void _line(String line) {
    if (_followers.isEmpty || !line.startsWith('B,')) return;
    final p = line.split(',');
    if (p.length < 4) return;
    final phase = int.tryParse(p[2]), flow = double.tryParse(p[3]);
    if (phase == null || flow == null) return;
    for (final f in _followers) {
      f.line(phase: phase, flow: flow, unworn: p.length > 12 && p[12] == '1');
    }
  }

  @override
  List<(DateTime, int)> get beats => [for (final b in _ble?.beats ?? const <BeatEvent>[]) (b.at, b.ibiMs)];

  // ---- a meditation: the glasses' own signals wait, the sensing doesn't
  bool _quieted = false;
  bool _guiding = false;
  int _minutes = 0;
  BreathingMode? _modeBefore;

  @override
  Future<void> beginMeditation(int minutes) async {
    final t = _therapy, ble = _ble;
    if (t == null || ble == null || !connected) return;
    _minutes = minutes.clamp(1, 120);
    if (t.sessionActive) await t.stopSession();
    // sensing itself was off: on again (put back at the end)
    if (ble.currentMode == BreathingMode.off) {
      _modeBefore = BreathingMode.off;
      await ble.setMode(BreathingMode.nudge);
    }
    await _quiet(t, ble);
  }

  /// Dark, with the glasses' own timer: if the phone goes, they come back by
  /// themselves. A pause the person set is theirs, and left alone.
  Future<void> _quiet(TherapyService t, BleService ble) async {
    if (_quieted || t.paused) return;
    _quieted = true;
    await ble.send('S,P,$_minutes');
  }

  @override
  Future<void> lights(GlassesLights mode, {int seconds = 60}) async {
    final t = _therapy, ble = _ble;
    if (t == null || ble == null || !connected || (t.paused && !_quieted)) return;
    if (_guiding && mode != GlassesLights.guide) {
      _guiding = false;
      await ble.send('C,0');
    }
    switch (mode) {
      case GlassesLights.dark:
        if (_modeBefore != null && ble.currentMode != _modeBefore && _modeBefore != BreathingMode.off) {
          await ble.setMode(_modeBefore!);
        }
        await _quiet(t, ble);
      case GlassesLights.heart:
        _modeBefore ??= ble.currentMode;
        await ble.setMode(BreathingMode.heart);
        await _wake(ble);
      case GlassesLights.guide:
        await _wake(ble);
        _guiding = true;
        // the wearer's own slow rate where the glasses know it, else six
        final rate = t.diag?.resonance ?? 0;
        await ble.send('C,G,${((rate >= 3 && rate <= 12 ? rate : 6.0) * 10).round()},$seconds');
    }
  }

  Future<void> _wake(BleService ble) async {
    if (!_quieted) return;
    _quieted = false;
    await ble.send('S,P,0');
  }

  @override
  Future<void> endMeditation() async {
    final ble = _ble;
    final before = _modeBefore;
    _modeBefore = null;
    if (ble == null || !connected) {
      _quieted = _guiding = false;
      return;
    }
    if (_guiding) {
      _guiding = false;
      await ble.send('C,0');
    }
    if (before != null && ble.currentMode != before) await ble.setMode(before);
    await _wake(ble);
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
    return MultiProvider(providers: [
      ChangeNotifierProvider.value(value: Profiles.instance),
      ChangeNotifierProvider.value(value: ble),
      ChangeNotifierProvider.value(value: t),
    ], child: const BreathSenseHost());
  }
}
