import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import 'beastie.dart';
import 'beastie_figure.dart';
import 'kids_app.dart';
import 'feed_beastie.dart';
import 'kids_draw.dart';
import 'kids_ritual.dart';
import 'kids_widgets.dart';
import 'my_book_screen.dart';

/// Exercise 2, Where does it live? A body map of up to three feelings. For
/// each in turn the child picks a feeling (each asked once; one already
/// placed isn't offered again), the beastie's face shows it, and they
/// scribble where it lives with any pen they choose, if anywhere. A new
/// scribble covers what it goes over (user). Then they can draw their map. Nothing is placed,
/// coloured or named for them.
class WhereScreen extends StatefulWidget {
  final Beastie beastie;
  const WhereScreen({super.key, required this.beastie});

  /// The id its drawings are kept under in My book.
  static const exerciseId = 1002;
  static const title = 'Where does it live?';
  static const most = 3;

  @override
  State<WhereScreen> createState() => _WhereScreenState();
}

enum _Step { pick, shows, place, feed, done }

class _WhereScreenState extends State<WhereScreen> with TickerProviderStateMixin, KidsTimers {
  _Step _step = _Step.pick;
  /// Stepping back out of the beastie at the end (it's become, and chosen,
  /// on the way in: [ChooseBeastie]).
  late final KidsRitual _ritual = KidsRitual(this, pauser: pauser, onSteppedOut: () {
    // the drawing goes on into its place in My book, by itself (user)
    if (mounted && _drawing != null) openMyBookWith(context, _session);
  });

  /// Said at the end after some feelings (see [grownUpWords]).
  String? _tell;

  void _finish() {
    setState(() => _step = _Step.done);
    final tell = grownUpWords(_feelings);
    if (tell == null) {
      _ritual.finish();
      return;
    }
    // the last words a moment, then this, then stepping out
    after(const Duration(milliseconds: 1800), () => setState(() => _tell = tell));
    _ritual.finish(after: const Duration(milliseconds: 6000));
  }

  @override
  void dispose() {
    _ritual.dispose();
    super.dispose();
  }

  /// The feelings in the order placed; the last is the one being placed.
  final _feelings = <Feeling>[];

  /// Where each feeling's scribbles start in [_scribbles].
  final _from = <Feeling, int>{};
  final _scribbles = <Scribble>[];
  Color? _pen;

  /// Picked on this pick step (shown chosen for a moment before moving on).
  bool _justPicked = false;
  final int _session = DateTime.now().millisecondsSinceEpoch;
  late final String _heroTag = 'where-$_session';
  bool _flyBack = true;
  ui.Image? _drawing;
  final _feedKey = GlobalKey<FeedBeastieState>();
  bool _feeding = false;

  Feeling? get _now => _feelings.isEmpty ? null : _feelings.last;

  /// The arms stay as the first feeling holds them, or scribbles on an arm
  /// would be left behind when it moved (and My book shows the first).
  Feeling? get _pose => _feelings.firstOrNull;

  /// The face: the feeling being placed now, kept while drawing, feeding and
  /// at the end (user: never back to neutral); neutral only while another
  /// feeling is being chosen.
  Feeling? get _face => switch (_step) {
        _Step.pick => _justPicked ? _now : null,
        _ => _now,
      };

  @override
  void initState() {
    super.initState();
    // a pen is in their hand from the start: the one they chose last time
    KidsPenMemory.load().then((c) {
      if (mounted) setState(() => _pen ??= c);
    });
  }

  void _choosePen(Color c) {
    setState(() => _pen = c);
    KidsPenMemory.save(c);
  }

  void _pick(Feeling f) {
    if (_justPicked) return;
    setState(() {
      _justPicked = true;
      _feelings.add(f);
      _from[f] = _scribbles.length;
    });
    after(const Duration(milliseconds: 450), () {
      // the face changes and the feeling is said, a moment to notice it,
      // then on to scribbling by itself (no Next: user)
      if (!mounted || _step != _Step.pick) return;
      setState(() => _step = _Step.shows);
      after(const Duration(milliseconds: 2000), () {
        if (mounted && _step == _Step.shows) setState(() => _step = _Step.place);
      });
    });
  }

  /// The pens each feeling was scribbled with (chosen by the child).
  List<Color> _pensOf(Feeling f) {
    final start = _from[f]!;
    final i = _feelings.indexOf(f);
    final end =
        i + 1 < _feelings.length ? _from[_feelings[i + 1]]! : _scribbles.length;
    final seen = <Color>[];
    for (final s in _scribbles.sublist(start, end)) {
      if (!seen.contains(s.colour)) seen.add(s.colour);
    }
    return seen;
  }

  bool get _canRubOut => _now != null && _scribbles.length > _from[_now]!;

  Future<void> _draw() async {
    final img = await drawForExercise(
      context,
      beastie: widget.beastie,
      feeling: _feelings.isEmpty ? null : _feelings.first,
      scribbles: _scribbles,
      pen: _pen,
      exerciseId: WhereScreen.exerciseId,
      exerciseTitle: WhereScreen.title,
      session: _session,
      drawingName: 'My feelings map',
      corner: Hero(
          tag: _heroTag,
          child: CornerBeastie(beastie: widget.beastie, feeling: _now, pose: _pose, scribbles: _scribbles)),
      onArrived: () {
        if (mounted) setState(() => _flyBack = false);
      },
    );
    if (!mounted) return;
    setState(() {
      _drawing = img;
      // kept: the child feeds it to their beastie to keep it safe
      if (img != null) _step = _Step.feed;
    });
    if (img == null) _finish();
  }

