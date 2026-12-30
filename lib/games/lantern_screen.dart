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
    // (only by the raw sensor: without it the breath is partly a guess, and the lantern waits)
    for (final e in _g.tick(dt, breath.fine ? breathingIn : null, held: breath.held, air: breath.pace ?? 1, told: breath.since, rested: breath.rested)) {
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
        case LanternEvent.missed:
        case LanternEvent.over:
          _finish();
      }
    }
  }

  Future<void> _finish() async {
    final id = _g.level.id;
    final place = await HighScores.add(id, HighScore(_g.score, LanternSteps.count, DateTime.now()));
    if (mounted) setState(() => _place = place);
    await _readBest();
  }

  void _begin([int? level]) => setState(() {
        _level = level ?? _level;
        _g = LanternSteps(LanternLevel.of(_level));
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

  /// This breath, its countdown, and the next.
  BreathCue get _cue {
    BreathCue cue(String now, {int? count, String? unit, String? next, String? note, bool change = false, bool changeNext = false}) => BreathCue(now,
        id: 'lantern', count: count, unit: unit, next: next, note: note, change: change, changeNext: changeNext, onPicture: true, compact: true);
    if (!sensed) return cue(BreathCue.waiting, note: 'Check the nose piece is in place');
    // (a top-up can only be told by the raw sensor)
    if (!breath.fine) return cue(BreathCue.waiting, note: 'This one needs fine control, on the Breathe page');
    const again = 'A little more in', twice = 'Double breath';
    final g = _g, fresh = g.since < 0.7, out = breath.breathingOut;
    int? secs(double left) => left <= 0.05 ? null : left.ceil();
    return switch (g.part) {
      LanternPart.free => cue(BreathCue.free,
          count: g.breathsLeft,
          unit: g.breathsLeft == 1 ? 'breath' : 'breaths',
          next: twice,
          note: g.sinceMiss < 6
              ? (g.step!.misses == 0 ? 'On to the next pair' : (g.tooLow ? 'Not quite high enough. A longer breath in next time' : 'The same pair again, when you are ready'))
              : null),
      // (lit as the last free breath goes out: the whole of it to get ready in)
      LanternPart.ready when out => cue('Exhale', next: twice, changeNext: true),
      LanternPart.ready => cue('Inhale', change: true, next: 'Rest', note: 'The double one, whenever you like'),
      LanternPart.rising when g.inLeft > 0 => cue('Inhale', count: secs(g.inLeft), next: 'Rest'),
      LanternPart.rising => cue('Rest', count: 1, change: true, next: again),
      LanternPart.short => cue('Inhale', change: true, next: 'Rest', note: 'A little higher'),
      LanternPart.landed => cue(again, change: true, next: 'Exhale'),
      LanternPart.crowned => cue('Exhale', count: secs(g.level.outFor), change: true, next: BreathCue.free),
      LanternPart.gliding when g.outLeft > 0 => cue('Exhale', count: secs(g.outLeft), change: fresh, next: BreathCue.free),
      LanternPart.gliding => cue(BreathCue.free, next: g.index == LanternSteps.count - 1 ? null : twice, note: g.step!.gathered == LanternSteps.trail ? 'All of them!' : null),
      LanternPart.sinking || LanternPart.over => cue(BreathCue.free, next: twice),
    };
  }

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
            child: CustomPaint(painter: LanternPainter(_g, fullness: breath.fullness, glow: _glow, whole: _whole, paper: Look.paper))),
        SafeArea(
          child: Stack(children: [
            if (_started && !over) ...[
              Positioned(
                right: 16,
                top: 8,
                child: Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                  Row(children: [
                    const Icon(Icons.auto_awesome, size: 18, color: Color(0xFFD9F7A8), shadows: shade),
                    const SizedBox(width: 5),
                    Text('${_g.score}',
                        key: const ValueKey('lantern-score'),
                        style: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w700, shadows: shade)),
                  ]),
                  Text('${_g.index + 1} of ${LanternSteps.count}', style: const TextStyle(color: Colors.white, fontSize: 14, shadows: shade)),
                ]),
              ),
              Positioned(left: 60, right: 96, top: 6, child: Center(heightFactor: 1, child: _cue)),
            ],
            if (!_started)
              _panel([
                Text('Lantern Steps', style: words(23, weight: FontWeight.w700)),
                const SizedBox(height: 8),
                Text(
                  'Drift over the water, breathing as you like. When the platforms light up, your next breath in is the double one: in, '
                  'rest a second, and a little more in. Then one long breath out, down through the fireflies.\n\n$_care',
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
                  FilledButton(key: const ValueKey('lantern-start'), style: go, onPressed: () => _begin(), child: const Text('Light the lantern')),
                ]),
                if (_best != null) Text('Your best: $_best', style: words(14, fade: 0.7)),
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
