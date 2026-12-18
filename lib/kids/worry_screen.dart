import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../services/database_service.dart';
import 'beastie.dart';
import 'beastie_figure.dart';
import 'kids_app.dart';
import 'kids_draw.dart';
import 'kids_widgets.dart';

/// Exercise 3, My worry monster (externalising, as in narrative therapy):
/// the child draws the worry as its own monster, outside themselves; can
/// give it a name of their own (or skip); shows how big it is; breathes it
/// smaller, one out-breath at a time; then lets it go, as they choose:
/// their beastie gobbles it up, or it floats away in a bubble. Ends with
/// the trusted grown-up line.
class WorryScreen extends StatefulWidget {
  final Beastie beastie;
  /// Tests: starts with this drawing (at the naming step).
  final ui.Image? debugWorry;
  const WorryScreen({super.key, required this.beastie, @visibleForTesting this.debugWorry});

  static const exerciseId = 1003;
  static const title = 'My worry monster';
  static const inCounts = 4, outCounts = 5;
  static const breaths = 3;

  @override
  State<WorryScreen> createState() => _WorryScreenState();
}

enum _Step { start, name, size, breathe, more, letGo, going, done }

enum _Way { gobble, float }

class _WorryScreenState extends State<WorryScreen> with TickerProviderStateMixin {
  _Step _step = _Step.start;
  ui.Image? _worry;
  final _name = TextEditingController();
  String get _called => _name.text.trim();
  /// How big the worry is: a share of the space (0.15 .. 1).
  double _size = 0.7;
  /// Its size before this breath (it shrinks on the out-breath).
  double _sizeBefore = 0.7;
  final int _session = DateTime.now().millisecondsSinceEpoch;
  _Way? _way;

  static const _count = Duration(seconds: 1);
  late final AnimationController _breath = AnimationController(
    vsync: this,
    duration: _count * (WorryScreen.inCounts + WorryScreen.outCounts),
  );
  int _breathsLeft = 0;
  late final AnimationController _go = AnimationController(vsync: this, duration: const Duration(milliseconds: 3200));

  @override
  void initState() {
    super.initState();
    if (widget.debugWorry != null) {
      _worry = widget.debugWorry;
      _step = _Step.name;
    }
    _breath.addStatusListener((s) {
      if (s != AnimationStatus.completed || !mounted) return;
      _breathsLeft--;
      if (_breathsLeft > 0 && _size > 0.16) {
        _sizeBefore = _size;
        _breath.forward(from: 0);
      } else {
        setState(() => _step = _Step.more);
      }
    });
    _breath.addListener(() {
      // the out-breath blows it smaller (a quarter each breath)
      final out = _breathOut;
      if (out > 0) _size = math.max(0.15, _sizeBefore * (1 - 0.25 * Curves.easeInOut.transform(out)));
    });
    _go.addStatusListener((s) {
      if (s == AnimationStatus.completed && mounted) setState(() => _step = _Step.done);
    });
  }

  @override
  void dispose() {
    _breath.dispose();
    _go.dispose();
    _name.dispose();
    super.dispose();
  }

  double get _breathT => _breath.value * (WorryScreen.inCounts + WorryScreen.outCounts);
  bool get _breathingIn => _breathT < WorryScreen.inCounts;
  /// How far through the out-breath (0 while breathing in).
  double get _breathOut => _breathingIn ? 0 : ((_breathT - WorryScreen.inCounts) / WorryScreen.outCounts).clamp(0.0, 1.0);
  int get _countNow => _breathingIn
      ? math.min(WorryScreen.inCounts, _breathT.floor() + 1)
      : math.min(WorryScreen.outCounts, (_breathT - WorryScreen.inCounts).floor() + 1);

  Future<void> _draw() async {
    final img = await drawForExercise(
      context,
      exerciseId: WorryScreen.exerciseId,
      exerciseTitle: WorryScreen.title,
      session: _session,
      drawingName: 'My worry monster',
    );
    if (!mounted || img == null) return;
    setState(() {
      _worry = img;
      _step = _Step.name;
    });
  }

  void _breathe(int times) {
    setState(() {
      _step = _Step.breathe;
      _breathsLeft = times;
      _sizeBefore = _size;
    });
    _breath.forward(from: 0);
  }

  void _letGo(_Way way) {
    setState(() {
      _way = way;
      _step = _Step.going;
    });
    _go.forward(from: 0);
  }

  String get _it => _called.isEmpty ? 'your worry monster' : _called;

