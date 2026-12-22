import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import 'beastie.dart';
import 'beastie_figure.dart';
import 'kids_draw.dart';
import 'kids_ritual.dart';
import 'kids_widgets.dart';
import 'my_book_screen.dart';

/// Exercise 8, Calm place. The child (as their beastie) thinks of a place
/// where they feel calm and safe, real or made up, and draws it; then they
/// go into it and settle there, noticing what they can see, hear and feel
/// under their feet. Kept in My book: the break button (I need a break)
/// takes them back to it. The beastie's face stays its own (no feeling is
/// shown for the child), and nothing about the place is suggested.
class CalmPlaceScreen extends StatefulWidget {
  final Beastie beastie;

  /// Tests: the drawing step (else the drawing screen).
  @visibleForTesting
  final Future<ui.Image?> Function(BuildContext context)? draw;

  const CalmPlaceScreen({super.key, required this.beastie, this.draw});

  static const title = 'Calm place';
  /// The id its drawings are kept under in My book.
  static const exerciseId = 1006;

  @override
  State<CalmPlaceScreen> createState() => _CalmPlaceScreenState();
}

enum _Step { think, draw, arrive, see, hear, feel, done }

class _CalmPlaceScreenState extends State<CalmPlaceScreen> with TickerProviderStateMixin {
  _Step _step = _Step.think;
  final int _session = DateTime.now().millisecondsSinceEpoch;
  ui.Image? _drawing;

  late final KidsRitual _ritual = KidsRitual(this, onSteppedOut: () {
    if (mounted && _drawing != null) openMyBookWith(context, _session);
  });

  /// Slow breaths throughout (the tummy rising and falling).
  late final AnimationController _breath = AnimationController(vsync: this, duration: const Duration(seconds: 8))
    ..repeat();

  /// Going into the place: from the edge to its middle, getting smaller as
  /// it goes further in.
  late final AnimationController _walk = AnimationController(vsync: this, duration: const Duration(milliseconds: 2600));

  static const _think = Duration(seconds: 9);
  static const _notice = Duration(seconds: 6);

  /// The steps to come (cancelled if the child leaves part way).
  final _timers = <Timer>[];
  void _after(Duration d, VoidCallback then) => _timers.add(Timer(d, () {
        if (mounted) then();
      }));

  @override
  void initState() {
    super.initState();
    _after(_think, () {
      if (_step == _Step.think) setState(() => _step = _Step.draw);
    });
  }

  @override
  void dispose() {
    for (final t in _timers) {
      t.cancel();
    }
    _ritual.dispose();
    _breath.dispose();
    _walk.dispose();
    super.dispose();
  }

  Future<void> _draw() async {
    final img = await (widget.draw?.call(context) ?? drawForExercise(
      context,
      beastie: widget.beastie,
      exerciseId: CalmPlaceScreen.exerciseId,
      exerciseTitle: CalmPlaceScreen.title,
      session: _session,
      drawingName: 'My calm place',
      corner: CornerBeastie(beastie: widget.beastie),
    ));
    if (!mounted) return;
    if (img == null) {
      setState(() => _step = _Step.done);
      _ritual.finish();
      return;
    }
    setState(() {
      _drawing = img;
      _step = _Step.arrive;
    });
    _walk.forward(from: 0);
    // in, then a moment for each thing to notice, then out again
    var at = const Duration(milliseconds: 3400);
    for (final next in [_Step.see, _Step.hear, _Step.feel, _Step.done]) {
      _after(at, () {
        setState(() => _step = next);
        if (next == _Step.done) _ritual.finish(after: const Duration(milliseconds: 3500));
      });
      at += _notice;
    }
  }

  // The words, all in one place (to be voiced). The child is the beastie: "you".
  String get _words => switch (_step) {
        _Step.think => 'Think of a place where you feel calm and safe. It can be real or made up.',
        _Step.draw => 'Draw your calm place.',
        _Step.arrive => 'Now go there, and settle in.',
        _Step.see => 'What can you see there?',
        _Step.hear => 'What can you hear?',
        _Step.feel => 'What can you feel under your feet?',
        _Step.done => _ritual.stepOutWords ??
            (_drawing == null ? "That's OK. You can come back any time." : 'Your calm place is in My book. Come back any time.'),
      };

  double get _belly => 0.5 - 0.5 * math.cos(_breath.value * 2 * math.pi);

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: Listenable.merge([_ritual.changes, _breath, _walk]),
        builder: (context, _) => KidsStage(
          wiggle: _ritual.wiggle,
          title: CalmPlaceScreen.title,
          // (here already: no break button)
          breakButton: false,
          words: _words,
          controlsKey: _step == _Step.done ? 'done ${_ritual.steppedOut}' : _step,
          stage: _drawing == null ? _alone() : _inThePlace(_drawing!),
          controls: switch (_step) {
            _Step.draw => KidsButton(label: 'Draw it', onTap: _draw),
            _Step.done when _ritual.steppedOut && _drawing == null => Align(
                alignment: Alignment.bottomCenter,
                child: KidsButton(label: 'Back home', onTap: () => Navigator.of(context).pop()),
              ),
            _ => const SizedBox.shrink(),
          },
        ),
      );

  /// Before the place is drawn: the beastie breathing slowly.
  Widget _alone() => FractionallySizedBox(
        heightFactor: 0.9,
        alignment: Alignment.bottomCenter,
        child: BeastieFigure(beastie: widget.beastie, belly: _step == _Step.done ? 0 : _belly * 0.5),
      );

  /// In the place: the drawing filling the stage, the beastie gone into it.
  Widget _inThePlace(ui.Image drawing) {
    final w = Curves.easeInOut.transform(_walk.value);
    return Stack(fit: StackFit.expand, children: [
      ClipRRect(
        borderRadius: BorderRadius.circular(24),
        child: DecoratedBox(
          decoration: const BoxDecoration(color: Colors.white),
          child: RawImage(key: const ValueKey('calm-place'), image: drawing, fit: BoxFit.contain),
        ),
      ),
      Align(
        // from the near edge, into the middle of the place, smaller as it goes
        alignment: Alignment.lerp(const Alignment(-1.4, 1), const Alignment(0, 0.85), w)!,
        child: FractionallySizedBox(
          heightFactor: 0.55 - 0.15 * w,
          child: BeastieFigure(
            key: const ValueKey('calm-beastie'),
            beastie: widget.beastie,
            belly: _step == _Step.done ? 0 : _belly * 0.5,
          ),
        ),
      ),
    ]);
  }
}
