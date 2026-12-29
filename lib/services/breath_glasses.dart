import 'dart:async';

import 'package:flutter/material.dart';
import 'package:glasses_kit/breath.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../config/flavor.dart';
import '../glasses/air_of.dart';
import '../glasses/breath_follower.dart';
import '../glasses/fine_follower.dart';
import '../glasses/glasses.dart';

/// The breath from the glasses, and nothing else: the link, fine control, and
/// their mode while an activity is open. It keeps no record of the wearer and
/// has no pages of readings: Inner Beasties, for children, uses just this.
/// Inner Lands' [KitGlasses] (glasses_online.dart) adds those.
///
/// Nothing touches Bluetooth (or asks to use it) until the glasses are turned
/// on.
class BreathGlasses extends Glasses {
  static const _key = 'glasses_enabled';

  /// The link; null while they're turned off.
  @protected
  BleService? ble;
  bool _enabled = false;

  @override
  bool get enabled => _enabled;

  /// The link this build uses.
  @protected
  BleService makeLink() => BleService();

  /// Before the link is made; once it is: hear more from it; and it's about
  /// to go.
  @protected
  Future<void> prepare() async {}
  @protected
  void linked(BleService ble) {}
  @protected
  void unlinking() {}

  /// Whatever else is running on the glasses stops for an activity.
  @protected
  Future<void> giveWay() async {}

  /// The wearer's own slow breaths a minute (0: not known); and whether they
  /// have paused the glasses themselves.
  @protected
  double get ownRate => 0;
  @protected
  bool get pausedByWearer => false;

  /// The room is too warm to read a breath in; the nose sensor is hardly in it.
  @protected
  bool get tooWarm => _warm;
  @protected
  bool get breathFaint => _faintNow;
  bool _warm = false, _faintNow = false;

  Future<void> load() async {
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
    if (ble != null) return;
    await prepare();
    final b = ble = link ?? makeLink();
    linked(b);
    b.addListener(changed);
    b.lineListeners.add(_line);
  }

  @override
  Future<void> setEnabled(bool on) async {
    if (on == _enabled) return;
    _enabled = on;
    await (await SharedPreferences.getInstance()).setBool(_key, on);
    if (on) {
      await _start();
    } else {
      ble?.removeListener(changed);
      unlinking();
      ble?.dispose();
      ble = null;
      _warm = _faintNow = false;
    }
    updatePresence();
    notifyListeners();
  }

  // told only when something the app shows has changed (not at every beat)
  Object? _last;
  @protected
  void changed() {
    _readyChanged();
    final now = (connected, bluetoothOff, status, heartSensed, breathSensed, nosePieceOff, _faint);
    if (now == _last) return;
    _last = now;
    updatePresence();
    notifyListeners();
  }

  @override
  bool get connected => ble?.connectionState == BleConnectionState.connected;
  @override
  String get status => ble?.statusMessage ?? 'Off';
  @override
  bool get bluetoothOff => ble?.isBluetoothOff ?? false;
  @override
  bool get heartSensed => ble?.heartDetected ?? false;
  @override
  bool get breathSensed => (ble?.breathActive ?? false) && !tooWarm;
  bool get _faint => connected && breathFaint;
  @override
  bool get nosePieceOff => _faint && _busy && _light != GlassesLights.heart;
  @override
  bool get nosePieceFaint => _faint;
  @override
  int get bpm => ble?.liveBpm ?? 0;

  final _followers = <BreathFollower>{};
  @override
  VoidCallback follow(BreathFollower follower) {
    if (follower is FineFollower) follower.gain = _gain;
    _followers.add(follower);
    return () => _followers.remove(follower);
  }

  void _line(String line) {
    // F,{too warm},{bead C x10},{hardly in the breath}
    if (line.startsWith('F,')) {
      final p = line.split(',');
      if (p.length < 3) return;
      _warm = p[1].trim() == '1';
      _faintNow = p.length > 3 && p[3].trim() == '1';
      return changed();
    }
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
  Future<void> _stream(bool on) async => on ? await ble?.wantRaw(this) : await ble?.releaseRaw(this);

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
  List<(DateTime, int)> get beats => [for (final b in ble?.beats ?? const <BeatEvent>[]) (b.at, b.ibiMs)];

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
    _fine.topUps = false;
    _minutes = minutes.clamp(1, 120);
    _light = GlassesLights.breath;
    changed();
    await _apply();
  }

  @override
  Future<void> lights(GlassesLights mode, {int seconds = 60}) async {
    if (!_busy) return;
    if (mode == _light && mode != GlassesLights.guide) return;
    _light = mode;
    _seconds = seconds;
    changed();
    await _apply();
  }

  @override
  set holdSensitivity(double v) => _fine.holdSensitivity = v.clamp(0.0, FineBreath.quick);

  @override
  set topUps(bool on) => _fine.topUps = on;

  @override
  Future<void> endActivity() async {
    _fine.holdSensitivity = 0;
    _fine.topUps = false;
    if (!_busy) return;
    _busy = false;
    changed();
    await _goBack();
  }

  Future<void> _apply() async {
    final ble = this.ble;
    if (ble == null || !connected || !ble.modeKnown) return;
    if (_before == null) {
      _before = ble.currentMode;
      await (await SharedPreferences.getInstance()).setString(_beforeKey, _before!.name);
    }
    if (!_busy) return;
    await _stream(_fineOn && _followers.any((f) => f is FineFollower));
    await giveWay();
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
        final rate = ownRate;
        await ble.send('C,G,${((rate >= 3 && rate <= 12 ? rate : 6.0) * 10).round()},$_seconds');
      case GlassesLights.dark:
        await mode(BreathingMode.open);
        // dark by the glasses' own timer, sensing on; a pause the person set
        // themselves is left alone
        if (!_quieted && !pausedByWearer) {
          _quieted = true;
          await ble.send('S,P,$_minutes');
        }
    }
  }

  Future<void> _wake(BleService ble) async {
    if (!_quieted) return;
    _quieted = false;
    await ble.send('S,P,0');
  }

  Future<void> _goBack() async {
    final ble = this.ble;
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
    final ready = connected && (ble?.modeKnown ?? false);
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

  @override
  Future<List<DayMoment>> today() async => const [];
  @override
  Future<List<DateTime>> stirredToday() async => const [];
  @override
  Widget monitor() => const SizedBox.shrink();
}

/// Inner Beasties' glasses: the breath alone.
Future<Glasses> kidsGlasses() async {
  GlassesKit.options = GlassesKitOptions(appName: Flavor.appName);
  final g = BreathGlasses();
  await g.load();
  return g;
}
