import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../breathe/breath_cue.dart';
import '../breathe/breathe_page.dart' show pageBack;
import '../config/flavor.dart';
import '../config/orientation.dart';
import '../config/theme.dart';
import '../glasses/fine_follower.dart';
import '../glasses/glasses.dart';
import '../widgets/space_backdrop.dart';
import 'beastie_drift.dart';
import 'beastie_painter.dart';
import 'breath_way.dart';
import 'cave_flight.dart';
import 'drift_painter.dart';
import 'high_scores.dart';
import 'star_drift.dart';

/// Cave Flight, Star Drift and Beastie Drift: always landscape, whichever way
/// the phone is held or locked. Choose a level (each with its best flight),
/// then fly it by breathing; it goes from one way of breathing to the next by
/// itself.
class CaveScreen extends StatefulWidget {
  /// Star Drift: open space and rocks, the easier one.
  final bool drift;

  /// Beastie Drift: the shooter, in the same open space.
  final bool beasties;
  const CaveScreen({super.key, this.drift = false, this.beasties = false});

  @override
  State<CaveScreen> createState() => _CaveScreenState();
}

class _CaveScreenState extends State<CaveScreen> with SingleTickerProviderStateMixin {
  static const _toldKey = 'cave_flight_told';
  final _breath = FineFollower();
  VoidCallback? _unfollow;
  late final Ticker _ticker = createTicker(_tick)..start();
  Duration _last = Duration.zero;
  BreathFlight? _flight;
  String get _name => widget.beasties ? 'Beastie Drift' : (widget.drift ? 'Star Drift' : 'Cave Flight');

  String get _game => widget.beasties ? 'beasties' : (widget.drift ? 'drift' : 'cave');

  /// Off: for whoever should leave breath-holds out.
  bool _holds = true;
  static const _holdsKey = 'flights_holds';
  final _best = <String, List<HighScore>>{};
  bool _told = true;
  bool _paused = false;
  int? _place;
  double _flash = 0;
  double _lost = 0;
  final _trail = <Offset>[]; // (time, height)
  String? _stage; // Beastie Drift's way of breathing, and seconds since it began
  double _stageFor = 0;

  @override
  void initState() {
    super.initState();
    SystemChrome.setPreferredOrientations(const [DeviceOrientation.landscapeLeft, DeviceOrientation.landscapeRight]);
    WakelockPlus.enable();
    _unfollow = Glasses.instance?.follow(_breath);
    Glasses.instance?.beginActivity(45); // breath tracking, until this closes
    // (all the flights are made of holds: told sooner, as in Breath Boxes. The
    // Drifts were left out, and the ship went on a while in every hold: user, 29 Dec 2026)
    Glasses.instance?.holdSensitivity = 0.5;
    _ticker;
    _load();
    if (widget.beasties) FeelingSheet.load();
    SharedPreferences.getInstance().then((p) {
      if (mounted) {
        setState(() {
          _told = p.getBool(_toldKey) ?? false;
          _holds = p.getBool(_holdsKey) ?? true;
        });
      }
    });
  }

  Future<void> _load() async {
    for (final id in [
      for (final holds in [true, false])
        for (var n = 1; n <= JourneyLevel.levels; n++) '${_game}_${JourneyLevel.of(n, holds: holds).id}',
    ]) {
      _best[id] = await HighScores.of(id);
    }
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _ticker.dispose();
    _unfollow?.call();
    if (_unfollow != null) Glasses.instance?.endActivity();
    WakelockPlus.disable();
    SystemChrome.setPreferredOrientations(usualOrientations()); // back to however the phone is held
    super.dispose();
  }

