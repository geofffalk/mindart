import 'dart:async';

import 'package:flutter/foundation.dart';

import '../models/minute.dart';
import 'ble_service.dart';
import 'bell.dart';
import 'longitudinal.dart';
import 'profiles.dart';
import 'record_db.dart';
import 'report_store.dart';

/// A stress episode waiting for the wearer's "how did you feel?" (THERAPY_PROPOSAL.md 4.3)
class PendingCheckin {
  final DateTime at;
  const PendingCheckin(this.at);
}

/// The app's side of the therapy upgrade (THERAPY_PROPOSAL.md 2-5): keeps the glasses' clock set, pulls and stores the
/// minute log, tracks the diagnosis, pause, still checks, calm sessions and coach events, and queues check-ins.
/// Check-ins appear while the app is open (in the foreground, or on the next open from the synced log): background
/// Bluetooth isn't reliable enough in Flutter, especially on iOS, to notify from the pocket.
class TherapyService extends ChangeNotifier {
  final BleService ble;
  TherapyService(this.ble) {
    ble.lineListeners.add(_onLine);
    ble.connectListeners.add(_onConnected);
    Profiles.instance.addListener(_onProfile);
    _profileId = Profiles.instance.active.id;
    _loadState();
  }

  String? _profileId;
  bool glassesUserKnown = false;   // The glasses confirmed they're on this profile (U reply)
  int _pullFrom = 0;
  bool _countRetried = false;

  /// Another profile became active: its own record, state, and (if connected) the glasses switch wearer
  Future<void> _onProfile() async {
    final id = Profiles.instance.active.id;
    if (id == _profileId) return;
    _profileId = id;
    diag = null;
    lastStill = null;
    lastCalm = null;
    checkins.clear();
    pauseLeftS = 0;
    _pausePeriodId = _markedPeriodId = null;
    markedSince = null;
    markedName = null;
    offerRestore = false;
    glassesUserKnown = false;
    Longitudinal.invalidate();
    await _loadState();
    if (connected) await _sendUser();
    notifyListeners();
  }

  /// The glasses know somebody else and this phone is new to them: is it the same person? (id, name)
  (String, String)? askWearer;

  /// "Yes, that's me": their calibration stays, and their minutes come over
  Future<void> wearerIsMe() async {
    final w = askWearer;
    if (w == null) return;
    askWearer = null;
    await Profiles.instance.adopt(w.$1, w.$2);
    await _onProfile();
    await ble.send('Q');   // Their log (Y,I) now
  }

  /// "I'm new": a new person on the glasses, learning from the start
  Future<void> wearerIsNew() async {
    askWearer = null;
    await Profiles.instance.confirm();
    if (connected) await _sendUser();
    notifyListeners();
  }

  Future<void> _sendUser() async {
    if (!Profiles.instance.confirmed) return;   // (settled first: see _onUser)
    final p = Profiles.instance.active;
    final name = p.name.replaceAll(RegExp(r'[^A-Za-z0-9 _.-]'), '').trim();
    await ble.send('U,${p.id},${name.length > 15 ? name.substring(0, 15) : name}');
  }

  // ---------------------------------------------------------------- state
  DiagInfo? diag;
  int pauseLeftS = 0; // 0 not paused, -1 until resumed, else seconds left (from the glasses' V line)
  DateTime? _pauseSeenAt;
  bool stillRunning = false;
  DateTime? stillStarted;
  int stillKind = 1;          // 1: 60 s still check; 2: the 10-minute calibration sit
  int? stillLeftS;            // From the glasses' G,P progress lines
  DateTime? _stillLeftAt;
  DateTime? calibratedAt;     // When this profile was first seen calibrated (for "settling: day N of 7")
  StillResult? lastStill;
  bool calmActive = false;
  bool guideActive = false;
  DateTime? sessionStartedAt;  // For the session view's countdown
  int sessionTotalS = 0;

  /// A guided session runs (a calming session, or a resonance-test step): the main screen shows the session view
  bool get sessionActive => calmActive || guideActive;

