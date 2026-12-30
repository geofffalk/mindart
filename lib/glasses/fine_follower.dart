import 'dart:math' as math;

import 'breath_follower.dart';

/// The air in the nose just now, as the glasses' raw sensor shows it.
class AirNow {
  /// Above 0 in, below 0 out, 0 still; 1 = the wearer's usual breath at its
  /// strongest.
  final double flow;

  /// The breath under way, held through a pause: 1 in, -1 out, 0 not known.
  final int way;
  final bool turned;

  /// Good enough to steer by.
  final bool clear;

  /// The breath under way is still going, however gently; false: it is held.
  /// ([flow] can't tell: a long, even breath reads 0 while it goes on.)
  final bool going;

  /// Seconds this breath, or this hold, has gone on.
  final double since;

  /// How fast the bead warms or cools (degrees a second): how soft a breath
  /// is, beside the wearer's own others.
  final double rate;

  /// How much [flow] x seconds a usual breath in, and out, comes to.
  final double usualIn, usualOut;

  /// This breath in is a top-up, after a rest so long (seconds); 0 it isn't.
  final double rested;
  const AirNow(this.flow, this.way,
      {this.turned = false, this.clear = true, this.going = true, this.since = 0, this.rate = 0, this.usualIn = 1.4, this.usualOut = 1.6, this.rested = 0});
}

/// Fine control, for games and drawing: things move when the air moves, as
/// fast as it moves, and stop when it stops. Nothing is guessed from earlier
/// breaths (as [BreathFollower] does, for scenes that should flow on).
///
/// Without the raw sensor (fine control off, older glasses, a room too warm
/// to read it) it is the plain follower, and [climb] and [pace] are null.
class FineFollower extends BreathFollower {
  FineFollower();

  AirNow? _air;
  double _at = 0, _airAt = -1e9;
  double _flow = 0, _level = 0, _cycle = 0, _from = 0;
  double _amount = 0, _raw = 0, _movingFor = 0, _stillFor = 0;
  double _mean = 0.55;
  int _way = 0;

  // The wearer's usual breath in and out (seconds, without its holds), and how
  // full it was as this one set out.
  double _inUsual = 3.5, _outUsual = 4, _set = 0;

  /// What the person set: how much a breath moves things (1 = as measured).
  double gain = 1;

  /// A reading (25 a second).
  void air(AirNow a) {
    _air = a;
    _airAt = _at;
    if (a.way != 0 && a.way != _way) _turn(a.way);
  }

  void _turn(int way) {
    if (_way != 0 && fine) {
      halves.add((_way > 0, _movingFor + _stillFor, clock));
      if (halves.length > 400) halves.removeRange(0, 100);
      if (_movingFor > 0.8 && _movingFor < 15) {
        _way > 0 ? _inUsual += (_movingFor - _inUsual) * 0.3 : _outUsual += (_movingFor - _outUsual) * 0.3;
      }
      if (_movingFor > 0.6) _mean += ((_raw / _movingFor).clamp(0.2, 1.2) - _mean) * 0.25;
    }
    _way = way;
    _amount = _raw = _movingFor = _stillFor = 0;
    _set = _level;
    _glide = 0;
    // the next whole (in) or half (out) on from what is shown
    _from = way > 0 ? _cycle.ceilToDouble() : (_cycle - 0.5).ceilToDouble() + 0.5;
  }

  /// Steering by the air itself. (The glasses now and then say nothing for a
  /// second or two: that is a pause, not a loss.)
  bool get fine => (_air?.clear ?? false) && _way != 0 && _at - _airAt < 2.5;

  double get _size => _way > 0 ? _air!.usualIn : _air!.usualOut;

  /// Breaths a second just now, in (+) or out (-): over a usual breath in it
  /// adds up to 1. What lifts a ship or draws a line.
  double? get climb => fine ? _flow * gain / math.max(0.2, _size) : null;

  /// The breath as steering: 1 all through a breath in, -1 all through a
  /// breath out, 0 when the air stops. NOT how strong it is, on purpose: a
  /// thing moved by this goes as far as the breath is long, and the softest
  /// breath flies as well as the hardest. (Speed from strength had people
  /// puffing hard to win: risky, and the opposite of calm; user, 28 Dec 2026.)
  ///
  /// A held breath is 0 wherever it is held (user, 28 Dec 2026: "holding
  /// breath just translates to ship keeping on moving"), and a long, even one
  /// is not a hold, though its flow reads 0 ("holding when I am breathing in"):
  /// it goes by [held].
  /// Without the raw sensor, the glasses' own gates say it, holds and all;
  /// null only when neither does.
  double? get stroke => fine
      ? _way * _glide * gain
      : _gated
          ? (super.breathingIn ? 1 : -1) * _glide * gain
          : null;
  double _glide = 0; // it starts and stops softly

