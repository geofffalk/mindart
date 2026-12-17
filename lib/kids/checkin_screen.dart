import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../models/drawing_level.dart';
import '../screens/paint_screen.dart';
import 'beastie.dart';
import 'beastie_figure.dart';
import 'kids_app.dart';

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

enum _Step { feeling, shows, canvas, draw, done }

const _who = 'your beastie';

/// Felt-tip pens: bright, easy to tell apart, none tied to a feeling.
const _pens = [
  Color(0xFFFF4D4D), Color(0xFFFF9F1C), Color(0xFFFFD23F), Color(0xFF3DDC84),
  Color(0xFF2EC4F1), Color(0xFF4D6BFF), Color(0xFFB45CFF), Color(0xFFFF6EC7),
];

class _CheckInScreenState extends State<CheckInScreen> with SingleTickerProviderStateMixin {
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
  late final AnimationController _payoff = AnimationController(vsync: this, duration: const Duration(milliseconds: 2600));

  @override
  void dispose() {
    _payoff.dispose();
    super.dispose();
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
    final route = MaterialPageRoute<PaintResult>(
      builder: (_) => PaintScreen(
        meditationId: CheckInScreen.meditationId,
        meditationTitle: 'Beastie check-in',
        sessionTime: _session,
        drawingIndex: 1,
        drawingName: 'My beastie today',
        level: DrawingLevel.basic,
        basicShapes: true,
        // the beastie zooms into the corner of the paper: still in view,
        // with its face and scribbles, while the child draws
        corner: Hero(
          tag: _heroTag,
          child: BeastieFigure(beastie: widget.beastie, feeling: _feeling, scribbles: _scribbles),
        ),
      ),
    );
    final pushed = Navigator.of(context).push(route);
    void arrived(AnimationStatus s) {
      if (s != AnimationStatus.completed) return;
      route.animation?.removeStatusListener(arrived);
      if (mounted) setState(() => _flyBack = false);
    }
    route.animation?.addStatusListener(arrived);
    final result = await pushed;
    final png = result != null && result.saved ? result.display : null;
    ui.Image? img;
    if (png != null) {
      final codec = await ui.instantiateImageCodec(png);
      img = (await codec.getNextFrame()).image;
    }
    if (!mounted) return;
    setState(() {
      _drawing = img;
      _step = _Step.done;
    });
    if (img != null) _payoff.forward(from: 0);
  }

  String get _words => switch (_step) {
        _Step.feeling => 'How is $_who feeling right now?',
        _Step.shows => 'Your beastie feels ${_feeling!.name}.',
        _Step.canvas => 'Where does $_who feel it? Pick a pen and scribble there. Anywhere, or nowhere.',
        _Step.draw => 'Want to draw it?',
        _Step.done => _drawing == null ? 'All done. Nice work.' : 'Kept in My book. Nice work.',
      };

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 4, 8, 0),
            child: Row(children: [
              IconButton(
                tooltip: 'Close',
                iconSize: 30,
                icon: const Icon(Icons.close_rounded, color: KidsColours.ink),
                onPressed: () => Navigator.of(context).pop(),
              ),
              const Spacer(),
              Text('Beastie check-in', style: kidsBody(17, colour: KidsColours.soft)),
              const Spacer(),
              const SizedBox(width: 48),
            ]),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: AnimatedBuilder(
                animation: _payoff,
                builder: (context, _) => HeroMode(
                enabled: _flyBack,
                child: Hero(
                tag: _heroTag,
                child: BeastieFigure(
                beastie: widget.beastie,
                feeling: _feeling,
                scribbles: _scribbles,
                pen: _step == _Step.canvas ? _pen : null,
                onScribble: () => setState(() {}),
                drawing: _drawing,
                drawingT: _payoff.value,
                ),
                ),
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(22, 8, 22, 8),
            child: Text(_words, textAlign: TextAlign.center, style: kidsHeading(24)),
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
      case _Step.feeling:
        return _FeelingChips(selected: _feeling, onPick: _pickFeeling);
      case _Step.shows:
        return _Go(label: 'Next', onTap: _toCanvas);
      case _Step.canvas:
        return Column(mainAxisSize: MainAxisSize.min, children: [
          Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
            for (final c in _pens)
              _PenButton(colour: c, chosen: _pen == c, onTap: () => setState(() => _pen = c)),
          ]),
          const SizedBox(height: 14),
          Row(children: [
            Expanded(
              child: _Go(
                label: 'Rub out',
                quiet: true,
                onTap: _scribbles.isEmpty ? null : () => setState(() => _scribbles.removeLast()),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(child: _Go(label: 'Done', onTap: _placed)),
          ]),
        ]);
      case _Step.draw:
        return Row(children: [
          Expanded(child: _Go(label: 'Not now', quiet: true, onTap: () => setState(() => _step = _Step.done))),
          const SizedBox(width: 12),
          Expanded(child: _Go(label: 'Draw it', onTap: _draw)),
        ]);
      case _Step.done:
        return _Go(label: 'Back home', onTap: () => Navigator.of(context).pop());
    }
  }
}