  /// Seconds left in the running session (0 when none or unknown)
  int get sessionLeftS {
    if (!sessionActive || sessionStartedAt == null || sessionTotalS <= 0) return 0;
    final left = sessionTotalS - DateTime.now().difference(sessionStartedAt!).inSeconds;
    return left > 0 ? left : 0;
  }

  // ---------------------------------------------------------------- Calming session: graded within the session
  // (user, 23 Nov 2026): every session starts at level 1; three 1-minute periods; the glasses move up a level after a
  // period followed well without running out of breath (C,L), and report the level with each step (C,H)
  static const sessionLevels = 3;
  static const levelSigh = <List<int>>[[3, 1, 6], [4, 1, 8], [4, 1, 10]];   // Seconds in, top up, out (config.h)
  static const levelBox = <int>[4, 5, 6];   // Box breathing: seconds per side (config.h CALM_BOX_LEVEL_S)
  bool sessionBox = false;           // This session is box breathing (else cyclic sighing)
  bool _belled = false;              // The app already rang the start bell for the session it started
  bool lastChoiceBox = false;        // The chooser highlights the last choice
  static const calmSessionS = 180;   // About: periods end at the first sigh boundary after each minute
  int sessionLevel = 1, sessionPeriod = 1;
  DateTime? levelUpAt;               // For the dialog's "Level up" moment
  final List<PeriodResult> periodResults = [];
  bool showSummary = false;          // After a session: how far it got
  int summaryLevel = 1;

  void dismissSummary() {
    showSummary = false;
    notifyListeners();
  }

  /// The session's current step from the glasses (C,H): 0 inhale, 1 top up, 2 exhale; -1 not known yet
  int sessionStep = -1;
  double sessionStepLenS = 0;
  DateTime? sessionStepAt;

  /// Seconds left in the current step
  double get sessionStepLeftS {
    if (sessionStepAt == null) return 0;
    final left = sessionStepLenS - DateTime.now().difference(sessionStepAt!).inMilliseconds / 1000;
    return left > 0 ? left : 0;
  }
  CalmResult? lastCalm;
  final List<PendingCheckin> checkins = [];
  bool syncing = false;
  int syncedRows = 0;
  int? _pausePeriodId;
  int? _markedPeriodId;
  DateTime? markedSince;
  String? markedName;

  bool get paused => pauseLeftS != 0;

  /// The nose sensor is too warm to read breath (the glasses' F line); breath features are off meanwhile
  bool tooWarm = false;
  double beadC = 0;

  /// Not calibrated yet: the glasses' D line says so, or (before it arrives) this profile was never seen calibrated
  bool get calibrating => diag == null ? calibratedAt == null : !diag!.done;
  bool get connected => ble.isConnected;

  /// Seconds of pause left now (counting down between V lines)
  int get pauseLeftNow {
    if (pauseLeftS <= 0 || _pauseSeenAt == null) return pauseLeftS;
    final left = pauseLeftS - DateTime.now().difference(_pauseSeenAt!).inSeconds;
    return left > 0 ? left : 1;
  }

  final List<MinuteRow> _pending = [];
  String? _dev;          // This connection's log: "<chip id>.<epoch>" (set by Y,I)
  (int, int)? _pendingTime;   // A T reply that came before Y,I: (boot, base)
  bool offerRestore = false;  // New glasses with a fresh diagnosis, and the phone has the old one's baselines
  String? _lastDLine;
  Timer? _tick;
  bool _disposed = false;

  @override
  void notifyListeners() {
    if (!_disposed) super.notifyListeners();
  }

