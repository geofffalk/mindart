import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import '../config/theme.dart';
import '../glasses/glasses.dart';
import '../services/audio_service.dart';
import 'breath_cue.dart';
import 'breathe_page.dart';

/// Breathing by Heart: a breath counted in the wearer's own heartbeats, in
/// for four and out for six. The heart keeps the time, so the breath slows as
/// it does.
class ByHeart {
  static const inBeats = 4, outBeats = 6;
  int beat = 0; // beats counted so far
  void add() => beat++;
  int get _at => beat % (inBeats + outBeats);
  bool get inward => _at < inBeats;
  int get count => inward ? _at + 1 : _at - inBeats + 1;
  int get of => inward ? inBeats : outBeats;
  int get breaths => beat ~/ (inBeats + outBeats);
  double get full => inward ? (_at + 1) / inBeats : 1 - (_at - inBeats + 1) / outBeats;
}

class ByHeartScreen extends StatefulWidget {
  const ByHeartScreen({super.key});

  @override
  State<ByHeartScreen> createState() => _ByHeartScreenState();
}

class _ByHeartScreenState extends State<ByHeartScreen> with SingleTickerProviderStateMixin, BreathLed {
  final _c = ByHeart();
  double _size = 0;
  bool _done = false;
  static const _breaths = 24;

  @override
  void onBreath(double dt, bool? breathingIn) => _size += (_c.full - _size) * (1 - math.exp(-dt / 0.35));

  @override
  void onHeartbeat(double ms) {
    if (_done) return;
    _c.add();
    HapticFeedback.selectionClick();
    if (_c.breaths >= _breaths) {
      _done = true;
      AudioService.playBell();
    }
  }

  @override
  Widget build(BuildContext context) {
    final ink = pageInk;
    return BreathePage(
      title: 'Breathing by Heart',
      child: Column(children: [
        Expanded(
          child: Center(
            child: FittedBox(
              child: SizedBox(
                width: 320,
                height: 320,
                child: Stack(alignment: Alignment.center, children: [
                  Container(
                    width: 120 + 170 * _size + 10 * beatGlow,
                    height: 120 + 170 * _size + 10 * beatGlow,
                    decoration: BoxDecoration(
                        shape: BoxShape.circle, color: AppTheme.primary.withValues(alpha: 0.2 + 0.25 * beatGlow)),
                  ),
                  if (sensed)
                    Container(
                      width: 120 + 170 * breath.fullness,
                      height: 120 + 170 * breath.fullness,
                      decoration: BoxDecoration(
                          shape: BoxShape.circle, border: Border.all(color: ink.withValues(alpha: 0.6), width: 2)),
                    ),
                ]),
              ),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: _done
              ? const BreathCue('That is the end')
              : !heartSensed
                  ? const BreathCue('Waiting for your heartbeat')
                  : BreathCue(_c.inward ? 'Inhale' : 'Exhale',
                      count: _c.of - _c.count + 1, unit: _c.of == _c.count ? 'beat' : 'beats', change: _c.count == 1, next: _c.inward ? 'Exhale' : 'Inhale'),
        ),
        const SizedBox(height: 8),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: Text(
            _done ? 'Your heart kept the time.' : 'In for four of your heartbeats, out for six. If it feels too long, breathe as you like',
            textAlign: TextAlign.center,
            style: TextStyle(color: ink.withValues(alpha: 0.7), fontSize: 14),
          ),
        ),
        const SizedBox(height: 32),
      ]),
    );
  }
}

/// Feeling the Beat: counting one's heartbeats by feeling alone for a while,
/// then seeing how many there were. For noticing, not for being good at it:
/// most people miss a good many, and nothing is kept.
class BeatCount {
  static const spans = [25, 35, 45];
  int round = 0;
  final List<double> _ms = [];
  double _t = 0;
  bool counting = false;
  void start() {
    counting = true;
    _t = 0;
    _ms.clear();
  }

  void beat(double ms) {
    if (counting) _ms.add(ms);
  }

  /// True as the time ends.
  bool tick(double dt) {
    if (!counting) return false;
    _t += dt;
    if (_t < spans[round % spans.length]) return false;
    counting = false;
    return true;
  }

