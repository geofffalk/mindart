import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import '../services/database_service.dart';
import 'beastie.dart';
import 'beastie_figure.dart';
import 'kids_app.dart';
import 'kids_draw.dart';
import 'kids_widgets.dart';
import 'my_book_screen.dart';

/// Exercise 5, Who's in my head? (parts work: several feelings at once, none
/// of them the enemy). The child's own head, a plain outline; they pick the
/// feelings in it, up to four, and each tumbles in as a little beastie with
/// that face. They show how loud each is (its size; they squash and shove
/// for room), listen to the loudest, which settles and makes room, draw what
/// it told them (user; its own page in My book, beside the head), then put
/// them where they like: they're in charge. No battle: a fight has a loser,
/// and teaches pushing feelings down. The finished head goes into My book.
/// Here the beasties are the feelings and the head is the child (never
/// "become").
class HeadScreen extends StatefulWidget {
  /// Tests: the cast (else the app's); not kept in My book.
  final List<Beastie>? cast;
  /// Tests: instead of opening the drawing screen.
  final Future<void> Function(Feeling)? debugDraw;
  const HeadScreen({super.key, this.cast, this.debugDraw});

  static const exerciseId = 1005;
  static const title = "Who's in my head?";
  static const most = 4;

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
  /// Taken out again: shrinking away.
  bool leaving = false;
  _Part(this.feeling, this.beastie, this.at);
}

/// The head's inside, as shares of its width: an oval this tall.
const _tall = 1.22;

class _HeadScreenState extends State<HeadScreen> with TickerProviderStateMixin {
  _Step _step = _Step.who;
  List<Beastie> _cast = const [];
  final _parts = <_Part>[];
  _Part? _held, _heard;
  late final Ticker _ticker;
  Duration _last = Duration.zero;
  final _rnd = math.Random();
  double _nextShove = 1;
  final _picture = GlobalKey();

