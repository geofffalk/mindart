import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../breathe/breathe_page.dart';
import '../config/flavor.dart';
import '../config/theme.dart';
import '../services/audio_service.dart';
import '../widgets/glasses_card.dart';
import 'breeze.dart';
import 'high_scores.dart';

/// Barely a Breeze: keep the breath so soft that it hardly stirs.
class BreezeScreen extends StatefulWidget {
  const BreezeScreen({super.key});

  @override
  State<BreezeScreen> createState() => _BreezeScreenState();
}

class _BreezeScreenState extends State<BreezeScreen> with SingleTickerProviderStateMixin, BreathLed {
  Breeze? _b;
  final _best = <String, int>{};
  int? _place;
  double _since = 9;
  bool _calm = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    for (final t in BreezeThing.values) {
      final all = await HighScores.of('breeze_${t.name}');
      if (all.isNotEmpty) _best[t.name] = all.first.score;
    }
    if (mounted) setState(() {});
  }

  @override
  void onBreath(double dt, bool? breathingIn) {
    _since += dt;
    final b = _b;
    if (b == null) return;
    // (the plain detector can't tell a soft breath from a hard one)
    for (final e in b.tick(dt, breath.fine ? breathingIn : null, rate: breath.rate, moving: breath.moving || breath.going)) {
      switch (e) {
        case BreezeEvent.calm:
        case BreezeEvent.stirred:
          _calm = e == BreezeEvent.calm;
          _since = 0;
        case BreezeEvent.over:
          AudioService.playBell();
          _finish(b);
      }
    }
  }

  Future<void> _finish(Breeze b) async {
    final place = await HighScores.add('breeze_${b.thing.name}', HighScore(b.score, b.calm, DateTime.now()));
    await _load();
    if (mounted) setState(() => _place = place);
  }

  void _begin(BreezeThing t) => setState(() {
        _b = Breeze(t, seed: DateTime.now().millisecondsSinceEpoch & 0xffff);
        _place = null;
        _since = 9;
      });

  (String, String) _words(Breeze b) {
    if (!breath.fine) return ('Waiting for your breath', 'This one needs Fine control on, and the nose piece in place');
    if (b.part == BreezePart.learning) return ('Breathe as you normally do', '${b.learnLeft} more, so it knows your breath');
    if (b.holding) return ('Keep breathing, softly', 'No need to hold');
    if (b.gust > 0.03) return ('Softer', 'It will settle');
    if (_since < 2.5) return _calm ? ('Barely a breeze', 'Soft and long') : ('It stirred', 'Slower and softer. It settles again');
    return ('Soft and slow', b.streak > 1 ? '${b.streak} calm breaths in a row' : 'Long, easy breaths, hardly there');
  }

  @override
  Widget build(BuildContext context) {
    final b = _b;
    final ink = pageInk;
    final soft = TextStyle(color: ink.withValues(alpha: 0.78), fontSize: 15, height: 1.35);
    if (b == null || b.full) {
      return BreathePage(
        title: 'Barely a Breeze',
        child: ListView(padding: const EdgeInsets.fromLTRB(24, 8, 24, 28), children: [
          if (b != null) ...[
            Text('${b.calm} of ${b.breaths} breaths barely stirred it',
                textAlign: TextAlign.center, style: TextStyle(color: ink, fontSize: 20, fontWeight: FontWeight.w600)),
            Text('${b.score}', textAlign: TextAlign.center, style: TextStyle(color: ink, fontSize: 46, fontWeight: FontWeight.w800)),
            Text(_place == 0 ? 'Your calmest yet' : 'The longest calm: ${b.best} ${b.best == 1 ? 'breath' : 'breaths'}',
                textAlign: TextAlign.center, style: soft),
          ] else
            Text(
              'Something light stands in the air of your breath. Breathe so softly, in and out through your nose, that it hardly '
              'moves.\n\nSoft doesn\'t mean short: long, slow breaths are the softest. Don\'t hold your breath, and take a fuller '
              'one whenever you want it. Everything settles again.',
              textAlign: TextAlign.center,
              style: soft,
            ),
          const SizedBox(height: 18),
          for (final t in BreezeThing.values)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: WideCard(
                key: ValueKey('breeze-${t.name}'),
                icon: const [Icons.toys_outlined, Icons.history_edu_outlined, Icons.grain][t.index],
                title: t.title,
                words: _best[t.name] == null ? t.words : '${t.words} · Best ${_best[t.name]}',
                onTap: () => _begin(t),
              ),
            ),
        ]),
      );
    }
    final (big, small) = _words(b);
    return BreathePage(
      title: b.thing.title,
      trailing: Text('${b.score}', key: const ValueKey('breeze-score'), style: TextStyle(color: ink, fontSize: 20, fontWeight: FontWeight.w700)),
      child: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 4, 24, 0),
          child: Column(children: [
            Text(big, textAlign: TextAlign.center, style: TextStyle(color: ink, fontSize: 23, fontWeight: FontWeight.w600)),
            const SizedBox(height: 2),
            Text(small, textAlign: TextAlign.center, style: soft),
          ]),
        ),
        Expanded(child: CustomPaint(size: Size.infinite, painter: BreezePainter(b, paper: Look.paper))),
        Padding(
          padding: const EdgeInsets.fromLTRB(40, 0, 40, 18),
          child: LinearProgressIndicator(
              value: b.time / Breeze.lasts, minHeight: 3, color: AppTheme.primary, backgroundColor: ink.withValues(alpha: 0.12)),
        ),
      ]),
    );
  }
}

