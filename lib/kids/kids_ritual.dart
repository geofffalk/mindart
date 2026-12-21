import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'beastie.dart';
import 'kids_app.dart';
import 'kids_widgets.dart';

/// Stepping into the beastie and back out (user: the child must BECOME the
/// beastie, or it's only a creature outside them; drama therapy's role-in
/// and de-roling).
///
/// - Becoming (user: a finger on the beastie, with a fingerprint to help; a
///   hand on their own tummy was too abstract): they put a finger on the
///   print and hold. A ring fills round it, stars spiral in under the finger
///   and light spreads from it through the beastie, which breathes with
///   them; then, by itself, the magic (user): it flares and springs up, a
///   ring of light ripples out and stars burst. "Now you are your beastie."
///   Lifting the finger only pauses it.
/// - Stepping out: "Shake your hands out!" while the beastie wiggles; then
///   "Step back out. You're you again."
///
/// Each exercise about the child's own body runs one at its start and end
/// (not the worry monster: there the worry is what isn't them); the words are here, in one
/// place (to be voiced).
class KidsRitual {
  /// Breaths together while becoming (Balloon belly, a breathing exercise
  /// itself, has none).
  final int breaths;
  final VoidCallback onBecome;
  /// Stepped back out (after a moment with the words).
  final VoidCallback? onSteppedOut;

  /// [become] runs only while the finger is down; [hold] eases the belly and
  /// the light in and out as it's put down and lifted; [pulse] beckons.
  late final AnimationController become, hold, pulse, stepOut;

  static const _join = 1600, _breath = 4000, _arrive = 2800, _shake = 2600;

  KidsRitual(TickerProvider vsync, {required this.onBecome, this.onSteppedOut, this.breaths = 2}) {
    become = AnimationController(
        vsync: vsync, duration: Duration(milliseconds: _join + breaths * _breath + _arrive))
      ..addListener(_feel)
      ..addStatusListener((s) {
        if (s != AnimationStatus.completed) return;
        pulse.stop();
        onBecome();
      });
    hold = AnimationController(vsync: vsync, duration: const Duration(milliseconds: 350));
    pulse = AnimationController(vsync: vsync, duration: const Duration(milliseconds: 1500));
    stepOut = AnimationController(vsync: vsync, duration: const Duration(milliseconds: _shake + 400))
      ..addStatusListener((s) {
        if (s != AnimationStatus.completed || onSteppedOut == null) return;
        Future.delayed(const Duration(milliseconds: 1500), () {
          if (!_gone && stepOut.isCompleted) onSteppedOut!();
        });
      });
  }

  bool _gone = false;

  /// The exercise is over: its last words a moment, then the stepping out.
  void finish({Duration after = const Duration(milliseconds: 1800)}) {
    Future.delayed(after, () {
      if (!_gone) startStepOut();
    });
  }

  /// Rebuilds whatever shows the words, the belly, the print, the wiggle.
  Listenable get changes => Listenable.merge([become, hold, pulse, stepOut]);

  void dispose() {
    _gone = true;
    become.dispose();
    hold.dispose();
    pulse.dispose();
    stepOut.dispose();
  }

  double get _ms => become.value * become.duration!.inMilliseconds;
  int get _held => _join + breaths * _breath;

  /// Ready for the finger.
  void startBecome() {
    stepOut.value = 0;
    become.value = 0;
    hold.value = 0;
    _turn = 0;
    pulse.repeat();
  }

  /// The finger is down / lifted. Once they are the beastie it no longer
  /// matters.
  void press() {
    if (become.isCompleted || arrived) return;
    HapticFeedback.lightImpact();
    hold.forward();
    become.forward();
  }

  void lift() {
    if (arrived) return;
    become.stop();
    hold.reverse();
  }

  // a tick as each breath turns, a bump on becoming it
  int _turn = 0;
  void _feel() {
    final t = _ms - _join;
    final turn = t < 0 ? 0 : math.min(breaths * 2, t ~/ (_breath / 2)) + 1;
    if (turn <= _turn) return;
    _turn = turn;
    if (!arrived) {
      HapticFeedback.selectionClick();
      return;
    }
    // the magic, felt: a bump, and two softer after it
    HapticFeedback.heavyImpact();
    for (final (ms, buzz) in [(180, HapticFeedback.mediumImpact), (360, HapticFeedback.lightImpact)]) {
      Future.delayed(Duration(milliseconds: ms), () {
        if (!_gone) buzz();
      });
    }
  }

