import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/database_service.dart';
import 'kids_app.dart';
import 'kids_draw.dart';
import 'kids_widgets.dart';

/// Exercise 3, My worry monster (externalising, as in narrative therapy):
/// only the child and their worry, no beastie (user: the beastie stands for
/// the child's own body, and here the worry is what's NOT them; a third
/// creature confused who was who). They draw the worry as its own monster,
/// can give it a name of their own, show how big it is, blow it smaller
/// themselves, one out-breath at a time, then let it go as they choose: it
/// pops, or floats away in a bubble. Ends with the trusted grown-up line.
class WorryScreen extends StatefulWidget {
  /// Tests: starts with this drawing (at the naming step).
  final ui.Image? debugWorry;
  const WorryScreen({super.key, @visibleForTesting this.debugWorry});

  static const exerciseId = 1003;
  static const title = 'My worry monster';
  static const inCounts = 4, outCounts = 5;
  static const breaths = 3;

  @override
  State<WorryScreen> createState() => _WorryScreenState();
}

enum _Step { start, size, breathe, letGo, going, done }

enum _Way { pop, float }

class _WorryScreenState extends State<WorryScreen> with TickerProviderStateMixin, KidsTimers {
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
  /// When it pops, as a share of its going.
  static const _popAt = 0.16;

  static const _count = Duration(seconds: 1);
  late final AnimationController _breath = pausable(AnimationController(
    vsync: this,
    duration: _count * (WorryScreen.inCounts + WorryScreen.outCounts),
  ));
  int _breathsLeft = 0;
  late final AnimationController _go = pausable(AnimationController(vsync: this, duration: const Duration(milliseconds: 3200)));

