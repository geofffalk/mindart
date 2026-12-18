import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'beastie.dart';
import 'beastie_figure.dart';
import 'kids_app.dart';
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

enum _Step { start, breathing, done }

class _BalloonScreenState extends State<BalloonScreen> with SingleTickerProviderStateMixin {
  _Step _step = _Step.start;
  static const _count = Duration(seconds: 1);
  static final _breath = _count * (BalloonScreen.inCounts + BalloonScreen.outCounts);
  late final AnimationController _clock = AnimationController(vsync: this, duration: _breath * BalloonScreen.breaths)
    ..addStatusListener((s) {
      if (s == AnimationStatus.completed && mounted) setState(() => _step = _Step.done);
    });

  @override
  void dispose() {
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
        _Step.start => "Let's breathe with your beastie. Its tummy fills up like a balloon, then lets the air out.",
        _Step.breathing => inward ? 'Breathe in…' : 'And out…',
        _Step.done => 'Five balloon breaths. Nice work.',
      };

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: AnimatedBuilder(
          animation: _clock,
          builder: (context, _) {
            final now = _now;
            final breathing = _step == _Step.breathing;
            return Column(children: [
              const KidsTopBar(BalloonScreen.title),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  // room above it to grow into
                  child: FractionallySizedBox(
                    heightFactor: 0.88,
                    alignment: Alignment.bottomCenter,
                    child: BeastieFigure(
                      beastie: widget.beastie,
                      belly: breathing ? now.full : 0,
                    ),
                  ),
                ),
              ),
              // the breaths done, and the count, big
              SizedBox(
                height: 64,
                child: breathing
                    ? Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                        Text('${now.count}', key: const ValueKey('balloon-count'), style: kidsHeading(52)),
                      ])
                    : null,
              ),
              Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                for (var i = 0; i < BalloonScreen.breaths; i++)
                  Container(
                    width: 18,
                    height: 18,
                    margin: const EdgeInsets.symmetric(horizontal: 5),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(color: KidsColours.ink, width: 2),
                      color: _step == _Step.done || (breathing && i < now.breath) ? KidsColours.go : KidsColours.card,
                    ),
                  ),
              ]),
              Padding(
                padding: const EdgeInsets.fromLTRB(22, 12, 22, 8),
                child: Text(_words(now.inward), textAlign: TextAlign.center, style: kidsHeading(24)),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
                child: switch (_step) {
                  _Step.start => KidsButton(label: 'Start', onTap: _start),
                  _Step.breathing => const SizedBox(height: 58),
                  _Step.done => Row(children: [
                      Expanded(child: KidsButton(label: 'Again', quiet: true, onTap: _start)),
                      const SizedBox(width: 12),
                      Expanded(child: KidsButton(label: 'Back home', onTap: () => Navigator.of(context).pop())),
                    ]),
                },
              ),
            ]);
          },
        ),
      ),
    );
  }
}
