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

class _PizzaScreenState extends State<PizzaScreen> with TickerProviderStateMixin, KidsTimers {
  _Step _step = _Step.pick;
  final _picked = <Feeling>[];
  final _colours = <Feeling, Color>{};
  final _sizes = <Feeling, double>{};
  /// Slices in the pizza (their emoji has flown down into it).
  final _landed = <Feeling>[];
  /// The feeling being given a colour.
  int _colouring = 0;
  /// The slice being dragged.
  Feeling? _dragging;
  final int _session = DateTime.now().millisecondsSinceEpoch;
  bool _drew = false;
  String? _tell;

  /// The slices easing to their sizes (growing in as they land).
  late final AnimationController _tick = AnimationController(vsync: this, duration: const Duration(seconds: 1))..repeat();
  final _shown = <Feeling, double>{};

  /// An emoji flying down from the row at the top into the pizza.
  late final AnimationController _fly =
      pausable(AnimationController(vsync: this, duration: const Duration(milliseconds: 750))..addStatusListener(_land));
  Feeling? _flying;

  @override
  void dispose() {
    _tick.dispose();
    _fly.dispose();
    super.dispose();
  }

  void _toggle(Feeling f) => setState(() {
        if (!_picked.remove(f) && _picked.length < PizzaScreen.most) _picked.add(f);
      });

  /// Plain slices, for feelings given no colour (pale, none like a pen).
  static const _plain = [Color(0xFFEDE8F2), Color(0xFFE2DCE9), Color(0xFFF4F0F7), Color(0xFFD9D2E2)];

  void _colour(Color c) {
    if (_flying != null) return;
    final f = _picked[_colouring];
    setState(() {
      _colours[f] = c;
      _flying = f;
    });
    // its emoji flies down into the pizza, where its slice grows in
    _fly.forward(from: 0);
  }

  /// The emoji has landed: its slice grows in, then the next feeling.
  void _land(AnimationStatus status) {
    final f = _flying;
    if (status != AnimationStatus.completed || f == null || !mounted) return;
    {
      setState(() {
        _flying = null;
        _landed.add(f);
        _sizes[f] = 2;
      });
      after(const Duration(milliseconds: 500), () {
        setState(() {
          if (_colouring < _picked.length - 1) {
            _colouring++;
          } else {
            _step = _Step.size;
          }
        });
      });
    }
  }

  /// A slice dragged up grows, dragged down shrinks (the drag, not buttons:
  /// "what child will understand this?" user).
  void _dragStart(Offset at, Size size) => setState(() => _dragging = PizzaPainter.sliceAt(at, size, _slices()));

  void _drag(double dy) {
    final f = _dragging;
    if (f == null) return;
    setState(() => _sizes[f] =
        (_sizes[f]! - dy / 45).clamp(PizzaScreen.smallest.toDouble(), PizzaScreen.biggest.toDouble()));
  }

  List<(Feeling, Color, double)> _slices() => [
        for (final f in _landed) (f, _colours[f]!, _shown[f] ?? 0),
      ];

