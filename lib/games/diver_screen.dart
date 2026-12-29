import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../breathe/breathe_page.dart';
import '../config/flavor.dart';
import '../config/theme.dart';
import 'beastie_painter.dart' show FeelingSheet;
import 'diver.dart';
import 'diver_painter.dart';
import 'high_scores.dart';

/// Treasure Dive and Beastie Rescue: one long breath out is one dive.
class DiverScreen extends StatefulWidget {
  final bool rescue;
  const DiverScreen({super.key, this.rescue = false});

  @override
  State<DiverScreen> createState() => _DiverScreenState();
}

class _DiverScreenState extends State<DiverScreen> with SingleTickerProviderStateMixin, BreathLed {
  late BreathDive _d = widget.rescue ? BeastieRescue() : Diver();
  String get _id => widget.rescue ? 'rescue' : 'diver';
  bool _started = false;
  List<HighScore> _best = const [];
  int? _place;
  final _bubbles = <DiverBubble>[];
  double _shine = 0, _nextBubble = 0, _since = 9;
  double _since2 = 9; // since the diver came up
  int _made = 0;
  double _safe = 99; // since a whole sea was cleared
  String _burst = '';
  int? _count; // the countdown's number, last time
  bool? _got; // the last dive: a treasure, or not quite

  @override
  void initState() {
    super.initState();
    if (widget.rescue) FeelingSheet.load();
    HighScores.of(_id).then((b) => mounted ? setState(() => _best = b) : null);
  }

