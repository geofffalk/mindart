import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'beastie.dart';
import 'beastie_figure.dart';
import 'kids_ritual.dart';
import 'kids_widgets.dart';

/// Exercise 7, Tree feet (grounding). As their beastie, the child stands
/// tall like a tree; roots grow from their feet down deep into the ground
/// and spread out. They pick a colour for the calm in the ground (theirs:
/// none is suggested), then breathe it in: on each in-breath it climbs the
/// roots and rises up through them; on each out-breath it settles.
class TreeFeetScreen extends StatefulWidget {
  final Beastie beastie;
  const TreeFeetScreen({super.key, required this.beastie});

  static const title = 'Tree feet';
  static const exerciseId = 1009;
  static const breaths = 3;
  static const inSecs = 4.0, outSecs = 5.0;

  @override
  State<TreeFeetScreen> createState() => _TreeFeetScreenState();
}

enum _Step { stand, roots, pick, breathe, done }

class _TreeFeetScreenState extends State<TreeFeetScreen> with TickerProviderStateMixin, KidsTimers {
  _Step _step = _Step.stand;
  Color? _calm;
  late final KidsRitual _ritual = KidsRitual(this, pauser: pauser);
  late final AnimationController _grow = pausable(AnimationController(vsync: this, duration: const Duration(seconds: 6)));
  late final AnimationController _breath = pausable(AnimationController(
      vsync: this,
      duration: Duration(milliseconds: ((TreeFeetScreen.inSecs + TreeFeetScreen.outSecs) * 1000 * TreeFeetScreen.breaths).round()))
    ..addStatusListener((s) {
      if (s == AnimationStatus.completed && mounted) {
        setState(() => _step = _Step.done);
        _ritual.finish(after: const Duration(milliseconds: 2500));
      }
    }));

  @override
  void initState() {
    super.initState();
    // (where the feet are)
    BeastieImages.bounds(widget.beastie.bodyAsset).then((_) => mounted ? setState(() {}) : null);
    BeastieImages.feet(widget.beastie.bodyAsset).then((_) => mounted ? setState(() {}) : null);
    // a pen already in hand: the one they chose last
    KidsPenMemory.load().then((c) {
      if (mounted) setState(() => _calm ??= c);
    });
    after(const Duration(milliseconds: 3500), () {
      setState(() => _step = _Step.roots);
      _grow.forward(from: 0);
      after(const Duration(milliseconds: 6500), () => setState(() => _step = _Step.pick));
    });
  }

  void _pick(Color c) {
    setState(() => _calm = c);
    KidsPenMemory.save(c);
  }

  void _start() {
    setState(() => _step = _Step.breathe);
    _breath.forward(from: 0);
  }

  @override
  void dispose() {
    _ritual.dispose();
    _grow.dispose();
    _breath.dispose();
    super.dispose();
  }

  /// Which breath, in or out, and how far up the calm has come (0..1).
  ({int breath, bool inward, double up}) get _now {
    final per = TreeFeetScreen.inSecs + TreeFeetScreen.outSecs;
    final secs = _breath.value * per * TreeFeetScreen.breaths;
    final breath = math.min(TreeFeetScreen.breaths - 1, secs ~/ per);
    final t = secs - breath * per;
    final inward = t < TreeFeetScreen.inSecs;
    // rising on the in-breath; on the out-breath it settles but stays a little
    final up = inward
        ? Curves.easeInOut.transform(t / TreeFeetScreen.inSecs)
        : 1 - 0.6 * Curves.easeInOut.transform((t - TreeFeetScreen.inSecs) / TreeFeetScreen.outSecs);
    return (breath: breath, inward: inward, up: up);
  }

