import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import 'beastie.dart';
import 'body_marks.dart';
import 'feeling_beastie.dart';
import 'kids_app.dart';
import 'kids_draw.dart';
import 'kids_widgets.dart';
import 'my_book_screen.dart';

/// Exercise 1, Beastie check-in (review §3·0, 23 Dec 2026). The child picks
/// the feeling they have now; a beastie arrives to BE that feeling (at
/// random, swappable: no beastie belongs to a feeling); then they colour
/// where they feel it on their OWN body (felt-tips, a stain that grows where
/// the finger rests, everywhere, or not in the body at all), and draw it.
/// The beastie holds the drawing up, and it's kept in My book. Nothing is
/// placed, coloured or named for them.
class CheckInScreen extends StatefulWidget {
  /// Tests: the beasties (else the cast and the child's own).
  final List<Beastie>? cast;
  /// Tests: the drawing step (else the drawing screen).
  @visibleForTesting
  final Future<ui.Image?> Function(BuildContext context)? draw;
  const CheckInScreen({super.key, this.cast, this.draw});

  /// The id its drawings are kept under in My book (the journal).
  static const meditationId = 1001;
  static const title = 'Beastie check-in';

  @override
  State<CheckInScreen> createState() => _CheckInScreenState();
}

enum _Step { feeling, arrives, canvas, keep, done }

class _CheckInScreenState extends State<CheckInScreen> with TickerProviderStateMixin, KidsTimers {
  _Step _step = _Step.feeling;
  Feeling? _feeling;
  Beastie? _beastie;
  FeelingCast _cast = FeelingCast(const []);
  /// The cast still loading (the child's own are made on the device: a
  /// moment); a feeling picked before then waits for it.
  Future<void>? _castLoading;
  Color? _pen;
  final _marks = <BodyMark>[];
  final int _session = DateTime.now().millisecondsSinceEpoch;
  ui.Image? _drawing;
  /// Said at the end after some feelings (see [grownUpWords]).
  String? _tell;
  late final AnimationController _hold = pausable(AnimationController(vsync: this, duration: const Duration(milliseconds: 700)));

  @override
  void initState() {
    super.initState();
    // a pen is in their hand from the start: the one they chose last time
    KidsPenMemory.load().then((c) {
      if (mounted) setState(() => _pen ??= c);
    });
    final given = widget.cast;
    if (given != null) {
      _cast = FeelingCast(given);
    } else {
      _castLoading = FeelingCast.load().then((all) {
        if (mounted) setState(() => _cast = FeelingCast(all));
      });
    }
  }

  @override
  void dispose() {
    _hold.dispose();
    super.dispose();
  }

  void _choosePen(Color c) {
    setState(() => _pen = c);
    KidsPenMemory.save(c);
  }

  Future<void> _pickFeeling(Feeling f) async {
    if (_step != _Step.feeling || _feeling != null) return;
    setState(() => _feeling = f);
    await _castLoading;
    if (!mounted) return;
    after(const Duration(milliseconds: 450), () {
      // a beastie comes to be it, a moment to see it, then on to colouring
      setState(() {
        _beastie = _cast.pick(f);
        _step = _Step.arrives;
      });
      after(const Duration(milliseconds: 2600), () {
        if (_step == _Step.arrives) setState(() => _step = _Step.canvas);
      });
    });
  }

  void _swap() {
    final f = _feeling;
    if (f == null) return;
    setState(() => _beastie = _cast.pick(f, not: _beastie));
  }

  Future<void> _draw() async {
    final b = _beastie;
    final img = await (widget.draw?.call(context) ??
        drawForExercise(
          context,
          beastie: b,
          feeling: _feeling,
          bodyMarks: _marks,
          pen: _pen,
          exerciseId: CheckInScreen.meditationId,
          exerciseTitle: CheckInScreen.title,
          session: _session,
          drawingName: 'My feeling today',
          corner: BodyCorner(marks: _marks, feelings: [if (b != null) (b, _feeling!)]),
        ));
    if (!mounted) return;
    if (img == null) return _finish();
    // kept: the beastie holds it up for a moment, then it goes into My book
    setState(() {
      _drawing = img;
      _step = _Step.keep;
    });
    _hold.forward(from: 0);
    after(const Duration(milliseconds: 3400), _finish);
  }

