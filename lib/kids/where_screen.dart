import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import 'beastie.dart';
import 'beastie_figure.dart';
import 'kids_app.dart';
import 'feed_beastie.dart';
import 'kids_draw.dart';
import 'kids_widgets.dart';

/// Exercise 2, Where does it live? A body map of up to three feelings. For
/// each in turn the child picks a feeling (each asked once; one already
/// placed isn't offered again), the beastie's face shows it, and they
/// scribble where it lives with any pen they choose, if anywhere. Felt-tips
/// mix where they overlap. Then they can draw their map. Nothing is placed,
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

enum _Step { pick, shows, place, more, draw, feed, done }

class _WhereScreenState extends State<WhereScreen> {
  _Step _step = _Step.pick;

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

  /// The face: the feeling being placed now; once they're all placed, none
  /// (no one feeling is made the main one).
  Feeling? get _face => switch (_step) {
        _Step.shows || _Step.place => _now,
        _Step.pick => _justPicked ? _now : null,
        _ => null,
      };

  void _pick(Feeling f) {
    if (_justPicked) return;
    setState(() {
      _justPicked = true;
      _feelings.add(f);
      _from[f] = _scribbles.length;
      _pen = null; // no pen chosen for them
    });
    Future.delayed(const Duration(milliseconds: 700), () {
      if (mounted && _step == _Step.pick) setState(() => _step = _Step.shows);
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
      exerciseId: WhereScreen.exerciseId,
      exerciseTitle: WhereScreen.title,
      session: _session,
      drawingName: 'My feelings map',
      corner: Hero(
          tag: _heroTag,
          child: BeastieFigure(
              beastie: widget.beastie, scribbles: _scribbles, mix: true)),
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

  // The words, all in one place (to be voiced).
  String get _words => switch (_step) {
        _Step.pick => _feelings.isEmpty
            ? 'Pick a feeling your beastie has today.'
            : 'Pick another feeling.',
        _Step.shows => 'Your beastie feels ${_now!.name}.',
        _Step.place =>
          'Where does the ${_now!.name} feeling live? Pick a pen and scribble there. Anywhere, or nowhere.',
        _Step.more => 'Does your beastie have another feeling too?',
        _Step.draw => 'Want to draw your feelings map?',
        _Step.feed => 'Feed it to your beastie to keep it safe.',
        _Step.done => _drawing == null
            ? 'All done. Nice work.'
            : 'Yum! Kept safe in My book.',
      };

  @override
  Widget build(BuildContext context) {
    final showKey = _feelings.isNotEmpty &&
        (_step == _Step.more || _step == _Step.draw || _step == _Step.done);
    return Scaffold(
      body: SafeArea(
        child: Column(children: [
          const KidsTopBar(WhereScreen.title),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: _step == _Step.feed
                  ? FeedBeastie(
                      key: _feedKey,
                      beastie: widget.beastie,
                      feeling: null,
                      scribbles: _scribbles,
                      mix: true,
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
                        feeling: _face,
                        scribbles: _scribbles,
                        pen: _step == _Step.place ? _pen : null,
                        onScribble: () => setState(() {}),
                        mix: true,
                      ),
                    ),
            ),
          ),
          if (showKey)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 14,
                  runSpacing: 6,
                  children: [
                    for (final f in _feelings)
                      _KeyChip(feeling: f, pens: _pensOf(f)),
                  ]),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(22, 8, 22, 8),
            child: Text(_words,
                textAlign: TextAlign.center, style: kidsHeading(24)),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
            child: _controls(),
          ),
        ]),
      ),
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
        return KidsButton(
            label: 'Next', onTap: () => setState(() => _step = _Step.place));
      case _Step.place:
        return Column(mainAxisSize: MainAxisSize.min, children: [
          PenRow(chosen: _pen, onPick: (c) => setState(() => _pen = c)),
          const SizedBox(height: 14),
          Row(children: [
            Expanded(
              child: KidsButton(
                label: 'Rub out',
                quiet: true,
                onTap: _canRubOut
                    ? () => setState(() => _scribbles.removeLast())
                    : null,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: KidsButton(
                label: 'Done',
                onTap: () => setState(() => _step =
                    _feelings.length < WhereScreen.most
                        ? _Step.more
                        : _Step.draw),
              ),
            ),
          ]),
        ]);
      case _Step.more:
        return Row(children: [
          Expanded(
              child: KidsButton(
                  label: "That's all",
                  quiet: true,
                  onTap: () => setState(() => _step = _Step.draw))),
          const SizedBox(width: 12),
          Expanded(
            child: KidsButton(
              label: 'Add one',
              onTap: () => setState(() {
                _justPicked = false;
                _step = _Step.pick;
              }),
            ),
          ),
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
            ? const SizedBox(height: 58)
            : KidsButton(
                label: 'Feed it', onTap: () => _feedKey.currentState?.feed());
      case _Step.done:
        return KidsButton(
            label: 'Back home', onTap: () => Navigator.of(context).pop());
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
