import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import '../services/database_service.dart';
import '../widgets/puffy.dart';
import 'beastie.dart';
import 'beastie_figure.dart';
import 'kids_app.dart';
import 'kids_draw.dart';
import 'kids_ritual.dart';
import 'kids_widgets.dart';
import 'my_book_screen.dart';

/// Exercise 5, Who's in my head? (parts work: several feelings at once, none
/// of them the enemy). The child's own head, a plain outline; they pick the
/// feelings in it, up to four, and each tumbles in as a little beastie with
/// that face. They show how loud each is (its size; they squash and shove
/// for room), listen to the loudest, draw what
/// it told them (user: that beastie holds it up, and it's the page in My
/// book, with the head in its corner), then put
/// them where they like: they're in charge. No battle: a fight has a loser,
/// and teaches pushing feelings down. The finished head goes into My book.
/// Here the beasties are the feelings and the head is the child (never
/// "become").
class HeadScreen extends StatefulWidget {
  /// Tests: the cast (else the app's); not kept in My book.
  final List<Beastie>? cast;
  /// Tests: instead of opening the drawing screen.
  final Future<ui.Image?> Function(Feeling)? debugDraw;
  const HeadScreen({super.key, this.cast, this.debugDraw});

  static const exerciseId = 1005;
  static const title = "Who's in my head?";
  static const most = 4;
  /// Where the head's picture is kept when there's a drawing too.
  static const headIndex = 2;

  @override
  State<HeadScreen> createState() => _HeadScreenState();
}

enum _Step { who, loud, listen, heard, charge, done }

/// A feeling in the head. Places and sizes are shares of the head's width,
/// from its middle.
class _Part {
  final Feeling feeling;
  final Beastie beastie;
  Offset at, speed = Offset.zero;
  double size = 0.2, shown = 0.02;
  /// How stretched it is by moving: following its speed slowly, or it
  /// flickered between round and stretched (user).
  double stretch = 0;
  /// Taken out again: shrinking away.
  bool leaving = false;
  _Part(this.feeling, this.beastie, this.at);
}

/// The head's inside, as shares of its width: an oval this tall.
const _tall = 1.22;

class _HeadScreenState extends State<HeadScreen> with TickerProviderStateMixin, KidsTimers {
  _Step _step = _Step.who;
  List<Beastie> _cast = const [];
  final _parts = <_Part>[];
  _Part? _held, _heard;
  late final Ticker _ticker;
  Duration _last = Duration.zero;
  final _rnd = math.Random();
  double _nextShove = 1;
  final _picture = GlobalKey();

