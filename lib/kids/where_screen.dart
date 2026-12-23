import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import 'beastie.dart';
import 'body_marks.dart';
import 'checkin_screen.dart' show BodyAndFeelings, BodyChoices;
import 'feeling_beastie.dart';
import 'kids_app.dart';
import 'kids_draw.dart';
import 'kids_widgets.dart';
import 'my_book_screen.dart';

/// Exercise 2, Where does it live? A body map of up to three feelings, on the
/// child's OWN body (review §3·0 / #36, 23 Dec 2026: colouring in, as the
/// body-map studies do; never a token dropped on a place). For each in
/// turn the child picks a feeling (each asked once), a beastie arrives to be
/// it (at random, swappable, a different one for each feeling), and they
/// colour where it lives: felt-tips, a stain that grows where the finger
/// rests (stronger), Everywhere, or Not in my body; in as many places as
/// they like. The beasties stay beside the body. Then they draw their map.
class WhereScreen extends StatefulWidget {
  final List<Beastie>? cast;
  @visibleForTesting
  final Future<ui.Image?> Function(BuildContext context)? draw;
  const WhereScreen({super.key, this.cast, this.draw});

  /// The id its drawings are kept under in My book.
  static const exerciseId = 1002;
  static const title = 'Where does it live?';
  static const most = 3;

  @override
  State<WhereScreen> createState() => _WhereScreenState();
}

enum _Step { pick, arrives, place, keep, done }

class _WhereScreenState extends State<WhereScreen> with TickerProviderStateMixin, KidsTimers {
  _Step _step = _Step.pick;
  FeelingCast _cast = FeelingCast(const []);
  /// The cast still loading (the child's own are made on the device: a
  /// moment); a feeling picked before then waits for it.
  Future<void>? _castLoading;

  /// The feelings in the order placed, each with the beastie playing it.
  final _feelings = <(Feeling, Beastie)>[];

  /// Where each feeling's marks start in [_marks].
  final _from = <Feeling, int>{};
  final _marks = <BodyMark>[];
  Color? _pen;
  /// While colouring: the line said now (where, then the choices, then
  /// holding still).
  int _hint = 0;

  bool _justPicked = false, _picking = false;
  /// Which colouring the hints belong to (a drawing opened stops them).
  int _hints = 0;
  final int _session = DateTime.now().millisecondsSinceEpoch;
  ui.Image? _drawing;
  String? _tell;
  late final AnimationController _hold = pausable(AnimationController(vsync: this, duration: const Duration(milliseconds: 700)));

  Feeling? get _now => _feelings.isEmpty ? null : _feelings.last.$1;