/// The feelings as words, all alike: no colours that would suggest one.
class _FeelingChips extends StatelessWidget {
  final Feeling? selected;
  final ValueChanged<Feeling> onPick;
  const _FeelingChips({required this.selected, required this.onPick});

  @override
  Widget build(BuildContext context) {
    return Wrap(
      alignment: WrapAlignment.center,
      spacing: 10,
      runSpacing: 10,
      children: [
        for (final f in Feeling.values)
          Semantics(
            button: true,
            selected: selected == f,
            child: GestureDetector(
              onTap: () => onPick(f),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                constraints: const BoxConstraints(minHeight: 52, minWidth: 96),
                padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                decoration: BoxDecoration(
                  color: selected == f ? KidsColours.ink : KidsColours.card,
                  borderRadius: BorderRadius.circular(26),
                  border: Border.all(color: KidsColours.ink, width: 2.5),
                ),
                child: Text(f.name, textAlign: TextAlign.center,
                    style: kidsBody(19, colour: selected == f ? Colors.white : KidsColours.ink, weight: FontWeight.w700)),
              ),
            ),
          ),
      ],
    );
  }
}

/// A felt-tip pen: its coloured cap and a white barrel; lifted when chosen.
class _PenButton extends StatelessWidget {
  final Color colour;
  final bool chosen;
  final VoidCallback onTap;
  const _PenButton({required this.colour, required this.chosen, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: chosen,
      label: 'Pen',
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          transform: Matrix4.translationValues(0, chosen ? -10 : 0, 0),
          width: 36,
          height: 72,
          child: Column(children: [
            Container(
              width: 22,
              height: 12,
              decoration: BoxDecoration(
                color: colour,
                borderRadius: const BorderRadius.vertical(top: Radius.circular(11)),
                border: Border.all(color: KidsColours.ink, width: 2),
              ),
            ),
            Container(
              width: 34,
              height: 56,
              decoration: BoxDecoration(
                color: colour,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: KidsColours.ink, width: chosen ? 3.5 : 2),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}

class _Go extends StatelessWidget {
  final String label;
  final VoidCallback? onTap;
  final bool quiet;
  const _Go({required this.label, required this.onTap, this.quiet = false});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      height: 58,
      child: FilledButton(
        onPressed: onTap,
        style: FilledButton.styleFrom(
          backgroundColor: quiet ? KidsColours.card : KidsColours.go,
          foregroundColor: quiet ? KidsColours.ink : Colors.white,
          disabledBackgroundColor: const Color(0xFFEDE3D3),
          side: quiet ? const BorderSide(color: KidsColours.ink, width: 2) : null,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(29)),
        ),
        child: Text(label, style: kidsBody(20, colour: quiet ? KidsColours.ink : Colors.white, weight: FontWeight.w700)),
      ),
    );
  }
}