  // The words, all in one place (to be voiced).
  String get _words => switch (_step) {
        _Step.start => 'Is something worrying you? Draw it as its own monster.',
        _Step.name => 'Want to give it a name? You can skip this.',
        _Step.size => 'How big is $_it? Drag up or down.',
        _Step.breathe => _breathingIn ? 'Breathe in…' : 'And blow it smaller…',
        _Step.more => 'Smaller still?',
        _Step.letGo => 'Ready to let $_it go?',
        _Step.going => _way == _Way.gobble ? 'Gobble gobble…' : 'Off it floats…',
        _Step.done => 'Gone. Telling a grown-up you trust can really help.',
      };

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _breath,
      builder: (context, _) => KidsStage(
        title: WorryScreen.title,
        words: _words,
        controlsKey: _step,
        resizeForKeyboard: _step == _Step.name,
        stage: _stage(),
        controls: _controls(),
      ),
    );
  }

  /// The worry on its paper, the beastie when it's time to let go, and
  /// the count while breathing.
  Widget _stage() {
    final worry = _worry;
    if (worry == null) {
      return const Center(child: Icon(Icons.edit_rounded, size: 96, color: Color(0x331C1B22)));
    }
    return LayoutBuilder(builder: (context, box) {
      final area = box.biggest;
      return GestureDetector(
        behavior: HitTestBehavior.opaque,
        onVerticalDragUpdate: _step == _Step.size
            ? (d) => setState(() => _size = (_size - d.delta.dy / area.height * 1.4).clamp(0.2, 1.0))
            : null,
        child: AnimatedBuilder(
          animation: Listenable.merge([_breath, _go]),
          builder: (context, _) {
            final letting = _step == _Step.letGo || _step == _Step.going || (_step == _Step.done && _way != null);
            final t = _go.value;
            // the beastie comes up from below when it's time to let go
            final beastieBox = Rect.fromLTWH(area.width * 0.2, area.height * 0.42, area.width * 0.6, area.height * 0.58);
            var centre = letting ? Offset(area.width / 2, area.height * 0.22) : area.center(Offset.zero);
            var side = math.min(area.width, area.height) * (letting ? math.min(_size, 0.45) : _size);
            var opacity = 1.0, turn = 0.0, bubble = 0.0;
            var swell = 1.0, open = 0.0;
            if (_step == _Step.going || _step == _Step.done) {
              if (_way == _Way.gobble) {
                // flies into the beastie's mouth, spinning smaller; a happy wobble
                final fly = Curves.easeInCubic.transform((t / 0.55).clamp(0.0, 1.0));
                // its real mouth, as BeastieFigure fits the beastie in its box
                final bs = widget.beastie.size;
                final k = math.min(beastieBox.width / bs.width, beastieBox.height / bs.height);
                final fit = Rect.fromCenter(center: beastieBox.center, width: bs.width * k, height: bs.height * k);
                final mouth = fit.topLeft + widget.beastie.mouth * k;
                // the mouth opens as it comes, then chomps and closes
                open = t < 0.5
                    ? Curves.easeOut.transform((t / 0.3).clamp(0.0, 1.0))
                    : (0.5 + 0.5 * math.cos((t - 0.5) / 0.3 * math.pi * 3)) * (1 - ((t - 0.5) / 0.3).clamp(0.0, 1.0));
                centre = Offset.lerp(centre, mouth, fly)!;
                side *= 1 - fly;
                turn = fly * math.pi * 1.5;
                opacity = 1 - ((t - 0.5) / 0.08).clamp(0.0, 1.0);
                final wobble = ((t - 0.55) / 0.45).clamp(0.0, 1.0);
                swell = 1 + 0.07 * math.sin(wobble * math.pi * 3) * (1 - wobble);
              } else {
                // a bubble forms round it, then it drifts up and away
                bubble = Curves.easeOut.transform((t / 0.25).clamp(0.0, 1.0));
                final rise = Curves.easeIn.transform(((t - 0.2) / 0.8).clamp(0.0, 1.0));
                centre = centre.translate(math.sin(rise * math.pi * 3) * area.width * 0.08, -rise * (area.height * 0.22 + side * 1.4));
                opacity = 1 - ((t - 0.7) / 0.3).clamp(0.0, 1.0);
              }
            }
            final aspect = worry.width / worry.height;
            final w = aspect >= 1 ? side : side * aspect, h = aspect >= 1 ? side / aspect : side;
            return Stack(clipBehavior: Clip.none, children: [
              if (letting)
                Positioned.fromRect(
                  rect: beastieBox,
                  child: TweenAnimationBuilder<double>(
                    tween: Tween(begin: 1, end: 0),
                    duration: const Duration(milliseconds: 600),
                    curve: Curves.easeOutBack,
                    builder: (context, v, child) => Transform.translate(offset: Offset(0, v * area.height * 0.5), child: child),
                    child: BeastieFigure(beastie: widget.beastie, swell: swell, mouthOpen: open),
                  ),
                ),
              if (opacity > 0 && side > 1)
                Positioned(
                  left: centre.dx - w / 2 - 10,
                  top: centre.dy - h / 2 - 10,
                  width: w + 20,
                  height: h + 20,
                  child: Opacity(
                    opacity: opacity,
                    child: Transform.rotate(
                      angle: turn,
                      child: CustomPaint(
                        key: const ValueKey('worry'),
                        painter: _WorryPainter(worry, bubble),
                      ),
                    ),
                  ),
                ),
              if (_called.isNotEmpty && !letting && _step != _Step.name)
                Positioned(
                  left: 0,
                  right: 0,
                  top: centre.dy + h / 2 + 16,
                  child: Text(_called, textAlign: TextAlign.center, style: kidsHeading(22)),
                ),
              if (_step == _Step.breathe)
                Positioned(
                  right: 8,
                  top: 0,
                  child: Text('$_countNow', key: const ValueKey('worry-count'), style: kidsHeading(52)),
                ),
            ]);
          },
        ),
      );
    });
  }

  Widget _controls() {
    switch (_step) {
      case _Step.start:
        return Align(alignment: Alignment.bottomCenter, child: KidsButton(label: 'Draw it', onTap: _draw));
      case _Step.name:
        return Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(
            key: const ValueKey('worry-name'),
            controller: _name,
            textAlign: TextAlign.center,
            textCapitalization: TextCapitalization.words,
            maxLength: 24,
            style: kidsHeading(24),
            decoration: InputDecoration(
              counterText: '',
              filled: true,
              fillColor: KidsColours.glass,
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(20), borderSide: const BorderSide(color: KidsColours.ink, width: 2)),
            ),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 12),
          Row(children: [
            Expanded(
              child: KidsButton(
                label: 'Skip',
                quiet: true,
                onTap: () {
                  _name.clear();
                  FocusScope.of(context).unfocus();
                  setState(() => _step = _Step.size);
                },
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: KidsButton(
                label: 'Next',
                onTap: _called.isEmpty
                    ? null
                    : () {
                        FocusScope.of(context).unfocus();
                        // its page in My book is called by its name
                        if (widget.debugWorry == null) DatabaseService().setDrawingLabel(_session, 1, _called);
                        setState(() => _step = _Step.size);
                      },
              ),
            ),
          ]),
        ]);
      case _Step.size:
        return Align(
            alignment: Alignment.bottomCenter,
            child: KidsButton(label: "That's how big", onTap: () => _breathe(WorryScreen.breaths)));
      case _Step.breathe:
      case _Step.going:
        return const SizedBox.shrink();
      case _Step.more:
        return Row(children: [
          Expanded(child: KidsButton(label: 'One more', quiet: true, onTap: _size > 0.16 ? () => _breathe(1) : null)),
          const SizedBox(width: 12),
          Expanded(child: KidsButton(label: 'Small enough', onTap: () => setState(() => _step = _Step.letGo))),
        ]);
      case _Step.letGo:
        return Row(children: [
          Expanded(child: KidsButton(label: 'Gobble it up', onTap: () => _letGo(_Way.gobble))),
          const SizedBox(width: 12),
          Expanded(child: KidsButton(label: 'Float it away', onTap: () => _letGo(_Way.float))),
        ]);
      case _Step.done:
        return Align(
            alignment: Alignment.bottomCenter,
            child: KidsButton(label: 'Back home', onTap: () => Navigator.of(context).pop()));
    }
  }
}

