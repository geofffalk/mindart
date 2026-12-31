import 'package:breath_activities/guided.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../breathe/breath_art.dart';
import '../breathe/breath_cue.dart';
import '../breathe/breathe_page.dart';
import '../config/flavor.dart';
import '../config/orientation.dart';
import '../config/theme.dart';
import 'high_scores.dart';
import 'lantern.dart';
import 'lantern_painter.dart';

/// Lantern Steps: in, a rest, a little more in, and one long breath out. On
/// its side, so that a whole breath can be seen at once.
class LanternScreen extends StatefulWidget {
  const LanternScreen({super.key});

  @override
  State<LanternScreen> createState() => _LanternScreenState();
}

class _LanternScreenState extends State<LanternScreen> with SingleTickerProviderStateMixin, BreathLed {
  @override
  double get holdSensitivity => 0.5;
  @override
  bool get topUps => true;

  int _level = 1;
  late LanternSteps _g = LanternSteps(LanternLevel.of(1));
  bool _started = false;
  int? _best, _place;
  double _glow = 0, _whole = 0;

  @override
  void initState() {
    super.initState();
    SystemChrome.setPreferredOrientations(const [DeviceOrientation.landscapeLeft, DeviceOrientation.landscapeRight]);
    _readBest();
  }

  @override
  void dispose() {
    SystemChrome.setPreferredOrientations(usualOrientations()); // back to however the phone is held
    super.dispose();
  }

  Future<void> _readBest() async {
    final id = LanternLevel.of(_level).id, all = await HighScores.of(id);
    if (mounted && id == LanternLevel.of(_level).id) setState(() => _best = all.isEmpty ? null : all.first.score);
  }

  @override
  void onBreath(double dt, bool? breathingIn) {
    _glow = (_glow - dt / 1.6).clamp(0.0, 1.0);
    if (_g.part == LanternPart.over) _whole = (_whole + dt / 2.5).clamp(0.0, 1.0);
    if (!_started) return;
    final guide = _guide;
    if (_g.part != LanternPart.over) guide?.tick(dt);
    for (final e in _g.follow(dt, guide?.follower ?? breath, sensed: guide != null || breathingIn != null)) {
      switch (e) {
        case LanternEvent.ready:
          HapticFeedback.mediumImpact();
        case LanternEvent.landed:
          HapticFeedback.lightImpact();
        case LanternEvent.crowned:
          _glow = 1;
          HapticFeedback.mediumImpact();
        case LanternEvent.firefly:
          HapticFeedback.selectionClick();
        case LanternEvent.over:
          if (guide == null) _finish();
      }
    }
  }

  Future<void> _finish() async {
    final id = _g.level.id;
    final place = await HighScores.add(id, HighScore(_g.score, LanternSteps.count, DateTime.now()));
    if (mounted) setState(() => _place = place);
    await _readBest();
  }

  /// The lantern leads, and the wearer breathes along: to see how it goes, or with no sensor. Nothing is kept of it.
  GuidedBreath? _guide;

  void _begin([int? level, bool guided = false]) => setState(() {
        _level = level ?? _level;
        _g = LanternSteps(LanternLevel.of(_level));
        _guide = guided ? GuidedBreath(lanternPlan(_g.level)) : null;
        _started = true;
        _place = null;
        _whole = _glow = 0;
      });

  void _pick(int level) {
    setState(() {
      _level = level;
      _g = LanternSteps(LanternLevel.of(level));
      _best = null;
    });
    _readBest();
  }

  Future<void> _complete() async {
    paused = true;
    await SystemChrome.setPreferredOrientations(usualOrientations());
    final img = await LanternPainter.picture(_g, paper: Look.paper);
    if (!mounted) return img.dispose();
    final kept = await completeDrawing(context, img, 'Lantern Steps');
    img.dispose();
    if (!mounted) return;
    if (kept) return Navigator.of(context).pop();
    await SystemChrome.setPreferredOrientations(const [DeviceOrientation.landscapeLeft, DeviceOrientation.landscapeRight]);
    if (mounted) setState(() => paused = false);
  }