  @override
  void initState() {
    super.initState();
    if (widget.debugWorry != null) {
      _worry = widget.debugWorry;
      _step = _Step.size;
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
      if (s != AnimationStatus.completed || !mounted) return;
      setState(() => _step = _Step.done);
      after(const Duration(milliseconds: 5600), () => setState(() => _told = true));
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
    if (_step != _Step.letGo) return;
    HapticFeedback.mediumImpact();
    _go.duration = Duration(milliseconds: way == _Way.pop ? 2600 : 3200);
    setState(() {
      _way = way;
      _step = _Step.going;
    });
    _go.forward(from: 0);
  }

  String get _it => _called.isEmpty ? 'your worry monster' : _called;

  /// The words as said: a name the child gave can't be recorded ahead, so
  /// the voice says "your worry monster" there.
  String get _said => _called.isEmpty ? _words : _words.replaceAll(_called, 'your worry monster');

  // The words, all in one place (to be voiced).
  String get _words => switch (_step) {
        _Step.start => 'Is something worrying you? Draw it as its own monster.',
        _Step.size => 'How big is $_it? Drag up or down.',
        // (slow: hard blowing makes anxious children dizzy)
        _Step.breathe => _breathingIn ? 'Breathe in…' : 'Blow out slowly, like cooling hot soup…',
        _Step.letGo => 'Look how much smaller it is. You made it smaller.',
        // never "gone": a worry may come back, and that is not failing
        _Step.going => _way == _Way.pop ? 'Pop! Much smaller now.' : 'Off it floats, further away.',
        _Step.done => _told
            ? 'Telling a grown-up you trust can really help.'
            : 'Worries can come back. Now you know how to make them smaller.',
      };

  /// At the end, after a moment: the grown-up line.
  bool _told = false;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _breath,
      builder: (context, _) => KidsStage(
        say: _said,
        pauser: pauser,
        title: WorryScreen.title,
        words: _words,
        controlsKey: _step,
        resizeForKeyboard: _step == _Step.size,
        stage: _stage(),
        controls: _controls(),
      ),
    );
  }

  /// The worry on its paper; the child's breath, at the foot of the screen
  /// where they are, and the count while breathing.
  Widget _stage() {
    final worry = _worry;
    // nothing that suggests what a worry looks like (user: never a monster)
    if (worry == null) return const Center(child: UnknownWorry());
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
            final t = _go.value;
            final gone = _step == _Step.going || _step == _Step.done;
            var centre = area.center(Offset.zero);
            var side = math.min(area.width, area.height) * _size;
            var opacity = 1.0, turn = 0.0, bubble = 0.0, breath = 0.0;
            if (_step == _Step.breathe) {
              // in: the child's breath fills, at the foot of the screen; out:
              // it blows up at the worry, which wobbles as the wind hits it
              breath = _breathingIn
                  ? Curves.easeInOut.transform((_breathT / WorryScreen.inCounts).clamp(0.0, 1.0))
                  : 1 - Curves.easeInOut.transform(_breathOut);
              if (!_breathingIn) {
                turn = math.sin(_breathT * 18) * 0.06 * (1 - _breathOut);
                centre = centre.translate(0, -10 * math.sin(math.pi * _breathOut));
              }
            }
            if (gone && _way == _Way.pop) {
              // it swells a moment, then pops
              side *= 1 + 0.3 * Curves.easeOut.transform((t / _popAt).clamp(0.0, 1.0));
              if (t >= _popAt) opacity = 0;
            } else if (gone) {
              // a bubble forms round it, then it drifts up and away
              bubble = Curves.easeOut.transform((t / 0.25).clamp(0.0, 1.0));
              final rise = Curves.easeIn.transform(((t - 0.2) / 0.8).clamp(0.0, 1.0));
              centre = centre.translate(
                  math.sin(rise * math.pi * 3) * area.width * 0.08, -rise * (area.height * 0.5 + side * 1.4));
              opacity = 1 - ((t - 0.7) / 0.3).clamp(0.0, 1.0);
            }
            final aspect = worry.width / worry.height;
            final w = aspect >= 1 ? side : side * aspect, h = aspect >= 1 ? side / aspect : side;
            return Stack(clipBehavior: Clip.none, children: [
              // the child's own breath, and its wind up to the worry
              if (_step == _Step.breathe)
                Positioned.fill(
                  child: IgnorePointer(
                    child: CustomPaint(
                      key: const ValueKey('own-breath'),
                      painter: _BreathPainter(breath, centre, _breathT, _breathingIn ? null : _breathOut),
                    ),
                  ),
                ),
              if (gone && _way == _Way.pop && t >= _popAt && t < 1)
                Positioned.fill(
                  child: CustomPaint(painter: _PopPainter(centre, side, (t - _popAt) / (1 - _popAt))),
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
                      child: GestureDetector(
                        // ready to go: a tap on it pops it too
                        onTap: _step == _Step.letGo ? () => _letGo(_Way.pop) : null,
                        child: CustomPaint(
                          key: const ValueKey('worry'),
                          painter: _WorryPainter(worry, bubble),
                        ),
                      ),
                    ),
                  ),
                ),
              if (_called.isNotEmpty && !gone)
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
        return Column(mainAxisAlignment: MainAxisAlignment.end, children: [
          KidsButton(label: 'Draw it', onTap: _draw),
          const SizedBox(height: 6),
          // (no worry today: fine, and out without fuss)
          KidsLink(key: const ValueKey('not-today'), label: 'Not today', onTap: () => Navigator.of(context).pop()),
        ]);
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
            // floating away first (further away, not destroyed); popping second
            Expanded(child: KidsButton(label: 'Float it away', onTap: () => _letGo(_Way.float))),
            const SizedBox(width: 12),
            Expanded(child: KidsButton(label: 'Pop it', quiet: true, onTap: () => _letGo(_Way.pop))),
          ]),
        ]);
      case _Step.done:
        return Align(
            alignment: Alignment.bottomCenter,
            child: KidsButton(label: 'Back home', onTap: () => Navigator.of(context).pop()));
    }
  }
}