  @override
  void onBreath(double dt, bool? breathingIn) {
    _shine = (_shine - dt / 1.2).clamp(0.0, 1.0);
    _since += dt;
    _since2 = _d.part == DiverPart.rising ? 0 : _since2 + dt;
    _safe += dt;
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
        case DiverEvent.freed:
        case DiverEvent.cracked:
          _burst = e == DiverEvent.freed ? 'Free!' : 'Crack!';
          _shine = 1;
          _got = true;
          _since = 0;
          HapticFeedback.mediumImpact();
        case DiverEvent.safe:
          _safe = 0;
        case DiverEvent.missed:
          _got = false;
          _since = 0;
        case DiverEvent.over:
          _finish();
      }
    }
    // (each number of the countdown is felt, and the last most)
    if (_d.count != _count) {
      _d.part == DiverPart.ready ? HapticFeedback.mediumImpact() : (_d.count == null ? null : HapticFeedback.selectionClick());
      _count = _d.count;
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
    if (_d.score == 0) return;
    final place = await HighScores.add(_id, HighScore(_d.score, _d.breaths, DateTime.now()));
    final best = await HighScores.of(_id);
    if (mounted) {
      setState(() {
        _place = place;
        _best = best;
      });
    }
  }

  void _begin() => setState(() {
        final seed = DateTime.now().millisecondsSinceEpoch & 0xffff;
        _d = widget.rescue ? BeastieRescue(seed: seed) : Diver(seed: seed);
        _started = true;
        _place = null;
        _got = null;
        _bubbles.clear();
      });

  (String, String) get _words {
    if (!sensed) return ('Waiting for your breath', 'Check the nose piece is in place');
    return switch (_d) { final Diver d => _treasureWords(d), final BeastieRescue d => _rescueWords(d), _ => ('', '') };
  }

  // before a dive: what the countdown is, whichever game
  (String, String) _resting(String? news) => _d.count == null
      ? (_d.dives == 0 ? 'Breathe in to begin' : 'Rest a moment', news ?? 'A countdown comes first: 3, 2, 1')
      : ('Next dive in', news ?? 'One easy breath for each number');

  (String, String) _rescueWords(BeastieRescue d) => switch (d.part) {
        DiverPart.resting => _resting(_safe < 6
            ? 'All safe! Now a deeper sea'
            : _since < 4 && _got == false
                ? 'They are coming up to meet you'
                : null),
        DiverPart.ready => ('Breathe in', 'Then one long, gentle breath out'),
        DiverPart.diving => (_since < 1.6 && _burst.isNotEmpty ? _burst : '${d.depth.round()} m', 'Out, slow and easy'),
        DiverPart.rising => ('Back up', 'Breathe as you like'),
        DiverPart.over => ('', ''),
      };

  (String, String) _treasureWords(Diver d) {
    final n = d.taken.length;
    return switch (d.part) {
      DiverPart.resting => _resting(_since2 >= 4 || d.dives == 0
          ? null
          : d.lately == 0
              ? 'Not quite. They are still down there'
              : d.lately == Diver.each
                  ? 'All four brought up!'
                  : '${d.lately} of ${Diver.each} brought up'),
      DiverPart.ready => ('Breathe in', 'Then one long, gentle breath out'),
      DiverPart.diving => d.allTaken
          ? ('You have them all!', 'Breathe in when you like')
          : (_since < 1.2 && n > 0 ? '$n of ${Diver.each}' : '${d.depth.round()} m', 'Out, slow and easy'),
      DiverPart.rising => (n > 0 ? 'Up with ${n == 1 ? 'it' : 'them'}' : 'Back up', 'Breathe as you like'),
      DiverPart.over => ('', ''),
    };
  }

  /// The countdown itself: a great number in a ring that swells with the
  /// breath, then "Dive!".
  Widget? get _counting {
    final n = _d.count, dive = _d.part == DiverPart.diving && _d.outFor < 0.9;
    if (!_started || !sensed || (n == null && !dive)) return null;
    return LayoutBuilder(builder: (context, box) {
      final side = (box.biggest.shortestSide * 0.36).clamp(84.0, 170.0);
      return Align(
        alignment: const Alignment(0, 0.32),
        child: Semantics(
          liveRegion: true,
          child: TweenAnimationBuilder<double>(
            key: ValueKey(dive ? 'dive' : n),
            tween: Tween(begin: 1.7, end: 1),
            duration: const Duration(milliseconds: 380),
            curve: Curves.easeOutBack,
            builder: (_, k, child) => Opacity(opacity: (1.9 - k).clamp(0.0, 1.0), child: Transform.scale(scale: k, child: child)),
            child: Transform.scale(
              scale: 0.86 + 0.2 * breath.fullness,
              child: Container(
                key: const ValueKey('diver-count'),
                width: side,
                height: side,
                padding: EdgeInsets.all(side * 0.12),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                    shape: BoxShape.circle, color: const Color(0x8800142B), border: Border.all(color: Colors.white.withValues(alpha: 0.9), width: 4)),
                child: FittedBox(
                    child: Text(dive ? 'Dive!' : '$n',
                        style: const TextStyle(color: Colors.white, fontSize: 90, height: 1.1, fontWeight: FontWeight.w800))),
              ),
            ),
          ),
        ),
      );
    });
  }

  static String get _care => Flavor.isKids
      ? 'Slow and gentle goes further than hard. Never squeeze out the last of it, and there is no need to hold your breath. '
          'If you feel dizzy or puffed out, stop and breathe how you like.\n\n'
          'Grown-ups: this is for sitting down, never in water. If your child has asthma, or a heart, lung or seizure condition, or '
          'has fainted before, ask their doctor first.'
      :
      'Slow and gentle goes further than hard. Never force out the last of it, and there is no need to hold. '
                  'If you feel light-headed or short of air, stop and breathe as you like.\n\n'
                  'Sitting down, never in water or while driving. If you are pregnant, have fainted before, or have a heart, '
                  'lung or seizure condition, ask your doctor first.';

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
                  if (_d case final Diver d) for (var i = 0; i < 3; i++)
                    Icon(i < d.air ? Icons.bubble_chart : Icons.bubble_chart_outlined,
                        size: 22, color: Colors.white.withValues(alpha: i < d.air ? 0.95 : 0.35), shadows: shade),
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
            if (_counting case final count?) Positioned.fill(child: IgnorePointer(child: count)),
            if (!_started)
              _panel([
                Text(widget.rescue ? 'Beastie Rescue' : 'Treasure Dive', style: words(24, weight: FontWeight.w700)),
                const SizedBox(height: 10),
                Text(
                  widget.rescue
                      ? 'Worried beasties are shut in bubbles under the sea. One long breath out, through your nose, takes you '
                          'down, and every bubble you reach opens. The really deep ones, and the big one at the bottom, take two or three '
                          'cracks. Before each dive, count down with three easy breaths.\n\n$_care'
                      : 'One long breath out, through your nose, takes you down to the treasure. The deeper it lies, the more it is '
                          'worth. Breathe in, and you swim up. Before each dive, count down with three easy breaths.\n\n$_care',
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
                Text(_d is BeastieRescue ? 'Everyone is safe' : (_place == 0 ? 'Your best dive yet' : 'Back on the boat'), style: words(18, fade: 0.85)),
                Text('${_d.score}', style: words(44, weight: FontWeight.w800)),
                Text(
                  switch (_d) {
                    final BeastieRescue d => '${d.rescued} beasties freed in ${d.dives} dives',
                    final Diver d when d.treasures.isNotEmpty =>
                      '${d.treasures.length} ${d.treasures.length == 1 ? 'treasure' : 'treasures'}, the deepest from ${d.deepest.round()} m',
                    _ => 'No treasure this time',
                  },
                  textAlign: TextAlign.center,
                  style: words(15, fade: 0.75),
                ),
                if (_d case final Diver d when d.treasures.isNotEmpty) ...[
                  const SizedBox(height: 14),
                  SizedBox(
                    height: 46,
                    width: double.infinity,
                    child: CustomPaint(painter: _HaulPainter([for (final (k, _) in d.treasures) k])),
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
