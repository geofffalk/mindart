import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../widgets/puffy.dart';
import 'beastie.dart';
import 'beastie_figure.dart';
import 'breath_magic.dart';
import 'kids_app.dart';
import 'kids_ritual.dart';
import 'kids_widgets.dart';

/// Exercise 4, Balloon belly: five slow breaths with the beastie. Its body
/// fills like a balloon on the in-breath (4 counts) and empties on the
/// out-breath (5 counts), with the count shown big. No feeling is asked.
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

enum _Step { breathing, done }

class _BalloonScreenState extends State<BalloonScreen> with TickerProviderStateMixin, KidsTimers {
  _Step _step = _Step.breathing;
  /// Stepping back out of the beastie at the end (it's become, and chosen,
  /// on the way in: [ChooseBeastie]).
  late final KidsRitual _ritual = KidsRitual(this, pauser: pauser);

  @override
  void initState() {
    super.initState();
    _clock.forward(from: 0); // the breaths begin by themselves
  }

  /// This session's magic: its seed, and the order the kinds come in.
  int _seed = DateTime.now().microsecondsSinceEpoch & 0x7fffffff;
  late List<BreathToy> _order = shuffledToys(_seed);

  void _again() {
    _ritual.stepOut.value = 0;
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
      _ritual.finish();
    }));

  @override
  void dispose() {
    _ritual.dispose();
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
        _Step.breathing => inward
            ? (breath == 0 ? 'Put a hand on your tummy. Breathe in through your nose.' : 'Breathe in through your nose. Feel your tummy puff up.')
            : 'Blow out slowly, like blowing bubbles. Feel it go down.',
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
          pauser: breathing ? pauser : null,
          title: BalloonScreen.title,
          words: _words(now.inward, now.breath),
          controlsKey: _step == _Step.done ? 'done ${_ritual.steppedOut}' : _step,
          // the beastie a little to the left: its breath toy stands to its
          // right
          stage: LayoutBuilder(builder: (context, c) {
            final b = widget.beastie;
            final h = c.maxHeight * 0.8;
            final k = math.min(c.maxWidth * 0.68 / b.size.width, h / b.size.height);
            final box = Rect.fromLTWH(c.maxWidth * 0.04, c.maxHeight - b.size.height * k, b.size.width * k, b.size.height * k);
            final mouth = box.topLeft + b.mouth * k;
            final blowing = breathing && !now.inward;
            return Stack(clipBehavior: Clip.none, children: [
              Positioned.fromRect(
                rect: box,
                child: BeastieFigure(
                  beastie: b,
                  belly: breathing ? now.full : 0,
                  idle: !breathing,
                  // a small round mouth as it blows
                  mouthOpen: blowing ? 0.32 * math.sin(math.pi * math.min(1, now.phase * 1.2)) : 0,
                ),
              ),
              // (at the end, the row of toys stays: a little reward)
              Positioned.fill(
                  child: IgnorePointer(
                    child: CustomPaint(
                      key: ValueKey(breathing ? 'breath-toys' : 'breath-toys-done'),
                      painter: BreathToysPainter(
                        mouth: mouth,
                        reach: b.size.height * k,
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
            child: Puffy(colour: i < done ? KidsColours.go : KidsColours.card, radius: 12, depth: 3),
          ),
      ]);
}