/// A worry not drawn yet: only a pair of worried eyes, glancing about, and a
/// question mark under them. No body and no shape: what it looks like is
/// the child's.
class UnknownWorry extends StatefulWidget {
  const UnknownWorry({super.key});

  @override
  State<UnknownWorry> createState() => _UnknownWorryState();
}

class _UnknownWorryState extends State<UnknownWorry> with SingleTickerProviderStateMixin {
  late final AnimationController _t = AnimationController(vsync: this, duration: const Duration(seconds: 5))..repeat();

  @override
  void dispose() {
    _t.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FittedBox(
        child: AnimatedBuilder(
          animation: _t,
          builder: (context, _) {
            final s = math.sin(_t.value * 2 * math.pi);
            return Column(mainAxisSize: MainAxisSize.min, children: [
              CustomPaint(key: const ValueKey('unknown-worry'), size: const Size(230, 120), painter: _WorriedEyes(_t.value)),
              Transform.translate(
                offset: Offset(0, 4 * s),
                child: Transform.rotate(angle: 0.05 * s, child: const _PuffyMark()),
              ),
            ]);
          },
        ),
      );
}

/// A plump question mark, as the title's letters.
class _PuffyMark extends StatelessWidget {
  const _PuffyMark();

  @override
  Widget build(BuildContext context) {
    Widget q(Color c, {List<Shadow>? shadows}) => Text('?', style: kidsPop(150, colour: c).copyWith(shadows: shadows));
    return Stack(children: [
      Transform.translate(
          offset: const Offset(0, 4),
          child: q(const Color(0xFF43366B), shadows: const [Shadow(color: Color(0x55302040), blurRadius: 8, offset: Offset(0, 5))])),
      ShaderMask(
        blendMode: BlendMode.srcIn,
        shaderCallback: (r) => const LinearGradient(
            begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFF7D6FA8), Color(0xFF5B4B8A)]).createShader(r),
        child: q(Colors.white),
      ),
    ]);
  }
}

class _WorriedEyes extends CustomPainter {
  final double t;
  _WorriedEyes(this.t);

  /// Where they look, moving on in quick glances (a share of the eye).
  static const _looks = [(0.0, Offset(-0.45, 0.1)), (0.3, Offset(0.45, 0.15)), (0.55, Offset(0.1, -0.05)), (0.8, Offset(-0.45, 0.1))];

  @override
  void paint(Canvas canvas, Size size) {
    var look = _looks.first.$2;
    for (final (i, (at, to)) in _looks.indexed) {
      if (t < at) break;
      final from = i == 0 ? to : _looks[i - 1].$2;
      look = Offset.lerp(from, to, Curves.easeOutCubic.transform(((t - at) / 0.05).clamp(0.0, 1.0)))!;
    }
    // a blink
    final b = ((t - 0.45) / 0.05).clamp(0.0, 1.0);
    final shut = math.sin(math.pi * b);
    const r = 46.0;
    for (final side in [-1.0, 1.0]) {
      final c = Offset(size.width / 2 + side * (r + 1), size.height / 2 + 12);
      final ball = Rect.fromCircle(center: c, radius: r);
      canvas.drawCircle(
          c + const Offset(0, 5),
          r,
          Paint()
            ..color = const Color(0x40302040)
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5));
      canvas.drawCircle(
          c,
          r,
          Paint()
            ..shader = const RadialGradient(
                center: Alignment(-0.35, -0.45), radius: 1.1, colors: [Colors.white, Colors.white, Color(0xFFC9BEDF)], stops: [0, 0.55, 1]).createShader(ball));
      final p = c + look * r * 0.9;
      if (shut < 0.6) {
        canvas.drawOval(Rect.fromCenter(center: p, width: r * 0.66, height: r * 0.7 * (1 - shut)), Paint()..color = const Color(0xFF261C3E));
        canvas.drawCircle(p + const Offset(-r * 0.11, -r * 0.13), r * 0.11, Paint()..color = Colors.white);
      } else {
        // blinking: a soft line
        canvas.drawArc(Rect.fromCircle(center: c - const Offset(0, r * 0.3), radius: r * 0.7), 0.5, math.pi - 1, false,
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeCap = StrokeCap.round
              ..strokeWidth = 6
              ..color = const Color(0xFF261C3E));
      }
      // the brows: high at the inside (worried)
      Offset at(double t) => c + Offset(side * r * (-0.62 + 1.4 * t), -r * 1.32 + r * 0.42 * t - r * 0.16 * math.sin(math.pi * t));
      for (var i = 0; i < 24; i++) {
        final t = i / 24;
        canvas.drawLine(at(t), at(t + 1 / 24), Paint()
          ..strokeCap = StrokeCap.round
          ..strokeWidth = 11 * (0.75 + 0.25 * math.sin(math.pi * t))
          ..color = const Color(0xFF261C3E));
      }
    }
  }

  @override
  bool shouldRepaint(_WorriedEyes old) => old.t != t;
}