  /// What to do next, its countdown, and what comes after: never what the sensor has just found out, which is a second
  /// or two late.
  BreathCue get _cue {
    BreathCue cue(String now, {int? count, String? unit, String? next, bool change = false, bool changeNext = false}) =>
        BreathCue(now, id: 'lantern', count: count, unit: unit, next: next, change: change, changeNext: changeNext, onPicture: true, compact: true);
    int? secs(double left) => left <= 0.05 ? null : left.ceil();
    if (_guide case final b?) {
      String word(GuidedPart p) => switch (p) { GuidedPart.inn => 'Inhale', GuidedPart.more => 'A little more in', GuidedPart.out => 'Exhale', _ => 'Rest' };
      final p = b.part;
      return cue(p == null ? 'Get ready' : word(p), count: secs(b.left), next: word(b.next));
    }
    // (a small second breath can only be told by the raw sensor)
    if (!sensed || !breath.fine) return cue(BreathCue.waiting);
    const twice = 'Double breath in', out = 'Long breath out';
    final g = _g;
    return switch (g.prompt) {
      LanternPrompt.free || LanternPrompt.soon => cue(BreathCue.free,
          count: g.breathsLeft,
          unit: g.breathsLeft == 1 ? 'breath' : 'breaths',
          next: g.part == LanternPart.gliding && g.index == LanternSteps.count - 1 ? null : twice,
          changeNext: g.prompt == LanternPrompt.soon),
      LanternPrompt.twice => cue(twice, change: true, next: out),
      LanternPrompt.out => cue(out, count: secs(g.outLeft), next: BreathCue.free),
    };
  }

  String get _line => _guide != null
      ? 'Guide only. Your breath is not being read'
      : !sensed
          ? 'Check the nose piece is in place'
          : !breath.fine
              ? 'This one needs fine control, on the Breathe page'
              : switch (_g.part) {
                  LanternPart.ready when _g.prompt == LanternPrompt.twice => 'Whenever you like',
                  LanternPart.landed => 'And a little more in',
                  _ => '',
                };

  static const _care = 'The second breath is only a small one: never strain to fill up. If you feel light-headed or short of air, stop and breathe '
      'as you like.\n\nSitting down, never in water or while driving. If you are pregnant, have fainted before, or have a heart, lung or '
      'seizure condition, ask your doctor first.';

