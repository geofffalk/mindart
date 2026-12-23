import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'beastie.dart';
import 'beastie_figure.dart';
import 'kids_ritual.dart';
import 'kids_widgets.dart';

/// Exercise 6, Squeeze and flop (progressive muscle relaxation for
/// children). As their beastie, the child squeezes one part of the body
/// tight, holds it, then lets it flop: hands, shoulders, face, tummy, toes.
/// The beastie scrunches down and trembles while squeezing, then flops
/// loose with a bounce and a sigh. No colours, no feelings: just tight,
/// then loose.
class SqueezeScreen extends StatefulWidget {
  final Beastie beastie;
  const SqueezeScreen({super.key, required this.beastie});

  static const title = 'Squeeze and flop';
  static const exerciseId = 1008;

  /// Each part: what to squeeze, and how to let it go.
  static const parts = <(String, String)>[
    ('Squeeze your hands into tight fists.', 'And flop! Let your hands go floppy.'),
    ('Lift your shoulders right up to your ears.', 'And flop! Let them drop.'),
    ('Scrunch up your whole face.', 'And flop! Let your face go soft.'),
    ('Make your tummy hard, like a drum.', 'And flop! Let it go soft.'),
    ('Curl your toes up tight.', 'And flop! Let your feet go loose.'),
  ];

  static const squeeze = Duration(seconds: 5), flop = Duration(seconds: 5);

  @override
  State<SqueezeScreen> createState() => _SqueezeScreenState();
}

class _SqueezeScreenState extends State<SqueezeScreen> with TickerProviderStateMixin, KidsTimers {
  /// Which part (-1: not started; parts.length: done), and squeezing or flopping.
  int _part = -1;
  bool _squeezing = false;
  late final KidsRitual _ritual = KidsRitual(this, pauser: pauser);
  late final AnimationController _phase = pausable(AnimationController(vsync: this, duration: SqueezeScreen.squeeze));
  late final AnimationController _shake = pausable(
      AnimationController(vsync: this, duration: const Duration(milliseconds: 120))..repeat(reverse: true),
      repeat: true,
      reverse: true);

  @override
  void initState() {
    super.initState();
    after(const Duration(milliseconds: 3500), () => _next(0));
  }

  void _next(int i) {
    if (i >= SqueezeScreen.parts.length) {
      setState(() => _part = i);
      _ritual.finish(after: const Duration(milliseconds: 2500));
      return;
    }
    setState(() {
      _part = i;
      _squeezing = true;
    });
    _phase
      ..duration = SqueezeScreen.squeeze
      ..forward(from: 0);
    after(SqueezeScreen.squeeze, () {
      setState(() => _squeezing = false);
      _phase
        ..duration = SqueezeScreen.flop
        ..forward(from: 0);
      after(SqueezeScreen.flop, () => _next(i + 1));
    });
  }

  @override
  void dispose() {
    _ritual.dispose();
    _phase.dispose();
    _shake.dispose();
    super.dispose();
  }

  // The words, all in one place (to be voiced). The child is the beastie: "you".
  String get _words => _part < 0
      ? "Let's squeeze and flop, like a rag doll."
      : _part >= SqueezeScreen.parts.length
          ? _ritual.stepOutWords ?? 'All floppy and loose. Nice work.'
          : _squeezing
              ? SqueezeScreen.parts[_part].$1
              : SqueezeScreen.parts[_part].$2;

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: Listenable.merge([_ritual.changes, _phase, _shake]),
        builder: (context, _) {
          final going = _part >= 0 && _part < SqueezeScreen.parts.length;
          final p = _phase.value;
          // squeezing: scrunched down and wider, trembling more as it's held;
          // flopping: a loose bounce back, a lean, settling
          double sx = 1, sy = 1, lean = 0;
          if (going && _squeezing) {
            final tight = Curves.easeOut.transform(math.min(1, p * 3));
            // (a real scrunch: squashed down and out, shaking with effort)
            sx = 1 + 0.11 * tight;
            sy = 1 - 0.17 * tight;
            lean = (_shake.value - 0.5) * 0.07 * tight;
          } else if (going) {
            final b = Curves.elasticOut.transform(math.min(1, p * 1.6));
            sx = 1.11 - 0.13 * b + 0.02 * p;
            sy = 0.83 + 0.19 * b - 0.02 * p;
            lean = 0.06 * math.sin(math.min(1, p * 1.2) * math.pi / 2) * (_part.isEven ? 1 : -1);
          }
          return KidsStage(
            wiggle: _ritual.wiggle,
            pauser: !going && _part >= 0 && _ritual.steppedOut ? null : pauser,
            title: SqueezeScreen.title,
            words: _words,
            controlsKey: going ? 'squeeze' : _part < 0 ? 'start' : 'done ${_ritual.steppedOut}',
            stage: FractionallySizedBox(
              heightFactor: 0.9,
              alignment: Alignment.bottomCenter,
              child: Stack(fit: StackFit.expand, clipBehavior: Clip.none, children: [
                Transform(
                  key: const ValueKey('squeeze-body'),
                  alignment: Alignment.bottomCenter,
                  transform: Matrix4.identity()
                    ..rotateZ(lean)
                    ..scaleByDouble(sx, sy, 1, 1),
                  child: BeastieFigure(beastie: widget.beastie),
                ),
                // a sigh as it flops
                if (going && !_squeezing)
                  IgnorePointer(child: CustomPaint(key: const ValueKey('sigh'), painter: _SighPainter(p, widget.beastie))),
              ]),
            ),
            controls: going
                ? _Parts(at: _part)
                : _part >= 0 && _ritual.steppedOut
                    ? Align(alignment: Alignment.bottomCenter, child: KidsButton(label: 'Back home', onTap: () => Navigator.of(context).pop()))
                    : const SizedBox.shrink(),
          );
        },
      );
}

/// Puffs of breath rising from the beastie's mouth as it flops.
class _SighPainter extends CustomPainter {
  final double t;
  final Beastie beastie;
  _SighPainter(this.t, this.beastie);

  @override
  void paint(Canvas canvas, Size size) {
    final s = beastie.size;
    final k = math.min(size.width / s.width, size.height / s.height);
    final origin = Offset((size.width - s.width * k) / 2, (size.height - s.height * k) / 2);
    final mouth = origin + beastie.mouth * k;
    for (var i = 0; i < 4; i++) {
      final p = (t * 1.5 - i * 0.18).clamp(0.0, 1.0);
      if (p <= 0 || p >= 1) continue;
      final at = mouth + Offset(math.sin(p * 4 + i) * 12 * k * 4, -p * size.height * 0.35);
      canvas.drawCircle(at, (6 + 14 * p) * k * 3, Paint()..color = Colors.white.withValues(alpha: 0.7 * (1 - p)));
    }
  }

  @override
  bool shouldRepaint(_SighPainter old) => old.t != t;
}

/// The parts, one dot each, the ones done filled.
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
