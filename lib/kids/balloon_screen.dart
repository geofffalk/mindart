import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../widgets/puffy.dart';
import 'beastie.dart';
import 'beastie_figure.dart';
import 'breath_magic.dart';
import 'kids_app.dart';
import 'child_body.dart';
import 'child_body_data.dart';
import 'kids_widgets.dart';

/// Exercise 4, Balloon belly: five slow breaths. On the child's own body
/// (review, 23 Dec 2026) the tummy fills like a balloon on the in-breath (4
/// counts), lit and swelling at the sides, and empties on the out-breath (5
/// counts), with the count shown big; the chosen beastie is the child's
/// breathing buddy, resting on the tummy and rising and falling with it (the
/// classroom "breathing buddies"). No feeling is asked.
/// Each breath has its own breath toy, a different one each time (a
/// dandelion, bubbles, a pinwheel, a feather, a paper boat, a kite): air
/// drifts in at its mouth as it breathes in, and as it blows out the toy
/// answers; the toys done wait small along the top.
class BalloonScreen extends StatefulWidget {
  final Beastie beastie;
  const BalloonScreen({super.key, required this.beastie});

  static const title = 'Balloon belly';
  static const breaths = 5;
  static const inCounts = 4, outCounts = 5;

  @override
  State<BalloonScreen> createState() => _BalloonScreenState();
}

enum _Step { ready, breathing, done }

class _BalloonScreenState extends State<BalloonScreen> with TickerProviderStateMixin, KidsTimers {
  _Step _step = _Step.ready;

  @override
  void initState() {
    super.initState();
    // the how, said once, then the breaths begin by themselves (the long
    // line in a 4 s breath was cut off)
    after(const Duration(milliseconds: 6500), () {
      setState(() => _step = _Step.breathing);
      _clock.forward(from: 0);
    });
  }

  /// This session's magic: its seed, and the order the kinds come in.
  int _seed = DateTime.now().microsecondsSinceEpoch & 0x7fffffff;
  late List<BreathToy> _order = shuffledToys(_seed);

  void _again() {
    // a fresh order of magic for the new round
    _seed = (_seed * 1103515245 + 12345) & 0x7fffffff;
    _order = shuffledToys(_seed);
    setState(() => _step = _Step.breathing);
    _clock.forward(from: 0);
  }

  static const _count = Duration(seconds: 1);
  static final _breath = _count * (BalloonScreen.inCounts + BalloonScreen.outCounts);
  late final AnimationController _clock = pausable(AnimationController(vsync: this, duration: _breath * BalloonScreen.breaths)
    ..addStatusListener((s) {
      if (s != AnimationStatus.completed || !mounted) return;
      setState(() => _step = _Step.done);
    }));

  @override
  void dispose() {
    _clock.dispose();
    super.dispose();
  }

  /// Where the breathing is: which breath (0..4), breathing in or out, the
  /// count (1..), and how full the balloon is (0..1).
  ({int breath, bool inward, int count, double full, double phase, double seconds}) get _now {
    final secs = _clock.value * _clock.duration!.inMilliseconds / 1000;
    final per = (BalloonScreen.inCounts + BalloonScreen.outCounts).toDouble();
    final breath = math.min(BalloonScreen.breaths - 1, secs ~/ per);
    final t = secs - breath * per;
    final inward = t < BalloonScreen.inCounts;
    final count = inward ? t.floor() + 1 : (t - BalloonScreen.inCounts).floor() + 1;
    final full = inward
        ? Curves.easeInOut.transform(t / BalloonScreen.inCounts)
        : 1 - Curves.easeInOut.transform(((t - BalloonScreen.inCounts) / BalloonScreen.outCounts).clamp(0.0, 1.0));
    final phase = inward ? t / BalloonScreen.inCounts : ((t - BalloonScreen.inCounts) / BalloonScreen.outCounts).clamp(0.0, 1.0);
    return (
      breath: breath,
      inward: inward,
      count: math.min(count, inward ? BalloonScreen.inCounts : BalloonScreen.outCounts),
      full: full,
      phase: phase,
      seconds: secs,
    );
  }

  // The words, all in one place (to be voiced).
  // (belly breathing taught: hand on the tummy, in through the nose, a
  // long slow blow; hard blowing tips anxious children into over-breathing)
  String _words(bool inward, int breath) => switch (_step) {
        _Step.ready => 'Hand on your tummy. In through your nose, then out slowly.',
        _Step.breathing => inward
            ? (breath == 0 ? 'In through your nose…' : 'Feel your tummy puff up…')
            : (breath == 0 ? 'Out slowly, like bubbles…' : 'And down it goes…'),
        _Step.done => 'Five balloon breaths. Nice work.',
      };

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _clock,
      builder: (context, _) {
        final now = _now;
        final breathing = _step == _Step.breathing;
        return KidsStage(
          pauser: _step == _Step.done ? null : pauser,
          title: BalloonScreen.title,
          words: _words(now.inward, now.breath),
          controlsKey: _step,
          // the beastie a little to the left: its breath toy stands to its
          // right
          // the body a little to the left: the breath toy stands to its right
          stage: LayoutBuilder(builder: (context, c) {
            final b = widget.beastie;
            final full = breathing ? now.full : 0.0;
            final box = ChildBody.fit(Size(c.maxWidth * 0.66, c.maxHeight), alignment: Alignment.bottomCenter);
            final k = box.width / ChildBody.size.width;
            final pts = ChildBody.points({'tummyOut': full});
            final tummy = ChildBody.part('tummy', pts).getBounds();
            final mouth = box.topLeft + Offset(childBodyFace.mouth.$1, childBodyFace.mouth.$2) * k;
            // the buddy on the tummy: as wide as the tummy, rising with it
            final bw = tummy.width * k * 0.9;
            final bh = bw * b.size.height / b.size.width;
            final buddyAt = box.topLeft + tummy.center * k - Offset(0, 6 * full * k + bh * 0.08);
            return Stack(clipBehavior: Clip.none, children: [
              Positioned.fromRect(
                rect: box,
                child: ChildBodyFigure(
                  key: const ValueKey('balloon-body'),
                  pose: {'tummyOut': full},
                  lit: {
                    'tummy': PartLight(0.35 + 0.5 * full, spread: 0.3 * full),
                    'chest': PartLight(0.15 + 0.2 * full),
                  },
                ),
              ),
              Positioned(
                left: buddyAt.dx - bw / 2,
                top: buddyAt.dy - bh / 2,
                width: bw,
                height: bh,
                child: Transform.scale(
                  scale: 1 + 0.1 * full,
                  child: BeastieFigure(key: const ValueKey('buddy'), beastie: b, belly: full, idle: !breathing),
                ),
              ),
              // (at the end, the row of toys stays: a little reward)
              Positioned.fill(
                  child: IgnorePointer(
                    child: CustomPaint(
                      key: ValueKey(breathing ? 'breath-toys' : 'breath-toys-done'),
                      painter: BreathToysPainter(
                        mouth: mouth,
                        reach: box.height * 0.8,
                        order: _order,
                        breath: breathing ? now.breath : _order.length,
                        inward: now.inward,
                        t: now.phase,
                        seconds: now.seconds,
                      ),
                    ),
                  ),
                ),
            ]);
          }),
          controls: switch (_step) {
            _Step.ready => const SizedBox.shrink(),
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
            child: Puffy(colour: i < done ? KidsColours.go : KidsColours.card, radius: 12, depth: 3),
          ),
      ]);
}