  void _tick(Duration e) {
    final dt = math.min(0.05, (e - _last).inMicroseconds / 1e6);
    _last = e;
    _breath.tick(dt);
    final f = _flight;
    if (f != null && !f.over && !_paused) {
      // nothing sensed for a moment: wait for the wearer, don't punish them
      _lost = _breath.live ? 0 : _lost + dt;
      // (the Drifts flow on, and nothing can bump it meanwhile; only a nose piece really gone holds it)
      if (_lost > (f is LevelFlight ? 8 : 0)) {
        if (mounted) setState(() {});
        return;
      }
      final going = _breath.stroke;
      final held = _breath.fine ? _breath.held : (going != null && going.abs() < 0.1);
      if (f is CaveFlight) f.hears(held: held, since: _breath.since);
      if (f is LevelFlight) f.hears(held: held, since: _breath.since);
      for (final ev in f.tick(dt, _lost > 0 ? null : _breath.breathingIn, stroke: f is BeastieDrift ? _breath.helm : _breath.stroke)) {
        switch (ev) {
          case FlightEvent.bump:
            _flash = 1;
            HapticFeedback.mediumImpact();
          case FlightEvent.cleanBreath:
            HapticFeedback.selectionClick();
          case FlightEvent.over:
            _finish(f);
          case FlightEvent.nova:
            _rumble();
          case FlightEvent.light when widget.beasties:
            HapticFeedback.lightImpact();
          case FlightEvent.light:
          case FlightEvent.shot:
        }
      }
      _stageFor += dt;
      if ((f is! BeastieDrift || f.boss == null) && f.stage != _stage) {
        _stage = f.stage;
        _stageFor = 0;
      }
      if (f is CaveFlight) _trail.add(Offset(f.time, f.height));
      _trail.removeWhere((p) => p.dx < f.time - 4);
    }
    _flash = math.max(0, _flash - dt * 1.6);
    if (mounted && f != null) setState(() {});
  }

  // the supernova, felt: a great thump, dying away
  Future<void> _rumble() async {
    HapticFeedback.heavyImpact();
    for (final (wait, feel) in [(110, HapticFeedback.heavyImpact), (150, HapticFeedback.mediumImpact), (200, HapticFeedback.mediumImpact), (260, HapticFeedback.lightImpact), (340, HapticFeedback.lightImpact)]) {
      await Future<void>.delayed(Duration(milliseconds: wait));
      if (!mounted) return;
      feel();
    }
  }

  Future<void> _finish(BreathFlight f) async {
    final place = await HighScores.add(f.id, HighScore(f.score, f.cleanBreaths, DateTime.now()));
    _best[f.id] = await HighScores.of(f.id);
    if (mounted) setState(() => _place = place);
  }

  void _fly(JourneyLevel level) => setState(() {
        final seed = DateTime.now().millisecondsSinceEpoch & 0xffff;
        _flight = widget.beasties
            ? BeastieDrift(seed: seed, level: level)
            : widget.drift
                ? StarDrift(seed: seed, level: level)
                : CaveFlight(level, seed: seed);
        _place = null;
        _paused = false;
        _stage = null;
        _trail.clear();
      });

  Color get _ink => Look.light ? AppTheme.inkText : Colors.white;
  TextStyle _style(double size, {FontWeight weight = FontWeight.w500, double fade = 1}) => TextStyle(
      color: _ink.withValues(alpha: fade), fontSize: size, fontWeight: weight, fontFeatures: const [FontFeature.tabularFigures()]);

  @override
  Widget build(BuildContext context) {
    final f = _flight;
    final page = Scaffold(
      backgroundColor: Colors.transparent,
      body: Container(
        decoration: pageBack(context),
        child: Stack(children: [
          if (f != null)
            Positioned.fill(
              child: GestureDetector(
                onTap: f.over || !_paused ? null : () => setState(() => _paused = false),
                child: CustomPaint(
                    painter: f is BeastieDrift
                        ? BeastiePainter(f, _flash, paper: Look.light, water: Look.water)
                        : f is CaveFlight
                        ? CavePainter(f, _trail, _flash, paper: Look.light, water: Look.water)
                        : DriftPainter(f as StarDrift, _flash, paper: Look.light, water: Look.water)),
              ),
            ),
          SafeArea(child: f == null ? _choose() : _over(f)),
        ]),
      ),
    );
    return Look.glass ? SpaceBackdrop(child: page) : page;
  }

  Widget _close(VoidCallback tap, [IconData icon = Icons.close]) => IconButton(
      onPressed: tap, tooltip: icon == Icons.close ? 'Close' : 'Levels', icon: Icon(icon, color: _ink), iconSize: 26);