class BreezePainter extends CustomPainter {
  final Breeze b;
  final bool paper;
  BreezePainter(this.b, {required this.paper});

  Color get _ink => paper ? const Color(0xFF243B58) : const Color(0xFFEAF4FF);

  @override
  void paint(Canvas canvas, Size size) {
    final s = math.min(size.shortestSide, size.height * 0.92);
    canvas.save();
    canvas.translate(size.width / 2, size.height / 2);
    canvas.scale(s);
    // (everything in a square of side 1, its middle at 0)
    switch (b.thing) {
      case BreezeThing.windmill:
        _windmill(canvas);
      case BreezeThing.feather:
        _feather(canvas);
      case BreezeThing.dandelion:
        _dandelion(canvas);
    }
    canvas.restore();
  }

  Paint _line(Color c, double w) => Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = w
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round
    ..color = c;

  void _windmill(Canvas canvas) {
    const hub = Offset(0, -0.12);
    canvas.drawLine(hub, const Offset(0, 0.46), _line(paper ? const Color(0xFF8A6A48) : const Color(0xFFC9B69A), 0.016));
    canvas.save();
    canvas.translate(hub.dx, hub.dy);
    canvas.rotate(b.angle);
    const sails = [(Color(0xFF8FE0C0), Color(0xFF4FAF90)), (Color(0xFF9CC9F5), Color(0xFF5A8FC8)), (Color(0xFFF5DE96), Color(0xFFC9A94E)), (Color(0xFFC3B4F5), Color(0xFF8676CC))];
    for (final (light, dark) in sails) {
      // a paper sail: the flat side, and the corner folded back to the hub
      canvas.drawPath(
          Path()
            ..moveTo(0, 0)
            ..lineTo(0, -0.27)
            ..lineTo(0.27, -0.27)
            ..close(),
          Paint()..shader = ui.Gradient.linear(Offset.zero, const Offset(0.2, -0.27), [dark, light]));
      canvas.drawPath(
          Path()
            ..moveTo(0, 0)
            ..lineTo(0.27, -0.27)
            ..quadraticBezierTo(0.2, -0.08, 0, 0),
          Paint()..color = dark);
      canvas.rotate(math.pi / 2);
    }
    canvas.restore();
    canvas.drawCircle(hub, 0.022, Paint()..color = _ink);
  }

