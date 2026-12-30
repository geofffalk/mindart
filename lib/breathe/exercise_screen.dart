import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import '../config/flavor.dart';
import '../config/theme.dart';
import '../services/audio_service.dart';
import '../widgets/mist_orb.dart';
import '../widgets/watercolour_bloom.dart';
import 'breath_cue.dart';
import 'breathe_page.dart';
import 'exercises.dart';

/// A guided exercise: the sphere breathes the pattern, a ring shows the
/// wearer's own breath over it, and at the end, how much of it they were
/// together.
class ExerciseScreen extends StatefulWidget {
  final BreathExercise exercise;
  const ExerciseScreen({super.key, required this.exercise});

  @override
  State<ExerciseScreen> createState() => _ExerciseScreenState();
}

class _ExerciseScreenState extends State<ExerciseScreen> with SingleTickerProviderStateMixin, BreathLed {
  BreathExercise get e => widget.exercise;
  @override
  bool get topUps => e.topUp > 0;
  double _t = -4; // a moment to get ready
  double _asked = 0, _together = 0;
  int _part = -1;
  bool _done = false;
  final _guide = <(double, bool)>[]; // which way the guide went, lately

  @override
  void onBreath(double dt, bool? breathingIn) {
    if (_done) return;
    _t += dt;
    if (_t < 0) return;
    if (_t >= e.minutes * 60 && _t % e.length < 0.2) {
      _done = true;
      AudioService.playBell();
      return;
    }
    final (part, _, _) = e.at(_t);
    if (part != _part) {
      _part = part;
      HapticFeedback.selectionClick();
    }
    final way = e.parts[part].$3;
    if (way != null) _guide.add((_t, way));
    _guide.removeWhere((g) => g.$1 < _t - 1.2);
    // together: going the way the guide went at any moment of the last
    // second or so (the glasses tell of a turn about half a second late; a
    // hold can't be told from going on, so holds aren't counted)
    if (breath.fine) {
      // (followed as it happens, and a hold is seen: half a second is allowed)
      _asked += dt;
      final lately = _guide.where((g) => g.$1 > _t - 0.5);
      if (way == null ? !breath.moving || lately.isNotEmpty : lately.any((g) => g.$2 == breathingIn)) _together += dt;
    } else if (way != null && breathingIn != null) {
      _asked += dt;
      if (_guide.any((g) => g.$2 == breathingIn)) _together += dt;
    }
  }

  int? get _share => _asked < 20 ? null : (100 * _together / _asked).round();

  @override
  Widget build(BuildContext context) {
    final ink = pageInk;
    final t = math.max(0.0, _t);
    final (part, left, full) = e.at(t);
    final size = 62 + 74 * Curves.easeInOut.transform(full.clamp(0.0, 1.0));
    final c = AppTheme.isNeon ? const Color(0xFF3D7BFF) : const Color(0xFF4F86C6);
    final remaining = math.max(0, e.minutes * 60 - t.floor());
    return BreathePage(
      title: e.name,
      trailing: _done
          ? null
          : Text('${remaining ~/ 60}:${(remaining % 60).toString().padLeft(2, '0')}',
              style: TextStyle(color: ink.withValues(alpha: 0.7), fontSize: 16)),
      child: _done
          ? _after(ink)
          : Column(children: [
              Expanded(
                child: Center(
                  child: FittedBox(
                    child: SizedBox(
                      width: 380,
                      height: 380,
                      child: Stack(alignment: Alignment.center, children: [
                        if (Look.paper)
                          SizedBox(width: 370, height: 370, child: WatercolourBloom(radius: size, colourA: c, colourB: Color.lerp(c, const Color(0xFF1A2A4A), 0.3)!))
                        else
                          BreathingSphere(size: size, colorA: c),
                        // the wearer's own breath, as a ring
                        if (sensed)
                          Container(
                            width: 2 * (62 + 74 * breath.fullness) + 22,
                            height: 2 * (62 + 74 * breath.fullness) + 22,
                            decoration: BoxDecoration(
                                shape: BoxShape.circle, border: Border.all(color: ink.withValues(alpha: 0.65), width: 2)),
                          ),
                      ]),
                    ),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: _t < 0
                    ? BreathCue('Get comfortable', count: (-_t).ceil(), next: e.parts.first.$1)
                    : BreathCue(e.parts[part].$1,
                        count: math.max(1, left.ceil()), change: e.parts[part].$2 - left < 0.7, next: e.parts[(part + 1) % e.parts.length].$1),
              ),
              const SizedBox(height: 10),
              Text(sensed ? 'The ring is your own breath' : 'Follow the light. Your breath will show as a ring when it is sensed',
                  textAlign: TextAlign.center, style: TextStyle(color: ink.withValues(alpha: 0.6), fontSize: 13)),
              const SizedBox(height: 28),
            ]),
    );
  }

  Widget _after(Color ink) => Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text('That is the end', style: TextStyle(color: ink, fontSize: 24, fontWeight: FontWeight.w600)),
            const SizedBox(height: 12),
            if (_share != null)
              Text('You and the guide went the same way for $_share% of the breaths in and out.',
                  textAlign: TextAlign.center, style: TextStyle(color: ink.withValues(alpha: 0.8), fontSize: 16, height: 1.4)),
            const SizedBox(height: 12),
            Text('Sit for a moment before you get up.',
                textAlign: TextAlign.center, style: TextStyle(color: ink.withValues(alpha: 0.7), fontSize: 15)),
            const SizedBox(height: 22),
            FilledButton(
                style: FilledButton.styleFrom(backgroundColor: AppTheme.primary, foregroundColor: onAccent),
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('Done')),
          ]),
        ),
      );
}