  Future<void> _loadState() async {
    lastChoiceBox = await RecordDb.get('last_calm') == 'box';
    final c = await RecordDb.get('calibrated_at');
    calibratedAt = c == null || c.isEmpty ? null : DateTime.tryParse(c);
    final p = await RecordDb.get('pause_period');
    _pausePeriodId = p == null ? null : int.tryParse(p);
    final m = await RecordDb.get('marked_period');
    if (m != null) {
      final parts = m.split('|');
      _markedPeriodId = int.tryParse(parts[0]);
      markedSince = parts.length > 1 ? DateTime.tryParse(parts[1]) : null;
      markedName = parts.length > 2 ? parts[2] : null;
    }
    await RecordDb.prune();
    _tick ??= Timer.periodic(const Duration(seconds: 1), (_) {
      if (paused || stillRunning || sessionActive) notifyListeners();
    });
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _tick?.cancel();
    Profiles.instance.removeListener(_onProfile);
    super.dispose();
  }

  // ---------------------------------------------------------------- connection
  Future<void> _onConnected() async {
    _dev = null;
    _countRetried = false;
    glassesUserKnown = false;
    await _sendUser();   // First: who is wearing them (their calibration, their minutes)
    final now = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    await ble.send('S,T,$now');
  }

  void _onLine(String line) {
    final c = line.isEmpty ? '' : line[0];
    switch (c) {
      case 'Y':
        _onLog(line);
        break;
      case 'D':
        final d = DiagInfo.parse(line);
        if (d != null) {
          _lastDLine = line;
          _checkRestore(d);
          if (d.done && calibratedAt == null) {
            calibratedAt = DateTime.now();
            RecordDb.put('calibrated_at', calibratedAt!.toIso8601String());
          }
          diag = d;
          notifyListeners();
        }
        break;
      case 'T':
        _onTime(line);
        break;
      case 'V':
        _onLevels(line);
        break;
      case 'G':
        _onStill(line);
        break;
      case 'C':
        _onCoach(line);
        break;
      case 'U':
        _onUser(line);
        break;
      case 'F':   // F,{too warm 0/1},{bead C x10}: too warm to read breath (near a heater, hot air)
        final p = line.split(',');
        if (p.length >= 3) {
          final warm = p[1].trim() == '1';
          beadC = (int.tryParse(p[2].trim()) ?? 0) / 10;
          if (warm != tooWarm) {
            tooWarm = warm;
            notifyListeners();
          }
        }
        break;
    }
  }

  /// U,{slot},{user id},{name},{fresh}: the glasses' wearer. fresh: a new slot, no calibration yet: offer to carry
  /// this person's last baselines over (from another pair of glasses, or before their slot was reused)
  Future<void> _onUser(String line) async {
    final p = line.split(',');
    if (p.length < 5) return;
    final theirs = p[2].trim().toUpperCase();
    if (!Profiles.instance.confirmed && theirs != Profiles.instance.active.id) {
      if (int.tryParse(theirs, radix: 16) == 0) {
        await wearerIsNew();   // Nobody's yet
      } else {
        askWearer = (theirs, p[3].trim());
        notifyListeners();
      }
      return;
    }
    if (theirs != Profiles.instance.active.id) {
      glassesUserKnown = false;   // Another wearer (an older app connected before): ours is sent again on connect
      notifyListeners();
      return;
    }
    glassesUserKnown = true;
    if (p[4].trim() == '1' && await RecordDb.get('last_done_d') != null) offerRestore = true;
    notifyListeners();
  }

  Future<void> _onTime(String line) async {
    final p = line.split(',');
    if (p.length < 3) return;
    final boot = int.tryParse(p[1]), up = int.tryParse(p[2]);
    if (boot == null || up == null) return;
    final base = DateTime.now().millisecondsSinceEpoch ~/ 1000 - up;
    if (_dev == null) {
      _pendingTime = (boot, base);   // Placed once Y,I says which log this is
    } else {
      await RecordDb.setBootBase(_dev!, boot, base);
    }
  }