  void _feather(Canvas canvas) {
    // still water, and what the feather does to it
    const at = 0.2;
    final low = 1 - (b.lift * 3).clamp(0.0, 1.0);
    for (var i = 0; i < 3; i++) {
      final k = ((b.time * 0.12 + i / 3) % 1);
      canvas.drawOval(Rect.fromCenter(center: Offset(b.drift * 0.3, at + 0.03), width: 0.3 + 0.6 * k, height: 0.05 + 0.1 * k),
          _line(_ink.withValues(alpha: (0.06 + 0.3 * math.min(1, b.push * 0.5)) * low * (1 - k)), 0.003));
    }
    canvas.drawOval(
        Rect.fromCenter(center: Offset(b.drift * 0.3, at + 0.035), width: 0.42 * (1 - 0.4 * b.lift), height: 0.045),
        Paint()
          ..color = Colors.black.withValues(alpha: 0.22 * (1 - 0.7 * b.lift))
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 0.012));
    canvas.save();
    canvas.translate(b.drift * 0.32, at - 0.5 * b.lift);
    canvas.rotate(-0.1 + 0.5 * b.drift + 0.25 * b.lift * math.sin(b.time * 2.2) + 0.006 * b.push * math.sin(b.time * 23));
    // the shaft curves; the barbs lie along it, longest in the middle
    Offset shaft(double t) => Offset(-0.32 + 0.64 * t, -0.07 * math.sin(math.pi * t) + 0.012 * b.push * math.sin(b.time * 9 + t * 5) * t);
    for (final side in const [-1.0, 1.0]) {
      final edge = Path()..moveTo(shaft(0.16).dx, shaft(0.16).dy);
      for (var i = 0; i <= 24; i++) {
        final t = 0.16 + 0.84 * i / 24, wide = 0.075 * math.pow(math.sin(math.pi * math.min(1, (t - 0.12) * 1.1)), 0.7);
        final c = shaft(t);
        edge.lineTo(c.dx + 0.04 * (1 - t), c.dy + side * wide * (side > 0 ? 0.8 : 1));
      }
      edge
        ..lineTo(shaft(1).dx + 0.02, shaft(1).dy)
        ..close();
      canvas.drawPath(
          edge,
          Paint()
            ..shader = ui.Gradient.linear(const Offset(-0.3, 0), const Offset(0.34, 0),
                paper ? const [Color(0xFFDFE8EC), Color(0xFF7FA6BE)] : const [Color(0xFFFFFFFF), Color(0xFF8FC4E8)]));
      for (var i = 0; i < 26; i++) {
        final t = 0.18 + 0.78 * i / 25, wide = 0.07 * math.pow(math.sin(math.pi * math.min(1, (t - 0.12) * 1.1)), 0.7);
        final c = shaft(t);
        canvas.drawLine(c, c + Offset(0.045, side * wide * (side > 0 ? 0.75 : 0.95)),
            _line((paper ? const Color(0xFF4F7488) : const Color(0xFF5B8FB5)).withValues(alpha: 0.35), 0.0016));
      }
    }
    final spine = Path()..moveTo(-0.4, 0.03);
    for (var i = 0; i <= 12; i++) {
      final c = shaft(i / 12);
      spine.lineTo(c.dx, c.dy);
    }
    canvas.drawPath(spine, _line(paper ? const Color(0xFF6B5B45) : const Color(0xFFF6EBD6), 0.005));
    canvas.restore();
  }

  void _dandelion(Canvas canvas) {
    final lean = 0.05 * b.drift + 0.004 * b.push * math.sin(b.time * 5);
    final head = Offset(lean * 2.4, -0.12);
    canvas.drawPath(
        Path()
          ..moveTo(0.02, 0.48)
          ..quadraticBezierTo(-0.03, 0.2, head.dx, head.dy),
        _line(paper ? const Color(0xFF6E8B52) : const Color(0xFF8DB87A), 0.012));
    final thread = _ink;
    for (final s in b.seeds) {
      // set evenly over the globe, nearer ones larger
      final up = 1 - 2 * (s.i + 0.5) / b.seeds.length, round = s.i * 2.399963;
      final flat = math.sqrt(1 - up * up), deep = math.sin(round) * flat;
      final dir = Offset(math.cos(round) * flat, -up);
      final near = 0.75 + 0.25 * deep;
      final tremble = 0.004 * b.push * math.sin(b.time * 11 + s.i);
      final t = s.away;
      final blown = Offset(s.vx * t + 0.03 * math.sin(t * 2 + s.i), s.vy * t + 0.012 * t * t);
      final fade = (1 - t / 6).clamp(0.0, 1.0);
      if (fade <= 0) continue;
      final from = head + dir * 0.02 + blown, to = head + dir * (0.2 * near) + Offset(tremble, 0) + blown;
      final a = fade * (0.35 + 0.45 * near);
      canvas.drawLine(from, to, _line(thread.withValues(alpha: a * 0.7), 0.0022));
      canvas.drawCircle(from, 0.006, Paint()..color = (paper ? const Color(0xFF7A5C3A) : const Color(0xFFB89A74)).withValues(alpha: a));
      // its parachute
      final along = math.atan2(to.dy - from.dy, to.dx - from.dx);
      for (var i = -4; i <= 4; i++) {
        canvas.drawLine(to, to + Offset.fromDirection(along + i * 0.27, 0.05 * near), _line(thread.withValues(alpha: a * 0.75), 0.0015));
      }
    }
    canvas.drawCircle(head, 0.022, Paint()..color = paper ? const Color(0xFF8A7350) : const Color(0xFFCDB98F));
  }

  @override
  bool shouldRepaint(BreezePainter old) => true;
}