/// The child's own breath, where they are: a soft dome at the foot of the
/// screen, filling as they breathe in and emptying as they blow, the wind
/// ([out] 0..1; null: breathing in) streaming from it up to the worry.
class _BreathPainter extends CustomPainter {
  final double full;
  final Offset worry;
  final double time;
  final double? out;
  _BreathPainter(this.full, this.worry, this.time, this.out);

  @override
  void paint(Canvas canvas, Size size) {
    final r = size.width * (0.16 + 0.3 * full);
    final c = Offset(size.width / 2, size.height + size.width * 0.1);
    canvas.drawCircle(
        c,
        r,
        Paint()
          ..shader = const RadialGradient(colors: [Color(0xE08FC0F0), Color(0x998FC0F0), Color(0x008FC0F0)], stops: [0, 0.7, 1])
              .createShader(Rect.fromCircle(center: c, radius: r)));
    final o = out;
    if (o != null) _WindPainter(Offset(c.dx, size.height - 6), worry, time, o).paint(canvas, size);
  }

  @override
  bool shouldRepaint(_BreathPainter old) => true;
}

/// The worry popping: a ring, and bits of its paper and stars flying out.
class _PopPainter extends CustomPainter {
  final Offset centre;
  final double side, t;
  _PopPainter(this.centre, this.side, this.t);

  static final _rnd = math.Random(3);
  static final _bits = [
    for (var i = 0; i < 44; i++)
      (i / 44 * 2 * math.pi + 0.25 * _rnd.nextDouble(), 0.4 + 0.6 * _rnd.nextDouble(), _rnd.nextDouble(), 5 + 9 * _rnd.nextDouble())
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final e = Curves.easeOutQuart.transform(t);
    if (t < 0.5) {
      canvas.drawCircle(
          centre,
          side * 0.4 + size.width * 0.45 * e,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 14 * (1 - t * 2) + 1
            ..color = KidsColours.go.withValues(alpha: 0.7 * (1 - t * 2)));
    }
    for (final (i, (angle, speed, spin, r)) in _bits.indexed) {
      final at = centre +
          Offset(math.cos(angle), math.sin(angle)) * (side * 0.3 + size.width * 0.6 * speed * e) +
          Offset(0, 130 * t * t);
      canvas.save();
      canvas.translate(at.dx, at.dy);
      canvas.rotate(spin * 6 + 5 * e);
      final colour = (i.isEven ? Colors.white : kidsPens[i ~/ 2 % kidsPens.length]);
      canvas.drawRRect(
          RRect.fromRectAndRadius(Rect.fromCenter(center: Offset.zero, width: r * 1.7, height: r * 1.2), const Radius.circular(2)),
          Paint()..color = colour.withValues(alpha: 1 - Curves.easeIn.transform(t)));
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_PopPainter old) => old.t != t;
}

/// Soft streams of wind curling up to the worry, flowing along with the
/// blow, thinning as the breath runs out.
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