  // The words, all in one place (to be voiced). The child is the beastie: "you".
  String get _words => switch (_step) {
        _Step.stand => 'Stand tall, like a tree.',
        _Step.roots => 'Roots grow from your feet, deep into the ground.',
        _Step.pick => 'Pick a colour for the calm in the ground.',
        _Step.breathe => _now.inward ? 'Breathe in. The calm comes up through your roots.' : 'Breathe out, slowly.',
        _Step.done => _ritual.stepOutWords ?? 'Strong roots, and calm all through you. Nice work.',
      };

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: Listenable.merge([_ritual.changes, _grow, _breath]),
        builder: (context, _) {
          final b = widget.beastie;
          final breathing = _step == _Step.breathe;
          final now = _now;
          final feet = BeastieImages.feetNow(b.bodyAsset);
          final ground = (feet?.$1 ?? 0.95) * b.size.height;
          final feetPoint = Offset(b.size.width / 2, ground - b.size.height * 0.05);
          return KidsStage(
            wiggle: _ritual.wiggle,
            pauser: _step == _Step.done && _ritual.steppedOut ? null : pauser,
            title: TreeFeetScreen.title,
            words: _words,
            controlsKey: _step == _Step.done ? 'done ${_ritual.steppedOut}' : _step,
            stage: LayoutBuilder(builder: (context, c) {
              // the beastie in the top part, the ground below for its roots
              final h = c.maxHeight * 0.66;
              final k = math.min(c.maxWidth / b.size.width, h / b.size.height);
              final left = (c.maxWidth - b.size.width * k) / 2;
              final top = (h - b.size.height * k);
              final soil = top + ground * k;
              final xs = [
                left + (feet?.$2 ?? 0.38) * b.size.width * k,
                left + (feet?.$3 ?? 0.62) * b.size.width * k,
              ];
              return Stack(clipBehavior: Clip.none, children: [
                Positioned.fill(
                  child: CustomPaint(
                    key: const ValueKey('roots'),
                    painter: _RootsPainter(
                      soil: soil,
                      feet: xs,
                      grown: _step == _Step.stand ? 0 : Curves.easeOut.transform(_grow.value),
                      calm: breathing ? _calm : null,
                      up: breathing ? now.up : 0,
                      seed: b.id.hashCode,
                    ),
                  ),
                ),
                Positioned(
                  left: left,
                  top: top,
                  width: b.size.width * k,
                  height: b.size.height * k,
                  child: BeastieFigure(
                    key: const ValueKey('tree-beastie'),
                    beastie: b,
                    // the calm rising from the feet through the body
                    touch: breathing ? feetPoint : null,
                    touchSpread: breathing ? 0.15 + 0.75 * now.up : 0,
                    touchLight: breathing ? 0.4 + 0.5 * now.up : 0,
                    touchColour: _calm,
                    belly: breathing ? 0.35 * now.up : 0,
                  ),
                ),
              ]);
            }),
            controls: switch (_step) {
              _Step.pick => Column(mainAxisSize: MainAxisSize.min, children: [
                  PenRow(chosen: _calm, onPick: _pick),
                  const SizedBox(height: 16),
                  KidsButton(label: 'Ready', onTap: _calm == null ? null : _start),
                ]),
              _Step.done when _ritual.steppedOut =>
                Align(alignment: Alignment.bottomCenter, child: KidsButton(label: 'Back home', onTap: () => Navigator.of(context).pop())),
              _ => const SizedBox.shrink(),
            },
          );
        },
      );
}

/// Roots from each foot, down into the soil and out to the sides, growing
/// ([grown] 0..1); then the calm climbing them ([up] 0..1) in its colour.
class _RootsPainter extends CustomPainter {
  final double soil;
  final List<double> feet;
  final double grown, up;
  final Color? calm;
  final int seed;
  _RootsPainter({required this.soil, required this.feet, required this.grown, required this.calm, required this.up, required this.seed});

  static const _brown = Color(0xFF8A5A44);

  /// Each root: a wavy line from a foot, down and out, with a few side shoots.
  List<List<Offset>> _roots(Size size) {
    final rnd = math.Random(seed);
    final out = <List<Offset>>[];
    final depth = size.height - soil;
    for (final x in feet) {
      for (var r = 0; r < 4; r++) {
        final spread = (r - 1.5) * size.width * 0.14 + (rnd.nextDouble() - 0.5) * size.width * 0.05;
        final pts = <Offset>[];
        for (var i = 0; i <= 24; i++) {
          final f = i / 24;
          pts.add(Offset(
            x + spread * math.pow(f, 0.8) + math.sin(f * 7 + r) * size.width * 0.012,
            soil + depth * 0.92 * f,
          ));
        }
        out.add(pts);
      }
    }
    return out;
  }

  Path _along(List<Offset> pts, double t) {
    final n = math.max(1, (pts.length * t).round());
    final p = Path()..moveTo(pts.first.dx, pts.first.dy);
    for (final q in pts.take(n).skip(1)) {
      p.lineTo(q.dx, q.dy);
    }
    return p;
  }

  @override
  void paint(Canvas canvas, Size size) {
    // the ground: soft soil below the feet
    final ground = Rect.fromLTRB(0, soil, size.width, size.height);
    canvas.drawRRect(
        RRect.fromRectAndCorners(ground, bottomLeft: const Radius.circular(24), bottomRight: const Radius.circular(24)),
        Paint()
          ..shader = const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [
            Color(0xFFD9C3A5),
            Color(0xFFC4A57F),
          ]).createShader(ground));
    if (grown <= 0) return;
    for (final pts in _roots(size)) {
      canvas.drawPath(
          _along(pts, grown),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeCap = StrokeCap.round
            ..strokeWidth = 7
            ..color = _brown);
      final c = calm;
      if (c != null && up > 0) {
        // the calm climbs from the deep end up to the foot
        final rev = pts.reversed.toList();
        canvas.drawPath(
            _along(rev, up),
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeCap = StrokeCap.round
              ..strokeWidth = 5
              ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2)
              ..color = c.withValues(alpha: 0.9));
      }
    }
  }

  @override
  bool shouldRepaint(_RootsPainter old) => true;
}

