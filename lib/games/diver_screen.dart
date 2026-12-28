import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../breathe/breathe_page.dart';
import '../config/flavor.dart';
import '../config/theme.dart';
import 'diver.dart';
import 'diver_painter.dart';
import 'high_scores.dart';

/// Treasure Dive: one long breath out is one dive.
class DiverScreen extends StatefulWidget {
  const DiverScreen({super.key});

  @override
  State<DiverScreen> createState() => _DiverScreenState();
}

class _DiverScreenState extends State<DiverScreen> with SingleTickerProviderStateMixin, BreathLed {
  Diver _d = Diver();
  bool _started = false;
  List<HighScore> _best = const [];
  int? _place;
  final _bubbles = <DiverBubble>[];
  double _shine = 0, _nextBubble = 0, _since = 9;
  int _made = 0;
  bool? _got; // the last dive: a treasure, or not quite

  @override
  void initState() {
    super.initState();
    HighScores.of('diver').then((b) => mounted ? setState(() => _best = b) : null);
  }

  @override
  void onBreath(double dt, bool? breathingIn) {
    _shine = (_shine - dt / 1.2).clamp(0.0, 1.0);
    _since += dt;
    for (final b in _bubbles) {
      b.age += dt;
      b.metres -= dt * (1.6 + b.size * 0.12);
    }
    _bubbles.removeWhere((b) => b.age > 3.5 || b.metres < 0);
    if (!_started || _d.part == DiverPart.over) return;
    for (final e in _d.tick(dt, breathingIn, breathingOut: breath.breathingOut)) {
      switch (e) {
        case DiverEvent.dived:
          HapticFeedback.selectionClick();
        case DiverEvent.treasure:
          _shine = 1;
          _got = true;
          _since = 0;
          HapticFeedback.mediumImpact();
        case DiverEvent.missed:
          _got = false;
          _since = 0;
        case DiverEvent.over:
          _finish();
      }
    }
    // the breath itself, leaving as bubbles: more of them the stronger it is
    if (_d.part == DiverPart.diving && breath.breathingOut) {
      _nextBubble -= dt * (0.6 + 2.2 * (breath.pace ?? 0.7).clamp(0.0, 2.0));
      if (_nextBubble <= 0) {
        _nextBubble = 0.22;
        _made++;
        _bubbles.add(DiverBubble(0.5 + 0.03 * ((_made * 0.618) % 1 - 0.5), _d.depth + 0.6, 3 + 5 * ((_made * 0.381) % 1), _made));
      }
    }
  }

  Future<void> _finish() async {
    if (_d.treasures.isEmpty) return;
    final place = await HighScores.add('diver', HighScore(_d.score, _d.breaths, DateTime.now()));
    final best = await HighScores.of('diver');
    if (mounted) {
      setState(() {
        _place = place;
        _best = best;
      });
    }
  }

  void _begin() => setState(() {
        _d = Diver(seed: DateTime.now().millisecondsSinceEpoch & 0xffff);
        _started = true;
        _place = null;
        _got = null;
        _bubbles.clear();
      });

  (String, String) get _words {
    if (!sensed) return ('Waiting for your breath', 'Check the nose piece is in place');
    final lately = _since < 4;
    return switch (_d.part) {
      DiverPart.resting => (
          lately && _got == true
              ? 'Brought up: a treasure from ${_d.treasures.isEmpty ? '' : '${_d.treasures.last.$2.round()} m'}'
              : lately && _got == false
                  ? 'Not quite. It is still there'
                  : 'Breathe as you like',
          '${_d.easyLeft} easy ${_d.easyLeft == 1 ? 'breath' : 'breaths'} before the next dive'
        ),
      DiverPart.ready => ('Breathe in, and dive', 'Then one long, gentle breath out'),
      DiverPart.diving => _d.carrying ? ('You have it!', 'Breathe in when you like') : ('${_d.depth.round()} m', 'Out, slow and easy'),
      DiverPart.rising => (_d.carrying ? 'Up with it' : 'Back up', 'Breathe as you like'),
      DiverPart.over => ('', ''),
    };
  }