  Future<void> _onLog(String line) async {
    if (line.startsWith('Y,I,')) {   // Y,I,{first},{next},{log id}: pull what we don't have yet
      final p = line.split(',');
      final first = int.tryParse(p[2]) ?? 0, next = int.tryParse(p[3]) ?? 0;
      final chip = p.length > 4 ? p[4].trim() : 'glasses';
      // A log that restarted (new board, or flash cleared) counts from 0 again: a new epoch, so nothing is overwritten
      var epoch = int.tryParse(await RecordDb.get('log_epoch_$chip') ?? '') ?? 0;
      if (next < await RecordDb.lastSeq('$chip.$epoch')) {
        epoch++;
        await RecordDb.put('log_epoch_$chip', '$epoch');
      }
      final dev = '$chip.$epoch';
      await RecordDb.put('last_dev', dev);
      _dev = dev;
      if (_pendingTime != null) {
        await RecordDb.setBootBase(dev, _pendingTime!.$1, _pendingTime!.$2);
        _pendingTime = null;
      }
      final last = await RecordDb.lastSeq(dev);
      final from = last + 1 < first ? first : last + 1;
      if (from < next) {
        syncing = true;
        syncedRows = 0;
        _pullFrom = from;
        notifyListeners();
        await ble.send('Y,$from,${Profiles.instance.active.id}');   // Only this person's minutes
      } else {
        await _flush();
      }
      return;
    }
    if (line.startsWith('Y,E,')) {
      await _flush();
      // Y,E,{next},{sent}: fewer received than sent means lines were lost: pull the same range once more
      final p = line.split(',');
      final sent = p.length > 3 ? int.tryParse(p[3]) : null;
      if (sent != null && syncedRows < sent && !_countRetried) {
        _countRetried = true;
        syncedRows = 0;
        await ble.send('Y,$_pullFrom,${Profiles.instance.active.id}');
        return;
      }
      syncing = false;
      notifyListeners();
      await _checkinsFromLog();
      return;
    }
    final r = MinuteRow.parse(line);
    if (r == null) return;
    _pending.add(r);
    syncedRows++;
    if (!syncing || _pending.length >= 200) await _flush();
  }

  Future<void> _flush() async {
    if (_pending.isEmpty || _dev == null) return;   // Rows wait until Y,I says which log they belong to
    final rows = List.of(_pending);
    _pending.clear();
    await RecordDb.addMinutes(_dev!, rows);
    if (rows.length == 1 && !syncing) await _saveD();
    Longitudinal.invalidate();
    notifyListeners();
  }

  void _onLevels(String line) {
    final p = line.split(',');
    if (p.length < 4) return;   // Firmware before 22 Nov 2026: no pause field
    final left = int.tryParse(p[3].trim());
    if (left == null) return;
    pauseLeftS = left;
    _pauseSeenAt = DateTime.now();
    if (!paused && _pausePeriodId != null) _endPausePeriod();   // Also after an app restart while paused
    notifyListeners();
  }

  /// Seconds left in the running check (the glasses' count, ticking down between its reports)
  int get stillLeftNow {
    if (!stillRunning) return 0;
    if (stillLeftS != null && _stillLeftAt != null) {
      return (stillLeftS! - DateTime.now().difference(_stillLeftAt!).inSeconds).clamp(0, 600);
    }
    final len = stillKind == 2 ? 600 : 60;
    return stillStarted == null ? len : (len - DateTime.now().difference(stillStarted!).inSeconds).clamp(0, len);
  }

  Future<void> _onStill(String line) async {
    final p = line.split(',');
    if (p.length >= 4 && p[1] == 'P') {   // G,P,{kind},{seconds left}
      stillRunning = true;
      stillKind = int.tryParse(p[2]) ?? stillKind;
      stillLeftS = int.tryParse(p[3]);
      _stillLeftAt = DateTime.now();
      notifyListeners();
      return;
    }
    if (p.length < 5) return;
    if (p.length > 5) stillKind = int.tryParse(p[5]) ?? stillKind;
    stillLeftS = null;
    final res = int.tryParse(p[1]) ?? 0;
    final rmssd = double.tryParse(p[2]) ?? 0, hr = double.tryParse(p[3]) ?? 0, br = (double.tryParse(p[4]) ?? 0) / 10;
    lastStill = StillResult(res, rmssd, hr, br, DateTime.now(), kind: stillKind);
    stillRunning = false;
    if (res != 4) await RecordDb.addStill(res, rmssd, hr, br);
    notifyListeners();
  }

