import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'child_body.dart';
import 'kids_widgets.dart';

/// Pause, as a skill (review #32, after InsideU's "Powerful Pause"): when a
/// feeling gets big you can stop, notice your body, and take one slow
/// breath. The Pause button in every exercise is this same thing.
class PauseSkillScreen extends StatefulWidget {
  const PauseSkillScreen({super.key});

  static const title = 'Pause';

  @override
  State<PauseSkillScreen> createState() => _PauseSkillScreenState();
}

enum _Step { big, stop, notice, breathe, done }

class _PauseSkillScreenState extends State<PauseSkillScreen> with TickerProviderStateMixin, KidsTimers {
  _Step _step = _Step.big;
  late final AnimationController _breath = pausable(AnimationController(vsync: this, duration: const Duration(seconds: 9)));

  @override
  void initState() {
    super.initState();
    after(const Duration(seconds: 5), () => setState(() => _step = _Step.stop));
    after(const Duration(seconds: 9), () => setState(() => _step = _Step.notice));
    after(const Duration(seconds: 17), () {
      setState(() => _step = _Step.breathe);
      _breath.forward(from: 0);
    });
    after(const Duration(seconds: 28), () => setState(() => _step = _Step.done));
  }

  @override
  void dispose() {
    _breath.dispose();
    super.dispose();
  }

  // The words, all in one place (to be voiced).
  String get _words => switch (_step) {
        _Step.big => 'When a feeling gets really big, you can pause.',
        _Step.stop => 'First, stop. Stay still for a moment.',
        _Step.notice => 'Notice your body. What is it doing?',
        _Step.breathe => 'Now take one slow breath, in… and out.',
        _Step.done => "That's a pause. You can do it any time, anywhere.",
      };

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _breath,
        builder: (context, _) {
          final t = _breath.value;
          final full = t < 4 / 9 ? Curves.easeInOut.transform(t * 9 / 4) : 1 - Curves.easeInOut.transform((t - 4 / 9) * 9 / 5);
          return KidsStage(
            title: PauseSkillScreen.title,
            pauser: _step == _Step.done ? null : pauser,
            words: _words,
            controlsKey: _step == _Step.done,
            stage: ChildBodyFigure(
              key: const ValueKey('pause-body'),
              pose: {'tummyOut': _step == _Step.breathe ? full : 0},
              lit: switch (_step) {
                _Step.notice => {for (final p in ChildBody.parts) p: const PartLight(0.35)},
                _Step.breathe => {'tummy': PartLight(0.3 + 0.5 * full), 'chest': PartLight(0.2 + 0.2 * math.min(1, full))},
                _ => const {},
              },
            ),
            controls: _step == _Step.done
                ? Align(alignment: Alignment.bottomCenter, child: KidsButton(label: 'Back home', onTap: () => Navigator.of(context).pop()))
                : const SizedBox.shrink(),
          );
        },
      );
}