  Widget _panel(List<Widget> children) => Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Container(
            constraints: const BoxConstraints(maxWidth: 440),
            padding: const EdgeInsets.fromLTRB(24, 20, 24, 20),
            decoration: BoxDecoration(color: AppTheme.surface.withValues(alpha: 0.94), borderRadius: BorderRadius.circular(24)),
            child: Column(mainAxisSize: MainAxisSize.min, children: children),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final ink = AppTheme.inkText;
    TextStyle words(double size, {double fade = 1, FontWeight weight = FontWeight.w500}) =>
        TextStyle(color: ink.withValues(alpha: fade), fontSize: size, fontWeight: weight, height: 1.35);
    final go = FilledButton.styleFrom(backgroundColor: AppTheme.primary, foregroundColor: onAccent);
    final (big, small) = _words;
    const shade = [Shadow(blurRadius: 8, color: Color(0xAA00142B))];
    return Scaffold(
      body: Stack(children: [
        Positioned.fill(
          child: CustomPaint(painter: DiverPainter(_d, _bubbles, fullness: breath.fullness, shine: _shine, paper: Look.paper)),
        ),
        SafeArea(
          child: Stack(children: [
            const Positioned(left: 4, top: 4, child: BackButton(color: Colors.white, style: ButtonStyle(backgroundColor: WidgetStatePropertyAll(Color(0x5500142B))))),
            if (_started && _d.part != DiverPart.over) ...[
              Positioned(
                right: 16,
                top: 12,
                child: Row(children: [
                  for (var i = 0; i < 3; i++)
                    Icon(i < _d.air ? Icons.bubble_chart : Icons.bubble_chart_outlined,
                        size: 22, color: Colors.white.withValues(alpha: i < _d.air ? 0.95 : 0.35), shadows: shade),
                  const SizedBox(width: 12),
                  Text('${_d.score}',
                      key: const ValueKey('diver-score'),
                      style: const TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.w700, shadows: shade)),
                ]),
              ),
              Positioned(
                left: 20,
                right: 20,
                top: 62,
                child: Column(children: [
                  Text(big,
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: Colors.white, fontSize: 25, fontWeight: FontWeight.w700, shadows: shade)),
                  const SizedBox(height: 2),
                  Text(small, textAlign: TextAlign.center, style: const TextStyle(color: Colors.white, fontSize: 16, shadows: shade)),
                ]),
              ),
            ],
            if (!_started)
              _panel([
                Text('Treasure Dive', style: words(24, weight: FontWeight.w700)),
                const SizedBox(height: 10),
                Text(
                  'One long breath out, through your nose, takes you down. Each treasure lies a little deeper than the last. '
                  'Breathe in, and you swim up.\n\n'
                  'Slow and gentle goes further than hard. Never force out the last of it, and there is no need to hold. '
                  'If you feel light-headed or short of air, stop and breathe as you like.\n\n'
                  'Sitting down, never in water or while driving. If you are pregnant, have fainted before, or have a heart, '
                  'lung or seizure condition, ask your doctor first.',
                  textAlign: TextAlign.center,
                  style: words(15, fade: 0.85),
                ),
                const SizedBox(height: 16),
                FilledButton(key: const ValueKey('diver-start'), style: go, onPressed: _begin, child: const Text('Into the water')),
                if (_best.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Text('Your best: ${_best.first.score}', style: words(14, fade: 0.7)),
                ],
              ])
            else if (_d.part == DiverPart.over)
              _panel([
                Text(_place == 0 ? 'Your best dive yet' : 'Back on the boat', style: words(18, fade: 0.85)),
                Text('${_d.score}', style: words(44, weight: FontWeight.w800)),
                Text(
                  _d.treasures.isEmpty
                      ? 'No treasure this time'
                      : '${_d.treasures.length} ${_d.treasures.length == 1 ? 'treasure' : 'treasures'}, the deepest from ${_d.deepest.round()} m',
                  textAlign: TextAlign.center,
                  style: words(15, fade: 0.75),
                ),
                if (_d.treasures.isNotEmpty) ...[
                  const SizedBox(height: 14),
                  SizedBox(
                    height: 46,
                    width: double.infinity,
                    child: CustomPaint(painter: _HaulPainter([for (final (k, _) in _d.treasures) k])),
                  ),
                ],
                const SizedBox(height: 16),
                Wrap(spacing: 10, runSpacing: 6, alignment: WrapAlignment.center, children: [
                  TextButton(onPressed: () => Navigator.of(context).pop(), child: Text('Finish', style: words(15))),
                  FilledButton(key: const ValueKey('diver-again'), style: go, onPressed: _begin, child: const Text('Dive again')),
                ]),
              ]),
          ]),
        ),
      ]),
    );
  }
}

/// What was brought up, side by side.
class _HaulPainter extends CustomPainter {
  final List<TreasureKind> haul;
  const _HaulPainter(this.haul);

  @override
  void paint(Canvas canvas, Size size) {
    final step = (size.width / (haul.length + 1)).clamp(6.0, 40.0);
    final from = size.width / 2 - step * (haul.length - 1) / 2;
    for (final (i, k) in haul.indexed) {
      paintTreasure(canvas, Offset(from + step * i, size.height / 2), 26, k, i.toDouble());
    }
  }

  @override
  bool shouldRepaint(_HaulPainter old) => old.haul.length != haul.length;
}
