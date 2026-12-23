import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'child_body.dart';
import 'kids_widgets.dart';

/// Exercise 7, Tree feet (grounding), on the child's own body (review, 23
/// Dec 2026). Grounding is felt contact first: stand up if you can, push the
/// feet into the floor, feel it push back (the feet light). Then roots grow
/// from the feet into the ground, in a colour the child picks for them (the
/// roots', never a feeling's), and with each breath in, it climbs up through
/// the body from the feet as the arms lift a little like branches; each
/// breath out, it settles.
class TreeFeetScreen extends StatefulWidget {
  const TreeFeetScreen({super.key});

  static const title = 'Tree feet';
  static const exerciseId = 1009;
  static const breaths = 5;
  static const inSecs = 4.0, outSecs = 5.0;

  @override
  State<TreeFeetScreen> createState() => _TreeFeetScreenState();
}

enum _Step { stand, press, roots, pick, breathe, done }

class _TreeFeetScreenState extends State<TreeFeetScreen> with TickerProviderStateMixin, KidsTimers {
  _Step _step = _Step.stand;
  Color? _roots;
  late final AnimationController _grow = pausable(AnimationController(vsync: this, duration: const Duration(seconds: 6)));
  late final AnimationController _feet = pausable(AnimationController(vsync: this, duration: const Duration(milliseconds: 1800)));
  late final AnimationController _breath = pausable(AnimationController(
      vsync: this,
      duration: Duration(milliseconds: ((TreeFeetScreen.inSecs + TreeFeetScreen.outSecs) * 1000 * TreeFeetScreen.breaths).round()))
    ..addStatusListener((s) {
      if (s == AnimationStatus.completed && mounted) setState(() => _step = _Step.done);
    }));

  @override
  void initState() {
    super.initState();
    // a pen already in hand: the one they chose last
    KidsPenMemory.load().then((c) {
      if (mounted) setState(() => _roots ??= c);
    });
    after(const Duration(milliseconds: 5000), () {
      setState(() => _step = _Step.press);
      _feet.forward(from: 0);
    });
    after(const Duration(milliseconds: 14000), () {
      setState(() => _step = _Step.roots);
      _grow.forward(from: 0);
    });
    after(const Duration(milliseconds: 21000), () => setState(() => _step = _Step.pick));
  }

  void _pick(Color c) {
    setState(() => _roots = c);
    KidsPenMemory.save(c);
  }

  void _start() {
    setState(() => _step = _Step.breathe);
    _breath.forward(from: 0);
  }

  @override
  void dispose() {
    _grow.dispose();
    _feet.dispose();
    _breath.dispose();
    super.dispose();
  }