/// Comfortable Pause: after an easy breath out, resting until the body asks
/// for the next one. Three rounds. It is about noticing, not lasting: there
/// is no best time, and at twenty seconds it says to breathe.
class PauseScreen extends StatefulWidget {
  const PauseScreen({super.key});

  @override
  State<PauseScreen> createState() => _PauseScreenState();
}

/// The rules, apart from the page (test/breath_boxes_test.dart).
class PauseRounds {
  static const rounds = 3, enough = 20.0, between = 4;
  final List<double> pauses = [];
  final List<double> _outs = [];
  bool? _was;
  double _half = 0;
  int _easy = 0;
  bool armed = false;

  /// The wearer's usual breath out (seconds), once a few are known.
  double? get usualOut => _outs.length < 2 ? null : _outs.reduce((a, b) => a + b) / _outs.length;
  bool get done => pauses.length >= rounds;

  /// Easy breaths still to take before the next round.
  int get easyLeft => math.max(0, between - _easy);

  double? _still;

  /// How long this pause has gone on (0 while still breathing out).
  double get pausing => _still != null && armed && _was == false ? _still! : !armed || _was != false || usualOut == null ? 0 : math.max(0, _half - usualOut!);

  /// [stillFor]: how long the air has been still (fine control): the pause
  /// itself, rather than what is left after a usual breath out.
  void tick(double dt, bool? breathingIn, {double? stillFor}) {
    if (done || breathingIn == null) return;
    final rested = _still;
    _still = stillFor;
    final was = _was;
    _was = breathingIn;
    if (was == breathingIn) {
      _half += dt;
      return;
    }
    if (was == false) {
      // a breath in: the end of an ordinary breath out, or of a pause
      if (armed) {
        final p = rested ?? _half - (usualOut ?? _half);
        if (p > 1) {
          pauses.add(p);
          armed = false;
          _easy = 0;
        }
      } else {
        if (_half > 0.8 && _half < 9) _outs.add(_half);
        if (_outs.length > 4) _outs.removeAt(0);
        _easy++;
        if (_easy >= between && usualOut != null) armed = true;
      }
    }
    _half = 0;
  }
}

class _PauseScreenState extends State<PauseScreen> with SingleTickerProviderStateMixin, BreathLed {
  @override
  double get holdSensitivity => 0.5;
  final _r = PauseRounds();
  bool _told = false;

  @override
  void onBreath(double dt, bool? breathingIn) {
    _r.tick(dt, breathingIn, stillFor: breath.fine ? breath.heldFor : null);
    final enough = _r.pausing >= PauseRounds.enough;
    if (enough && !_told) HapticFeedback.mediumImpact();
    _told = enough;
  }

  @override
  Widget build(BuildContext context) {
    final ink = pageInk;
    final p = _r.pausing;
    final cue = _r.done
        ? const BreathCue('That is all three', note: 'What told you it was time to breathe?')
        : !sensed
            ? const BreathCue(BreathCue.waiting, note: 'Check the nose piece is in place')
            : p >= PauseRounds.enough
                ? const BreathCue('Inhale', change: true, note: 'That is plenty')
                : p > 0.8
                    ? const BreathCue('Rest', next: 'Inhale', note: 'Until you feel the first wish to breathe')
                    : _r.armed
                        ? BreathCue(breath.breathingIn ? 'Inhale' : 'Exhale', next: breath.breathingIn ? 'Exhale' : 'Rest', note: 'Out gently, and stop there. Not empty: just an easy breath out')
                        : BreathCue(BreathCue.free, count: math.max(1, _r.easyLeft), unit: _r.easyLeft < 2 ? 'breath' : 'breaths', next: 'Exhale, and rest');
    return BreathePage(
      title: 'Comfortable Pause',
      child: Column(children: [
        Expanded(
          child: Center(
            child: Stack(alignment: Alignment.center, children: [
              SizedBox(
                width: 220,
                height: 220,
                child: CircularProgressIndicator(
                    value: (p / PauseRounds.enough).clamp(0.0, 1.0),
                    strokeWidth: 5,
                    color: AppTheme.primary,
                    backgroundColor: ink.withValues(alpha: 0.12)),
              ),
              AnimatedContainer(
                duration: const Duration(milliseconds: 120),
                width: 80 + 90 * breath.fullness,
                height: 80 + 90 * breath.fullness,
                decoration: BoxDecoration(shape: BoxShape.circle, color: AppTheme.primary.withValues(alpha: 0.25)),
              ),
            ]),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: cue,
        ),
        const SizedBox(height: 18),
        Text(
          _r.pauses.isEmpty ? ' ' : 'You rested for about ${[for (final s in _r.pauses) '${s.round()} s'].join(', ')}',
          style: TextStyle(color: ink.withValues(alpha: 0.7), fontSize: 14),
        ),
        const SizedBox(height: 36),
      ]),
    );
  }
}
