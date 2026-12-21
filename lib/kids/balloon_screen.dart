import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'beastie.dart';
import 'beastie_figure.dart';
import 'kids_app.dart';
import 'kids_ritual.dart';
import 'kids_widgets.dart';

/// Exercise 4, Balloon belly: five slow breaths with the beastie. Its body
/// fills like a balloon on the in-breath (4 counts) and empties on the
/// out-breath (5 counts), with the count shown big. No feeling is asked.
class BalloonScreen extends StatefulWidget {
  final Beastie beastie;
  const BalloonScreen({super.key, required this.beastie});

  static const title = 'Balloon belly';
  static const breaths = 5;
  static const inCounts = 4, outCounts = 5;

  @override
  State<BalloonScreen> createState() => _BalloonScreenState();
}

enum _Step { become, breathing, done }

class _BalloonScreenState extends State<BalloonScreen> with TickerProviderStateMixin {
  _Step _step = _Step.become;
  /// Becoming the beastie (short: this is a breathing exercise already),
  /// then the breaths begin by themselves; stepping back out at the end.
  late final KidsRitual _ritual = KidsRitual(this, breaths: 0, onBecome: () {
    if (mounted) _start();
  });

  @override
  void initState() {
    super.initState();
    _ritual.startBecome();
  }

  void _again() {
    setState(() => _step = _Step.become);
    _ritual.startBecome();
  }

  static const _count = Duration(seconds: 1);
  static final _breath = _count * (BalloonScreen.inCounts + BalloonScreen.outCounts);
  late final AnimationController _clock = AnimationController(vsync: this, duration: _breath * BalloonScreen.breaths)
    ..addStatusListener((s) {
      if (s != AnimationStatus.completed || !mounted) return;
      setState(() => _step = _Step.done);
      _ritual.finish();
    });

  @override
  void dispose() {
    _ritual.dispose();
    _clock.dispose();
    super.dispose();
  }

  void _start() {
    setState(() => _step = _Step.breathing);
    _clock.forward(from: 0);
  }

  /// Where the breathing is: which breath (0..4), breathing in or out, the
  /// count (1..), and how full the balloon is (0..1).
  ({int breath, bool inward, int count, double full}) get _now {
    final secs = _clock.value * _clock.duration!.inMilliseconds / 1000;
    final per = (BalloonScreen.inCounts + BalloonScreen.outCounts).toDouble();
    final breath = math.min(BalloonScreen.breaths - 1, secs ~/ per);
    final t = secs - breath * per;
    final inward = t < BalloonScreen.inCounts;
    final count = inward ? t.floor() + 1 : (t - BalloonScreen.inCounts).floor() + 1;
    final full = inward
        ? Curves.easeInOut.transform(t / BalloonScreen.inCounts)
        : 1 - Curves.easeInOut.transform(((t - BalloonScreen.inCounts) / BalloonScreen.outCounts).clamp(0.0, 1.0));
    return (breath: breath, inward: inward, count: math.min(count, inward ? BalloonScreen.inCounts : BalloonScreen.outCounts), full: full);
  }

  // The words, all in one place (to be voiced).
  String _words(bool inward) => switch (_step) {
        _Step.become => _ritual.becomeWords,
        _Step.breathing => inward ? 'Breathe in…' : 'And out…',
        _Step.done => _ritual.stepOutWords ?? 'Five balloon breaths. Nice work.',
      };

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: Listenable.merge([_clock, _ritual.changes]),
      builder: (context, _) {
        final now = _now;
        final breathing = _step == _Step.breathing;
        return KidsStage(
          wiggle: _ritual.wiggle,
          overlay: _step == _Step.become ? BecomePrint(ritual: _ritual, beastie: widget.beastie, heightFactor: 0.88) : null,
          title: BalloonScreen.title,
          words: _words(now.inward),
          controlsKey: _step == _Step.done ? 'done ${_ritual.steppedOut}' : _step,
          stage: FractionallySizedBox(
            // room above it to grow into
            heightFactor: 0.88,
            alignment: Alignment.bottomCenter,
            child: BeastieFigure(
              beastie: widget.beastie,
              belly: breathing ? now.full : 0,
              idle: !breathing,
              swell: _step == _Step.become ? _ritual.spring : 1,
              touch: beastieTummy(widget.beastie),
              touchSpread: _ritual.lit,
              touchLight: _step == _Step.become ? _ritual.light : 0,
            ),
          ),
          controls: switch (_step) {
            _Step.become => RitualSkip(_ritual),
            // the count, big, and the breaths done
            _Step.breathing => Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 200),
                  transitionBuilder: (child, a) =>
                      ScaleTransition(scale: Tween(begin: 1.25, end: 1.0).animate(a), child: FadeTransition(opacity: a, child: child)),
                  child: Text('${now.count}', key: ValueKey('${now.breath}${now.inward}${now.count}'), style: kidsHeading(56)),
                ),
                const SizedBox(height: 10),
                _dots(now.breath),
              ]),
            _Step.done when !_ritual.steppedOut => const SizedBox.shrink(),
            _Step.done => Column(mainAxisAlignment: MainAxisAlignment.end, children: [
                _dots(BalloonScreen.breaths),
                const SizedBox(height: 18),
                Row(children: [
                  Expanded(child: KidsButton(label: 'Again', quiet: true, onTap: _again)),
                  const SizedBox(width: 12),
                  Expanded(child: KidsButton(label: 'Back home', onTap: () => Navigator.of(context).pop())),
                ]),
              ]),
          },
        );
      },
    );
  }

  Widget _dots(int done) => Row(mainAxisAlignment: MainAxisAlignment.center, children: [
        for (var i = 0; i < BalloonScreen.breaths; i++)
          AnimatedContainer(
            duration: const Duration(milliseconds: 300),
            curve: Curves.easeOutBack,
            width: i < done ? 22 : 18,
            height: i < done ? 22 : 18,
            margin: const EdgeInsets.symmetric(horizontal: 5),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: KidsColours.ink, width: 2),
              color: i < done ? KidsColours.go : KidsColours.card,
            ),
          ),
      ]);
}
