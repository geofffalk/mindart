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
  final VoidCallback? onBecome;
  /// Stepped back out (after a moment with the words).
  final VoidCallback? onSteppedOut;

  /// [become] runs only while the finger is down; [hold] eases the belly and
  /// the light in and out as it's put down and lifted; [pulse] beckons.
  late final AnimationController become, hold, pulse, stepOut;

  static const _join = 1600, _breath = 4000, _arrive = 2800, _shake = 2600;

  /// The exercise's pause: its delays and animations freeze with it.
  final KidsPauser? pauser;

  void _later(Duration d, VoidCallback then) =>
      pauser == null ? Future.delayed(d, then) : pauser!.after(d, then);

  KidsRitual(TickerProvider vsync, {this.onBecome, this.onSteppedOut, this.breaths = 2, this.pauser}) {
    become = AnimationController(
        vsync: vsync, duration: Duration(milliseconds: _join + breaths * _breath + _arrive))
      ..addListener(_feel)
      ..addStatusListener((s) {
        if (s != AnimationStatus.completed) return;
        pulse.stop();
        onBecome?.call();
      });
    hold = AnimationController(vsync: vsync, duration: const Duration(milliseconds: 350));
    pulse = AnimationController(vsync: vsync, duration: const Duration(milliseconds: 1500));
    stepOut = AnimationController(vsync: vsync, duration: const Duration(milliseconds: _shake + 400))
      ..addStatusListener((s) {
        if (s != AnimationStatus.completed || onSteppedOut == null) return;
        _later(const Duration(milliseconds: 1500), () {
          if (!_gone && stepOut.isCompleted) onSteppedOut!();
        });
      });
    _register();
  }

  bool _gone = false;

  /// (its stepping out freezes with the exercise)
  void _register() => pauser?.add(stepOut);

  /// The exercise is over: its last words a moment, then the stepping out.
  void finish({Duration after = const Duration(milliseconds: 1800)}) {
    _later(after, () {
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
    if (become.isCompleted || _skipping) return;
    _turn = 1 << 20; // (quietly: no buzz)
    _skipping = true;
    // it takes the stage, and on
    hold.forward().then((_) {
      if (!_gone) become.value = 1; // completes: onBecome
    });
  }

  bool _skipping = false;

  /// The chosen one taking the stage, the others slipping away (0..1).
  double get focus => arrived ? 1 : Curves.easeInOut.transform(hold.value);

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
    if (arrived || _skipping) return 'Now you are your beastie.';
    if (!holding) {
      return _ms == 0 ? 'Who are you today? Swipe, then hold the fingerprint.' : 'Put your finger back to carry on.';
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

/// Over the beastie while becoming it: the fingerprint on its tummy,
/// beckoning, with a ring that fills round the finger. A wide zone round it
/// counts (small hands needn't aim); a finger moving off sideways at once is
/// a swipe, for the carousel.
class BecomePrint extends StatefulWidget {
  final KidsRitual ritual;
  final Beastie beastie;
  const BecomePrint({super.key, required this.ritual, required this.beastie});

  @override
  State<BecomePrint> createState() => _BecomePrintState();
}

class _BecomePrintState extends State<BecomePrint> {
  KidsRitual get ritual => widget.ritual;
  Offset? _down;
  final _since = Stopwatch();

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, c) {
        final beastie = widget.beastie;
        final h = c.maxHeight;
        final s = beastie.size;
        final k = math.min(c.maxWidth / s.width, h / s.height);
        final centre = Offset((c.maxWidth - s.width * k) / 2, (h - s.height * k) / 2) +
            beastieTummy(beastie) * k;
        // (sized to the beastie, so it keeps clear of the mouth)
        final size = (170 * k).clamp(62.0, 84.0);
        final beckon = ritual.holding ? 0.0 : 0.5 - 0.5 * math.cos(ritual.pulse.value * 2 * math.pi);
        final zone = size * 1.9;
        return Stack(clipBehavior: Clip.none, children: [
          Positioned.fill(
            child: IgnorePointer(
              child: CustomPaint(
                painter: _MagicPainter(centre, ritual.heldMs, ritual.progress, ritual.hold.value, ritual.magic),
              ),
            ),
          ),
          Positioned(
            left: centre.dx - zone / 2,
            top: centre.dy - zone / 2,
            width: zone,
            height: zone,
            child: Semantics(
              button: true,
              label: 'Become your beastie',
              onTap: ritual.skip, // (a screen reader can't hold)
              child: Listener(
                key: const ValueKey('become-print'),
                behavior: HitTestBehavior.opaque,
                onPointerDown: (e) {
                  _down = e.position;
                  _since
                    ..reset()
                    ..start();
                  ritual.press();
                },
                onPointerMove: (e) {
                  final d = _down;
                  if (d == null) return;
                  // off at once: a swipe; later, only right off it
                  final far = (e.position - d).distance;
                  if (far > (_since.elapsedMilliseconds < 350 ? 12 : zone)) {
                    _down = null;
                    ritual.lift();
                  }
                },
                onPointerUp: (_) => ritual.lift(),
                onPointerCancel: (_) => ritual.lift(),
                child: Center(
                  child: AnimatedOpacity(
                    opacity: ritual.arrived ? 0 : 1,
                    duration: const Duration(milliseconds: 160),
                    child: Transform.scale(
                      scale: 1 + 0.07 * beckon,
                      child: SizedBox.square(
                        dimension: size,
                        child: CustomPaint(
                          painter: _RingPainter(ritual.progress),
                          child: Icon(Icons.fingerprint_rounded,
                              size: size * 0.6, color: Colors.white.withValues(alpha: 0.8 + 0.2 * beckon)),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ]);
      });
}

/// Where the print goes on a beastie wearing [feeling]: under its mouth,
/// however wide that's open (image pixels).
Offset printUnder(Beastie b, Feeling feeling, double radius) {
  final eye = b.mouthSize.height / 2; // (the face is measured in these)
  final open = switch (feeling) {
    Feeling.happy => 1.08,
    Feeling.excited => 1.4,
    Feeling.scared => 0.8,
    Feeling.cross || Feeling.sad => 0.56,
    _ => 0.34,
  };
  return b.mouth + Offset(0, eye * open + radius * 1.06);
}

/// The fingerprint with its ring, as big as its box.
class FingerPrint extends StatelessWidget {
  final double progress, beckon;
  const FingerPrint({super.key, required this.progress, this.beckon = 0});

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, c) => Transform.scale(
          scale: 1 + 0.07 * beckon,
          child: CustomPaint(
            painter: _RingPainter(progress),
            child: Center(
              child: Icon(Icons.fingerprint_rounded,
                  size: c.maxWidth * 0.6, color: Colors.white.withValues(alpha: 0.8 + 0.2 * beckon)),
            ),
          ),
        ),
      );
}

/// Listening to a feeling: quieter than becoming (attention, not a
/// transformation). A warm glow behind it and stars drifting in as it's
/// heard; then one soft ripple, and the stars float off.
class ListenPainter extends CustomPainter {
  final Offset centre;
  /// How big the beastie is.
  final double radius;
  /// Held (ms), how far through, how near it has come, and after it's heard
  /// (0..1).
  final double heldMs, progress, near, after;
  /// The glow (behind it), or the stars (before it).
  final bool behind;
  ListenPainter(this.centre, this.radius,
      {required this.heldMs, required this.progress, required this.near, required this.after, required this.behind});

  @override
  void paint(Canvas canvas, Size size) {
    if (near <= 0 && (after <= 0 || after >= 1)) return;
    const gold = Color(0xFFFFC23D);
    if (behind) {
      final r = radius * (1.25 + 0.45 * progress);
      final a = near * (0.25 + 0.4 * progress);
      canvas.drawCircle(
          centre,
          r,
          Paint()
            ..shader = RadialGradient(colors: [gold.withValues(alpha: a), gold.withValues(alpha: a * 0.6), gold.withValues(alpha: 0)], stops: const [0, 0.5, 1])
                .createShader(Rect.fromCircle(center: centre, radius: r)));
      if (after > 0 && after < 1) {
        final e = Curves.easeOutCubic.transform(after);
        canvas.drawCircle(
            centre,
            radius * (0.8 + 1.3 * e),
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = 14 * (1 - after) + 1
              ..color = gold.withValues(alpha: 0.6 * (1 - after)));
      }
      return;
    }
    if (after > 0) {
      // floating off, up and out, slowing
      final e = Curves.easeOutCubic.transform(after);
      for (final (i, (angle, speed, phase, r)) in _MagicPainter._out.take(36).indexed) {
        final a = angle * 2.5;
        final at = centre + Offset(math.cos(a), math.sin(a)) * radius * (0.75 + 1.0 * speed * e) + Offset(0, -radius * 0.45 * after);
        _MagicPainter._star(canvas, at, r * 0.7 * (1 - 0.4 * after), phase * 6 + after,
            (i.isEven ? gold : kidsPens[i % kidsPens.length]).withValues(alpha: math.pow(1 - after, 1.3).toDouble()));
      }
      return;
    }
    // drifting in, more of them the longer it's heard, gone before its face
    final n = (30 * (0.3 + 0.7 * progress)).round();
    for (final (i, (angle, far, phase, r)) in _MagicPainter._in.take(n).indexed) {
      final p = (heldMs / 3200 + phase) % 1.0;
      final a = angle + 0.9 * p;
      final d = radius * (0.85 + (0.7 + far) * (1 - p));
      _MagicPainter._star(canvas, centre + Offset(math.cos(a), math.sin(a)) * d, r * 0.75, p * 3,
          (i.isEven ? gold : kidsPens[i % kidsPens.length]).withValues(alpha: near * math.sin(math.pi * p)));
    }
  }

  @override
  bool shouldRepaint(ListenPainter old) => true;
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
  Widget build(BuildContext context) =>
      KidsLink(key: const ValueKey('ritual-skip'), label: 'Skip', onTap: ritual.skip);
}
