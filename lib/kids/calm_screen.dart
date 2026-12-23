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
/// where they feel calm and cosy, real or made up, and draws it; then they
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

enum _Step { think, draw, place, arrive, see, hear, smell, warm, body, word, done }

class _CalmPlaceScreenState extends State<CalmPlaceScreen> with TickerProviderStateMixin, KidsTimers {
  _Step _step = _Step.think;
  final int _session = DateTime.now().millisecondsSinceEpoch;
  ui.Image? _drawing;

  late final KidsRitual _ritual = KidsRitual(this, pauser: pauser, onSteppedOut: () {
    if (mounted && _drawing != null) openMyBookWith(context, _session);
  });

  /// Slow breaths throughout (the tummy rising and falling).
  late final AnimationController _breath = AnimationController(vsync: this, duration: const Duration(seconds: 8))
    ..repeat();

  /// Going into the place: from the edge to its middle, getting smaller as
  /// it goes further in.
  late final AnimationController _walk = pausable(AnimationController(vsync: this, duration: const Duration(milliseconds: 2600)));

  static const _think = Duration(seconds: 12);
  /// Time with each thing to notice (6 s was over before a child could
  /// look: the line alone takes 2): the senses, then the body, then a word.
  static const _notice = {
    _Step.see: Duration(seconds: 12),
    _Step.hear: Duration(seconds: 12),
    _Step.smell: Duration(seconds: 10),
    _Step.warm: Duration(seconds: 10),
    _Step.body: Duration(seconds: 15),
    _Step.word: Duration(seconds: 12),
  };

  /// Thinking: a moment in, it's said a place can be changed.
  bool _thinkMore = false;

  /// The steps to come (cancelled if the child leaves part way; frozen
  /// while paused).
  void _after(Duration d, VoidCallback then) => after(d, then);

  @override
  void initState() {
    super.initState();
    _after(const Duration(seconds: 6), () => setState(() => _thinkMore = true));
    _after(_think, () {
      if (_step == _Step.think) setState(() => _step = _Step.draw);
    });
  }

  @override
  void dispose() {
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
    // in the place: the child puts themselves where they'd be (user)
    setState(() {
      _drawing = img;
      _step = _Step.place;
    });
    _walk.forward(from: 0);
  }

  /// Where the beastie stands in the place (its feet; shares of the stage)
  /// and how tall it is (a share of the stage's height).
  Offset _spot = const Offset(0.5, 0.92);
  double _tall = 0.42;
  static const _shortest = 0.15, _tallest = 0.8;
  double _pinchFrom = 0.42;
  /// The size handle's centre (stage pixels), and whether a drag began on it.
  Offset? _handle;
  bool _resizing = false;

  void _settled() {
    setState(() => _step = _Step.arrive);
    // a moment to settle, then each thing to notice (senses, the body, a
    // word to come back with), then out again
    var at = const Duration(milliseconds: 3400);
    for (final next in [..._notice.keys, _Step.done]) {
      _after(at, () {
        setState(() => _step = next);
        if (next == _Step.done) _ritual.finish(after: const Duration(milliseconds: 3500));
      });
      at += _notice[next] ?? Duration.zero;
    }
  }

  // The words, all in one place (to be voiced). The child is the beastie: "you".
  String get _words => switch (_step) {
        // "calm" and "cosy", not "safe": some children have no safe place
        _Step.think => _thinkMore
            ? "If a place doesn't feel nice, you can choose another."
            : 'Think of a calm, cosy place. It can be real or made up.',
        _Step.draw => 'Draw your calm place.',
        _Step.place => 'Drag yourself to your spot. Pinch to change your size.',
        _Step.arrive => 'Now settle in.',
        _Step.see => 'Look around. What colours can you see?',
        _Step.hear => 'What can you hear?',
        _Step.smell => 'What can you smell?',
        _Step.warm => 'Is it warm or cool there?',
        _Step.body => 'How does your body feel here? Where do you feel it most?',
        // (a cue word: the way back to it later)
        _Step.word => 'Pick a special word for this place. Say it in your head.',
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
          pauser: _step == _Step.done ? null : pauser,
          words: _words,
          controlsKey: _step == _Step.done ? 'done ${_ritual.steppedOut}' : _step,
          stage: _drawing == null ? _alone() : _inThePlace(_drawing!),
          controls: switch (_step) {
            _Step.draw => KidsButton(label: 'Draw it', onTap: _draw),
            _Step.place => Align(alignment: Alignment.bottomCenter, child: KidsButton(label: 'Here!', onTap: _settled)),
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

  /// In the place: the drawing filling the stage, and the beastie where the
  /// child put it (dragged with a finger; pinched, or its corner handle
  /// dragged, to size), arriving from the near edge the first time.
  Widget _inThePlace(ui.Image drawing) => LayoutBuilder(builder: (context, box) {
        final size = box.biggest;
        final b = widget.beastie;
        final w = Curves.easeOutBack.transform(_walk.value);
        final h = size.height * _tall;
        final bw = h * b.size.width / b.size.height;
        // from the left edge to where it is, the first time
        final feet = Offset.lerp(Offset(-bw, size.height * 0.92), Offset(_spot.dx * size.width, _spot.dy * size.height), w)!;
        final rect = Rect.fromLTWH(feet.dx - bw / 2, feet.dy - h, bw, h);
        final placing = _step == _Step.place;
        _handle = rect.topRight;
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          // one gesture for all: begun on the handle, it sizes; else it moves
          // (and two fingers pinch)
          onScaleStart: placing
              ? (d) {
                  _pinchFrom = _tall;
                  _resizing = _handle != null && (d.localFocalPoint - _handle!).distance < 36;
                }
              : null,
          onScaleUpdate: placing
              ? (d) => setState(() {
                    if (_resizing) {
                      _tall = (_tall + (d.focalPointDelta.dx - d.focalPointDelta.dy) / size.height).clamp(_shortest, _tallest);
                      return;
                    }
                    _spot = Offset(
                      (_spot.dx + d.focalPointDelta.dx / size.width).clamp(0.05, 0.95),
                      (_spot.dy + d.focalPointDelta.dy / size.height).clamp(0.25, 1.0),
                    );
                    if (d.pointerCount > 1) _tall = (_pinchFrom * d.scale).clamp(_shortest, _tallest);
                  })
              : null,
          child: Stack(fit: StackFit.expand, clipBehavior: Clip.none, children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(24),
              child: DecoratedBox(
                decoration: const BoxDecoration(color: Colors.white),
                child: RawImage(key: const ValueKey('calm-place'), image: drawing, fit: BoxFit.contain),
              ),
            ),
            Positioned.fromRect(
              rect: rect,
              child: BeastieFigure(
                key: const ValueKey('calm-beastie'),
                beastie: b,
                belly: _step == _Step.done ? 0 : _belly * 0.5,
              ),
            ),
            // the size handle on its top corner (pinching is hard for small hands)
            if (placing && w >= 0.99)
              Positioned(
                left: rect.right - 22,
                top: rect.top - 22,
                width: 44,
                height: 44,
                child: IgnorePointer(
                  key: const ValueKey('calm-size'),
                  child: Container(
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: Colors.white,
                      border: Border.all(color: const Color(0xFFFF6B4A), width: 3),
                      boxShadow: const [BoxShadow(color: Color(0x33000000), blurRadius: 6)],
                    ),
                    child: const Icon(Icons.open_in_full_rounded, size: 22, color: Color(0xFF2A2433)),
                  ),
                ),
              ),
          ]),
        );
      });
}
