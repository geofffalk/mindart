import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'beastie.dart';
import 'kids_app.dart';
import 'kids_draw.dart';
import 'kids_widgets.dart';
import 'my_book_screen.dart';

/// Exercise 9, Feelings pizza. The child picks today's feelings (as many as
/// they like), gives each a colour of their own (none is suggested: no
/// colour stands for a feeling), and makes each slice of the pizza as big
/// as that feeling is today. Then they draw it, kept in My book. After
/// lonely, sad or scared, the grown-up line.
class PizzaScreen extends StatefulWidget {
  const PizzaScreen({super.key});

  static const title = 'Feelings pizza';
  static const exerciseId = 1010;
  static const smallest = 1, biggest = 5;
  /// The most feelings on one pizza (their size buttons must fit).
  static const most = 4;

  @override
  State<PizzaScreen> createState() => _PizzaScreenState();
}

enum _Step { pick, colour, size, done }

class _PizzaScreenState extends State<PizzaScreen> with SingleTickerProviderStateMixin, KidsTimers {
  _Step _step = _Step.pick;
  final _picked = <Feeling>[];
  final _colours = <Feeling, Color>{};
  final _sizes = <Feeling, int>{};
  /// The feeling being given a colour.
  int _colouring = 0;
  final int _session = DateTime.now().millisecondsSinceEpoch;
  bool _drew = false;
  String? _tell;

  /// The slices easing to their sizes.
  late final AnimationController _tick = AnimationController(vsync: this, duration: const Duration(seconds: 1))..repeat();
  final _shown = <Feeling, double>{};

  @override
  void dispose() {
    _tick.dispose();
    super.dispose();
  }

  void _toggle(Feeling f) => setState(() {
        if (!_picked.remove(f) && _picked.length < PizzaScreen.most) _picked.add(f);
      });

  void _colour(Color c) {
    final f = _picked[_colouring];
    setState(() => _colours[f] = c);
    after(const Duration(milliseconds: 700), () {
      setState(() {
        if (_colouring < _picked.length - 1) {
          _colouring++;
        } else {
          for (final f in _picked) {
            _sizes[f] = 2;
          }
          _step = _Step.size;
        }
      });
    });
  }

  void _resize(Feeling f, int by) => setState(() {
        _sizes[f] = (_sizes[f]! + by).clamp(PizzaScreen.smallest, PizzaScreen.biggest);
      });

  Future<void> _draw() async {
    final img = await drawForExercise(
      context,
      exerciseId: PizzaScreen.exerciseId,
      exerciseTitle: PizzaScreen.title,
      session: _session,
      drawingName: 'My feelings pizza',
    );
    if (!mounted) return;
    _drew = img != null;
    setState(() => _step = _Step.done);
    final tell = grownUpWords(_picked);
    if (tell != null) after(const Duration(milliseconds: 2500), () => setState(() => _tell = tell));
    if (_drew) after(Duration(milliseconds: tell == null ? 3000 : 7000), () => openMyBookWith(context, _session));
  }