  Future<void> _onCoach(String line) async {
    final p = line.split(',');
    if (p.length < 7) return;
    final type = p[1];
    final v = [for (var i = 2; i < 7; i++) int.tryParse(p[i]) ?? 0];
    if (type != 'H') await RecordDb.addEvent(type, v);
    switch (type) {
      case 'S':
        calmActive = v[0] == 0;
        guideActive = v[0] == 1;
        if (calmActive) {   // Also when the glasses start one by themselves (a stress offer)
          if (!_belled) Bell.ring();   // Started by the glasses: the bell now
          _belled = false;
          sessionBox = v[3] == 1;
          periodResults.clear();
          showSummary = false;
          sessionStartedAt ??= DateTime.now();
          if (sessionTotalS <= 0) sessionTotalS = calmSessionS;
        }
        break;
      case 'H':   // A new step: keeps the session dialog in step with the lights; c = level, d = period
        sessionStep = v[0];
        sessionStepLenS = v[1] / 1000;
        sessionStepAt = DateTime.now();
        if (v[2] > 0) {
          if (v[2] > sessionLevel) levelUpAt = DateTime.now();
          sessionLevel = v[2];
        }
        if (v[3] > 0) sessionPeriod = v[3];
        notifyListeners();
        return;   // Not stored: several a minute
      case 'L':   // A period ended: {period},{level it was at},{follow %},{sustain %},{1 passed 0 not 2 no data}
        periodResults.add(PeriodResult(v[0], v[1], v[2], v[3], v[4]));
        break;
      case 'E':
        if (calmActive) {
          _calmEnded();
          Bell.ring();   // The end of the session
        }
        calmActive = guideActive = false;
        sessionStartedAt = null;
        sessionTotalS = 0;
        sessionStep = -1;
        lastCalm = CalmResult(v[0], v[1], v[2], v[3], v[4], DateTime.now());
        break;
      case 'N':
        await _queueCheckin(DateTime.now());
        break;
    }
    notifyListeners();
  }

  // ---------------------------------------------------------------- check-ins (max 3 a day; 6 in the first two weeks)
  Future<int> _checkinLimit() async {
    final first = await RecordDb.firstDay();
    if (first == null || DateTime.now().difference(first).inDays < 14) return 6;
    return 3;
  }

  Future<void> _queueCheckin(DateTime at) async {
    final today = await RecordDb.checkinsOn(DateTime.now());
    if (today + checkins.length >= await _checkinLimit()) return;
    if (checkins.any((c) => (c.at.difference(at).inMinutes).abs() < 20)) return;
    checkins.add(PendingCheckin(at));
    notifyListeners();
  }

  /// Episodes found in the synced log since the last look (the phone wasn't there), from the last 24 h
  Future<void> _checkinsFromLog() async {
    final seen = int.tryParse(await RecordDb.get('checkin_scan') ?? '') ?? 0;
    final now = DateTime.now();
    final from = DateTime.fromMillisecondsSinceEpoch(seen * 1000);
    final since = from.isAfter(now.subtract(const Duration(hours: 24))) ? from : now.subtract(const Duration(hours: 24));
    final rows = await RecordDb.minutes(since, now);
    MinuteRow? prev;
    for (final m in rows) {
      if (m.has(MinuteRow.episode) && (prev == null || !prev.has(MinuteRow.episode) || m.unix - prev.unix > 180)) {
        await _queueCheckin(m.time!);
      }
      prev = m;
    }
    await RecordDb.put('checkin_scan', '${now.millisecondsSinceEpoch ~/ 1000}');
  }

  Future<void> answerCheckin(PendingCheckin c, String answer) async {
    checkins.remove(c);
    await RecordDb.addCheckin(c.at.millisecondsSinceEpoch ~/ 1000, answer);
    notifyListeners();
  }