  void _finish() {
    setState(() => _step = _Step.done);
    final tell = grownUpWords([_feeling]);
    if (tell != null) after(const Duration(milliseconds: 2800), () => setState(() => _tell = tell));
    if (_drawing != null && widget.draw == null) {
      // the drawing goes on into its place in My book, by itself (user)
      after(Duration(milliseconds: tell == null ? 3200 : 7800), () => openMyBookWith(context, _session));
    }
  }

  // The words, all in one place (to be voiced).
  String get _words => switch (_step) {
        _Step.feeling => 'How are you feeling right now?',
        _Step.arrives => 'Here is your ${_feeling!.name} feeling.',
        _Step.canvas => 'Where do you feel it in your body? Colour there.',
        _Step.keep => 'Kept safe in My book.',
        _Step.done => _tell ?? (_drawing == null ? 'All done. Nice work.' : 'Kept safe in My book.'),
      };

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _hold,
        builder: (context, _) => KidsStage(
          title: CheckInScreen.title,
          pauser: _step == _Step.done ? null : pauser,
          words: _words,
          highlight: _feeling == null || _step != _Step.arrives || _beastie == null ? null : (_feeling!.name, _beastie!.colour),
          controlsKey: _step,
          controls: _controls(),
          stage: BodyAndFeelings(
            marks: _marks,
            pen: _step == _Step.canvas ? _pen : null,
            onMark: () => setState(() {}),
            feelings: [
              if (_beastie case final b? when _feeling != null) (b, _feeling!),
            ],
            drawing: _drawing,
            hold: _hold.value,
            onSwap: _step == _Step.arrives || _step == _Step.canvas ? _swap : null,
          ),
        ),
      );

  Widget _controls() {
    switch (_step) {
      case _Step.feeling:
        return FeelingChips(selected: _feeling, onPick: _pickFeeling);
      case _Step.arrives:
      case _Step.keep:
        return const SizedBox.shrink();
      case _Step.canvas:
        return Column(mainAxisSize: MainAxisSize.min, children: [
          PenRow(chosen: _pen, onPick: _choosePen),
          const SizedBox(height: 8),
          BodyChoices(
            onEverywhere: _pen == null ? null : () => setState(() => _marks.add(BodyMark(MarkKind.everywhere, _pen!))),
            onNotInBody: _pen == null ? null : () => setState(() => _marks.add(BodyMark(MarkKind.outside, _pen!))),
          ),
          const SizedBox(height: 8),
          Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            RubOutButton(onTap: _marks.isEmpty ? null : () => setState(() => _marks.removeLast())),
            const SizedBox(width: 12),
            // the feeling was asked once: straight on to drawing it (user:
            // always draw; closing the drawing unsaved just ends)
            Expanded(child: KidsButton(label: 'Draw it', onTap: _draw)),
          ]),
        ]);
      case _Step.done:
        // (a drawing: on to My book by itself)
        if (_drawing != null && widget.draw == null) return const SizedBox.shrink();
        return Align(
            alignment: Alignment.bottomCenter,
            child: KidsButton(label: 'Back home', onTap: () => Navigator.of(context).pop()));
    }
  }
}