  // The words, all in one place (to be voiced).
  String get _words => switch (_step) {
        _Step.pick => 'Which feelings are in you today? Pick up to four.',
        _Step.colour => 'What colour is ${_picked[_colouring].name} for you?',
        _Step.size => 'Make each slice as big as it feels.',
        _Step.done => _tell ?? (_drew ? 'Your feelings pizza is in My book.' : 'All done. Nice work.'),
      };

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _tick,
        builder: (context, _) {
          for (final f in _picked) {
            final target = (_sizes[f] ?? 2).toDouble();
            final now = _shown[f] ?? 0;
            _shown[f] = now + (target - now) * 0.18;
          }
          final slices = [
            for (final f in _picked)
              if (_colours[f] != null) (f, _colours[f]!, _shown[f] ?? 0),
          ];
          return KidsStage(
            title: PizzaScreen.title,
            words: _words,
            controlsKey: _step == _Step.colour ? 'colour $_colouring' : _step,
            stage: Column(children: [
              Expanded(
                child: Center(
                  child: AspectRatio(
                    aspectRatio: 1,
                    child: CustomPaint(key: const ValueKey('pizza'), painter: PizzaPainter(slices)),
                  ),
                ),
              ),
              // (the feelings fill the dock: "that's all" waits here)
              if (_step == _Step.pick)
                AnimatedOpacity(
                  opacity: _picked.isEmpty ? 0 : 1,
                  duration: const Duration(milliseconds: 250),
                  child: KidsButton(
                      label: "That's all",
                      onTap: _picked.isEmpty ? null : () => setState(() => _step = _Step.colour)),
                ),
            ]),
            controls: switch (_step) {
              _Step.pick => FeelingChips(selected: null, ticked: _picked.toSet(), onPick: _toggle),
              _Step.colour => Center(child: PenRow(chosen: _colours[_picked[_colouring]], onPick: _colour)),
              _Step.size => Column(mainAxisSize: MainAxisSize.min, children: [
                  Wrap(alignment: WrapAlignment.center, spacing: 10, runSpacing: 6, children: [
                    for (final f in _picked) _SizeRow(feeling: f, colour: _colours[f]!, onSize: (by) => _resize(f, by)),
                  ]),
                  const SizedBox(height: 10),
                  KidsButton(label: 'Draw it', onTap: _draw),
                ]),
              _Step.done => _drew
                  ? const SizedBox.shrink()
                  : Align(alignment: Alignment.bottomCenter, child: KidsButton(label: 'Back home', onTap: () => Navigator.of(context).pop())),
            },
          );
        },
      );
}

/// One feeling's size: smaller, its emoji, bigger.
class _SizeRow extends StatelessWidget {
  final Feeling feeling;
  final Color colour;
  final ValueChanged<int> onSize;
  const _SizeRow({required this.feeling, required this.colour, required this.onSize});

  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
        _round('−', 'Smaller ${feeling.name}', () => onSize(-1)),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Text(feelingEmoji[feeling]!, style: const TextStyle(fontSize: 26)),
        ),
        _round('+', 'Bigger ${feeling.name}', () => onSize(1)),
      ]);

  Widget _round(String sign, String label, VoidCallback onTap) => Semantics(
        label: label,
        button: true,
        child: GestureDetector(
          onTap: onTap,
          child: Container(
            width: 40,
            height: 40,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: Colors.white,
              border: Border.all(color: colour, width: 3),
            ),
            child: Text(sign, style: kidsPop(22)),
          ),
        ),
      );
}

/// The pizza: a crust, and a slice per feeling in the colour the child gave
/// it, as big as they made it, its emoji on top.
class PizzaPainter extends CustomPainter {
  final List<(Feeling, Color, double)> slices;
  PizzaPainter(this.slices);

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.shortestSide * 0.44;
    // the crust
    canvas.drawCircle(c, r * 1.08, Paint()..color = const Color(0xFFE8B66B));
    canvas.drawCircle(c, r, Paint()..color = const Color(0xFFFFF4DF));
    final total = slices.fold<double>(0, (a, s) => a + s.$3);
    if (total <= 0) {
      // nothing yet: a plain base
      canvas.drawCircle(c, r, Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..color = const Color(0xFFE8D2AE));
      return;
    }
    var start = -math.pi / 2;
    final rect = Rect.fromCircle(center: c, radius: r);
    for (final (f, colour, share) in slices) {
      final sweep = 2 * math.pi * share / total;
      canvas.drawArc(rect, start, sweep, true, Paint()..color = colour);
      canvas.drawArc(rect, start, sweep, true, Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4
        ..color = Colors.white);
      // its emoji on top, in the middle of the slice
      final mid = start + sweep / 2;
      final at = c + Offset(math.cos(mid), math.sin(mid)) * r * 0.6;
      final tp = TextPainter(
        text: TextSpan(text: feelingEmoji[f], style: TextStyle(fontSize: r * 0.22)),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, at - Offset(tp.width / 2, tp.height / 2));
      start += sweep;
    }
  }

  @override
  bool shouldRepaint(PizzaPainter old) => true;
}