  // ---- the levels
  String get _words => switch (_game) {
        'beasties' =>
          'Breathe in to rise, out to sink. Full breaths fill your light: send it to the sad ones before you reach them, and miss the rocks. A huge one needs your breath alone',
        'drift' => 'Breathe in to rise, out to sink. Gather the lights with your breath, and keep clear of the rocks',
        _ => 'Breathe in to rise, out to sink. Follow the lights through the caves; in the open between them, breathe as you like',
      };

  Widget _choose() => Padding(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            _close(() => Navigator.of(context).pop()),
            const SizedBox(width: 6),
            Expanded(child: Text(_name, maxLines: 1, softWrap: false, overflow: TextOverflow.fade, style: _style(24, weight: FontWeight.w700))),
            if (_told) ...[
              Text('Holds', style: _style(14, fade: 0.8)),
              Switch(
                key: const ValueKey('flights-holds'),
                value: _holds,
                activeTrackColor: AppTheme.primary,
                onChanged: (v) {
                  setState(() => _holds = v);
                  SharedPreferences.getInstance().then((p) => p.setBool(_holdsKey, v));
                },
              ),
            ],
          ]),
          const SizedBox(height: 4),
          Expanded(child: _told ? _levels() : _before()),
        ]),
      );

  Widget _levels() {
    final ways = JourneyLevel.of(1, holds: _holds).stages.map((s) => s.$1).toList();
    return Column(children: [
      Text('$_words. It goes from ${ways[0]} to ${ways[1]} to ${ways[2]} by itself.',
          textAlign: TextAlign.center, maxLines: 3, overflow: TextOverflow.ellipsis, style: _style(14, fade: 0.85)),
      const SizedBox(height: 8),
      Expanded(
        child: Column(children: [
          for (final row in const [[1, 2, 3], [4, 5, 6]]) ...[
            if (row.first > 1) const SizedBox(height: 10),
            Expanded(
              child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                for (final n in row) ...[
                  if (n > row.first) const SizedBox(width: 10),
                  Expanded(child: _levelTile(JourneyLevel.of(n, holds: _holds))),
                ],
              ]),
            ),
          ],
        ]),
      ),
    ]);
  }

  Widget _levelTile(JourneyLevel l) {
    final best = _best['${_game}_${l.id}'] ?? const <HighScore>[], sides = l.stages.first.$2;
    String s(double v) => v == v.roundToDouble() ? '${v.round()}' : v.toStringAsFixed(1);
    return Material(
      color: Look.light ? AppTheme.surface : const Color(0x5C0B1426),
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        key: ValueKey('fly-level-${l.number}'),
        borderRadius: BorderRadius.circular(20),
        onTap: () => _fly(l),
        child: Container(
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          decoration:
              BoxDecoration(borderRadius: BorderRadius.circular(20), border: Border.all(color: AppTheme.primary.withValues(alpha: 0.4))),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text('Level ${l.number}', style: _style(20, weight: FontWeight.w700)),
              Text(l.holds ? '${s(sides[0])} seconds a side' : 'In ${s(sides[0])}, out ${s(sides[2])}', style: _style(13, fade: 0.75)),
              Text(best.isEmpty ? 'Not flown yet' : 'Best ${best.first.score}', style: _style(13, fade: best.isEmpty ? 0.55 : 0.95)),
            ]),
          ),
        ),
      ),
    );
  }

  static const _kidsCare =
      'Sit down to play, and breathe gently through your nose. Easy, steady breaths fly best. '
      'If you feel dizzy or puffed out, stop and breathe how you like: the ship will wait.\n\n'
      'Grown-ups: not in water, or while walking about. If your child has asthma, or a heart, lung or seizure condition, or has '
      'fainted before, ask their doctor first, and switch Holds off on the next page.';

  Widget _before() => Center(
        child: SingleChildScrollView(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text(
                Flavor.isKids ? _kidsCare : 'Sit down to play, and breathe through your nose, gently. This is about steady breathing, not big breaths. '
                'If you feel light-headed or short of air, stop and breathe as you like: the ship will wait.\n\n'
                "Not for driving, or in water. If you are pregnant, have fainted before, or have a heart, lung or "
                'seizure condition, ask your doctor first, and switch Holds off on the next page.',
                textAlign: TextAlign.center,
                style: _style(15.5).copyWith(height: 1.4),
              ),
              const SizedBox(height: 16),
              FilledButton(
                key: const ValueKey('cave-told'),
                style: FilledButton.styleFrom(backgroundColor: AppTheme.primary, foregroundColor: Look.light ? Colors.white : const Color(0xFF06202B)),
                onPressed: () {
                  setState(() => _told = true);
                  SharedPreferences.getInstance().then((p) => p.setBool(_toldKey, true));
                },
                child: Text(Flavor.isKids ? 'Got it' : 'I understand'),
              ),
            ]),
          ),
        ),
      );

  // ---- flying
  /// This breath, how long it has to go, and the next: as the way ahead has them.
  /// (Never in Beastie Drift, where only the beasties' places say it: user, 28 Dec 2026.)
  BreathCue _cue(BreathFlight f) {
    const words = ['Inhale', 'Hold', 'Exhale', 'Hold'];
    BreathCue cue(String now, {double? left, String? next, bool change = false}) => BreathCue(now,
        id: 'flight', count: left == null || left <= 0 ? null : left.ceil(), next: next, change: change, onPicture: !Look.light, compact: true);
    final t = f.time;
    // the parts from here on: (what, from, to), null for the open
    final List<(int?, double, double)> parts;
    if (f is CaveFlight) {
      parts = [
        for (final p in f.parts)
          // (the moment at a breath's foot is only its turn)
          if (p.end > t && (p.rest || p.from != p.to || p.end - p.start > 0.6))
            (p.rest ? null : (p.from < p.to ? 0 : (p.from > p.to ? 2 : (p.from > 0.5 ? 1 : 3))), p.start, p.end),
      ];
    } else {
      final l = f as LevelFlight;
      if (!l.laid) return cue(BreathCue.free);
      parts = [for (final g in l.way.legs) if (g.end > t) (g.part, g.start, g.end)];
    }
    if (parts.isEmpty) return cue(BreathCue.free);
    final (now, from, to) = parts.first;
    final next = parts.length > 1 ? parts[1].$1 : null;
    if (now == null) {
      // (the caves wait for a breath in)
      if (parts.length < 2) return cue(BreathCue.free);
      return f.hovering ? cue(words[0], change: true) : cue(BreathCue.free, left: to - t, next: words[0]);
    }
    return cue(words[now], left: to - math.max(t, from), change: t - from < 0.7, next: next == null ? BreathCue.free : words[next]);
  }

  Widget _over(BreathFlight f) {
    final String? words = _lost > (f is LevelFlight ? 3 : 0.5)
        ? 'Waiting for your breath. Check the nose piece, or tap ‹ to leave'
        : _paused
            ? 'Paused. Tap to fly on'
            : null;
    return Stack(children: [
      Positioned(left: 8, top: 4, child: _close(() => setState(() => _flight = null), Icons.chevron_left)),
      if (!f.over && !_paused)
        Positioned(
          left: 56,
          top: 4,
          child: IconButton(
              key: const ValueKey('flight-pause'),
              onPressed: () => setState(() => _paused = true),
              tooltip: 'Pause',
              icon: Icon(Icons.pause, color: _ink.withValues(alpha: 0.7)),
              iconSize: 24),
        ),
      Positioned(
        right: 20,
        top: 10,
        child: Row(children: [
          for (var i = 0; i < 3; i++)
            Padding(
              padding: const EdgeInsets.only(left: 4),
              child: Icon(i < f.shields ? Icons.shield : Icons.shield_outlined, size: 20, color: _ink.withValues(alpha: i < f.shields ? 0.9 : 0.3)),
            ),
          const SizedBox(width: 18),
          Text('${f.score}', key: const ValueKey('cave-score'), style: _style(24, weight: FontWeight.w700)),
        ]),
      ),
      // (gone while there's a boss: only the breath is needed then)
      if (f is BeastieDrift && f.boss == null && !f.over && !_paused)
        Positioned(
          right: 28,
          bottom: 20,
          child: Semantics(
            button: true,
            label: 'Send light',
            onTap: () {
              f.press();
              f.release();
            },
            child: Listener(
              key: const ValueKey('beastie-fire'),
              behavior: HitTestBehavior.opaque,
              onPointerDown: (_) => f.press(),
              onPointerUp: (_) => f.release(),
              onPointerCancel: (_) => f.release(),
              // (so a tap here isn't also the tap that pauses)
              child: GestureDetector(
                onTap: () {},
                // (the ring is the light there is: the breath fills it)
                child: SizedBox(
                  width: 96,
                  height: 96,
                  child: Stack(fit: StackFit.expand, children: [
                    Padding(
                      padding: const EdgeInsets.all(4),
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: AppTheme.primary.withValues(alpha: f.light < 1 ? 0.1 : (f.firing ? 0.6 : 0.28)),
                        ),
                        child: Icon(Icons.wb_sunny_outlined, size: 38, color: _ink.withValues(alpha: f.light < 1 ? 0.35 : 1)),
                      ),
                    ),
                    CircularProgressIndicator(
                      value: f.light / BeastieDrift.most,
                      strokeWidth: 5,
                      strokeCap: StrokeCap.round,
                      color: Look.light ? AppTheme.primary : const Color(0xFFFFE3A0),
                      backgroundColor: _ink.withValues(alpha: 0.18),
                    ),
                  ]),
                ),
              ),
            ),
          ),
        ),
      if (!f.over && !_paused && words == null && f is! BeastieDrift)
        Positioned(
          left: 110,
          right: 190,
          top: 4,
          child: IgnorePointer(child: Center(heightFactor: 1, child: _cue(f))),
        ),
      if (!f.over && !_paused && words == null)
        Positioned(
          left: 110,
          right: 190,
          top: f is BeastieDrift ? 16 : 54,
          // (its name, as each way of breathing begins, and then gone)
          child: IgnorePointer(
            child: AnimatedOpacity(
              opacity: _stageFor < 4 ? 0.85 : 0,
              duration: const Duration(milliseconds: 700),
              child: Text(_stage ?? '', textAlign: TextAlign.center, style: _style(18, weight: FontWeight.w600)),
            ),
          ),
        ),
      if (words != null && !f.over)
        Positioned(left: 70, right: 200, top: 14, child: Text(words, style: _style(16, fade: 0.95), overflow: TextOverflow.ellipsis)),
      if (f.over)
        Center(
          child: Container(
            constraints: const BoxConstraints(maxWidth: 420),
            padding: const EdgeInsets.fromLTRB(28, 18, 28, 18),
            decoration: BoxDecoration(color: AppTheme.surface.withValues(alpha: 0.94), borderRadius: BorderRadius.circular(24)),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text(f.level.name, style: _style(15, fade: 0.75)),
              if (f.won) Text('You made it all the way home', style: _style(20, weight: FontWeight.w700)),
              Text(_place == 0 ? 'Your best flight yet' : (_place != null ? 'One of your best five' : 'Home again'),
                  style: _style(18, fade: 0.85)),
              Text('${f.score}', style: _style(44, weight: FontWeight.w800)),
Text(
                  f is BeastieDrift
                      ? '${f.turned} turned happy, ${f.takenIn} picked up'
                      : '${f.cleanBreaths} ${f is CaveFlight ? 'clean' : 'long'} ${f.cleanBreaths == 1 ? 'breath' : 'breaths'}',
                  style: _style(15, fade: 0.75)),
              const SizedBox(height: 14),
              Row(mainAxisSize: MainAxisSize.min, children: [
                TextButton(onPressed: () => setState(() => _flight = null), child: Text('Levels', style: _style(15))),
                const SizedBox(width: 10),
                if (f.won && f.level.next != null) ...[
                  FilledButton(
                      key: const ValueKey('next-level'),
                      style: FilledButton.styleFrom(
                          backgroundColor: AppTheme.primary, foregroundColor: Look.light ? Colors.white : const Color(0xFF06202B)),
                      onPressed: () {
                        _fly(f.level.next!);
                      },
                      child: Text('Level ${f.level.next!.number}')),
                  const SizedBox(width: 10),
                ],
                FilledButton(
                    key: const ValueKey('cave-again'),
                    style: FilledButton.styleFrom(backgroundColor: AppTheme.primary, foregroundColor: Look.light ? Colors.white : const Color(0xFF06202B)),
                    onPressed: () => _fly(f.level),
                    child: const Text('Fly again')),
              ]),
            ]),
          ),
        ),
    ]);
  }
}