  /// Straight on (a child who knows it).
  void skip() {
    if (become.isCompleted) return;
    _turn = 1 << 20; // (quietly: no buzz)
    become.value = 1; // completes: onBecome
  }

  bool get holding => hold.status == AnimationStatus.forward || hold.isCompleted;

  /// Held long enough: the child is the beastie now.
  bool get arrived => _ms >= _held;

  /// How much of the hold is done (0..1): the ring round the finger.
  double get progress => (_ms / _held).clamp(0.0, 1.0);

  void startStepOut() {
    HapticFeedback.mediumImpact();
    stepOut.forward(from: 0);
  }

  bool get steppedOut => stepOut.isCompleted;

  /// The words while becoming.
  String get becomeWords {
    if (arrived) return 'Now you are your beastie.';
    if (!holding) {
      return _ms == 0 ? 'Put your finger on the print to become your beastie.' : 'Put your finger back to carry on.';
    }
    final b = _ms - _join;
    if (b < 0) return 'Keep it there…';
    return (b % _breath) < _breath / 2 ? 'Breathe in together…' : 'And out…';
  }

  /// How full the beastie's belly is while becoming (0..1); it settles when
  /// the finger is lifted.
  double get belly {
    final b = _ms - _join;
    if (b < 0 || arrived) return 0;
    final p = (b % _breath) / _breath; // 0..1 through one breath
    return Curves.easeInOut.transform(p < 0.5 ? p * 2 : 2 - p * 2) * hold.value;
  }

  /// How far the light has spread from the finger (0..1), and how bright.
  double get lit => progress;
  double get light {
    if (!arrived) return hold.value;
    // flaring as they become it, then settling
    final a = magic;
    return a < 0.12 ? 1 + 0.4 * a / 0.12 : 1.4 * (1 - Curves.easeInOut.transform(((a - 0.12) / 0.6).clamp(0.0, 1.0)));
  }

  /// The magic of becoming it, 0..1 (0: not yet).
  double get magic => ((_ms - _held) / _arrive).clamp(0.0, 1.0);

  /// How far the finger has been held (ms), for the stars streaming in.
  double get heldMs => math.min(_ms, _held.toDouble());

  /// The beastie's squash and spring as they become it.
  double get spring {
    final a = magic;
    if (a <= 0 || a >= 1) return 1;
    return 1 - 0.2 * math.exp(-5.5 * a) * math.cos(a * 22) * (a < 0.03 ? a / 0.03 : 1);
  }

  /// The words while stepping out (null: not stepping out).
  String? get stepOutWords {
    if (!stepOut.isAnimating && !stepOut.isCompleted) return null;
    return stepOut.value * stepOut.duration!.inMilliseconds < _shake
        ? 'Shake your hands out!'
        : 'Step back out. You\'re you again.';
  }

  /// The beastie's shake while stepping out (an angle).
  double get wiggle {
    final ms = stepOut.value * stepOut.duration!.inMilliseconds;
    if (!stepOut.isAnimating || ms > _shake) return 0;
    final t = ms / _shake;
    return math.sin(t * math.pi * 14) * 0.09 * (1 - t);
  }
}

/// Where the finger goes on a beastie: its tummy, just under the mouth
/// (image pixels).
Offset beastieTummy(Beastie b) {
  final k = b.mouthSize.width / 128; // the face's scale
  // clear of the mouth, whatever the face's size
  return b.mouth + Offset(0, 127 - 20 * k);
}