  Widget _panel(List<Widget> children, {Alignment at = Alignment.center}) => Align(
        alignment: at,
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          child: Container(
            constraints: const BoxConstraints(maxWidth: 480),
            padding: const EdgeInsets.fromLTRB(24, 16, 24, 16),
            decoration: BoxDecoration(color: AppTheme.surface.withValues(alpha: 0.94), borderRadius: BorderRadius.circular(24)),
            child: Column(mainAxisSize: MainAxisSize.min, children: children),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final ink = AppTheme.inkText, over = _g.part == LanternPart.over, next = _g.level.next;
    TextStyle words(double size, {double fade = 1, FontWeight weight = FontWeight.w500}) =>
        TextStyle(color: ink.withValues(alpha: fade), fontSize: size, fontWeight: weight, height: 1.35);
    final go = FilledButton.styleFrom(backgroundColor: AppTheme.primary, foregroundColor: onAccent);
    const shade = [Shadow(blurRadius: 8, color: Color(0xAA070C20))];
    return Scaffold(
      body: Stack(children: [
        Positioned.fill(
            child: CustomPaint(painter: LanternPainter(_g, fullness: _guide?.fullness ?? breath.fullness, glow: _glow, whole: _whole, paper: Look.paper))),
        SafeArea(
          child: Stack(children: [
            if (_started && !over) ...[
              Positioned(
                right: 16,
                top: 12,
                child: Text('${_g.index + 1} of ${LanternSteps.count}', style: const TextStyle(color: Colors.white, fontSize: 14, shadows: shade)),
              ),
              Positioned(
                left: 60,
                right: 60,
                bottom: 8,
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Text(_line, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontSize: 15, shadows: shade)),
                  const SizedBox(height: 5),
                  _cue,
                ]),
              ),
            ],
            if (!_started)
              _panel([
                Text('Lantern Steps', style: words(23, weight: FontWeight.w700)),
                const SizedBox(height: 8),
                Text(
                  'Breathe in, rest a moment, then a little more in. One long breath out. In between, breathe as you like: the lantern goes '
                  'with you.\n\n$_care',
                  textAlign: TextAlign.center,
                  style: words(14.5, fade: 0.85),
                ),
                const SizedBox(height: 8),
                Wrap(alignment: WrapAlignment.center, crossAxisAlignment: WrapCrossAlignment.center, children: [
                  IconButton(
                      key: const ValueKey('lantern-easier'),
                      tooltip: 'Lower platforms',
                      onPressed: _level > 1 ? () => _pick(_level - 1) : null,
                      icon: Icon(Icons.remove, color: ink.withValues(alpha: _level > 1 ? 1 : 0.3))),
                  SizedBox(width: 78, child: Text('Level $_level', textAlign: TextAlign.center, style: words(16, weight: FontWeight.w600))),
                  IconButton(
                      key: const ValueKey('lantern-harder'),
                      tooltip: 'Higher platforms',
                      onPressed: _level < LanternLevel.levels ? () => _pick(_level + 1) : null,
                      icon: Icon(Icons.add, color: ink.withValues(alpha: _level < LanternLevel.levels ? 1 : 0.3))),
                  const SizedBox(width: 14),
                  TextButton(key: const ValueKey('lantern-show'), onPressed: () => _begin(null, true), child: Text('Show me first', style: words(15))),
                  const SizedBox(width: 6),
                  FilledButton(key: const ValueKey('lantern-start'), style: go, onPressed: () => _begin(), child: const Text('Light the lantern')),
                ]),
                if (_best != null) Text('Your best: $_best', style: words(14, fade: 0.7)),
              ])
            else if (over && _guide != null && _whole >= 1)
              _panel(at: Alignment.topCenter, [
                Text('Six rounds done', style: words(18, weight: FontWeight.w600)),
                const SizedBox(height: 8),
                Wrap(spacing: 8, children: [
                  TextButton(onPressed: () => Navigator.of(context).pop(), child: Text('Finish', style: words(15))),
                  FilledButton(key: const ValueKey('lantern-own'), style: go, onPressed: () => _begin(), child: const Text('With my own breath')),
                ]),
              ])
            else if (over && _whole >= 1)
              _panel(at: Alignment.topCenter, [
                Text(
                    _g.litSteps == LanternSteps.count
                        ? 'Every lamp is lit'
                        : _place == 0
                            ? 'Your brightest night yet'
                            : 'Your lights',
                    style: words(16, fade: 0.85)),
                Text.rich(
                  TextSpan(children: [
                    TextSpan(text: '${_g.score}', style: words(34, weight: FontWeight.w800)),
                  ]),
                ),
                Text('fireflies, and ${_g.litSteps} of ${LanternSteps.count} double breaths', style: words(14, fade: 0.75)),
                const SizedBox(height: 8),
                Wrap(spacing: 8, runSpacing: 4, alignment: WrapAlignment.center, crossAxisAlignment: WrapCrossAlignment.center, children: [
                  TextButton(onPressed: () => Navigator.of(context).pop(), child: Text('Finish', style: words(15))),
                  TextButton(key: const ValueKey('lantern-again'), onPressed: () => _begin(), child: Text('Again', style: words(15))),
                  if (next != null)
                    FilledButton(key: const ValueKey('lantern-next'), style: go, onPressed: () => _begin(next.number), child: Text('Level ${next.number}')),
                  completeButton(_g.litSteps == 0 || paused ? null : _complete),
                ]),
              ]),
            const Positioned(
                left: 4,
                top: 4,
                child: BackButton(color: Colors.white, style: ButtonStyle(backgroundColor: WidgetStatePropertyAll(Color(0x55070C20))))),
          ]),
        ),
      ]),
    );
  }
}