/// The caves, in the look in use: rock above and below in two depths, the
/// lights along the way, and the ship, a small lantern with a glowing wake.
class CavePainter extends CustomPainter {
  final CaveFlight f;
  final List<Offset> trail;
  final double flash;
  final bool paper, water;
  CavePainter(this.f, this.trail, this.flash, {required this.paper, required this.water});

  /// Seconds of cave across the screen, and where along it the ship is.
  static const across = 13.0, shipAt = 0.22;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    double x(double t) => w * (shipAt + (t - f.time) / across);
    // (the ship's whole range, with room for rock above and below)
    double y(double v) => h * (0.76 - 0.5 * v);
    final rock = paper ? const Color(0xFF5B7796) : (water ? const Color(0xFF0A2F4C) : const Color(0xFF221D4E));
    final far = paper ? const Color(0xFFB9C9DA) : (water ? const Color(0xFF1C5D85) : const Color(0xFF3C3680));
    final edge = paper ? const Color(0xFF243B58) : (water ? const Color(0xFF8FE3F5) : const Color(0xFFB9A8FF));
    // rough rock, the same wherever it's seen
    double rough(double t, double s) =>
        0.5 * math.sin(t * 2.1 + s) + 0.3 * math.sin(t * 4.7 + s * 2.3) + 0.2 * math.sin(t * 9.1 + s * 1.7);