/// Laid over the stage while becoming: the fingerprint on the beastie's
/// tummy, beckoning, with a ring that fills round the finger. Pressing
/// anywhere on the stage counts (small hands needn't aim).
class BecomePrint extends StatelessWidget {
  final KidsRitual ritual;
  final Beastie beastie;
  /// The share of the stage's height the beastie is drawn in (from the
  /// bottom).
  final double heightFactor;
  const BecomePrint({super.key, required this.ritual, required this.beastie, this.heightFactor = 1});


  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, c) {
        final h = c.maxHeight * heightFactor;
        final s = beastie.size;
        final k = math.min(c.maxWidth / s.width, h / s.height);
        final centre = Offset((c.maxWidth - s.width * k) / 2, c.maxHeight - h + (h - s.height * k) / 2) +
            beastieTummy(beastie) * k;
        // (sized to the beastie, so it keeps clear of the mouth)
        final size = (170 * k).clamp(62.0, 84.0);
        final beckon = ritual.holding ? 0.0 : 0.5 - 0.5 * math.cos(ritual.pulse.value * 2 * math.pi);
        return Semantics(
          button: true,
          label: 'Become your beastie',
          onTap: ritual.skip, // (a screen reader can't hold)
          child: Listener(
            key: const ValueKey('become-print'),
            behavior: HitTestBehavior.opaque,
            onPointerDown: (_) => ritual.press(),
            onPointerUp: (_) => ritual.lift(),
            onPointerCancel: (_) => ritual.lift(),
            child: Stack(clipBehavior: Clip.none, children: [
              Positioned.fill(
                child: CustomPaint(
                  painter: _MagicPainter(centre, ritual.heldMs, ritual.progress, ritual.hold.value, ritual.magic),
                ),
              ),
              Positioned(
                left: centre.dx - size / 2,
                top: centre.dy - size / 2,
                width: size,
                height: size,
                child: AnimatedOpacity(
                  opacity: ritual.arrived ? 0 : 1,
                  duration: const Duration(milliseconds: 160),
                  child: Transform.scale(
                    scale: 1 + 0.07 * beckon,
                    child: CustomPaint(
                      painter: _RingPainter(ritual.progress),
                      child: Center(
                        child: Icon(Icons.fingerprint_rounded,
                            size: size * 0.6, color: Colors.white.withValues(alpha: 0.8 + 0.2 * beckon)),
                      ),
                    ),
                  ),
                ),
              ),
            ]),
          ),
        );
      });
}

/// The magic: stars in every pen's colour (so none stands for a feeling)
/// spiralling in under the finger, more as it's held; then a ripple of
/// light and a burst of them as the child becomes the beastie.
class _MagicPainter extends CustomPainter {
  final Offset centre;
  final double heldMs, progress, hold, magic;
  _MagicPainter(this.centre, this.heldMs, this.progress, this.hold, this.magic);

  static final _rnd = math.Random(7);
  // for each star: angle, how far out, phase, size
  static final _in = [
    for (var i = 0; i < 70; i++)
      (_rnd.nextDouble() * 2 * math.pi, 0.45 + 0.4 * _rnd.nextDouble(), _rnd.nextDouble(), 8 + 10 * _rnd.nextDouble())
  ];
  static final _out = [
    for (var i = 0; i < 90; i++)
      (i / 90 * 2 * math.pi + 0.3 * _rnd.nextDouble(), 0.3 + 0.7 * _rnd.nextDouble(), _rnd.nextDouble(), 10 + 16 * _rnd.nextDouble())
  ];