  void dismissCheckin(PendingCheckin c) {
    checkins.remove(c);
    notifyListeners();
  }

  // ---------------------------------------------------------------- commands
  /// Pause the LEDs (sensing and recording go on). minutes: 30, 60, 120, or null = until resumed
  Future<void> pause(int? minutes) async {
    await ble.send('S,P,${minutes ?? 255}');
    pauseLeftS = minutes == null ? -1 : minutes * 60;
    _pauseSeenAt = DateTime.now();
    if (_pausePeriodId == null) {
      _pausePeriodId = await RecordDb.addPeriod('Paused', DateTime.now(), null);
      await RecordDb.put('pause_period', '$_pausePeriodId');
    }
    notifyListeners();
  }

  Future<void> resume() async {
    await ble.send('S,P,0');
    pauseLeftS = 0;
    await _endPausePeriod();
    notifyListeners();
  }

  Future<void> _endPausePeriod() async {
    if (_pausePeriodId == null) return;
    await RecordDb.endPeriod(_pausePeriodId!, DateTime.now());
    _pausePeriodId = null;
    await RecordDb.put('pause_period', '');
  }

  /// box: box breathing (C,2); else cyclic sighing (C,1)
  Future<void> startCalm({bool box = false}) async {
    sessionBox = box;
    lastChoiceBox = box;
    await RecordDb.put('last_calm', box ? 'box' : 'sigh');
    calmActive = true;
    showSummary = false;
    sessionLevel = 1;
    sessionPeriod = 1;
    levelUpAt = null;
    periodResults.clear();
    sessionStartedAt = DateTime.now();
    sessionTotalS = calmSessionS;
    sessionStep = -1;
    notifyListeners();
    _belled = true;
    Bell.ring();   // The start of the session
    await ble.send(box ? 'C,2' : 'C,1');
  }

  /// The session ended (time up or STOP): show how far it got
  void _calmEnded() {
    summaryLevel = periodResults.isEmpty ? sessionLevel : periodResults.map((r) => r.level).reduce((a, b) => a > b ? a : b);
    // Passing the last period counts as mastering that level
    showSummary = true;
  }

  /// Stop the session now: the view closes at once (the glasses confirm with their E line)
  Future<void> stopSession() async {
    if (calmActive) {
      _calmEnded();
      Bell.ring();
    }
    calmActive = guideActive = false;
    sessionStep = -1;
    sessionStartedAt = null;
    sessionTotalS = 0;
    notifyListeners();
    await ble.send('C,0');
  }

  /// A fixed-rate guide (the resonance test's steps)
  Future<void> runGuide(double rate, int seconds) async {
    guideActive = true;
    sessionStartedAt = DateTime.now();
    sessionTotalS = seconds;
    notifyListeners();
    await ble.send('C,G,${(rate * 10).round()},$seconds');
  }

  Future<void> setResonance(double rate) async => ble.send('S,R,${(rate * 10).round()}');

  Future<void> startStillCheck() async {
    stillRunning = true;
    stillKind = 1;
    stillLeftS = null;
    stillStarted = DateTime.now();
    lastStill = null;
    notifyListeners();
    await ble.send('G,1');
  }

  /// The 10-minute calibration sit: starting baselines, then coaching on
  Future<void> startCalibrationSit() async {
    stillRunning = true;
    stillKind = 2;
    stillLeftS = null;
    stillStarted = DateTime.now();
    lastStill = null;
    notifyListeners();
    await ble.send('G,2');
  }

  Future<void> cancelStillCheck() async {
    stillRunning = false;
    notifyListeners();
    await ble.send('G,0');
  }

  Future<void> restartDiagnosis() async {
    calibratedAt = null;
    await RecordDb.put('calibrated_at', '');
    await ble.send('S,D,0');
    Longitudinal.invalidate();
  }

  Future<void> finishDiagnosis() async => ble.send('S,D,1');

  // ---------------------------------------------------------------- marked periods (replace the session reports)
  bool get marking => _markedPeriodId != null;