  Future<void> _draw() async {
    final img = await drawForExercise(
      context,
      exerciseId: PizzaScreen.exerciseId,
      exerciseTitle: PizzaScreen.title,
      session: _session,
      drawingName: 'My feelings pizza',
      // the pizza in the paper's top right, to draw from (user)
      corner: Align(
        alignment: Alignment.topRight,
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: AspectRatio(
            aspectRatio: 1,
            child: CustomPaint(
              key: const ValueKey('corner-pizza'),
              painter: PizzaPainter([for (final f in _landed) (f, _colours[f]!, _sizes[f] ?? 2)], emoji: 0.46),
            ),
          ),
        ),
      ),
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
        // (the colour is optional, and always the child pick)
        _Step.colour => 'Pick a colour for ${_picked[_colouring].name}, if you like.',
        _Step.size => 'Drag a slice up to make it bigger, or down to make it smaller.',
        _Step.done => _tell ?? (_drew ? 'Your feelings pizza is in My book.' : 'All done. Nice work.'),
      };

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: Listenable.merge([_tick, _fly]),
        builder: (context, _) {
          for (final f in _landed) {
            final target = _sizes[f] ?? 2;
            final now = _shown[f] ?? 0;
            _shown[f] = now + (target - now) * 0.18;
          }
          return KidsStage(
            pauser: _step == _Step.done ? null : pauser,
            title: PizzaScreen.title,
            words: _words,
            controlsKey: _step == _Step.colour ? 'colour $_colouring' : _step,
            stage: LayoutBuilder(builder: (context, box) => _stage(box.biggest)),
            controls: switch (_step) {
              _Step.pick => Align(
                  alignment: Alignment.bottomCenter,
                  child: KidsButton(
                      label: "That's all",
                      onTap: _picked.isEmpty ? null : () => setState(() => _step = _Step.colour)),
                ),
              _Step.colour => Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                  PenRow(chosen: _colours[_picked[_colouring]], onPick: _colour),
                  const SizedBox(height: 8),
                  // no colour: a plain slice, a shade of its own so slices stay apart
                  KidsLink(
                      key: const ValueKey('pizza-skip-colour'),
                      label: 'Skip',
                      onTap: () => _colour(_plain[_colouring % _plain.length])),
                ]),
              _Step.size => Align(alignment: Alignment.bottomCenter, child: KidsButton(label: 'Draw it', onTap: _draw)),
              _Step.done => _drew
                  ? const SizedBox.shrink()
                  : Align(alignment: Alignment.bottomCenter, child: KidsButton(label: 'Back home', onTap: () => Navigator.of(context).pop())),
            },
          );
        },
      );

  /// Picking: the eight feelings as big buttons, nothing else. Then the
  /// picked ones glide up into a row at the top (the rest fade away), and
  /// the pizza waits below for them.
  Widget _stage(Size size) {
    final picking = _step == _Step.pick;
    const cols = 4;
    final gap = size.width * 0.03;
    final bw = (size.width - gap * (cols + 1)) / cols;
    final bh = math.min(bw * 1.15, (size.height - gap * 3) / 2);
    final gridTop = (size.height - (bh * 2 + gap)) / 2;
    // the row at the top, once picked
    final rw = math.min(bw * 0.85, size.width / (_picked.length + 1));
    final rowLeft = (size.width - rw * _picked.length - gap * (_picked.length - 1)) / 2;
    Rect topSpot(int i) => Rect.fromLTWH(rowLeft + i * (rw + gap), 0, rw, rw * 1.1);
    final pizzaTop = rw * 1.1 + gap * 1.5;
    final pizza = Rect.fromLTWH(0, pizzaTop, size.width, math.max(0, size.height - pizzaTop));
    final pizzaC = pizza.center;

    final children = <Widget>[
      // the pizza, once the feelings are up top
      AnimatedPositioned(
        duration: const Duration(milliseconds: 600),
        curve: Curves.easeOutCubic,
        left: pizza.left,
        top: picking ? size.height : pizza.top,
        width: pizza.width,
        height: pizza.height,
        child: AnimatedOpacity(
          duration: const Duration(milliseconds: 500),
          opacity: picking ? 0 : 1,
          child: Center(
            child: AspectRatio(
              aspectRatio: 1,
              child: LayoutBuilder(
                builder: (context, box) => GestureDetector(
                  onVerticalDragStart: _step == _Step.size ? (d) => _dragStart(d.localPosition, box.biggest) : null,
                  onVerticalDragUpdate: _step == _Step.size ? (d) => _drag(d.delta.dy) : null,
                  onVerticalDragEnd: _step == _Step.size ? (_) => setState(() => _dragging = null) : null,
                  child: CustomPaint(
                    key: const ValueKey('pizza'),
                    painter: PizzaPainter(_slices(), lifted: _dragging, arrows: _step == _Step.size),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    ];
    for (final (i, f) in Feeling.values.indexed) {
      final picked = _picked.indexOf(f);
      final inGrid = Rect.fromLTWH(gap + (i % cols) * (bw + gap), gridTop + (i ~/ cols) * (bh + gap), bw, bh);
      final spot = picking || picked < 0 ? inGrid : topSpot(picked);
      final asked = _step == _Step.colour && picked == _colouring;
      children.add(AnimatedPositioned(
        key: ValueKey('feeling-${f.name}'),
        duration: const Duration(milliseconds: 650),
        curve: Curves.easeInOutBack,
        left: spot.left,
        top: spot.top,
        width: spot.width,
        height: spot.height,
        child: AnimatedOpacity(
          duration: const Duration(milliseconds: 350),
          // the ones not picked fade away
          opacity: picking || picked >= 0 ? 1 : 0,
          child: IgnorePointer(
            ignoring: !picking,
            child: AnimatedScale(
              duration: const Duration(milliseconds: 300),
              scale: asked ? 1.18 : 1,
              child: _FeelingButton(
                feeling: f,
                picked: picking && picked >= 0,
                colour: _colours[f],
                small: !picking,
                onTap: () => _toggle(f),
              ),
            ),
          ),
        ),
      ));
    }
    // a colour chosen: its emoji flies down into the pizza
    final flying = _flying;
    if (flying != null) {
      final from = topSpot(_picked.indexOf(flying)).center;
      final t = Curves.easeIn.transform(_fly.value);
      final at = Offset.lerp(from, pizzaC, t)! + Offset(0, -math.sin(math.pi * t) * size.height * 0.08);
      children.add(Positioned(
        left: at.dx - 30,
        top: at.dy - 30,
        width: 60,
        height: 60,
        child: IgnorePointer(
          child: Transform.scale(
            scale: 1.3 - 0.5 * t,
            child: FittedBox(child: Text(feelingEmoji[flying]!, key: const ValueKey('flying'), style: const TextStyle(fontSize: 48))),
          ),
        ),
      ));
    }
    return Stack(clipBehavior: Clip.none, children: children);
  }
}

/// One feeling as a big soft button: its emoji, its word under it; ticked
/// when picked; once up top, ringed in the colour the child gave it.
class _FeelingButton extends StatelessWidget {
  final Feeling feeling;
  final bool picked, small;
  final Color? colour;
  final VoidCallback onTap;
  const _FeelingButton({required this.feeling, required this.picked, required this.small, required this.colour, required this.onTap});

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        selected: picked,
        label: feeling.name,
        child: GestureDetector(
          onTap: onTap,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 300),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(22),
              // (one width for all: a thicker border nudged the picked one's
              // emoji and word out of line with the rest)
              border: Border.all(color: colour ?? (picked ? const Color(0xFFFF6B4A) : const Color(0xFFE1E8F0)), width: 4),
              boxShadow: const [BoxShadow(color: Color(0x22000000), blurRadius: 8, offset: Offset(0, 4))],
            ),
            child: Stack(clipBehavior: Clip.none, children: [
              // emoji and word together, centred in the button both ways
              // (they used to cling to its top left)
              Positioned.fill(
                child: LayoutBuilder(
                  builder: (context, box) => Center(
                    child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.center, children: [
                      Text(feelingEmoji[feeling]!,
                          textAlign: TextAlign.center,
                          style: TextStyle(fontSize: math.min(box.maxWidth, box.maxHeight) * (small ? 0.62 : 0.42), height: 1.1)),
                      // every word the same size (sized for the longest,
                      // from the button's width: user's rule for siblings)
                      if (!small)
                        Text(feeling.name,
                            maxLines: 1,
                            softWrap: false,
                            textAlign: TextAlign.center,
                            style: kidsPop(math.min(18, box.maxWidth / 4.6))),
                    ]),
                  ),
                ),
              ),
              // picked: a tick on its corner (the emoji keeps its size)
              if (picked)
                const Positioned(
                  right: -8,
                  top: -8,
                  child: CircleAvatar(
                    radius: 13,
                    backgroundColor: Color(0xFF2A2433),
                    child: Icon(Icons.check_rounded, size: 18, color: Colors.white),
                  ),
                ),
            ]),
          ),
        ),
      );
}

/// The pizza: a crust, and a slice per feeling in the colour the child gave
/// it, as big as they made it, its emoji on top.
class PizzaPainter extends CustomPainter {
  final List<(Feeling, Color, double)> slices;
  /// The slice being dragged: lifted out a little.
  final Feeling? lifted;
  /// Up-and-down arrows on each slice (they can be dragged).
  final bool arrows;
  /// The emojis' size, as a share of the pizza's radius (bigger on a small
  /// pizza, as in the drawing's corner, so they still read: user).
  final double emoji;
  PizzaPainter(this.slices, {this.lifted, this.arrows = false, this.emoji = 0.22});

  /// The slice under [at] (in a pizza of [size]), if any.
  static Feeling? sliceAt(Offset at, Size size, List<(Feeling, Color, double)> slices) {
    final c = size.center(Offset.zero);
    final d = at - c;
    if (d.distance > size.shortestSide * 0.48) return null;
    final total = slices.fold<double>(0, (a, s) => a + s.$3);
    if (total <= 0) return null;
    // the angle round from the top, clockwise
    var a = math.atan2(d.dy, d.dx) + math.pi / 2;
    if (a < 0) a += 2 * math.pi;
    var start = 0.0;
    for (final (f, _, share) in slices) {
      final sweep = 2 * math.pi * share / total;
      if (a < start + sweep) return f;
      start += sweep;
    }
    return slices.last.$1;
  }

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
      final mid = start + sweep / 2;
      // the one held lifts out of the pizza a little
      final out = f == lifted ? Offset(math.cos(mid), math.sin(mid)) * r * 0.06 : Offset.zero;
      final slice = rect.shift(out);
      canvas.drawArc(slice, start, sweep, true, Paint()..color = colour);
      canvas.drawArc(slice, start, sweep, true, Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4
        ..color = Colors.white);
      // its emoji on top, in the middle of the slice
      final at = c + out + Offset(math.cos(mid), math.sin(mid)) * r * 0.6;
      if (arrows) {
        final up = TextPainter(
          text: TextSpan(text: '↕', style: TextStyle(fontSize: r * 0.16, color: Colors.white, fontWeight: FontWeight.w900)),
          textDirection: TextDirection.ltr,
        )..layout();
        up.paint(canvas, at + Offset(-up.width / 2, r * 0.12));
      }
      final tp = TextPainter(
        text: TextSpan(text: feelingEmoji[f], style: TextStyle(fontSize: r * emoji)),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, at - Offset(tp.width / 2, tp.height / 2));
      start += sweep;
    }
  }

  @override
  bool shouldRepaint(PizzaPainter old) => true;
}