  /// [stroke], with a little of the breath's speed in it: a quick breath lifts
  /// a ship somewhat faster than a soft one (user, 28 Dec 2026: "some effect
  /// ... just not as much as in first iteration"). Beside the wearer's own
  /// usual, and within narrow bounds, so puffing wins nothing and the softest
  /// long breath still goes nearly all the way.
  double? get helm => fine ? stroke! * _keen * 1.07 : stroke; // (a breath fades towards its end)
  static const softest = 0.88, keenest = 1.3;
  double _keen = 1;

  /// The breath is held, in or out.
  bool get held => fine && _at - _airAt < 0.4 && !_air!.going;

  /// Seconds it has been held; 0 while the breath goes.
  double get heldFor => held ? math.max(1e-3, _air!.since + _at - _airAt) : 0;

  /// Seconds this breath (or hold) has gone on.
  double get since => fine ? _air!.since + _at - _airAt : 0;

  /// This breath in is a top-up, after a rest so long (0: it isn't one). The
  /// rest may never have been [held]: see FineBreath.rested.
  double get rested => fine ? _air!.rested : 0;

  // The glasses' gate (firmware of 28 Dec 2026 on): 0 none, 1 in, 2 held in,
  // 3 out, 4 held out.
  int _gate = 0;
  double _gateAt = -1e9;
  bool get _gated => super.live && _gate > 0 && _at - _gateAt < 0.5;
  void gate(int g) {
    _gate = g;
    _gateAt = _at;
  }

  /// For what grows with the breath: about 1 all through it, somewhat more in
  /// a strong moment, 0 while it is held. It goes on for as long as the breath
  /// does. (It was the measured air, which fades to nothing half-way through a
  /// long, even breath: user, 28 Dec 2026, "the drawing seems to stop growing
  /// half way through inhale".)
  double? get pace => fine ? (going ? (0.75 + 0.3 * math.min(2.0, _flow.abs() / _mean)) * gain : 0) : null;

  bool get moving => !fine || going;

  /// How softly the air moves, for comparing one breath with another.
  double get rate => fine && _at - _airAt < 0.25 ? _air!.rate.abs() : 0;

  /// The breath under way isn't over, in or out, however faint.
  bool get going => fine && _at - _airAt < 0.4 && _air!.going;

  /// Air is still leaving, to the very end of a long breath out. (Without fine
  /// control a pause can't be told from one: only the breath in ends it.)
  bool get breathingOut => fine ? _way < 0 && _at - _airAt < 0.4 && _air!.going : live && !super.breathingIn;

  /// Seconds the air has been still.
  double get stillFor => _stillFor;

  @override
  bool get live => fine || super.live;
  @override
  bool get breathingIn => fine ? _way > 0 : super.breathingIn;
  @override
  double get flow => fine ? _flow : super.flow;
  @override
  double get fullness => _level;
  @override
  double get cycle => _cycle;
  @override
  double get phase => _cycle % 1.0;

  void _ease(bool goes, double dt) {
    _glide += ((goes ? 1 : 0) - _glide) * (1 - math.exp(-dt / 0.12));
    if (!goes && _glide < 0.02) _glide = 0;
  }

  @override
  void tick(double dt) {
    super.tick(dt);
    if (dt <= 0) return;
    _at += dt;
    if (!fine) {
      _flow = 0;
      _ease(_gated && _gate.isOdd, dt);
      _level += (super.fullness - _level) * (1 - math.exp(-dt / 0.2));
      // on to where the plain breath is, never back
      final on = (super.cycle - _cycle) % 1.0;
      if (on < 0.85) _cycle += on * (1 - math.exp(-dt / 0.2));
      return;
    }
    // (readings are 40 ms apart: the least smoothing that hides the steps)
    final want = _at - _airAt < 0.25 ? _air!.flow : 0.0;
    _flow += (want - _flow) * (1 - math.exp(-dt / 0.03));
    if (want == 0 && _flow.abs() < 0.02) _flow = 0;
    // (no readings for a moment is a pause too)
    final stopped = held || _at - _airAt >= 0.4;
    _ease(!stopped, dt);
    if (want != 0) {
      final k = math.pow(_flow.abs() / _mean, 0.35).toDouble().clamp(softest, keenest);
      _keen += (k - _keen) * (1 - math.exp(-dt / 0.3));
    }
    if (moving) {
      _movingFor += _stillFor + dt;
      _stillFor = 0;
    } else {
      _stillFor += dt;
    }
    _raw += _flow.abs() * dt;
    // how full: a usual breath in comes to three quarters, and a longer one
    // still goes on, more and more slowly; the breath out goes back from there
    _amount += pace! * dt / (_way > 0 ? _inUsual : _outUsual);
    _level = _way > 0 ? 1 - (1 - _set) * math.exp(-1.4 * _amount) : _set * math.exp(-1.7 * _amount);
    _cycle = math.max(_cycle, _from + 0.49 * (1 - math.exp(-1.7 * _amount)));
  }
}