    void layer(Color c, double wider, double seed, bool near) {
      const n = 110;
      final roof = <Offset>[], floor = <Offset>[];
      for (var i = -1; i <= n + 1; i++) {
        final px = w * i / n;
        final t = f.time + (px / w - shipAt) * across;
        final m = f.middleAt(t), g = f.gapAt(t) + wider;
        final bump = (near ? 0.03 : 0.05);
        // (never nearer than the opening the rules use)
        roof.add(Offset(px, y(m + g + bump + bump * rough(t, seed))));
        floor.add(Offset(px, y(m - g - bump - bump * rough(t, seed + 5))));
      }
      final up = Path()..addPolygon([...roof, Offset(w * 1.1, -10), const Offset(-20, -10)], true);
      final down = Path()..addPolygon([...floor, Offset(w * 1.1, h + 10), Offset(-20, h + 10)], true);
      final paint = Paint()
        ..blendMode = paper ? BlendMode.multiply : BlendMode.srcOver
        ..color = c.withValues(alpha: near ? (paper ? 0.8 : 0.96) : (paper ? 0.45 : 0.5));
      canvas.drawPath(up, paint);
      canvas.drawPath(down, paint);
      if (near) {
        for (final line in [roof, floor]) {
          canvas.drawPath(
              Path()..addPolygon(line, false),
              Paint()
                ..style = PaintingStyle.stroke
                ..strokeWidth = paper ? 1.6 : 2.2
                ..strokeJoin = StrokeJoin.round
                ..maskFilter = paper ? null : const MaskFilter.blur(BlurStyle.solid, 5)
                ..color = edge.withValues(alpha: paper ? 0.7 : 0.55));
        }
      }
    }

    // (in open space there is no rock: it ends in a mouth, and begins in one)
    layer(far, -0.05, 2, false);
    layer(rock, 0, 0, true);

    final gold = paper ? const Color(0xFFC7862B) : const Color(0xFFFFE0A3);
    for (final l in f.lights) {
      if (l.taken) continue;
      final at = Offset(x(l.at), y(l.height));
      if (at.dx < -20 || at.dx > w + 20) continue;
      final r = 11 + 1.5 * math.sin(f.time * 2 + l.at);
      canvas.drawCircle(at, r, Paint()..shader = ui.Gradient.radial(at, r, [gold.withValues(alpha: 0.6), gold.withValues(alpha: 0)]));
      canvas.drawCircle(at, 3, Paint()..color = gold);
    }

    paintShip(canvas, size, f, trail, flash, x, y, paper: paper, shipAt: shipAt);
  }

  @override
  bool shouldRepaint(CavePainter old) => true;
}