  static void _star(Canvas canvas, Offset at, double r, double turn, Color colour) {
    canvas.save();
    canvas.translate(at.dx, at.dy);
    canvas.rotate(turn);
    final path = Path()..moveTo(0, -r);
    for (var i = 1; i <= 4; i++) {
      final a = -math.pi / 2 + i * math.pi / 2;
      path.quadraticBezierTo(0, 0, r * math.cos(a), r * math.sin(a));
    }
    canvas.drawPath(path, Paint()..color = colour);
    canvas.restore();
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (magic <= 0) {
      if (hold <= 0) return;
      // spiralling in: a few at first, all of them by the end
      final n = (_in.length * (0.35 + 0.65 * progress)).round();
      for (final (i, (angle, far, phase, r)) in _in.take(n).indexed) {
        final p = (heldMs / 1900 + phase) % 1.0;
        final a = angle + 2.4 * p * p;
        final d = far * size.height * math.pow(1 - p, 1.4);
        _star(canvas, centre + Offset(math.cos(a), math.sin(a)) * d.toDouble(), r * (1 - 0.6 * p), p * 5,
            kidsPens[i % kidsPens.length].withValues(alpha: hold * math.pow(math.sin(math.pi * p), 0.5)));
      }
      return;
    }
    // golden rays fanning out behind the burst, turning a little (clear of
    // the face, soft: no hard flash)
    final glow = magic < 0.1 ? magic / 0.1 : (1 - (magic - 0.1) / 0.6).clamp(0.0, 1.0);
    if (glow > 0) {
      final far = size.height * 0.95;
      final rays = Path();
      for (var i = 0; i < 12; i++) {
        final a = i * math.pi / 6 + magic * 0.7;
        rays
          ..moveTo(centre.dx, centre.dy)
          ..lineTo(centre.dx + far * math.cos(a - 0.11), centre.dy + far * math.sin(a - 0.11))
          ..lineTo(centre.dx + far * math.cos(a + 0.11), centre.dy + far * math.sin(a + 0.11))
          ..close();
      }
      canvas.drawPath(
          rays,
          Paint()
            ..shader = RadialGradient(colors: [
              const Color(0x00FFC23D),
              const Color(0xFFFFC23D).withValues(alpha: 0.55 * glow),
              const Color(0x00FFC23D),
            ], stops: const [0.18, 0.42, 1]).createShader(Rect.fromCircle(center: centre, radius: far)));
    }
    // ripples in every pen's colour
    for (final late in [0.0, 0.12]) {
      final t = ((magic - late) / 0.45).clamp(0.0, 1.0);
      if (t <= 0 || t >= 1) continue;
      final e = Curves.easeOutCubic.transform(t);
      canvas.drawCircle(
          centre,
          size.height * 0.75 * e,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 26 * (1 - t) + 2
            ..shader = SweepGradient(
              colors: [for (final c in [...kidsPens, kidsPens.first]) c.withValues(alpha: 0.9 * (1 - t))],
              transform: GradientRotation(magic * 3 + late * 20),
            ).createShader(Rect.fromCircle(center: centre, radius: size.height)));
    }
    // the burst, slowing and drifting down as it fades
    final t = (magic / 0.85).clamp(0.0, 1.0);
    final e = Curves.easeOutQuart.transform(t);
    for (final (i, (angle, speed, spin, r)) in _out.indexed) {
      final at = centre +
          Offset(math.cos(angle), math.sin(angle)) * (size.height * 0.72 * speed * e) +
          Offset(0, 70 * t * t);
      final twinkle = 0.75 + 0.25 * math.sin(t * 22 + spin * 6);
      _star(canvas, at, r * (1 - 0.35 * t) * twinkle, spin * 6 + 3 * e,
          (i % 4 == 0 ? const Color(0xFFFFC23D) : kidsPens[i % kidsPens.length])
              .withValues(alpha: (1 - Curves.easeIn.transform(t)).clamp(0.0, 1.0)));
    }
  }

  @override
  bool shouldRepaint(_MagicPainter old) => old.heldMs != heldMs || old.hold != hold || old.magic != magic;
}

class _RingPainter extends CustomPainter {
  final double progress;
  _RingPainter(this.progress);

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero), r = size.width / 2 - 6;
    canvas.drawCircle(c, r, Paint()..color = KidsColours.ink.withValues(alpha: 0.4));
    final ring = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 5
      ..strokeCap = StrokeCap.round;
    canvas.drawCircle(c, r, ring..color = Colors.white.withValues(alpha: 0.4));
    if (progress > 0) {
      canvas.drawArc(Rect.fromCircle(center: c, radius: r), -math.pi / 2, 2 * math.pi * progress, false,
          ring..color = Colors.white);
    }
  }

  @override
  bool shouldRepaint(_RingPainter old) => old.progress != progress;
}

/// While becoming the beastie: a small way straight on, for a child who has
/// done it before.
class RitualSkip extends StatelessWidget {
  final KidsRitual ritual;
  const RitualSkip(this.ritual, {super.key});

  @override
  Widget build(BuildContext context) => TextButton(
        key: const ValueKey('ritual-skip'),
        onPressed: ritual.skip,
        child: Text('Skip', style: kidsBody(17, colour: KidsColours.soft, weight: FontWeight.w700)),
      );
}