  /// Listening (user: as becoming a beastie is, but calmer): a finger held on
  /// one's print. It comes nearer while the others step back, and trembles
  /// less and less as it's heard. Lifting the finger pauses it.
  _Part? _near;
  // (6 s was too short to hear anything inside; a question part way)
  static const _listenMs = 12000;
  late final AnimationController _listen = pausable(AnimationController(vsync: this, duration: const Duration(milliseconds: _listenMs))
    ..addListener(_feel)
    ..addStatusListener((s) {
      if (s == AnimationStatus.completed) _wasHeard();
    }));
  /// How near the one listened to has come.
  late final AnimationController _come = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 550), reverseDuration: const Duration(milliseconds: 700));
  /// The soft ripple once it's heard, then back among the others.
  late final AnimationController _after = pausable(AnimationController(vsync: this, duration: const Duration(milliseconds: 1900))
    ..addStatusListener((s) {
      if (s == AnimationStatus.completed && mounted) _come.reverse();
    }));

  // a soft tick now and then, like a slow heartbeat
  int _beat = 0;
  void _feel() {
    final b = _listen.value * _listenMs ~/ 1500;
    if (b > _beat && _listen.isAnimating) HapticFeedback.selectionClick();
    _beat = b;
  }

  @override
  void initState() {
    super.initState();
    if (widget.cast != null) {
      _cast = widget.cast!;
    } else {
      Beastie.load().then((c) {
        if (mounted) setState(() => _cast = [...c]..shuffle(_rnd));
      });
    }
    _ticker = createTicker(_move)..start();
  }

  @override
  void dispose() {
    _ticker.dispose();
    _listen.dispose();
    _come.dispose();
    _after.dispose();
    _pin.dispose();
    super.dispose();
  }

  // ---- how they move: drifting to the middle, shoving each other apart,
  // kept inside the head
  void _move(Duration t) {
    final dt = math.min(0.033, (t - _last).inMicroseconds / 1e6);
    _last = t;
    _parts.removeWhere((p) => p.leaving && p.shown < 0.015);
    if (_parts.isEmpty) return;
    // quite still while one is being listened to
    if (_come.value > 0) {
      setState(() {});
      return;
    }
    // now and then one shoves off, while they're all being loud
    _nextShove -= dt;
    if (_nextShove <= 0 && _step == _Step.loud) {
      _nextShove = 0.7 + _rnd.nextDouble();
      final p = _parts[_rnd.nextInt(_parts.length)];
      final a = _rnd.nextDouble() * 2 * math.pi;
      p.speed += Offset(math.cos(a), math.sin(a)) * 0.55 * (p.size / 0.3);
    }
    for (final p in _parts) {
      p.shown += (p.size - p.shown) * math.min(1, dt * 9);
      final to = p == _held ? 0.0 : (p.speed.distance * 0.22).clamp(0.0, 0.08);
      p.stretch += (to - p.stretch) * math.min(1, dt * 5);
      if (p == _held && _step == _Step.charge) continue;
      if (_step != _Step.charge) p.speed -= p.at * 1.6 * dt;
      p.speed *= math.pow(0.12, dt).toDouble();
      p.at += p.speed * dt;
    }
    for (var pass = 0; pass < 3; pass++) {
      for (var i = 0; i < _parts.length; i++) {
        for (var j = i + 1; j < _parts.length; j++) {
          final a = _parts[i], b = _parts[j];
          var d = b.at - a.at;
          if (d.distance < 0.001) d = const Offset(0.001, 0.001);
          final over = (a.shown + b.shown) * 0.92 - d.distance;
          if (over <= 0) continue;
          final push = d / d.distance * over * 0.5;
          // the louder gives way less
          final share = b.shown / (a.shown + b.shown);
          if (a != _held) a.at -= push * 2 * share * 0.5;
          if (b != _held) b.at += push * 2 * (1 - share) * 0.5;
          // (the finger alone moves the one it holds)
          if (a != _held) a.speed -= push * 1.5;
          if (b != _held) b.speed += push * 1.5;
        }
      }
      for (final p in _parts) {
        p.at = _inside(p.at, p.shown);
      }
    }
    setState(() {});
  }

  static Offset _inside(Offset at, double r) {
    final rx = math.max(0.02, 0.47 - r * 0.96), ry = math.max(0.02, 0.47 * _tall - r * 0.96);
    final f = math.sqrt(math.pow(at.dx / rx, 2) + math.pow(at.dy / ry, 2));
    return f <= 1 ? at : at / f;
  }

  /// Those in the head (not the ones on their way out).
  Iterable<_Part> get _here => _parts.where((p) => !p.leaving);

  /// A tap on a feeling: in it comes, or out it goes again (user).
  void _toggle(Feeling f) {
    final was = _parts.where((p) => p.feeling == f).firstOrNull;
    if (was != null && !was.leaving) {
      setState(() {
        was.leaving = true;
        was.size = 0;
      });
      return;
    }
    if (_cast.isEmpty || _here.length >= HeadScreen.most) return;
    if (was != null) {
      setState(() {
        was.leaving = false;
        was.size = 0.2;
      });
      return;
    }
    // each its own beastie, while there are enough
    final free = _cast.where((b) => !_parts.any((p) => p.beastie == b)).toList();
    final who = free.where((b) => !lookAlike(b, f)).firstOrNull ?? free.firstOrNull ?? _cast[_parts.length % _cast.length];
    // tumbling in at the top of the head
    setState(() => _parts.add(_Part(f, who, Offset(0.1 * (_rnd.nextDouble() - 0.5), -0.5))
      ..speed = const Offset(0, 1.2)));
  }

  // with only one there's no one to be louder than: still sized, listened to
  void _everyone() => setState(() => _step = _Step.loud);

  _Part? _partAt(Offset at) {
    _Part? best;
    var near = 0.0;
    for (final p in _parts) {
      final d = (p.at - at).distance / (p.shown + 0.05);
      if (d < 1.1 && (best == null || d < near)) {
        best = p;
        near = d;
      }
    }
    return best;
  }

  void _down(Offset at) {
    final p = _partAt(at);
    if (p == null || _step == _Step.who || _step == _Step.heard || _step == _Step.done) return;
    HapticFeedback.selectionClick();
    setState(() => _held = p);
    if (_step == _Step.listen) {
      // (another one: from the start)
      if (p != _near) _listen.value = 0;
      _near = p;
      _come.forward();
      _listen.forward();
    }
  }

  void _drag(Offset by) {
    final p = _held;
    if (p == null) return;
    switch (_step) {
      case _Step.loud:
        // up: louder, down: quieter
        p.size = (p.size - by.dy * 0.7).clamp(0.12, 0.33);
      case _Step.charge:
        p.at = _inside(p.at + by, p.shown);
        p.speed = Offset.zero;
      default:
        break;
    }
  }

  void _up() {
    if (_step == _Step.listen && _listen.isAnimating) {
      _listen.stop();
      _come.reverse();
    }
    setState(() => _held = null);
  }

  void _wasHeard() {
    HapticFeedback.mediumImpact();
    final p = _near ?? _parts.first;
    _after.forward(from: 0);
    setState(() {
      _heard = p;
      _held = null;
      _step = _Step.heard;
      // (every one stays as loud as the child made it: user)
    });
  }

  bool _drawn = false, _flyBack = true;
  String? _tell;
  /// What was drawn, held up by the one it's from.
  ui.Image? _drawing;
  late final AnimationController _pin = AnimationController(vsync: this, duration: const Duration(milliseconds: 520));
  /// The head on the stage (for its picture).
  Offset _mid = Offset.zero;
  double _w = 0;
  final int _session = DateTime.now().millisecondsSinceEpoch;

  /// What the loudest told them, drawn with it in the paper's corner. Kept
  /// or not, on to putting them all in their places.
  Future<void> _draw() async {
    final p = _heard;
    if (_drawn || p == null || _step != _Step.heard) return;
    _drawn = true;
    if (widget.debugDraw != null) {
      _drawing = await widget.debugDraw!(p.feeling);
    } else {
      _drawing = await drawForExercise(
        context,
        exerciseId: HeadScreen.exerciseId,
        exerciseTitle: HeadScreen.title,
        session: _session,
        drawingName: 'What I heard',
        beastie: p.beastie,
        feeling: p.feeling,
        corner: Hero(tag: 'head-$_session', child: CornerBeastie(beastie: p.beastie, feeling: p.feeling)),
        onArrived: () {
          if (mounted) setState(() => _flyBack = false);
        },
      );
    }
    if (!mounted) return;
    setState(() => _step = _Step.charge);
    if (_drawing != null) _pin.forward();
  }

  Future<void> _keep() async {
    setState(() => _step = _Step.done);
    // it puts the picture down first: in My book the head sits on that very
    // drawing, so it isn't shown twice (user)
    if (_drawing != null) _pin.reverse();
    // (after some feelings: telling someone helps; see [grownUpWords])
    final tell = grownUpWords(_here.map((p) => p.feeling));
    if (tell != null) {
      after(const Duration(milliseconds: 1800), () => setState(() => _tell = tell));
    }
    if (widget.cast != null) return;
    if (_drawing != null) await Future<void>.delayed(const Duration(milliseconds: 750)); // (its arms too)
    if (!mounted) return;
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted) return;
    final box = _picture.currentContext?.findRenderObject() as RenderRepaintBoundary?;
    final all = await box?.toImage(pixelRatio: 2);
    // just the head, without the stage's empty edges
    ui.Image? img;
    if (all != null) {
      final around = Rect.fromLTRB(_mid.dx - _w * 0.59, _mid.dy - _w * 0.63, _mid.dx + _w * 0.59, _mid.dy + _w * _tall * 0.6)
          .intersect(Offset.zero & box!.size);
      final rec = ui.PictureRecorder();
      Canvas(rec).drawImage(all, -around.topLeft * 2, Paint());
      img = await rec.endRecording().toImage((around.width * 2).round(), (around.height * 2).round());
    }
    final png = (await img?.toByteData(format: ui.ImageByteFormat.png))?.buffer.asUint8List();
    final session = _session;
    if (png != null) {
      await DatabaseService().saveDrawing(
        meditationId: HeadScreen.exerciseId,
        meditationTitle: HeadScreen.title,
        sessionTime: session,
        // beside what was drawn: My book shows it in that page's corner
        drawingIndex: _drawing == null ? 1 : HeadScreen.headIndex,
        drawingName: 'In my head today',
        drawing: png,
      );
    }
    await Future<void>.delayed(Duration(milliseconds: tell == null ? 1100 : 5200));
    if (mounted && png != null) openMyBookWith(context, session);
  }

  // The words, all in one place (to be voiced).
  String get _words => switch (_step) {
        _Step.who => switch (_here.length) {
            0 => "This is your head. Who's in it today?",
            HeadScreen.most => 'A full head! Tap one again to take it out.',
            _ => 'Anyone else in there?',
          },
        _Step.loud => 'How loud is each one? Drag it bigger or smaller.',
        _Step.listen => _listen.isAnimating && _near != null
            ? (_listen.value < 0.4
                ? 'What does the ${_near!.feeling.name} one want you to know?'
                // (what parts work asks: what is it trying to do for you?)
                : _listen.value < 0.8
                    ? 'Is it trying to help you somehow?'
                    : 'Keep listening…')
            : _listen.value > 0
                ? 'Put your finger back to carry on.'
                : "Who's loudest? Hold its fingerprint and listen.",
        _Step.heard => 'You listened to the ${_heard!.feeling.name} one. Draw what it said, or what it wants.',
        _Step.charge => "You're in charge. Put them where you like.",
        _Step.done => _tell ?? 'All of them belong. Kept in My book.',
      };

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: Listenable.merge([_listen, _come, _after, _pin]),
        builder: (context, _) => KidsStage(
          pauser: _step == _Step.done ? null : pauser,
          title: HeadScreen.title,
          words: _words,
          highlight: switch (_step) {
            _Step.listen => _near == null ? null : (_near!.feeling.name, _near!.beastie.colour),
            _Step.heard => _heard == null ? null : (_heard!.feeling.name, _heard!.beastie.colour),
            _ => null,
          },
          controlsKey: _step,
          stage: _head(),
          controls: switch (_step) {
            _Step.who => FeelingChips(selected: null, ticked: {for (final p in _here) p.feeling}, onPick: _toggle),
            _Step.loud => KidsButton(label: 'Next', onTap: () => setState(() => _step = _Step.listen)),
            _Step.heard => KidsButton(label: 'Draw it', onTap: _draw),
            _Step.charge => KidsButton(label: 'Keep it in My book', onTap: _keep),
            _ => const SizedBox.shrink(),
          },
        ),
      );

  Widget _head() => LayoutBuilder(builder: (context, c) {
        // the head's oval, with room for its neck below
        // and its ears inside the picture that's kept (they were cut off)
        final w = math.min(c.maxWidth * 0.86, c.maxHeight * 0.86 / _tall);
        final mid = Offset(c.maxWidth / 2, w * _tall / 2 + c.maxHeight * 0.02);
        Offset share(Offset local) => (local - mid) / w;
        _mid = mid;
        _w = w;
        return Stack(children: [
          Positioned.fill(
            child: Listener(
              key: const ValueKey('head'),
              behavior: HitTestBehavior.opaque,
              onPointerDown: (e) => _down(share(e.localPosition)),
              onPointerMove: (e) => _drag(e.localDelta / w),
              onPointerUp: (_) => _up(),
              onPointerCancel: (_) => _up(),
              child: RepaintBoundary(
                key: _picture,
                child: Stack(clipBehavior: Clip.none, children: [
                  Positioned.fill(child: CustomPaint(painter: _HeadPainter(mid, w))),
                  for (final p in _parts)
                    if (p != _near) _place(p, mid + p.at * w, p.shown * w),
                  // the one listened to, in front
                  if (_near case final p? when _parts.contains(p)) ..._listenedTo(p, mid + p.at * w, w, c.biggest),
                ]),
              ),
            ),
          ),
          if (_step == _Step.who && _here.isNotEmpty)
            Positioned(
              right: 0,
              bottom: 4,
              width: 112,
              child: KidsButton(label: "That's all", onTap: _everyone),
            ),
        ]);
      });

  /// The one a finger is held on: grown round the finger, glowing, with
  /// stars about it.
  List<Widget> _listenedTo(_Part p, Offset at, double w, Size stage) {
    final near = Curves.easeInOut.transform(_come.value);
    final r0 = p.shown * w;
    final r = r0 + near * (math.min(math.max(r0 * 1.4, 0.3 * w), 0.42 * w) - r0);
    // round the finger: its print stays put as it grows (but on the stage)
    final before = _print(p, r0), after = _print(p, r);
    var c = at;
    if (before != null && after != null) {
      c += (before.center - Offset(r0, r0)) - (after.center - Offset(r, r));
    }
    double on(double v, double size) => size < 2 * r ? size / 2 : v.clamp(r, size - r);
    c = Offset.lerp(at, Offset(on(c.dx, stage.width), on(c.dy, stage.height)), near)!;
    ListenPainter paint(bool behind) => ListenPainter(c, r,
        heldMs: _listen.value * _listenMs, progress: _listen.value, near: near, after: _after.value, behind: behind);
    return [
      Positioned.fill(child: IgnorePointer(child: CustomPaint(painter: paint(true)))),
      _place(p, c, r),
      Positioned.fill(child: IgnorePointer(child: CustomPaint(painter: paint(false)))),
    ];
  }

  /// Where its fingerprint is, in its box of radius [r].
  Rect? _print(_Part p, double r) {
    final fig = CornerBeastie.place(p.beastie, p.feeling, Size.square(r * 2), Alignment.center);
    if (fig == null) return null;
    final k = fig.width / p.beastie.size.width;
    final size = (290 * k).clamp(58.0, 96.0);
    return Rect.fromCircle(center: fig.topLeft + printUnder(p.beastie, p.feeling, size / 2 / k) * k, radius: size / 2);
  }

  /// What it told them, on its paper: held up in both hands (user: never
  /// pinned to it!), in the beastie's own picture's pixels.
  Rect _paperOf(_Part p) {
    final b = p.beastie;
    const wide = 300.0, tall = 320.0;
    return Rect.fromLTWH(b.mouth.dx - wide / 2, printUnder(b, p.feeling, 0).dy + 14, wide, tall);
  }

  /// The paper, and the hands holding it.
  Widget _holding(_Part p, ui.Image d, double r) {
    final fig = CornerBeastie.place(p.beastie, p.feeling, Size.square(r * 2), Alignment.center);
    if (fig == null) return const SizedBox.shrink(key: ValueKey('holding')); // (not measured yet)
    final k = fig.width / p.beastie.size.width;
    final paper = _paperOf(p);
    final at = Rect.fromLTWH(fig.left + paper.left * k, fig.top + paper.top * k, paper.width * k, paper.height * k);
    return Positioned.fromRect(
      key: const ValueKey('holding'),
      rect: at,
      child: Transform.scale(
        scale: Curves.easeOutBack.transform(_pin.value),
        child: CustomPaint(painter: _HeldPainter(d, p.beastie.colour)),
      ),
    );
  }

  Widget _place(_Part p, Offset at, double r) {
    final near = _come.value;
    final it = p == _near;
    final v = p.stretch * (1 - near);
    // the others step back and fade; the one listened to trembles at first,
    // stiller and stiller as it's heard, then just breathes
    final back = it ? 1.0 : 1 - 0.18 * near;
    final ms = _listen.value * _listenMs;
    final tremble = it && _step == _Step.listen ? 0.055 * near * math.pow(1 - _listen.value, 1.4) * math.sin(ms / 34) : 0.0;
    final breath = it ? 1 + 0.03 * near * _listen.value * math.sin(ms / 2600 * 2 * math.pi) : 1.0;
    final print = _step == _Step.listen ? _print(p, r) : null;
    final beckon = 0.5 - 0.5 * math.cos(_last.inMilliseconds / 1500 * 2 * math.pi);
    return Positioned(
      key: ValueKey('part-${p.feeling.name}'),
      left: at.dx - r,
      top: at.dy - r,
      width: r * 2,
      height: r * 2,
      child: IgnorePointer(
        child: Opacity(
          opacity: it ? 1 : 1 - 0.72 * near,
          child: Transform.rotate(
            angle: tremble.toDouble(),
            alignment: const Alignment(0, 0.8),
            child: Transform.scale(
              key: ValueKey('stretch-${p.feeling.name}'),
              scaleX: back * breath * (1 - v),
              scaleY: back * breath * (1 + v),
              child: Stack(clipBehavior: Clip.none, children: [
                Positioned.fill(
                  child: BeastieHero(
                    tag: 'head-$_session',
                    active: _step == _Step.heard && p == _heard,
                    flyBack: _flyBack,
                    child: CornerBeastie(
                      beastie: p.beastie,
                      feeling: p.feeling,
                      still: true,
                      alignment: Alignment.center,
                      holding: p == _heard && _drawing != null && _step == _Step.charge ? _paperOf(p) : null,
                      touch: it ? beastieTummy(p.beastie) : null,
                      touchSpread: it ? _listen.value : 0,
                      touchLight: it ? 0.4 * near : 0,
                    ),
                  ),
                ),
                if (print != null)
                  Positioned.fromRect(
                    rect: print,
                    child: Opacity(
                      opacity: it ? 1 : 1 - near,
                      child: FingerPrint(progress: it ? _listen.value : 0, beckon: near > 0 ? 0 : beckon),
                    ),
                  ),
                if (_drawing case final d? when p == _heard && _pin.value > 0) _holding(p, d, r),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

/// A drawing on its sheet of paper, with the hands that hold it: fingers
/// over its two sides.
class _HeldPainter extends CustomPainter {
  final ui.Image image;
  final Color colour;
  _HeldPainter(this.image, this.colour);

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final paper = RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(w * 0.07));
    canvas.drawRRect(
        paper.shift(Offset(0, w * 0.04)),
        Paint()
          ..color = const Color(0x55302030)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, w * 0.05));
    canvas.drawRRect(paper, Paint()..color = Colors.white);
    final room = Rect.fromLTRB(w * 0.12, w * 0.1, w * 0.88, size.height - w * 0.1);
    final fit = applyBoxFit(BoxFit.contain, Size(image.width.toDouble(), image.height.toDouble()), room.size);
    canvas.drawImageRect(image, Offset.zero & fit.source, Alignment.center.inscribe(fit.destination, room),
        Paint()..filterQuality = FilterQuality.medium);
    for (final side in [-1.0, 1.0]) {
      for (var i = 0; i < 3; i++) {
        final y = size.height * 0.5 + (i - 1) * w * 0.095;
        final out = Offset(w / 2 + side * w * 0.53, y), tip = Offset(w / 2 + side * w * 0.43, y + w * 0.01);
        final line = Paint()
          ..strokeCap = StrokeCap.round
          ..strokeWidth = w * 0.095;
        canvas.drawLine(out, tip, line..color = Puffy.darker(colour, 0.3));
        canvas.drawLine(out - Offset(0, w * 0.012), tip - Offset(w * 0.005, w * 0.012), line
          ..strokeWidth = w * 0.06
          ..color = Puffy.lighter(colour, 0.12));
      }
    }
  }

  @override
  bool shouldRepaint(_HeldPainter old) => old.image != image || old.colour != colour;
}

/// A plain head and neck, nobody's in particular: no face, no hair.
class _HeadPainter extends CustomPainter {
  final Offset mid;
  final double w;
  _HeadPainter(this.mid, this.w);

  static Path outline(Offset mid, double w) {
    final h = w * _tall;
    final oval = Path()..addOval(Rect.fromCenter(center: mid, width: w, height: h));
    final ears = Path()
      ..addOval(Rect.fromCenter(center: mid + Offset(-w * 0.5, h * 0.03), width: w * 0.13, height: h * 0.17))
      ..addOval(Rect.fromCenter(center: mid + Offset(w * 0.5, h * 0.03), width: w * 0.13, height: h * 0.17));
    final top = mid.dy + h * 0.4, low = mid.dy + h * 0.6;
    final neck = Path()
      ..moveTo(mid.dx - w * 0.17, top)
      ..quadraticBezierTo(mid.dx - w * 0.16, low - h * 0.03, mid.dx - w * 0.22, low)
      ..lineTo(mid.dx + w * 0.22, low)
      ..quadraticBezierTo(mid.dx + w * 0.16, low - h * 0.03, mid.dx + w * 0.17, top)
      ..close();
    return Path.combine(PathOperation.union, Path.combine(PathOperation.union, oval, ears), neck);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final path = outline(mid, w);
    // the neck fades away: no line across the bottom (user)
    final low = mid.dy + w * _tall * 0.6;
    Shader fade(Color c) => LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [c, c, c.withValues(alpha: 0)],
          stops: const [0, 0.45, 0.96],
        ).createShader(Rect.fromLTRB(mid.dx - w, low - w * _tall * 0.2, mid.dx + w, low));
    canvas.drawPath(path, Paint()..shader = fade(const Color(0xFFFFFFFF)));
    // rounded: a soft shade inside its edge, more to the lower right
    canvas.save();
    canvas.clipPath(path);
    canvas.drawPath(
        path.shift(Offset(-w * 0.02, -w * 0.025)),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = w * 0.09
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, w * 0.035)
          ..shader = fade(const Color(0x66A596C9)));
    canvas.restore();
    canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = math.max(1.8, w * 0.009)
          ..strokeJoin = StrokeJoin.round
          ..shader = fade(KidsColours.soft));
  }

  @override
  bool shouldRepaint(_HeadPainter old) => old.mid != mid || old.w != w;
}

/// The head as a small picture (the menu).
class HeadOutline extends StatelessWidget {
  final Widget child;
  const HeadOutline({super.key, required this.child});

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, c) {
        final w = math.min(c.maxWidth * 0.8, c.maxHeight * 0.86 / _tall);
        final mid = Offset(c.maxWidth / 2, w * _tall / 2 + 3);
        return CustomPaint(
          painter: _HeadPainter(mid, w),
          child: Stack(children: [
            Positioned.fromRect(rect: Rect.fromCenter(center: mid, width: w * 0.8, height: w * 0.9), child: child),
          ]),
        );
      });
}

/// A beastie that would look like a famous film's character for [feeling]
/// (user, IP care): the spiky orange one is never the worried one by itself.
bool lookAlike(Beastie b, Feeling feeling) => b.id == 'spiky' && feeling == Feeling.worried;