  // The words, all in one place (to be voiced). The child is the beastie
  // now: "you" (user).
  String get _words => switch (_step) {
        _Step.pick => _feelings.isEmpty ? 'Pick a feeling you have today.' : 'Pick another feeling.',
        _Step.shows => 'You feel ${_now!.name}.',
        _Step.place => 'Where does the ${_now!.name} feeling live in you? Scribble anywhere.',
        _Step.feed => 'Feed it to your beastie to keep it safe.',
        _Step.done => _ritual.stepOutWords ?? _tell ?? (_drawing == null ? 'All done. Nice work.' : 'Yum! Kept safe in My book.'),
      };

  @override
  Widget build(BuildContext context) =>
      AnimatedBuilder(animation: _ritual.changes, builder: (context, _) => _stage(context));

  Widget _stage(BuildContext context) {
    final showKey = _feelings.isNotEmpty &&
        (_step == _Step.feed || _step == _Step.done);
    final fed = _step == _Step.feed || (_step == _Step.done && _drawing != null);
    return KidsStage(
      wiggle: _ritual.wiggle,
      pauser: _step == _Step.done && _ritual.steppedOut ? null : pauser,
      title: WhereScreen.title,
      words: _words,
      highlight: _now == null || (_step != _Step.shows && _step != _Step.place) ? null : (_now!.name, widget.beastie.colour),
      controlsKey: _step == _Step.done ? 'done ${_ritual.steppedOut}' : _feeding ? 'feeding' : _step,
      controls: _controls(),
      stage: Stack(children: [
        Positioned.fill(
          child: fed
              ? FeedBeastie(
                  key: _feedKey,
                  beastie: widget.beastie,
                  feeling: _now,
                  pose: _pose,
                  scribbles: _scribbles,
                  drawing: _drawing!,
                  onFed: _finish,
                  onFeeding: () => setState(() => _feeding = true),
                )
              : BeastieHero(
                  tag: _heroTag,
                  active: _step == _Step.place,
                  flyBack: _flyBack,
                  child: BeastieFigure(
                    beastie: widget.beastie,
                    feeling: _face,
                    pose: _pose,
                    scribbles: _scribbles,
                    pen: _step == _Step.place ? _pen : null,
                    onScribble: () => setState(() {}),
                  ),
                ),
        ),
        // the child's own key, over the stage's foot (nothing moves for it)
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          child: IgnorePointer(
            child: AnimatedOpacity(
              opacity: showKey ? 1 : 0,
              duration: const Duration(milliseconds: 220),
              child: Wrap(alignment: WrapAlignment.center, spacing: 14, runSpacing: 6, children: [
                for (final f in _feelings) _KeyChip(feeling: f, pens: _pensOf(f)),
              ]),
            ),
          ),
        ),
      ]),
    );
  }

  Widget _controls() {
    switch (_step) {
      case _Step.pick:
        final placed = _justPicked
            ? _feelings.sublist(0, _feelings.length - 1)
            : _feelings;
        return FeelingChips(
            selected: _justPicked ? _now : null,
            hidden: placed.toSet(),
            onPick: _pick);
      case _Step.shows:
        return const SizedBox.shrink();
      case _Step.place:
        final more = _feelings.length < WhereScreen.most;
        return Column(mainAxisSize: MainAxisSize.min, children: [
          PenRow(chosen: _pen, onPick: _choosePen),
          const SizedBox(height: 16),
          Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            RubOutButton(onTap: _canRubOut ? () => setState(() => _scribbles.removeLast()) : null),
            const SizedBox(width: 10),
            // another feeling, if they like (up to three); else straight on
            // to drawing the map (user: always draw, fewer choices)
            if (more) ...[
              Expanded(
                child: KidsButton(
                  label: 'Add a feeling',
                  quiet: true,
                  onTap: () => setState(() {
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
      case _Step.feed:
        return _feeding
            ? const SizedBox.shrink()
            : KidsButton(
                label: 'Feed it', onTap: () => _feedKey.currentState?.feed());
      case _Step.done:
        // (a drawing: on to My book by itself)
        if (!_ritual.steppedOut || _drawing != null) return const SizedBox.shrink();
        return Align(
            alignment: Alignment.bottomCenter,
            child: KidsButton(label: 'Back home', onTap: () => Navigator.of(context).pop()));
    }
  }
}

/// A feeling and the pens the child scribbled it with: their own key.
class _KeyChip extends StatelessWidget {
  final Feeling feeling;
  final List<Color> pens;
  const _KeyChip({required this.feeling, required this.pens});

  @override
  Widget build(BuildContext context) =>
      Row(mainAxisSize: MainAxisSize.min, children: [
        for (final c in pens)
          Container(
            width: 16,
            height: 16,
            margin: const EdgeInsets.only(right: 4),
            decoration: BoxDecoration(
                color: c,
                shape: BoxShape.circle,
                border: Border.all(color: KidsColours.ink, width: 1.5)),
          ),
        if (pens.isNotEmpty) const SizedBox(width: 2),
        Text(feeling.name, style: kidsBody(16)),
      ]);
}
