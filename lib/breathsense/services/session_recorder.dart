import '../models/scores.dart';
import '../models/session_record.dart';

/// Records the current session in memory: one sample per K line (~1 s), real heartbeats (E) and the nudge's
/// warnings (W). A session runs from the first reading (after the app starts or the last report was saved) until a
/// report is saved (user, 15 Nov 2026). Gaps while disconnected or off simply have no samples.
class SessionRecorder {
  DateTime? _start;
  DateTime? _last;
  final List<Sample> _samples = [];
  int _beats = 0, _holds = 0, _shallow = 0;

  bool get hasData => _samples.length >= 30; // At least half a minute of readings
  DateTime? get start => _start;
  Duration get length => _start == null || _last == null ? Duration.zero : _last!.difference(_start!);

  void addScores(Scores k, {required bool heartOn, required bool breathOn}) {
    final now = DateTime.now();
    _start ??= now;
    _last = now;
    _samples.add(Sample(now.difference(_start!).inMilliseconds / 1000.0, k.bpm, k.hrvMs, k.breathRate, k.stress,
        k.coherence, k.spo2, heartOn, breathOn));
  }

  void addBeat() {
    if (_start != null) _beats++;
  }

  /// W line: reason bit 1 = breath held, bit 2 = shallow breathing
  void addWarning(int reason) {
    if (_start == null) return;
    if (reason & 1 != 0) _holds++;
    if (reason & 2 != 0) _shallow++;
  }

  /// The session so far, as a report (not saved)
  SessionRecord? snapshot() {
    if (_start == null || _samples.isEmpty) return null;
    return SessionRecord.build(
        start: _start!, end: _last!, samples: List.of(_samples), beats: _beats, holdWarnings: _holds,
        shallowWarnings: _shallow);
  }

  /// Start a new session (after a report is saved)
  void restart() {
    _start = null;
    _last = null;
    _samples.clear();
    _beats = _holds = _shallow = 0;
  }
}