  /// Which breath, in or out, and how far up it has come (0..1).
  ({int breath, bool inward, double up}) get _now {
    const per = TreeFeetScreen.inSecs + TreeFeetScreen.outSecs;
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

  // The words, all in one place (to be voiced).
  String get _words => switch (_step) {
        _Step.stand => 'Stand up if you can, and put your phone down where you can see it.',
        _Step.press => 'Push your feet into the floor. Feel the floor pushing back.',
        _Step.roots => 'Imagine roots growing down from your feet, deep into the ground.',
        _Step.pick => 'Pick a colour for your roots.',
        _Step.breathe => _now.inward ? 'Breathe in… feel tall and strong.' : 'Breathe out… feel heavy and steady.',
        _Step.done => 'Strong roots, steady feet. Nice work.',
      };

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: Listenable.merge([_grow, _breath, _feet]),
        builder: (context, _) {
          final breathing = _step == _Step.breathe;
          final now = _now;
          final feetLit = _step == _Step.press || _step == _Step.roots || _step == _Step.pick || breathing;
          return KidsStage(
            title: TreeFeetScreen.title,
            pauser: _step == _Step.done ? null : pauser,
            words: _words,
            controlsKey: _step,
            stage: LayoutBuilder(builder: (context, c) {
              // the body in the top part, the ground below for its roots
              final h = c.maxHeight * 0.74;
              final box = ChildBody.fit(Size(c.maxWidth, h));
              final k = box.width / ChildBody.size.width;
              final pts = ChildBody.points();
              final soles = ChildBody.outline(pts).getBounds().bottom;
              final soil = box.top + soles * k - 6;
              final xs = [
                box.left + ChildBody.at('toe2', pts, left: true).dx * k,
                box.left + ChildBody.at('toe2', pts).dx * k,
              ];
              return Stack(clipBehavior: Clip.none, children: [
                Positioned.fill(
                  child: CustomPaint(
                    key: const ValueKey('roots'),
                    painter: _RootsPainter(
                      soil: soil,
                      feet: xs,
                      grown: _step.index < _Step.roots.index ? 0 : Curves.easeOut.transform(_grow.value),
                      // (brown until the child picks their colour)
                      colour: _step.index >= _Step.pick.index ? _roots : null,
                      up: breathing ? now.up : 0,
                    ),
                  ),
                ),
                Positioned(
                  left: 0,
                  right: 0,
                  top: 0,
                  height: h,
                  child: ChildBodyFigure(
                    key: const ValueKey('tree-body'),
                    // standing tall: the arms lift a little like branches
                    pose: breathing ? {'branches': 0.55 * now.up} : const {},
                    lit: feetLit ? {'feet': PartLight(0.8, reveal: Curves.easeOut.transform(_feet.value))} : const {},
                    // what's breathed in comes up from the roots through the body
                    fill: breathing ? 0.1 + 0.8 * now.up : 0,
                    fillColour: _roots,
                  ),
                ),
              ]);
            }),
            controls: switch (_step) {
              _Step.pick => Column(mainAxisSize: MainAxisSize.min, children: [
                  PenRow(chosen: _roots, onPick: _pick),
                  const SizedBox(height: 16),
                  KidsButton(label: 'Ready', onTap: _roots == null ? null : _start),
                ]),
              _Step.done =>
                Align(alignment: Alignment.bottomCenter, child: KidsButton(label: 'Back home', onTap: () => Navigator.of(context).pop())),
              _ => const SizedBox.shrink(),
            },
          );
        },
      );
}

/// Roots from each foot, down into the soil and out to the sides, growing
/// ([grown] 0..1), in the child's colour; then what's breathed in climbing
/// them ([up] 0..1).
class _RootsPainter extends CustomPainter {
  final double soil;
  final List<double> feet;
  final double grown, up;
  final Color? colour;
  _RootsPainter({required this.soil, required this.feet, required this.grown, required this.colour, required this.up});

  static const _brown = Color(0xFF8A5A44);

  List<List<Offset>> _roots(Size size) {
    final rnd = math.Random(7);
    final out = <List<Offset>>[];
    final depth = size.height - soil;
    for (final x in feet) {
      for (var r = 0; r < 4; r++) {
        final spread = (r - 1.5) * size.width * 0.11 + (rnd.nextDouble() - 0.5) * size.width * 0.04;
        final pts = <Offset>[];
        for (var i = 0; i <= 24; i++) {
          final f = i / 24;
          pts.add(Offset(
            x + spread * math.pow(f, 0.8) + math.sin(f * 7 + r) * size.width * 0.012,
            soil + depth * 0.9 * f,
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
    final c = colour ?? _brown;
    for (final pts in _roots(size)) {
      canvas.drawPath(
          _along(pts, grown),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeCap = StrokeCap.round
            ..strokeWidth = 6
            ..color = Color.lerp(c, _brown, 0.35)!);
      if (up > 0) {
        // climbing from the deep end up to the foot
        canvas.drawPath(
            _along(pts.reversed.toList(), up),
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeCap = StrokeCap.round
              ..strokeWidth = 5
              ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 2)
              ..color = c.withValues(alpha: 0.95));
      }
    }
  }

  @override
  bool shouldRepaint(_RootsPainter old) => true;
}
