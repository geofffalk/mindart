import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import 'beastie.dart';
import 'beastie_figure.dart';
import 'kids_app.dart';
import 'kids_draw.dart';
import 'child_body.dart';
import 'feeling_beastie.dart';
import 'kids_widgets.dart';
import 'my_book_screen.dart';

/// Exercise 10, Before and after. A beastie arrives to play the feeling the
/// child names (at random); the child gives it the
/// big feeling they have now (asked once; its face shows it and keeps it),
/// draws it just as it is, breathes three slow balloon breaths, then draws
/// it again just as it is now; the two are shown side by side to look at
/// together. It ends, as the worry monster does, with telling a grown-up
/// they trust. Both drawings are kept in My book.
class BeforeAfterScreen extends StatefulWidget {
  /// Tests: the beasties (else the cast and the child's own).
  final List<Beastie>? cast;

  /// Tests: the drawing steps (drawing 1, then 2), else the drawing screen.
  @visibleForTesting
  final Future<ui.Image?> Function(BuildContext context, int drawing)? draw;

  const BeforeAfterScreen({super.key, this.cast, this.draw});

  static const title = 'Before and after';
  static const exerciseId = 1011;
  // (five balloon breaths: three was too thin a change to compare across)
  static const breaths = 5;
  static const inSecs = 4.0, outSecs = 5.0;

  @override
  State<BeforeAfterScreen> createState() => _BeforeAfterScreenState();
}

enum _Step { feeling, shows, before, breathe, after, compare, done }

class _BeforeAfterScreenState extends State<BeforeAfterScreen> with TickerProviderStateMixin, KidsTimers {
  _Step _step = _Step.feeling;
  Feeling? _feeling;
  ui.Image? _before, _after;
  String? _tell;
  final int _session = DateTime.now().millisecondsSinceEpoch;

  /// The beastie playing the feeling (at random once it's named: review
  /// §3·0; none belongs to a feeling).
  Beastie? _beastie;
  FeelingCast _cast = FeelingCast(const []);

  @override
  void initState() {
    super.initState();
    final given = widget.cast;
    if (given != null) {
      _cast = FeelingCast(given);
    } else {
      FeelingCast.load().then((all) {
        if (mounted) setState(() => _cast = FeelingCast(all));
      });
    }
  }
  late final AnimationController _breath = pausable(AnimationController(
      vsync: this,
      duration: Duration(
          milliseconds: ((BeforeAfterScreen.inSecs + BeforeAfterScreen.outSecs) * 1000 * BeforeAfterScreen.breaths).round()))
    ..addStatusListener((s) {
      if (s == AnimationStatus.completed && mounted) setState(() => _step = _Step.after);
    }));

  @override
  void dispose() {
    _breath.dispose();
    super.dispose();
  }

  void _pick(Feeling f) {
    if (_feeling != null) return;
    setState(() => _feeling = f);
    after(const Duration(milliseconds: 450), () {
      setState(() {
        _beastie = _cast.pick(f);
        _step = _Step.shows;
      });
      after(const Duration(milliseconds: 2000), () {
        if (_step == _Step.shows) setState(() => _step = _Step.before);
      });
    });
  }

  Future<ui.Image?> _drawing(int which) =>
      widget.draw?.call(context, which) ??
      drawForExercise(
        context,
        beastie: _beastie,
        feeling: _feeling,
        exerciseId: BeforeAfterScreen.exerciseId,
        exerciseTitle: BeforeAfterScreen.title,
        session: _session,
        drawingIndex: which,
        drawingName: which == 1 ? 'Before' : 'After',
        corner: _beastie == null ? null : CornerBeastie(beastie: _beastie!, feeling: _feeling),
      );

  Future<void> _drawBefore() async {
    final img = await _drawing(1);
    if (!mounted) return;
    if (img == null) return _end();
    setState(() {
      _before = img;
      _step = _Step.breathe;
    });
    _breath.forward(from: 0);
  }

  Future<void> _drawAfter() async {
    final img = await _drawing(2);
    if (!mounted) return;
    if (img == null) return _end();
    setState(() {
      _after = img;
      _step = _Step.compare;
    });
    after(const Duration(seconds: 8), _end);
  }

