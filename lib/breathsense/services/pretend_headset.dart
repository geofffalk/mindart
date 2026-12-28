import 'dart:async';
import 'dart:math' as math;

/// A stand-in for the glasses, line for line (the emulator has no Bluetooth: --dart-define=GLASSES_SIM=true). It
/// breathes, beats, answers the app's commands and holds a day of minutes, so everything above the radio is the real
/// code. Never in a store build.
class PretendHeadset {
  final void Function(String line) out;
  PretendHeadset(this.out);

  final _clock = Stopwatch()..start();
  Timer? _fast, _second;
  final _rnd = math.Random(4);
  String _mode = 'N';
  int _pauseUntil = 0; // s; 0 none, -1 until resumed
  double _breathAt = 0, _in = 2.6, _outFor = 3.4;
  double _nextBeat = 0, _lastBeat = 0;
  int _beats = 0, _n = 0;
  int _phase = 1;
  double _cycleFrom = 0;
  String _user = '1A2B3C4D', _name = 'Sam';
  double get _t => _clock.elapsedMilliseconds / 1000;

  void start() {
    _fast = Timer.periodic(const Duration(milliseconds: 40), (_) => _tick());
    _second = Timer.periodic(const Duration(seconds: 1), (_) => _slow());
  }

  void stop() {
    _fast?.cancel();
    _second?.cancel();
  }

  void _tick() {
    final t = _t, ms = _clock.elapsedMilliseconds;
    if (_mode == 'O') return;
    // breath: uneven, as people's are
    var u = t - _cycleFrom;
    if (u > _in + _outFor) {
      _cycleFrom = t;
      u = 0;
      _in = 2.3 + _rnd.nextDouble() * 1.5;
      _outFor = 3.0 + _rnd.nextDouble() * 2.6;
    }
    _phase = u < _in ? 1 : 2;
    final edge = math.min(1.0, math.min(u < _in ? u : u - _in, (u < _in ? _in : _in + _outFor) - u) / 0.35);
    final flow = (_phase == 1 ? 1 : -1) * edge * (0.95 + 0.05 * math.sin(t * 9));
    _breathAt = _phase == 1 ? u / _in : 1 - (u - _in) / _outFor;
    if (++_n % 3 == 0) {
      out('B,$ms,$_phase,${flow.toStringAsFixed(3)},${_outFor > 4.4 ? 2 : 1},-1,${_outFor.toStringAsFixed(2)},'
          '${_in.toStringAsFixed(2)},${(_in + _outFor).toStringAsFixed(2)},82,0.80,55,0,0.8');
    }
    // heart: faster on the in-breath, slower on the out
    if (t >= _nextBeat) {
      final ibi = 60 / (66 + 7 * _breathAt + _rnd.nextDouble() * 1.5);
      if (_lastBeat > 0) out('E,$ms,${((t - _lastBeat) * 1000).round()}');
      _lastBeat = t;
      _nextBeat = t + ibi;
      _beats++;
    }
    final b = t - _lastBeat;
    final wave = math.exp(-math.pow((b - 0.12) / 0.07, 2)) + 0.35 * math.exp(-math.pow((b - 0.36) / 0.08, 2)) - 0.25;
    out('H,$ms,${wave.toStringAsFixed(3)},${68 + (_breathAt * 4).round()},1,$_beats,24,48');
  }

  int get _pauseLeft => _pauseUntil <= 0 ? _pauseUntil : math.max(0, _pauseUntil - _t.round());

  void _slow() {
    if (_mode != 'O') out('K,24,20,30,1,1,0,69,48,${(600 / (_in + _outFor)).round()},58,97');
    if (_t.round() % 10 == 0) {
      out('P,3920,74,0');
      out('F,0,322');
      out('Z,1480,${_t.round()},12');
      out('N,0.4,0.800,0.700,0.0,0,0.82,1.350,0.480,1,0,0');
    }
    if (_pauseUntil > 0 && _pauseLeft == 0) {
      _pauseUntil = 0;
      _levels();
    }
  }

  void _levels() => out('V,6.0,2,$_pauseLeft');

  /// A line from the app.
  void receive(String line) {
    final p = line.trim().split(',');
    switch (p[0]) {
      case 'Q':
        out('R,2.00,3.50,5.00,6.50,5,5.0,5.0,5.0,5.0,2,9,1.50,0.10,0.15,6,1,0');
        out('M,$_mode');
        _levels();
        out('D,1,2310,14,96,62.0,46.0,118,46,72,58,9,215,1000');
        out('Y,I,0,840,51C0');
        out('U,0,$_user,$_name,0');
      case 'U':
        final fresh = p[1] != _user;
        _user = p[1];
        if (p.length > 2) _name = p[2];
        out('U,0,$_user,$_name,${fresh ? 1 : 0}');
      case 'M':
        _mode = p[1];
        out('M,$_mode');
      case 'S' when p[1] == 'P':
        final m = int.parse(p[2]);
        _pauseUntil = m == 0 ? 0 : (m >= 255 ? -1 : _t.round() + m * 60);
        _levels();
      case 'S' when p[1] == 'T':
        out('T,12,${_t.round()},51C0');
      case 'C' when p[1] == 'G':
        out('C,S,1,1,${p[2]},0,0');
      case 'C' when p[1] == '0':
        out('C,E,0,70,68,44,46');
      case 'C':
        out('C,S,0,1,0,${p[1] == '2' ? 1 : 0},0');
        out('C,H,0,3000,1,1,0');
      case 'G' when p[1] == '1':
        out('G,P,1,60');
        Timer(const Duration(seconds: 6), () => out('G,1,47.0,63.0,121,1'));
      case 'Y':
        // (only the asker's own minutes, as the glasses do: these are Sam's)
        p.length > 2 && p[2].trim() != '1A2B3C4D' ? out('Y,E,840,0') : _log(int.parse(p[1]));
    }
  }

  /// Today since seven, one line a minute, with two stirred-up stretches and lunch without the glasses.
  void _log(int from) {
    final now = DateTime.now();
    final start = DateTime(now.year, now.month, now.day, now.hour < 8 ? 0 : 7);
    final minutes = math.min(839, now.difference(start).inMinutes);
    var sent = 0;
    for (var i = math.max(0, from); i < minutes; i++) {
      final hour = start.add(Duration(minutes: i));
      final f = minutes <= 0 ? 0.0 : i / minutes;
      if (f > 0.42 && f < 0.5) continue;
      final high = (f > 0.22 && f < 0.28) || (f > 0.7 && f < 0.78);
      final stress = (high ? 72 : 22 + 12 * math.sin(i / 23)).round() + _rnd.nextInt(8);
      out('Y,$i,${hour.millisecondsSinceEpoch ~/ 1000},12,$i,60,${1 | 2 | 4 | (high ? 32 : 0)},${high ? 86 : 66},'
          '${high ? 24 : 46},${high ? 168 : 128},${high ? 21 : 33},62,$stress,$stress,${high ? 28 : 52},4,0,0,0,0,0,97');
      sent++;
    }
    out('Y,E,840,$sent');
  }
}