  Future<void> startMarking(String name) async {
    if (marking) return;
    final now = DateTime.now();
    _markedPeriodId = await RecordDb.addPeriod(name, now, null);
    markedSince = now;
    markedName = name;
    await RecordDb.put('marked_period', '$_markedPeriodId|${now.toIso8601String()}|$name');
    ble.restartRecorder();
    notifyListeners();
  }

  /// End the marked period; its detailed live report is saved with it (when there was enough data)
  Future<void> stopMarking() async {
    if (!marking) return;
    final snap = ble.sessionSnapshot();
    String? reportId;
    if (snap != null && ble.hasSessionData) {
      await ReportStore.save(snap);
      reportId = snap.id;
    }
    await RecordDb.endPeriod(_markedPeriodId!, DateTime.now(), reportId: reportId);
    _markedPeriodId = null;
    markedSince = null;
    markedName = null;
    await RecordDb.put('marked_period', '');
    ble.restartRecorder();
    notifyListeners();
  }

  /// One-off: the saved session reports become marked periods (decided 22 Nov 2026)
  static Future<void> importOldReports() async {
    if (await RecordDb.get('reports_imported') == '1') return;
    final have = (await RecordDb.periods()).map((p) => p.reportId).toSet();
    for (final r in await ReportStore.all()) {
      if (have.contains(r.id)) continue;
      await RecordDb.addPeriod('Session', r.start, r.end, reportId: r.id);
    }
    await RecordDb.put('reports_imported', '1');
  }

  // ---------------------------------------------------------------- carrying baselines to new glasses
  Future<void> _saveD() async {
    if (_lastDLine != null && diag != null && diag!.done) await RecordDb.put('last_done_d', _lastDLine!);
  }

  Future<void> _checkRestore(DiagInfo d) async {
    if (d.done) {
      await RecordDb.put('last_done_d', _lastDLine!);
      offerRestore = false;
      return;
    }
    if (offerRestore && d.wornMin >= 60) {   // Already learning for an hour: too late to offer
      offerRestore = false;
      notifyListeners();
    }
  }

  /// New glasses: send the old glasses' baselines (S,B) so the diagnosis needn't start again
  Future<void> restoreBaselines() async {
    final old = await RecordDb.get('last_done_d');
    final d = old == null ? null : DiagInfo.parse(old);
    if (d == null) return;
    await ble.send('S,B,${d.restBpm.toStringAsFixed(1)},${d.rmssd.toStringAsFixed(1)},${(d.calmRate * 10).round()},'
        '${(d.calmExhale * 10).round()},${(d.ie * 100).round()},${(d.resonance * 10).round()},1');
    offerRestore = false;
    notifyListeners();
  }

  void declineRestore() {
    offerRestore = false;
    notifyListeners();
  }

}

class StillResult {
  final int result; // 1 ok, 2 moved, 3 too few beats, 4 cancelled
  final double rmssd, hr, breathRate;
  final DateTime at;
  final int kind; // 1 still check, 2 calibration sit
  const StillResult(this.result, this.rmssd, this.hr, this.breathRate, this.at, {this.kind = 1});
  bool get ok => result == 1;
  String get message => switch (result) {
        1 => 'Done',
        2 => 'You moved: try again sitting still',
        3 => 'Not enough clean heartbeats: check the sensor touches the skin',
        _ => 'Cancelled',
      };
}

class CalmResult {
  final int outcome; // 0 no clear change, 1 worked, 2 not followed
  final int hrBefore, hrAfter, rmssdBefore, rmssdAfter;
  final DateTime at;
  const CalmResult(this.outcome, this.hrBefore, this.hrAfter, this.rmssdBefore, this.rmssdAfter, this.at);
}

/// One minute of a calming session, as judged by the glasses
class PeriodResult {
  final int period, level, follow, sustain, verdict; // verdict: 1 passed, 0 not yet, 2 no breath data
  const PeriodResult(this.period, this.level, this.follow, this.sustain, this.verdict);
}