/// The stage of the "where do you feel it?" exercises: the child's body to
/// colour on, and beside it the beastie(s) playing their feelings, small;
/// with [drawing], the newest holds it up.
class BodyAndFeelings extends StatelessWidget {
  final List<BodyMark> marks;
  final Color? pen;
  final VoidCallback? onMark, onSwap;
  final List<(Beastie, Feeling)> feelings;
  final ui.Image? drawing;
  final double hold;
  const BodyAndFeelings({
    super.key,
    required this.marks,
    required this.feelings,
    this.pen,
    this.onMark,
    this.onSwap,
    this.drawing,
    this.hold = 0,
  });

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, c) {
        // the body a little to the left; the feelings' beasties in a column
        // to its right, newest at the foot (never over the body: it's for
        // colouring on)
        final bodyBox = Rect.fromLTWH(0, 0, c.maxWidth * (feelings.isEmpty ? 1 : 0.64), c.maxHeight);
        final slotH = c.maxHeight / 3;
        Rect slot(int i) => Rect.fromLTWH(c.maxWidth * 0.62, c.maxHeight - slotH * (i + 1), c.maxWidth * 0.38, slotH);
        return Stack(clipBehavior: Clip.none, children: [
          AnimatedPositioned(
            duration: const Duration(milliseconds: 420),
            curve: Curves.easeInOutCubic,
            left: bodyBox.left,
            top: bodyBox.top,
            width: bodyBox.width,
            height: bodyBox.height,
            child: BodyMapCanvas(marks: marks, pen: pen, onMark: onMark),
          ),
          for (final (i, (b, f)) in feelings.indexed)
            if (i < 3)
              Positioned.fromRect(
                rect: feelings.length == 1 ? Rect.fromLTWH(c.maxWidth * 0.6, c.maxHeight * 0.5, c.maxWidth * 0.4, c.maxHeight * 0.5) : slot(i),
                child: IgnorePointer(
                  child: TweenAnimationBuilder<double>(
                    key: ValueKey('arrive-${b.id}-$i'),
                    tween: Tween(begin: 0, end: 1),
                    duration: const Duration(milliseconds: 520),
                    curve: Curves.easeOutBack,
                    builder: (context, t, child) => Transform.scale(scale: t, alignment: Alignment.bottomCenter, child: child),
                    child: FeelingBeastie(
                      beastie: b,
                      feeling: f,
                      drawing: i == feelings.length - 1 ? drawing : null,
                      hold: hold,
                    ),
                  ),
                ),
              ),
          // swap the newest one for another (no beastie belongs to a feeling)
          if (onSwap != null && feelings.isNotEmpty)
            Builder(builder: (context) {
              final r = feelings.length == 1
                  ? Rect.fromLTWH(c.maxWidth * 0.6, c.maxHeight * 0.5, c.maxWidth * 0.4, c.maxHeight * 0.5)
                  : slot(feelings.length - 1);
              return Positioned(
                right: 0,
                top: r.top,
                child: Semantics(
                  button: true,
                  label: 'Another beastie',
                  child: GestureDetector(
                    key: const ValueKey('swap-beastie'),
                    onTap: onSwap,
                    child: const _RoundIcon(Icons.autorenew_rounded),
                  ),
                ),
              );
            }),
        ]);
      });
}

/// The two quiet choices for a feeling that is everywhere, or not in the
/// body at all (in the dock, under the pens).
class BodyChoices extends StatelessWidget {
  final VoidCallback? onEverywhere, onNotInBody;
  const BodyChoices({super.key, this.onEverywhere, this.onNotInBody});

  @override
  Widget build(BuildContext context) => Row(mainAxisAlignment: MainAxisAlignment.center, children: [
        _Chip(key: const ValueKey('everywhere'), label: 'Everywhere', onTap: onEverywhere),
        const SizedBox(width: 10),
        _Chip(key: const ValueKey('not-in-body'), label: 'Not in my body', onTap: onNotInBody),
      ]);
}

class _RoundIcon extends StatelessWidget {
  final IconData icon;
  const _RoundIcon(this.icon);

  @override
  Widget build(BuildContext context) => Container(
        width: 42,
        height: 42,
        decoration: BoxDecoration(
          color: Colors.white,
          shape: BoxShape.circle,
          boxShadow: const [BoxShadow(color: Color(0x30302040), blurRadius: 4, offset: Offset(0, 2))],
        ),
        child: Icon(icon, color: const Color(0xFF6B6580), size: 24),
      );
}

class _Chip extends StatelessWidget {
  final String label;
  final VoidCallback? onTap;
  const _Chip({super.key, required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: label,
        excludeSemantics: true,
        child: GestureDetector(
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(18),
              boxShadow: const [BoxShadow(color: Color(0xFFCBD6E2), offset: Offset(0, 3))],
            ),
            child: Text(label, style: kidsBody(14, weight: FontWeight.w700)),
          ),
        ),
      );
}
