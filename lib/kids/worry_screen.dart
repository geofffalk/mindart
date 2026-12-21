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
  /// Opens straight into drawing the worry (tests of the start screen: off).
  final bool startDrawing;
  const WorryScreen(
      {super.key, required this.beastie, @visibleForTesting this.debugWorry, @visibleForTesting this.startDrawing = true});

  static const exerciseId = 1003;
  static const title = 'My worry monster';
  static const inCounts = 4, outCounts = 5;
  static const breaths = 3;

  @override
  State<WorryScreen> createState() => _WorryScreenState();
}

enum _Step { start, size, breathe, letGo, going, done }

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
      _step = _Step.size;
    } else if (widget.startDrawing) {
      // straight into drawing the worry (user: fewer taps); closed without
      // a drawing, the start's Draw it is there
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _draw();
      });
    }
    _breath.addStatusListener((s) {
      if (s != AnimationStatus.completed || !mounted) return;
      _breathsLeft--;
      if (_breathsLeft > 0 && _size > 0.16) {
        _sizeBefore = _size;
        _breath.forward(from: 0);
      } else {
        // breathed small: straight on to letting it go (one more breath is
        // offered there)
        setState(() => _step = _Step.letGo);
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
      beastie: widget.beastie,
      exerciseId: WorryScreen.exerciseId,
      exerciseTitle: WorryScreen.title,
      session: _session,
      drawingName: 'My worry monster',
    );
    if (!mounted || img == null) return;
    setState(() {
      _worry = img;
      _step = _Step.size;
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
        _Step.size => 'How big is $_it? Drag up or down.',
        _Step.breathe => _breathingIn ? 'Breathe in…' : 'And blow it smaller…',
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
        resizeForKeyboard: _step == _Step.size,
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
            // breathing it smaller: the child's beastie blows at it (user)
            final blowing = _step == _Step.breathe;
            final withBeastie = letting || blowing;
            final t = _go.value;
            // the worry takes most of the screen; the beastie comes up into
            // the bottom corner (user)
            final beastieBox = Rect.fromLTWH(area.width * 0.64, area.height * 0.6, area.width * 0.36, area.height * 0.4);
            final bs = widget.beastie.size;
            final bk = math.min(beastieBox.width / bs.width, beastieBox.height / bs.height);
            final bfit = Rect.fromCenter(center: beastieBox.center, width: bs.width * bk, height: bs.height * bk);
            final mouth = bfit.topLeft + widget.beastie.mouth * bk;
            var centre = withBeastie ? Offset(area.width * 0.42, area.height * 0.4) : area.center(Offset.zero);
            // (with the beastie there a little smaller, still in proportion)
            var side = math.min(area.width, area.height) * _size * (withBeastie ? 0.8 : 1);
            var opacity = 1.0, turn = 0.0, bubble = 0.0;
            var swell = 1.0, open = 0.0, belly = 0.0, blow = 0.0;
            if (_step == _Step.breathe) {
              // in: its belly fills; out: lips pursed, it blows, the worry
              // wobbles as the wind hits it
              belly = _breathingIn ? Curves.easeInOut.transform((_breathT / WorryScreen.inCounts).clamp(0.0, 1.0)) : 1 - Curves.easeInOut.transform(_breathOut);
              blow = _breathingIn ? 0 : 1 - _breathOut * 0.4;
              if (!_breathingIn) turn = math.sin(_breathT * 18) * 0.06 * (1 - _breathOut);
            }
            if (_step == _Step.going || _step == _Step.done) {
              if (_way == _Way.gobble) {
                // flies into the beastie's mouth, spinning smaller; a happy wobble
                final fly = Curves.easeInCubic.transform((t / 0.55).clamp(0.0, 1.0));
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
              if (withBeastie)
                Positioned.fromRect(
                  rect: beastieBox,
                  child: TweenAnimationBuilder<double>(
                    tween: Tween(begin: 1, end: 0),
                    duration: const Duration(milliseconds: 600),
                    curve: Curves.easeOutBack,
                    builder: (context, v, child) => Transform.translate(offset: Offset(0, v * area.height * 0.5), child: child),
                    child: BeastieFigure(
                        beastie: widget.beastie, swell: swell, mouthOpen: open, belly: belly, blow: blow, idle: !blowing),
                  ),
                ),
              // the wind from its mouth to the worry
              if (blow > 0)
                Positioned.fill(
                  child: IgnorePointer(
                    child: CustomPaint(painter: _WindPainter(mouth, centre, _breathT, _breathOut)),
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
              if (_called.isNotEmpty && !withBeastie)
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
      case _Step.size:
        // sizing it, and a name of their own if they like (never suggested)
        return Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(
            key: const ValueKey('worry-name'),
            controller: _name,
            textAlign: TextAlign.center,
            textCapitalization: TextCapitalization.words,
            maxLength: 24,
            style: kidsHeading(22),
            decoration: InputDecoration(
              counterText: '',
              hintText: 'Its name, if you like',
              hintStyle: kidsBody(18, colour: KidsColours.soft),
              filled: true,
              fillColor: KidsColours.glass,
              contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(20), borderSide: BorderSide.none),
            ),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 10),
          KidsButton(
            label: 'Blow it smaller',
            onTap: () {
              FocusScope.of(context).unfocus();
              // its page in My book is called by its name
              if (_called.isNotEmpty && widget.debugWorry == null) {
                DatabaseService().setDrawingLabel(_session, 1, _called);
              }
              _breathe(WorryScreen.breaths);
            },
          ),
        ]);
      case _Step.breathe:
      case _Step.going:
        return const SizedBox.shrink();
      case _Step.letGo:
        return Column(mainAxisSize: MainAxisSize.min, children: [
          // smaller still, if they like
          if (_size > 0.16)
            TextButton(
              onPressed: () => _breathe(1),
              child: Text('One more breath', style: kidsBody(17, colour: KidsColours.soft, weight: FontWeight.w700)),
            ),
          Row(children: [
            Expanded(child: KidsButton(label: 'Gobble it up', onTap: () => _letGo(_Way.gobble))),
            const SizedBox(width: 12),
            Expanded(child: KidsButton(label: 'Float it away', onTap: () => _letGo(_Way.float))),
          ]),
        ]);
      case _Step.done:
        return Align(
            alignment: Alignment.bottomCenter,
            child: KidsButton(label: 'Back home', onTap: () => Navigator.of(context).pop()));
    }
  }
}

/// The beastie's breath: soft streams of wind curling from its mouth up to
/// the worry, flowing along as it blows, thinning as the breath runs out.
class _WindPainter extends CustomPainter {
  final Offset from, to;
  final double time, done;
  _WindPainter(this.from, this.to, this.time, this.done);

  @override
  void paint(Canvas canvas, Size size) {
    final d = to - from;
    final len = d.distance;
    if (len < 1) return;
    final dir = d / len, normal = Offset(-dir.dy, dir.dx);
    final strength = 1 - done;
    for (final (lane, phase) in [(-1.6, 0.1), (-0.8, 0.55), (0.0, 0.0), (0.8, 0.4), (1.6, 0.75)]) {
      // dashes flowing along a gently waving lane
      for (var k = 0; k < 3; k++) {
        final p = ((time * 0.9 + phase + k / 3) % 1.0);
        final path = Path();
        for (var j = 0; j <= 12; j++) {
          final q = (p + j / 12 * 0.2).clamp(0.0, 1.0);
          final spread = lane * len * 0.16 * q;
          final wave = math.sin(q * math.pi * 3 + time * 6 + lane) * 6 * q;
          final pt = from + dir * (len * q * 0.88) + normal * (spread + wave);
          j == 0 ? path.moveTo(pt.dx, pt.dy) : path.lineTo(pt.dx, pt.dy);
        }
        canvas.drawPath(
            path,
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = 7
              ..strokeCap = StrokeCap.round
              ..color = const Color(0xFF6E9BD6).withValues(alpha: 0.95 * strength * math.sin(math.pi * p)));
      }
    }
  }

  @override
  bool shouldRepaint(_WindPainter old) => true;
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
