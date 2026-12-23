import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'child_body.dart';
import 'kids_app.dart';
import 'kids_widgets.dart';

/// Exercise 5, Glow scan: a body scan for children, on the child's own body
/// (review, 23 Dec 2026: a beastie has no shoulders or chest to light, and
/// the old halo lit the legs for "arms"). A warm light comes into each part
/// in turn, from the feet up to the top of the head: the part itself lights,
/// shape-true, and stays faintly lit as the light moves on. Each stop has
/// time to notice (any feeling, or none, is fine), then the whole body glows.
class GlowScanScreen extends StatefulWidget {
  const GlowScanScreen({super.key});

  static const title = 'Glow scan';
  static const exerciseId = 1007;

  /// Each stop on the way up: the parts lit, the line naming it, and the
  /// noticing line after it.
  static const parts = <(List<String>, String, String)>[
    (['feet'], 'Notice your feet. Are they warm or cool? Heavy or light?', "Maybe you can't feel much at all. That's fine too."),
    (['legs'], 'Now your legs. What can you feel in them?', 'Tingly, heavy, or nothing much. All fine.'),
    (['tummy'], 'Your tummy. Feel it move as you breathe.', 'Just notice it, going in and out.'),
    (['chest'], 'Your chest, going up and down as you breathe.', 'Nothing to change. Just notice.'),
    (['shoulders'], 'Your shoulders. Are they up high or down low?', 'Just notice. There is no right answer.'),
    (['arms', 'hands'], 'Your arms, all the way down to your hands.', 'Can you feel your fingers?'),
    (['face'], 'Your face. Your cheeks, your mouth, your eyes.', 'Let it go soft, if it wants to.'),
    (['head'], 'And the very top of your head.', 'Warm, cool, or nothing at all: all fine.'),
  ];

  /// How long the light stays at each part (the second line half way).
  static const stay = Duration(seconds: 18);
  static const whole = Duration(seconds: 10);

  @override
  State<GlowScanScreen> createState() => _GlowScanScreenState();
}

class _GlowScanScreenState extends State<GlowScanScreen> with TickerProviderStateMixin, KidsTimers {
  /// The stop the light is at (-1: not started; parts.length: all of you;
  /// parts.length + 1: done).
  int _at = -1;
  bool _noticing = false;

  /// The light coming into the part (0..1), and a slow breath in it.
  late final AnimationController _come = pausable(AnimationController(vsync: this, duration: const Duration(milliseconds: 2200)));
  late final AnimationController _pulse =
      pausable(AnimationController(vsync: this, duration: const Duration(seconds: 5))..repeat(), repeat: true);

  @override
  void initState() {
    super.initState();
    after(const Duration(milliseconds: 5500), () => _go(0));
  }

  void _go(int i) {
    setState(() {
      _at = i;
      _noticing = false;
    });
    if (i > GlowScanScreen.parts.length) return;
    _come.forward(from: 0);
    if (i == GlowScanScreen.parts.length) {
      after(GlowScanScreen.whole, () => _go(i + 1));
      return;
    }
    after(GlowScanScreen.stay ~/ 2, () => setState(() => _noticing = true));
    after(GlowScanScreen.stay, () => _go(i + 1));
  }

  @override
  void dispose() {
    _come.dispose();
    _pulse.dispose();
    super.dispose();
  }

  bool get _done => _at > GlowScanScreen.parts.length;
  bool get _whole => _at == GlowScanScreen.parts.length;

  // The words, all in one place (to be voiced).
  String get _words => _at < 0
      ? "Let's send a warm glow up through your body, feet to head."
      : _done
          ? 'Nice work. You can come back to this any time.'
          : _whole
              ? 'Now your whole self, all at once.'
              : _noticing
                  ? GlowScanScreen.parts[_at].$3
                  : GlowScanScreen.parts[_at].$2;

  /// What's lit: the part the light is at, coming in; the parts it has
  /// passed, faintly; at the end, all of the body.
  Map<String, PartLight> get _lit {
    final breathe = 0.5 - 0.5 * math.cos(_pulse.value * 2 * math.pi);
    final come = Curves.easeInOut.transform(_come.value);
    final out = <String, PartLight>{};
    if (_at < 0) return out;
    if (_whole || _done) {
      final s = _done ? 0.55 : (0.55 + 0.1 * breathe) * come;
      // (all of it, the pelvis too: never a band left out)
      return {'body': PartLight(s)};
    }
    for (var i = 0; i < _at; i++) {
      for (final p in GlowScanScreen.parts[i].$1) {
        out[p] = const PartLight(0.16);
      }
    }
    for (final p in GlowScanScreen.parts[_at].$1) {
      out[p] = PartLight(0.8 + 0.12 * breathe, reveal: come);
    }
    return out;
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: Listenable.merge([_come, _pulse]),
        builder: (context, _) => KidsStage(
          title: GlowScanScreen.title,
          pauser: _done ? null : pauser,
          words: _words,
          controlsKey: _done ? 'done' : 'scan',
          stage: ChildBodyFigure(key: const ValueKey('glow-body'), lit: _lit),
          controls: _done
              ? Align(alignment: Alignment.bottomCenter, child: KidsButton(label: 'Back home', onTap: () => Navigator.of(context).pop()))
              : _Stops(at: _at),
        ),
      );
}

/// The way up, as a row of dots (one per part), the ones passed filled.
class _Stops extends StatelessWidget {
  final int at;
  const _Stops({required this.at});

  @override
  Widget build(BuildContext context) => Center(
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          for (var i = 0; i < GlowScanScreen.parts.length; i++)
            AnimatedContainer(
              duration: const Duration(milliseconds: 300),
              margin: const EdgeInsets.symmetric(horizontal: 5),
              width: i == at ? 20 : 14,
              height: i == at ? 20 : 14,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: i <= at ? KidsColours.go : Colors.white,
                border: Border.all(color: KidsColours.edge, width: 2),
              ),
            ),
        ]),
      );
}