/// The worry on its white paper; with [bubble] > 0, inside a soap bubble.
class _WorryPainter extends CustomPainter {
  final ui.Image image;
  final double bubble;
  _WorryPainter(this.image, this.bubble);

  @override
  void paint(Canvas canvas, Size size) {
    final r = (Offset.zero & size).deflate(10);
    canvas.drawRRect(RRect.fromRectAndRadius(r.inflate(8), const Radius.circular(14)), Paint()..color = Colors.white);
    canvas.drawRRect(RRect.fromRectAndRadius(r.inflate(8), const Radius.circular(14)), Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..color = const Color(0x22000000));
    canvas.drawImageRect(image, Offset.zero & Size(image.width.toDouble(), image.height.toDouble()), r,
        Paint()..filterQuality = FilterQuality.medium);
    if (bubble > 0) {
      final c = size.center(Offset.zero);
      final rad = size.longestSide * 0.62 * (0.7 + 0.3 * bubble);
      canvas.drawCircle(c, rad, Paint()
        ..shader = RadialGradient(colors: [
          const Color(0x00FFFFFF),
          const Color(0x2280D8FF),
          Color.fromRGBO(170, 220, 255, 0.55 * bubble),
        ], stops: const [0.6, 0.88, 1]).createShader(Rect.fromCircle(center: c, radius: rad)));
      canvas.drawCircle(c, rad, Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5
        ..color = Color.fromRGBO(120, 190, 240, 0.8 * bubble));
      // the shine
      canvas.drawArc(Rect.fromCircle(center: c, radius: rad * 0.78), math.pi * 1.1, math.pi * 0.35, false, Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 5
        ..strokeCap = StrokeCap.round
        ..color = Color.fromRGBO(255, 255, 255, 0.85 * bubble));
    }
  }

  @override
  bool shouldRepaint(_WorryPainter old) => old.image != image || old.bubble != bubble;
}