  /// How many there were: the time over the usual beat, since the glasses can
  /// miss one here and there. Null: too few felt to say.
  int? get truly {
    if (_ms.length < 8) return null;
    final s = [..._ms]..sort();
    return (_t * 1000 / s[s.length ~/ 2]).round();
  }
}

class FeelBeatScreen extends StatefulWidget {
  const FeelBeatScreen({super.key});

  @override
  State<FeelBeatScreen> createState() => _FeelBeatScreenState();
}

class _FeelBeatScreenState extends State<FeelBeatScreen> with SingleTickerProviderStateMixin, BreathLed {
  final _b = BeatCount();
  int _guess = 30;
  int _stage = 0; // 0 before, 1 counting, 2 how many, 3 shown

  /// (no light may give the beat away)
  @override
  GlassesLights get glassesLights => GlassesLights.dark;

  @override
  void onBreath(double dt, bool? breathingIn) {
    if (_b.tick(dt)) {
      _stage = 2;
      HapticFeedback.mediumImpact();
      AudioService.playBell();
    }
  }

  @override
  void onHeartbeat(double ms) => _b.beat(ms);

  @override
  Widget build(BuildContext context) {
    final ink = pageInk;
    final truly = _b.truly;
    Widget button(String label, VoidCallback? tap) => FilledButton(
        key: ValueKey('feel-$_stage'),
        style: FilledButton.styleFrom(backgroundColor: AppTheme.primary, foregroundColor: onAccent),
        onPressed: tap,
        child: Text(label));
    final (String big, String small, Widget act) = switch (_stage) {
      0 => (
          'Can you feel your heart?',
          'Sit still, with your hands resting apart. Without touching your pulse, count the beats you feel, until the bell. '
              'Count only what you feel; feeling none is an answer too.\n\nIf it makes you uneasy, stop, and feel your feet on the floor.',
          button(heartSensed ? 'Begin' : 'Waiting for your heartbeat', heartSensed ? () => setState(() {
                _b.start();
                _stage = 1;
              }) : null)
        ),
      1 => ('Counting', 'Eyes closed, if you like. The bell will ring', const SizedBox(height: 48)),
      2 => (
          'How many did you feel?',
          '',
          Column(mainAxisSize: MainAxisSize.min, children: [
            Row(mainAxisSize: MainAxisSize.min, children: [
              IconButton(iconSize: 32, tooltip: 'Fewer', onPressed: () => setState(() => _guess = math.max(0, _guess - 1)), icon: Icon(Icons.remove_circle_outline, color: ink)),
              SizedBox(width: 90, child: Text('$_guess', textAlign: TextAlign.center, style: TextStyle(color: ink, fontSize: 44, fontWeight: FontWeight.w600))),
              IconButton(iconSize: 32, tooltip: 'More', onPressed: () => setState(() => _guess++), icon: Icon(Icons.add_circle_outline, color: ink)),
            ]),
            SizedBox(width: 280, child: Slider(value: _guess.toDouble().clamp(0, 90), max: 90, activeColor: AppTheme.primary, onChanged: (v) => setState(() => _guess = v.round()))),
            button('See', () => setState(() => _stage = 3)),
          ])
        ),
      _ => (
          truly == null ? 'Your heart was hard to hear' : 'There were about $truly',
          truly == null
              ? 'The sensor lost it for a while, so there is nothing to compare. Try again when you like.'
              : 'You felt $_guess. ${_guess >= truly * 0.85 && _guess <= truly * 1.15 ? 'You were close to it.' : 'Most people miss a good many. It grows clearer with quiet practice.'}\n\nWhere did you feel it?',
          button('Again, a little longer', () => setState(() {
                _b.round++;
                _stage = 0;
              }))
        ),
    };
    return BreathePage(
      title: 'Feeling the Beat',
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(28),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 460),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text(big, textAlign: TextAlign.center, style: TextStyle(color: ink, fontSize: 27, fontWeight: FontWeight.w600)),
              const SizedBox(height: 14),
              if (small.isNotEmpty)
                Text(small, textAlign: TextAlign.center, style: TextStyle(color: ink.withValues(alpha: 0.8), fontSize: 16, height: 1.45)),
              const SizedBox(height: 24),
              act,
            ]),
          ),
        ),
      ),
    );
  }
}
