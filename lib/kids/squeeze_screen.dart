import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'child_body.dart';
import 'kids_widgets.dart';

/// Exercise 6, Squeeze and flop (progressive muscle relaxation for children,
/// after Koeppen: the lemons and the turtle are in the words only). On the
/// child's own body (review, 23 Dec 2026), one part at a time: the figure
/// SHOWS the squeeze gently, at about half strength, over a couple of
/// seconds (fists close, shoulders rise part way, a mild scrunch; no
/// straining, no trembling), then goes quiet for the rest of the hold so
/// attention goes to the child's own body, not the phone. Letting go is the
/// big moment: the part opens, drops and softens, its light spreading out,
/// then time to notice how it feels. Hands twice.
class SqueezeScreen extends StatefulWidget {
  const SqueezeScreen({super.key});

  static const title = 'Squeeze and flop';
  static const exerciseId = 1008;

  /// Each squeeze: the part lit, the pose and how far the figure shows it,
  /// what to squeeze, how to let go, and what to notice.
  static const parts = <({String part, String pose, double show, String squeeze, String letGo, String notice})>[
    (
      part: 'hands', pose: 'fists', show: 0.9,
      squeeze: 'Pretend to squeeze a lemon in each hand. Squeeze, squeeze…',
      letGo: 'And drop the lemons. Let your hands go soft and floppy.',
      notice: 'Notice how your hands feel now.',
    ),
    (
      part: 'hands', pose: 'fists', show: 0.9,
      squeeze: 'Once more: squeeze the juice out of the lemons.',
      letGo: 'And drop them. Feel how soft your hands are.',
      notice: 'Notice how different they feel.',
    ),
    (
      part: 'shoulders', pose: 'shouldersUp', show: 0.75,
      squeeze: 'Be a turtle: pull your shoulders up towards your ears.',
      letGo: 'And pop back out. Let your shoulders sink down.',
      notice: 'Notice how your shoulders feel now.',
    ),
    (
      part: 'face', pose: 'scrunch', show: 0.6,
      squeeze: 'Scrunch up your face, like you smelled something funny.',
      letGo: 'And let it go smooth and soft.',
      notice: 'Notice how your face feels now.',
    ),
    (
      part: 'tummy', pose: 'tummyTight', show: 0.7,
      squeeze: 'Make your tummy tight and strong, like a drum.',
      letGo: 'And let your tummy go soft.',
      notice: 'Notice your tummy moving as you breathe.',
    ),
    (
      part: 'feet', pose: 'toesCurled', show: 0.8,
      squeeze: 'Squish your toes down into some squishy mud.',
      letGo: 'And step out. Let your feet go loose.',
      notice: 'Notice how your feet feel now.',
    ),
  ];

  /// The squeeze said and shown (the figure eases in over [ease], after the
  /// line has begun), then held quietly; letting go, then noticing. Each
  /// long enough for its line to be heard whole.
  static const show = Duration(milliseconds: 5200), ease = Duration(milliseconds: 2500);
  static const hold = Duration(milliseconds: 4600);
  static const letGo = Duration(milliseconds: 5600), notice = Duration(seconds: 9);

  @override
  State<SqueezeScreen> createState() => _SqueezeScreenState();
}

enum _Phase { start, safe, squeeze, hold, letGo, notice, done }

class _SqueezeScreenState extends State<SqueezeScreen> with TickerProviderStateMixin, KidsTimers {
  int _part = 0;
  _Phase _phase = _Phase.start;

  /// How tight the part is shown (0..1, eased in and released).
  late final AnimationController _tight =
      pausable(AnimationController(vsync: this, duration: SqueezeScreen.ease, reverseDuration: const Duration(milliseconds: 1400)));
  /// The light spreading out once it's let go.
  late final AnimationController _spread = pausable(AnimationController(vsync: this, duration: const Duration(seconds: 5)));

  @override
  void initState() {
    super.initState();
    after(const Duration(milliseconds: 6000), () => setState(() => _phase = _Phase.safe));
    after(const Duration(milliseconds: 11800), () => _next(0));
  }

