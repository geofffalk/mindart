import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import 'beastie.dart';
import 'beastie_figure.dart';
import 'kids_app.dart';
import 'kids_ritual.dart';
import 'kids_widgets.dart';

/// Exercise 5, Glow scan: a body scan for children. As their beastie, a
/// soft glow travels slowly up through them from the feet to the top of
/// the head, and the guide names each part as it gets there: just noticing
/// it, nothing to do or feel. The glow is the beastie's own colour (no
/// colour stands for a feeling).
class GlowScanScreen extends StatefulWidget {
  final Beastie beastie;
  const GlowScanScreen({super.key, required this.beastie});

  static const title = 'Glow scan';
  static const exerciseId = 1007;

  /// Each stop on the way up: its words, and where the glow is (as shares
  /// down the beastie's body, from its outline and anchors; see [_at]).
  static const parts = <(String, String)>[
    ('feet', 'Notice your feet.'),
    ('legs', 'Now your legs.'),
    ('tummy', 'Your tummy.'),
    ('chest', 'Your chest, going up and down as you breathe.'),
    ('arms', 'Your arms, all the way to your hands.'),
    ('shoulders', 'Your shoulders.'),
    ('face', 'Your face.'),
    ('head', 'And the very top of your head.'),
  ];

  /// How long the glow stays at each part.
  static const stay = Duration(seconds: 6);

  @override
  State<GlowScanScreen> createState() => _GlowScanScreenState();
}

class _GlowScanScreenState extends State<GlowScanScreen> with TickerProviderStateMixin, KidsTimers {
  /// The stop the glow is at (-1: not started; parts.length: done).
  int _at = -1;
  late final KidsRitual _ritual = KidsRitual(this);

  /// The glow moving from one part up to the next.
  late final AnimationController _move = AnimationController(vsync: this, duration: const Duration(milliseconds: 1400));
  Offset? _from, _to;
  late final AnimationController _pulse = AnimationController(vsync: this, duration: const Duration(seconds: 4))..repeat();

  @override
  void initState() {
    super.initState();
    // (the body's outline, for where each part is)
    BeastieImages.bounds(widget.beastie.bodyAsset).then((_) => mounted ? setState(() {}) : null);
    BeastieImages.feet(widget.beastie.bodyAsset).then((_) => mounted ? setState(() {}) : null);
    after(const Duration(milliseconds: 2500), () => _go(0));
  }

  void _go(int i) {
    if (i >= GlowScanScreen.parts.length) {
      setState(() => _at = i);
      _ritual.finish(after: const Duration(milliseconds: 2500));
      return;
    }
    setState(() {
      _from = _to ?? _point(GlowScanScreen.parts.first.$1);
      _to = _point(GlowScanScreen.parts[i].$1);
      _at = i;
    });
    _move.forward(from: 0);
    after(GlowScanScreen.stay, () => _go(i + 1));
  }

  @override
  void dispose() {
    _ritual.dispose();
    _move.dispose();
    _pulse.dispose();
    super.dispose();
  }

  /// Where [part] is on the beastie (image pixels): each stop at least a
  /// little above the one before (whatever a made beastie's shape).
  Offset _point(String part) {
    var y = double.infinity;
    Offset? found;
    for (final (p, _) in GlowScanScreen.parts) {
      final at = _rawPoint(p);
      if (p == 'arms') {
        if (p == part) found = at;
        continue;
      }
      y = math.min(at.dy, y - widget.beastie.size.height * 0.03);
      if (p == part) found = Offset(at.dx, y);
    }
    return found!;
  }

  Offset _rawPoint(String part) {
    final b = widget.beastie;
    final s = b.size;
    final box = BeastieImages.boundsNow(b.bodyAsset) ?? const ui.Rect.fromLTRB(0.15, 0.08, 0.85, 0.95);
    final ground = (BeastieImages.feetNow(b.bodyAsset)?.$1 ?? box.bottom) * s.height;
    final tummy = beastieTummy(b);
    final x = s.width / 2;
    return switch (part) {
      'feet' => Offset(x, ground - s.height * 0.04),
      'legs' => Offset(x, tummy.dy + (ground - tummy.dy) * 0.62),
      'tummy' => tummy,
      'chest' => Offset(x, b.mouth.dy + (tummy.dy - b.mouth.dy) * 0.55),
      'arms' => Offset(box.right * s.width - s.width * 0.06, b.mouth.dy + (tummy.dy - b.mouth.dy) * 0.8),
      'shoulders' => Offset(x, b.mouth.dy + (tummy.dy - b.mouth.dy) * 0.25),
      'face' => b.mouth - Offset(0, b.mouthSize.height * 1.2),
      _ => Offset(x, box.top * s.height + s.height * 0.05),
    };
  }

  // The words, all in one place (to be voiced). The child is the beastie: "you".
  String get _words => _at < 0
      ? "Let's send a soft glow through you, from your feet to your head."
      : _at >= GlowScanScreen.parts.length
          ? _ritual.stepOutWords ?? 'All of you, glowing softly. Nice work.'
          : GlowScanScreen.parts[_at].$2;

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: Listenable.merge([_ritual.changes, _move, _pulse]),
        builder: (context, _) {
          final done = _at >= GlowScanScreen.parts.length;
          final glowing = _at >= 0 && !done;
          final at = glowing ? Offset.lerp(_from, _to, Curves.easeInOut.transform(_move.value)) : null;
          // the arms: the glow spreads wider (both arms and hands)
          final wide = glowing && GlowScanScreen.parts[_at].$1 == 'arms';
          final breathe = 0.5 - 0.5 * math.cos(_pulse.value * 2 * math.pi);
          return KidsStage(
            wiggle: _ritual.wiggle,
            title: GlowScanScreen.title,
            words: _words,
            controlsKey: done ? 'done ${_ritual.steppedOut}' : 'scan',
            stage: FractionallySizedBox(
              heightFactor: 0.92,
              alignment: Alignment.bottomCenter,
              child: BeastieFigure(
                key: const ValueKey('glow-beastie'),
                beastie: widget.beastie,
                touch: at,
                touchSpread: glowing ? (wide ? 0.42 : 0.2) + 0.04 * breathe : 0,
                touchLight: glowing ? 0.55 + 0.25 * breathe : 0,
              ),
            ),
            controls: done && _ritual.steppedOut
                ? Align(alignment: Alignment.bottomCenter, child: KidsButton(label: 'Back home', onTap: () => Navigator.of(context).pop()))
                : _Stops(at: _at),
          );
        },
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
