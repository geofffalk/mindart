/// Turns the glasses' breath lines (10 a second) into one smooth breath the
/// meditations can draw every frame. No plug-ins, no widgets: tested against
/// real recordings (test/breath_follower_test.dart).
///
/// [cycle] counts breaths and only ever moves forward: n.0 is the start of
/// an in-breath, n.5 the turn to the out-breath, so [phase] (its fraction)
/// is what BreathFlow draws. The glasses say when each half begins; how fast
/// to move through it comes from the wearer's own last breaths, easing off
/// near the end, so a longer breath than usual slows down and waits there
/// (as a held breath does) and never runs on by itself.
///
/// With no breath sensed it carries on as a gentle timed breath, so a scene
/// never stops; [live] says which it is.
class BreathFollower {
  BreathFollower({this.pacedIn = 4.5, this.pacedOut = 5.5});

  /// The timed breath's halves (seconds).
  final double pacedIn, pacedOut;

  /// No line for this long: not live.
  static const staleSeconds = 2.0;

  /// No change of direction for this long: no breath (the nose piece is off,
  /// or lying on a table). Longer than any comfortable hold.
  static const stuckSeconds = 25.0;

  double _now = 0;
  double _lastLine = -1e9;
  double _lastTurn = -1e9;
  double _halfFrom = 0; // when this half began
  bool _in = true;
  bool _worn = false;
  bool _turnedSinceWorn = false;
  int? _phaseSeen;
  double _inFor = 3, _outFor = 3.5; // the wearer's usual halves
  double _target = 0, _shown = 0;
  double _flow = 0;

  /// The breath's flow now, about -1 (out) to 1 (in).
  double get flow => live ? _flow : (_in ? 1 : -1) * 0.8;

  /// Completed halves as they happen: (in-breath?, seconds, [clock] at its end).
  final List<(bool, double, double)> halves = [];

  /// This follower's clock, in seconds (moved on by [tick]).
  double get clock => _now;

  /// Following the wearer's own breath now.
  bool get live =>
      _worn && _turnedSinceWorn && _now - _lastLine < staleSeconds && _now - _lastTurn < stuckSeconds;

  /// Breaths so far, moving smoothly and only forward.
  double get cycle => _shown;
  double get phase => _shown % 1.0;
  bool get breathingIn => _in;

  /// How full the breath is: 0 empty, 1 full.
  double get fullness {
    final p = phase;
    final k = p < 0.5 ? p * 2 : 2 - p * 2;
    return k * k * (3 - 2 * k);
  }

  /// Seconds of out-breath so far (what moves a scene on).
  double get outSeconds => _outSeconds;
  double _outSeconds = 0;

  /// One B line: [phase] 0 idle, 1 in, 2 out.
  void line({required int phase, required double flow, required bool unworn}) {
    _lastLine = _now;
    _flow = flow.clamp(-1.3, 1.3);
    if (unworn) {
      _worn = false;
      _turnedSinceWorn = false;
      _phaseSeen = null;
      return;
    }
    _worn = true;
    if (phase != 1 && phase != 2) return; // resting between breaths: stay
    final before = _phaseSeen;
    _phaseSeen = phase;
    if (before == null || before == phase) return;
    // a turn: from here on the glasses lead
    final wasLive = live;
    _lastTurn = _now;
    if (!wasLive) {
      _turnedSinceWorn = true;
      _begin(phase == 1, learn: false);
    } else {
      _begin(phase == 1, learn: true);
    }
  }

  void _begin(bool inhale, {required bool learn}) {
    final lasted = _now - _halfFrom;
    if (learn) {
      halves.add((_in, lasted, _now));
      if (halves.length > 400) halves.removeRange(0, 100);
      // (sniffs and long holds say nothing about the usual breath)
      if (lasted > 0.8 && lasted < 9) {
        if (_in) {
          _inFor += (lasted - _inFor) * 0.35;
        } else {
          _outFor += (lasted - _outFor) * 0.35;
        }
      }
    }
    _in = inhale;
    _halfFrom = _now;
    // the next whole (in) or half (out) step forward from what is shown
    final base = inhale ? _target.ceilToDouble() : (_target - 0.5).ceilToDouble() + 0.5;
    _start = base;
    _target = base;
  }

  double _start = 0;

  /// How far through a half that usually lasts [usual], [t] seconds in:
  /// steady to four fifths, then easing towards (never past) its end.
  static double _along(double t, double usual) {
    final u = t / usual;
    if (u <= 0.8) return u;
    final over = (u - 0.8) / 0.2;
    return 0.8 + 0.18 * (over / (1 + over));
  }

  /// Moves on [dt] seconds (each frame).
  void tick(double dt) {
    if (dt <= 0) return;
    final wasLive = live;
    _now += dt;
    if (live) {
      _target = _start + 0.5 * _along(_now - _halfFrom, _in ? _inFor : _outFor);
    } else {
      if (wasLive) {
        // the signal went: carry on from here, timed
        _turnedSinceWorn = false;
        _phaseSeen = null;
        _start = _target;
      }
      final p = _target % 1.0;
      _in = p < 0.5;
      _target += dt * 0.5 / (_in ? pacedIn : pacedOut);
      _halfFrom = _now;
    }
    if (!_in) _outSeconds += dt;
    // glide to it: a turn that came early or late is caught up, never jumped
    final k = 1 - _exp(-dt / 0.16);
    _shown += (_target - _shown) * k;
  }

  static double _exp(double x) {
    // (dt is a frame: small; a short series is exact enough, and clamps a
    // long gap to "all the way")
    if (x < -4) return 0;
    final y = 1 + x / 16;
    var r = y * y;
    r *= r;
    r *= r;
    return r * r;
  }
}