  void _next(int i) {
    if (i >= SqueezeScreen.parts.length) {
      setState(() => _phase = _Phase.done);
      return;
    }
    setState(() {
      _part = i;
      _phase = _Phase.squeeze;
    });
    _spread.value = 0;
    _tight.value = 0;
    // (the line first; the figure shows it as the line goes on)
    after(const Duration(milliseconds: 1500), () => _tight.forward(from: 0));
    after(SqueezeScreen.show, () => setState(() => _phase = _Phase.hold));
    after(SqueezeScreen.show + SqueezeScreen.hold, () {
      setState(() => _phase = _Phase.letGo);
      _tight.reverse();
      _spread.forward(from: 0);
    });
    after(SqueezeScreen.show + SqueezeScreen.hold + SqueezeScreen.letGo, () => setState(() => _phase = _Phase.notice));
    after(SqueezeScreen.show + SqueezeScreen.hold + SqueezeScreen.letGo + SqueezeScreen.notice, () => _next(i + 1));
  }

  @override
  void dispose() {
    _tight.dispose();
    _spread.dispose();
    super.dispose();
  }

  // The words, all in one place (to be voiced).
  String get _words {
    final p = SqueezeScreen.parts[_part];
    return switch (_phase) {
      _Phase.start => "Put your phone down where you can still see it. Let's squeeze and let go.",
      _Phase.safe => 'Squeeze just a bit, not so hard it hurts. Keep breathing.',
      _Phase.squeeze => p.squeeze,
      _Phase.hold => 'Close your eyes if you like, and feel the squeeze.',
      _Phase.letGo => p.letGo,
      _Phase.notice => p.notice,
      _Phase.done => 'All soft and floppy. Nice work.',
    };
  }

  /// How each tensing is let go of, shown: the opposite shape.
  static const _release = {'fists': 'handsOpen', 'shouldersUp': 'shouldersDown', 'tummyTight': 'tummyOut'};

  bool get _going => _phase.index >= _Phase.squeeze.index && _phase != _Phase.done;

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: Listenable.merge([_tight, _spread]),
        builder: (context, _) {
          final p = SqueezeScreen.parts[_part];
          // shown gently: eased in, held still; let go with a small settle
          final letting = _phase == _Phase.letGo || _phase == _Phase.notice;
          final t = Curves.easeInOut.transform(_tight.value);
          final settle = letting ? -0.06 * math.sin(math.pi * _spread.value.clamp(0.0, 0.5) * 2) : 0.0;
          final w = _going ? (t * p.show + settle).clamp(-0.1, 1.0) : 0.0;
          final spread = Curves.easeOut.transform(_spread.value);
          final light = !_going
              ? null
              : letting
                  ? PartLight(0.75 - 0.4 * spread, spread: spread)
                  : PartLight(0.55 + 0.35 * t);
          return KidsStage(
            title: SqueezeScreen.title,
            pauser: _phase == _Phase.done ? null : pauser,
            words: _words,
            controlsKey: _phase == _Phase.done ? 'done' : 'squeeze',
            stage: ChildBodyFigure(
              key: const ValueKey('squeeze-body'),
              pose: {
                if (p.pose != 'scrunch' && _going) p.pose: w,
                // let go: the part goes the other way a little (hands open
                // wide, shoulders drop low), then settles
                if (letting && _release[p.pose] != null) _release[p.pose]!: 0.8 * math.sin(math.pi * 0.75 * spread),
              },
              scrunch: p.pose == 'scrunch' && _going ? w.clamp(0.0, 1.0) : 0,
              lit: light == null ? const {} : {p.part: light},
            ),
            controls: _phase == _Phase.done
                ? Align(alignment: Alignment.bottomCenter, child: KidsButton(label: 'Back home', onTap: () => Navigator.of(context).pop()))
                : _Parts(at: _going ? _part : -1),
          );
        },
      );
}

/// The squeezes, one dot each, the ones done filled.
class _Parts extends StatelessWidget {
  final int at;
  const _Parts({required this.at});

  @override
  Widget build(BuildContext context) => Center(
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          for (var i = 0; i < SqueezeScreen.parts.length; i++)
            AnimatedContainer(
              duration: const Duration(milliseconds: 300),
              margin: const EdgeInsets.symmetric(horizontal: 6),
              width: i == at ? 22 : 16,
              height: i == at ? 22 : 16,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: i <= at ? const Color(0xFFFF6B4A) : Colors.white,
                border: Border.all(color: const Color(0xFFCBD6E2), width: 2),
              ),
            ),
        ]),
      );
}
