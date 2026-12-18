import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import 'beastie.dart';
import 'beastie_figure.dart';
import 'feed_beastie.dart';
import 'kids_draw.dart';
import 'kids_widgets.dart';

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

enum _Step { feeling, shows, canvas, draw, feed, done }

const _who = 'your beastie';

class _CheckInScreenState extends State<CheckInScreen> {
  _Step _step = _Step.feeling;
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
      Future.delayed(const Duration(milliseconds: 700), () {
        if (mounted) setState(() => _step = _Step.shows);
      });
    }
  }

  // the face stays as it is while the child scribbles (user)
  void _toCanvas() => setState(() => _step = _Step.canvas);

  // the feeling was said once already: straight on to drawing (user)
  void _placed() => setState(() => _step = _Step.draw);

  Future<void> _draw() async {
    final img = await drawForExercise(
      context,
      exerciseId: CheckInScreen.meditationId,
      exerciseTitle: 'Beastie check-in',
      session: _session,
      drawingName: 'My beastie today',
      // the beastie zooms into the corner of the paper: still in view,
      // with its face and scribbles, while the child draws
      corner: Hero(
        tag: _heroTag,
        child: BeastieFigure(
            beastie: widget.beastie, feeling: _feeling, scribbles: _scribbles),
      ),
      onArrived: () {
        if (mounted) setState(() => _flyBack = false);
      },
    );
    if (!mounted) return;
    setState(() {
      _drawing = img;
      // kept: the child feeds it to their beastie to keep it safe
      _step = img == null ? _Step.done : _Step.feed;
    });
  }

  String get _words => switch (_step) {
        _Step.feeling => 'How is $_who feeling right now?',
        _Step.shows => 'Your beastie feels ${_feeling!.name}.',
        _Step.canvas => 'Where does $_who feel it? Scribble there, or anywhere.',
        _Step.draw => 'Want to draw it?',
        _Step.feed => 'Feed it to your beastie to keep it safe.',
        _Step.done => _drawing == null
            ? 'All done. Nice work.'
            : 'Yum! Kept safe in My book.',
      };

  @override
  Widget build(BuildContext context) {
    return KidsStage(
      title: 'Beastie check-in',
      words: _words,
      controlsKey: _feeding ? 'feeding' : _step,
      controls: _controls(),
      stage: _step == _Step.feed || (_step == _Step.done && _drawing != null)
          ? FeedBeastie(
              key: _feedKey,
              beastie: widget.beastie,
              feeling: _feeling,
              scribbles: _scribbles,
              drawing: _drawing!,
              onFed: () => setState(() => _step = _Step.done),
              onFeeding: () => setState(() => _feeding = true),
            )
          : BeastieHero(
              tag: _heroTag,
              active: _step == _Step.draw,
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
        return KidsButton(label: 'Next', onTap: _toCanvas);
      case _Step.canvas:
        return Column(mainAxisSize: MainAxisSize.min, children: [
          PenRow(chosen: _pen, onPick: _choosePen),
          const SizedBox(height: 6),
          Row(children: [
            Expanded(
              child: KidsButton(
                label: 'Rub out',
                quiet: true,
                onTap: _scribbles.isEmpty
                    ? null
                    : () => setState(() => _scribbles.removeLast()),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(child: KidsButton(label: 'Done', onTap: _placed)),
          ]),
        ]);
      case _Step.draw:
        return Row(children: [
          Expanded(
              child: KidsButton(
                  label: 'Not now',
                  quiet: true,
                  onTap: () => setState(() => _step = _Step.done))),
          const SizedBox(width: 12),
          Expanded(child: KidsButton(label: 'Draw it', onTap: _draw)),
        ]);
      case _Step.feed:
        return _feeding
            ? const SizedBox.shrink()
            : KidsButton(
                label: 'Feed it', onTap: () => _feedKey.currentState?.feed());
      case _Step.done:
        return KidsButton(
            label: 'Back home', onTap: () => Navigator.of(context).pop());
    }
  }
}
