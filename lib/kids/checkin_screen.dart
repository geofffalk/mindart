import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import 'beastie.dart';
import 'beastie_figure.dart';
import 'feed_beastie.dart';
import 'kids_draw.dart';
import 'kids_ritual.dart';
import 'kids_widgets.dart';
import 'my_book_screen.dart';

/// Exercise 1, Beastie check-in. The child gives their beastie the feeling
/// they have now (its face shows it, and keeps showing it), then scribbles
/// with felt-tips wherever it is felt, if anywhere, in colours they choose.
/// Then they can draw it: kept in My book, the drawing flies into the place
/// they scribbled and settles there. Nothing is
/// placed, coloured or named for them: the beastie has no name.
class CheckInScreen extends StatefulWidget {
  final Beastie beastie;
  const CheckInScreen({super.key, required this.beastie});

  /// The id its drawings are kept under in My book (the journal).
  static const meditationId = 1001;

  @override
  State<CheckInScreen> createState() => _CheckInScreenState();
}

enum _Step { feeling, shows, canvas, feed, done }

class _CheckInScreenState extends State<CheckInScreen> with TickerProviderStateMixin, KidsTimers {
  _Step _step = _Step.feeling;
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
    final tell = grownUpWords([_feeling]);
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

  Feeling? _feeling;
  Color? _pen;
  final _scribbles = <Scribble>[];
  final int _session = DateTime.now().millisecondsSinceEpoch;
  late final String _heroTag = 'beastie-$_session';
  // the beastie flies into the drawing's corner, but not back (user): once
  // the drawing screen is up, this side's hero is switched off
  bool _flyBack = true;

  /// The payoff: the drawing, appearing large then zooming into the place
  /// the child scribbled.
  ui.Image? _drawing;
  final _feedKey = GlobalKey<FeedBeastieState>();
  bool _feeding = false;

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

  void _pickFeeling(Feeling f) {
    setState(() => _feeling = f);
    if (_step == _Step.feeling) {
      after(const Duration(milliseconds: 450), () {
        // the face changes and the feeling is said, a moment to notice it,
        // then on to scribbling by itself (no Next: user)
        if (!mounted) return;
        setState(() => _step = _Step.shows);
        after(const Duration(milliseconds: 2000), () {
          if (mounted && _step == _Step.shows) setState(() => _step = _Step.canvas);
        });
      });
    }
  }


  Future<void> _draw() async {
    final img = await drawForExercise(
      context,
      beastie: widget.beastie,
      feeling: _feeling,
      scribbles: _scribbles,
      pen: _pen,
      exerciseId: CheckInScreen.meditationId,
      exerciseTitle: 'Beastie check-in',
      session: _session,
      drawingName: 'My beastie today',
      // the beastie zooms into the corner of the paper: still in view,
      // with its face and scribbles, while the child draws
      corner: Hero(
        tag: _heroTag,
        child: CornerBeastie(beastie: widget.beastie, feeling: _feeling, scribbles: _scribbles),
      ),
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
        _Step.feeling => 'How are you feeling right now?',
        _Step.shows => 'You feel ${_feeling!.name}.',
        _Step.canvas => 'Where do you feel it? Scribble there, or anywhere.',
        _Step.feed => 'Feed it to your beastie to keep it safe.',
        _Step.done => _ritual.stepOutWords ?? _tell ?? (_drawing == null ? 'All done. Nice work.' : 'Yum! Kept safe in My book.'),
      };

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(animation: _ritual.changes, builder: (context, _) => _stage(context));
  }

  Widget _stage(BuildContext context) {
    return KidsStage(
      wiggle: _ritual.wiggle,
      pauser: _step == _Step.done && _ritual.steppedOut ? null : pauser,
      title: 'Beastie check-in',
      words: _words,
      highlight: _feeling == null || _step != _Step.shows ? null : (_feeling!.name, widget.beastie.colour),
      controlsKey: _step == _Step.done ? 'done ${_ritual.steppedOut}' : _feeding ? 'feeding' : _step,
      controls: _controls(),
      stage: _step == _Step.feed || (_step == _Step.done && _drawing != null)
          ? FeedBeastie(
              key: _feedKey,
              beastie: widget.beastie,
              feeling: _feeling,
              scribbles: _scribbles,
              drawing: _drawing!,
              onFed: _finish,
              onFeeding: () => setState(() => _feeding = true),
            )
          : BeastieHero(
              tag: _heroTag,
              active: _step == _Step.canvas,
              flyBack: _flyBack,
              child: BeastieFigure(
                beastie: widget.beastie,
                feeling: _feeling,
                scribbles: _scribbles,
                pen: _step == _Step.canvas ? _pen : null,
                onScribble: () => setState(() {}),
              ),
            ),
    );
  }

  Widget _controls() {
    switch (_step) {
      case _Step.feeling:
        return FeelingChips(selected: _feeling, onPick: _pickFeeling);
      case _Step.shows:
        return const SizedBox.shrink();
      case _Step.canvas:
        return Column(mainAxisSize: MainAxisSize.min, children: [
          PenRow(chosen: _pen, onPick: _choosePen),
          const SizedBox(height: 16),
          Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            RubOutButton(onTap: _scribbles.isEmpty ? null : () => setState(() => _scribbles.removeLast())),
            const SizedBox(width: 12),
            // the feeling was asked once: Done goes straight on to drawing it
            // (user: always draw; closing the drawing unsaved just ends it)
            Expanded(child: KidsButton(label: 'Draw it', onTap: _draw)),
          ]),
        ]);
      case _Step.feed:
        return _feeding
            ? const SizedBox.shrink()
            : KidsButton(label: 'Feed it', onTap: () => _feedKey.currentState?.feed());
      case _Step.done:
        // (a drawing: on to My book by itself)
        if (!_ritual.steppedOut || _drawing != null) return const SizedBox.shrink();
        return Align(
            alignment: Alignment.bottomCenter,
            child: KidsButton(label: 'Back home', onTap: () => Navigator.of(context).pop()));
    }
  }
}