  @override
  void initState() {
    super.initState();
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

  Future<void> _pick(Feeling f) async {
    if (_justPicked || _picking) return;
    _picking = true;
    await _castLoading;
    _picking = false;
    if (!mounted) return;
    final b = _cast.pick(f, taken: [for (final (_, b) in _feelings) b]);
    if (b == null) return;
    setState(() {
      _justPicked = true;
      _feelings.add((f, b));
      _from[f] = _marks.length;
    });
    after(const Duration(milliseconds: 450), () {
      setState(() => _step = _Step.arrives);
      after(const Duration(milliseconds: 2600), () {
        if (_step != _Step.arrives) return;
        setState(() {
          _step = _Step.place;
          _hint = 0;
        });
        final at = ++_hints;
        after(const Duration(seconds: 6), () {
          if (_step == _Step.place && _hints == at) setState(() => _hint = 1);
        });
        after(const Duration(seconds: 12), () {
          if (_step == _Step.place && _hints == at) setState(() => _hint = 2);
        });
      });
    });
  }

  void _swap() {
    final (f, was) = _feelings.last;
    final b = _cast.pick(f, taken: [for (final (_, b) in _feelings) b], not: was);
    if (b != null) setState(() => _feelings[_feelings.length - 1] = (f, b));
  }

  /// The pens each feeling was marked with (chosen by the child).
  List<Color> _pensOf(Feeling f) {
    final start = _from[f]!;
    final i = _feelings.indexWhere((e) => e.$1 == f);
    final end = i + 1 < _feelings.length ? _from[_feelings[i + 1].$1]! : _marks.length;
    final seen = <Color>[];
    for (final m in _marks.sublist(start, end)) {
      if (!seen.contains(m.colour)) seen.add(m.colour);
    }
    return seen;
  }

  bool get _canRubOut => _now != null && _marks.length > _from[_now]!;

  Future<void> _draw() async {
    _hints++; // (no more hints said behind the drawing screen)
    final first = _feelings.firstOrNull;
    final img = await (widget.draw?.call(context) ??
        drawForExercise(
          context,
          beastie: first?.$2,
          feeling: first?.$1,
          bodyMarks: _marks,
          pen: _pen,
          exerciseId: WhereScreen.exerciseId,
          exerciseTitle: WhereScreen.title,
          session: _session,
          drawingName: 'My feelings map',
          corner: BodyCorner(marks: _marks, feelings: [for (final (f, b) in _feelings) (b, f)]),
        ));
    if (!mounted) return;
    if (img == null) return _finish();
    setState(() {
      _drawing = img;
      _step = _Step.keep;
    });
    _hold.forward(from: 0);
    after(const Duration(milliseconds: 3400), _finish);
  }

  void _finish() {
    setState(() => _step = _Step.done);
    final tell = grownUpWords([for (final (f, _) in _feelings) f]);
    if (tell != null) after(const Duration(milliseconds: 2800), () => setState(() => _tell = tell));
    if (_drawing != null && widget.draw == null) {
      after(Duration(milliseconds: tell == null ? 3200 : 7800), () => openMyBookWith(context, _session));
    }
  }

  // The words, all in one place (to be voiced).
  String get _words => switch (_step) {
        _Step.pick => _feelings.isEmpty || (_justPicked && _feelings.length == 1)
            ? 'Pick a feeling you have today.'
            : 'Pick another feeling.',
        _Step.arrives => 'Here is your ${_now!.name} feeling.',
        _Step.place => switch (_hint) {
            0 => 'Where do you feel the ${_now!.name} feeling? Colour where it is.',
            1 => 'It can be in lots of places, everywhere, or nowhere.',
            _ => 'Hold your finger still to make it stronger.',
          },
        _Step.keep => 'Kept safe in My book.',
        _Step.done => _tell ?? (_drawing == null ? 'All done. Nice work.' : 'Kept safe in My book.'),
      };

  @override
  Widget build(BuildContext context) {
    final placing = _step == _Step.place;
    return AnimatedBuilder(
      animation: _hold,
      builder: (context, _) => KidsStage(
        title: WhereScreen.title,
        pauser: _step == _Step.done ? null : pauser,
        words: _words,
        highlight: _now == null || (_step != _Step.arrives && _step != _Step.place)
            ? null
            : (_now!.name, _feelings.last.$2.colour),
        controlsKey: _step,
        controls: _controls(),
        stage: Stack(children: [
          Positioned.fill(
            child: BodyAndFeelings(
              marks: _marks,
              pen: placing ? _pen : null,
              onMark: () => setState(() {}),
              feelings: [
                for (final (i, (f, b)) in _feelings.indexed)
                  // (one just picked shows once it arrives)
                  if (i < _feelings.length - 1 || _step != _Step.pick) (b, f),
              ],
              drawing: _drawing,
              hold: _hold.value,
              onSwap: _step == _Step.arrives || placing ? _swap : null,
            ),
          ),
          // the child's own key, over the stage's foot (nothing moves for it)
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: IgnorePointer(
              child: AnimatedOpacity(
                opacity: _feelings.isNotEmpty && (_step == _Step.keep || _step == _Step.done) ? 1 : 0,
                duration: const Duration(milliseconds: 220),
                child: Wrap(alignment: WrapAlignment.center, spacing: 14, runSpacing: 6, children: [
                  for (final (f, _) in _feelings) _KeyChip(feeling: f, pens: _pensOf(f)),
                ]),
              ),
            ),
          ),
        ]),
      ),
    );
  }

  Widget _controls() {
    switch (_step) {
      case _Step.pick:
        final placed = _justPicked ? _feelings.sublist(0, _feelings.length - 1) : _feelings;
        return FeelingChips(
            selected: _justPicked ? _now : null, hidden: {for (final (f, _) in placed) f}, onPick: _pick);
      case _Step.arrives:
      case _Step.keep:
        return const SizedBox.shrink();
      case _Step.place:
        final more = _feelings.length < WhereScreen.most;
        return Column(mainAxisSize: MainAxisSize.min, children: [
          PenRow(chosen: _pen, onPick: _choosePen),
          const SizedBox(height: 8),
          BodyChoices(
            onEverywhere: _pen == null ? null : () => setState(() => _marks.add(BodyMark(MarkKind.everywhere, _pen!))),
            onNotInBody: _pen == null ? null : () => setState(() => _marks.add(BodyMark(MarkKind.outside, _pen!))),
          ),
          const SizedBox(height: 8),
          Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            RubOutButton(onTap: _canRubOut ? () => setState(() => _marks.removeLast()) : null),
            const SizedBox(width: 10),
            if (more) ...[
              Expanded(
                child: KidsButton(
                  label: 'Add a feeling',
                  quiet: true,
                  onTap: () => setState(() {
                    _hints++;
                    _justPicked = false;
                    _step = _Step.pick;
                  }),
                ),
              ),
              const SizedBox(width: 10),
            ],
            Expanded(child: KidsButton(label: 'Draw it', onTap: _draw)),
          ]),
        ]);
      case _Step.done:
        if (_drawing != null && widget.draw == null) return const SizedBox.shrink();
        return Align(
            alignment: Alignment.bottomCenter,
            child: KidsButton(label: 'Back home', onTap: () => Navigator.of(context).pop()));
    }
  }
}

/// A feeling and the pens the child marked it with: their own key.
class _KeyChip extends StatelessWidget {
  final Feeling feeling;
  final List<Color> pens;
  const _KeyChip({required this.feeling, required this.pens});

  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
        for (final c in pens)
          Container(
            width: 16,
            height: 16,
            margin: const EdgeInsets.only(right: 4),
            decoration: BoxDecoration(color: c, shape: BoxShape.circle, border: Border.all(color: KidsColours.ink, width: 1.5)),
          ),
        if (pens.isNotEmpty) const SizedBox(width: 2),
        Text(feeling.name, style: kidsBody(16)),
      ]);
}