  void _end() {
    setState(() => _step = _Step.done);
    // (only after the tender feelings, as everywhere else: not after happy)
    final tell = grownUpWords([_feeling]);
    if (tell != null) after(const Duration(milliseconds: 1500), () => setState(() => _tell = tell));
    // with drawings: on into My book by itself
    if (_before != null && widget.draw == null) {
      after(Duration(milliseconds: tell == null ? 3000 : 6500), () => openMyBookWith(context, _session));
    }
  }

  ({bool inward, int count, double full}) get _now {
    final per = BeforeAfterScreen.inSecs + BeforeAfterScreen.outSecs;
    final secs = _breath.value * per * BeforeAfterScreen.breaths;
    final t = secs - math.min(BeforeAfterScreen.breaths - 1, secs ~/ per) * per;
    final inward = t < BeforeAfterScreen.inSecs;
    final count = inward ? t.floor() + 1 : (t - BeforeAfterScreen.inSecs).floor() + 1;
    final full = inward
        ? Curves.easeInOut.transform(t / BeforeAfterScreen.inSecs)
        : 1 - Curves.easeInOut.transform(((t - BeforeAfterScreen.inSecs) / BeforeAfterScreen.outSecs).clamp(0.0, 1.0));
    return (inward: inward, count: count, full: full);
  }

  // The words, all in one place (to be voiced). The child is the beastie: "you".
  String get _words => switch (_step) {
        _Step.feeling => 'What big feeling do you have right now?',
        _Step.shows => 'Here is your ${_feeling!.name} feeling.',
        _Step.before => 'Draw your ${_feeling!.name} feeling.',
        _Step.breathe => _now.inward ? 'Breathe in…' : 'And out…',
        _Step.after => 'Now draw it again, just as it is now.',
        // (no change is expected: asking what is different asks for one)
        _Step.compare => 'Look at both. Is anything different, or the same? Both are OK.',
        _Step.done => _tell ?? 'All done. Nice work.',
      };

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _breath,
        builder: (context, _) => KidsStage(
          pauser: _step == _Step.done ? null : pauser,
          title: BeforeAfterScreen.title,
          words: _words,
          highlight: _feeling == null || _step != _Step.shows || _beastie == null ? null : (_feeling!.name, _beastie!.colour),
          controlsKey: _step == _Step.breathe ? 'breathe ${_now.count}' : _step,
          stage: _step == _Step.compare || (_step == _Step.done && _after != null) ? _together() : _figure(),
          controls: switch (_step) {
            _Step.feeling => FeelingChips(selected: _feeling, onPick: _pick),
            _Step.before => KidsButton(label: 'Draw it', onTap: _drawBefore),
            _Step.breathe => Center(child: Text('${_now.count}', style: kidsHeading(56))),
            _Step.after => KidsButton(label: 'Draw it again', onTap: _drawAfter),
            _Step.done when _before == null || widget.draw != null =>
              Align(alignment: Alignment.bottomCenter, child: KidsButton(label: 'Back home', onTap: () => Navigator.of(context).pop())),
            _ => const SizedBox.shrink(),
          },
        ),
      );

  Widget _figure() => _beastie == null
      // (before a feeling is named: no beastie yet; the child's own body)
      ? const ChildBodyFigure()
      : FractionallySizedBox(
        heightFactor: 0.9,
        alignment: Alignment.bottomCenter,
        child: BeastieFigure(
          key: const ValueKey('before-after-beastie'),
          beastie: _beastie!,
          // its face keeps the feeling (never back to neutral)
          feeling: _feeling,
          belly: _step == _Step.breathe ? _now.full : 0,
          idle: _step != _Step.breathe,
        ),
      );

  /// Before and after, side by side, each on its own paper.
  Widget _together() => Row(children: [
        for (final (i, (label, img)) in [('Before', _before), ('After', _after)].indexed) ...[
          if (i > 0) const SizedBox(width: 12),
          Expanded(
            child: Column(children: [
              Expanded(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(18),
                  child: ColoredBox(
                    color: Colors.white,
                    child: img == null ? const SizedBox.expand() : RawImage(key: ValueKey('drawing-$label'), image: img, fit: BoxFit.contain),
                  ),
                ),
              ),
              const SizedBox(height: 6),
              Text(label, style: kidsPop(17, colour: KidsColours.soft)),
            ]),
          ),
        ],
      ]);
}