  /// Listening: a finger held on one.
  late final AnimationController _listen = AnimationController(vsync: this, duration: const Duration(milliseconds: 4000))
    ..addStatusListener((s) {
      if (s == AnimationStatus.completed) _wasHeard();
    });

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
    super.dispose();
  }

  // ---- how they move: drifting to the middle, shoving each other apart,
  // kept inside the head
  void _move(Duration t) {
    final dt = math.min(0.033, (t - _last).inMicroseconds / 1e6);
    _last = t;
    _parts.removeWhere((p) => p.leaving && p.shown < 0.015);
    if (_parts.isEmpty) return;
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
          a.speed -= push * 1.5;
          b.speed += push * 1.5;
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
    final who = _cast.where((b) => !_parts.any((p) => p.beastie == b)).firstOrNull ?? _cast[_parts.length % _cast.length];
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
    if (_step == _Step.listen) _listen.forward(from: 0);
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
    if (_listen.isAnimating) _listen.reverse();
    setState(() => _held = null);
  }

  void _wasHeard() {
    HapticFeedback.mediumImpact();
    final p = _held ?? _parts.first;
    setState(() {
      _heard = p;
      _held = null;
      _step = _Step.heard;
      // it settles, and there's room for the rest
      p.size = math.min(p.size, 0.19);
      for (final o in _parts) {
        if (o != p) o.size = o.size.clamp(0.17, 0.24);
      }
    });
    // a moment to take it in, then the paper opens by itself, or at once
    // with Draw it
    Future.delayed(const Duration(milliseconds: 3500), () {
      if (mounted) _draw();
    });
  }

  bool _drawn = false, _flyBack = true;
  final int _session = DateTime.now().millisecondsSinceEpoch;

  /// What the loudest told them, drawn with it in the paper's corner. Kept
  /// or not, on to putting them all in their places.
  Future<void> _draw() async {
    final p = _heard;
    if (_drawn || p == null || _step != _Step.heard) return;
    _drawn = true;
    if (widget.debugDraw != null) {
      await widget.debugDraw!(p.feeling);
    } else {
      await drawForExercise(
        context,
        exerciseId: HeadScreen.exerciseId,
        exerciseTitle: HeadScreen.title,
        session: _session,
        drawingName: 'What ${p.feeling.name} said',
        beastie: p.beastie,
        feeling: p.feeling,
        corner: Hero(tag: 'head-$_session', child: CornerBeastie(beastie: p.beastie, feeling: p.feeling)),
        onArrived: () {
          if (mounted) setState(() => _flyBack = false);
        },
      );
    }
    if (mounted) setState(() => _step = _Step.charge);
  }

  Future<void> _keep() async {
    setState(() => _step = _Step.done);
    if (widget.cast != null) return;
    await WidgetsBinding.instance.endOfFrame;
    if (!mounted) return;
    final box = _picture.currentContext?.findRenderObject() as RenderRepaintBoundary?;
    final img = await box?.toImage(pixelRatio: 2);
    final png = (await img?.toByteData(format: ui.ImageByteFormat.png))?.buffer.asUint8List();
    final session = DateTime.now().millisecondsSinceEpoch;
    if (png != null) {
      await DatabaseService().saveDrawing(
        meditationId: HeadScreen.exerciseId,
        meditationTitle: HeadScreen.title,
        sessionTime: session,
        drawingIndex: 1,
        drawingName: 'In my head today',
        drawing: png,
      );
    }
    await Future<void>.delayed(const Duration(milliseconds: 1500));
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
        _Step.listen => _listen.isAnimating && _held != null
            ? 'What does ${_held!.feeling.name} want you to know?'
            : "Who's loudest? Hold a finger on it and listen.",
        _Step.heard => 'You listened to ${_heard!.feeling.name}. Draw what it told you.',
        _Step.charge => "You're in charge. Put them where you like.",
        _Step.done => 'All of them belong. Kept in My book.',
      };

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _listen,
        builder: (context, _) => KidsStage(
          title: HeadScreen.title,
          words: _words,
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
                    _place(p, mid + p.at * w, p.shown * w),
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

  Widget _place(_Part p, Offset at, double r) {
    final listening = p == _held && _step == _Step.listen;
    // squashed by its own speed; swelling a little as it's heard
    final v = (p.speed.distance * 0.35).clamp(0.0, 0.16);
    final grow = listening ? 1 + 0.12 * Curves.easeOut.transform(_listen.value) : 1.0;
    return Positioned(
      key: ValueKey('part-${p.feeling.name}'),
      left: at.dx - r,
      top: at.dy - r,
      width: r * 2,
      height: r * 2,
      child: IgnorePointer(
        child: CustomPaint(
          painter: listening ? _ListenRing(_listen.value) : null,
          child: Transform.scale(
            scaleX: grow * (1 - v),
            scaleY: grow * (1 + v),
            child: BeastieHero(
              tag: 'head-$_session',
              active: _step == _Step.heard && p == _heard,
              flyBack: _flyBack,
              child: CornerBeastie(beastie: p.beastie, feeling: p.feeling, still: true, alignment: Alignment.center),
            ),
          ),
        ),
      ),
    );
  }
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
    canvas.drawPath(path, Paint()..shader = fade(const Color(0xF2FFFFFF)));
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

class _ListenRing extends CustomPainter {
  final double t;
  _ListenRing(this.t);

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero), r = size.width * 0.62;
    canvas.drawCircle(
        c,
        r * 1.25,
        Paint()
          ..shader = RadialGradient(colors: [const Color(0xFFFFC23D).withValues(alpha: 0.55 * t), const Color(0x00FFC23D)])
              .createShader(Rect.fromCircle(center: c, radius: r * 1.25)));
    canvas.drawArc(
        Rect.fromCircle(center: c, radius: r),
        -math.pi / 2,
        2 * math.pi * t,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 6
          ..strokeCap = StrokeCap.round
          ..color = KidsColours.go);
  }

  @override
  bool shouldRepaint(_ListenRing old) => old.t != t;
}
