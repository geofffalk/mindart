import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/settings.dart';
import '../services/ble_service.dart';
import '../services/therapy_service.dart';

/// Every live reading on one panel, in any mode: heart rate and HRV, breath rate, blood oxygen, heart and breath in
/// step (coherence, as a chart), combined stress (with its heart and breath parts). Focus and meditation removed
/// (user, 15 Nov 2026). A signal that isn't detected says so plainly and its numbers are hidden rather than shown stale.
class VitalsPanel extends StatelessWidget {
  const VitalsPanel({super.key});

  static const Color _card = Color(0x0FFFFFFF);
  static const Color _muted = Color(0xFF9AA0B4);

  @override
  Widget build(BuildContext context) {
    return Consumer<BleService>(
      builder: (context, ble, _) {
        if (!ble.isConnected) return const SizedBox.shrink();
        if (ble.currentMode == BreathingMode.off) {   // Only the glasses' own state can be off now: offer the way back
          return Column(children: [
            const _Note(icon: Icons.power_settings_new, text: 'Headset off: sensing paused'),
            TextButton(onPressed: () => ble.setMode(BreathingMode.nudge), child: const Text('Resume')),
          ]);
        }
        final k = ble.scores;
        final heart = ble.heartDetected;
        final therapy = context.watch<TherapyService>();
        final tooWarm = therapy.tooWarm;
        final trackable = !therapy.sessionActive;   // A session drives the lights: no TRACK meanwhile
        final breath = ble.breathDetected && !tooWarm;

        return Column(
          children: [
            // TRACK inside each panel (user, 15 Nov 2026): the LEDs follow that signal; one at a time; tapping the one
            // that's on returns to the default (alerts only). The whole panel lights up while it's tracked
            IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    child: _TrackPanel(
                      showButton: trackable,
                      on: ble.currentMode == BreathingMode.heart,
                      color: const Color(0xFFFF8A80),
                      missing: !heart,
                      onTap: () => ble.setMode(
                          ble.currentMode == BreathingMode.heart ? BreathingMode.nudge : BreathingMode.heart),
                      child: heart
                          ? _HeartTile(bpm: ble.liveBpm, hrvMs: ble.liveHrv)
                          : _MissingTile(
                              icon: Icons.favorite_border,
                              title: 'Heart not detected',
                              hint: k.heartWorn ? 'Finding your pulse...' : 'Check the sensor touches skin',
                            ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _TrackPanel(
                      showButton: trackable,
                      on: ble.currentMode == BreathingMode.open,
                      color: const Color(0xFF4DD0E1),
                      missing: !breath,
                      onTap: () => ble.setMode(
                          ble.currentMode == BreathingMode.open ? BreathingMode.nudge : BreathingMode.open),
                      child: breath
                          ? _BreathTile(rate: ble.breathRate)
                          : tooWarm
                              ? const _MissingTile(
                                  icon: Icons.thermostat,
                                  title: 'Too warm for the breath sensor',
                                  hint: 'Breath features pause in hot air (e.g. near a heater); heart carries on',
                                )
                              : _MissingTile(
                                  icon: Icons.air,
                                  title: 'Breath not detected',
                                  hint: k.noseWorn ? 'Waiting for a breath...' : 'Check the nose sensor is in place',
                                ),
                    ),
                  ),
                ],
              ),
            ),
            if (heart) ...[
              const SizedBox(height: 10),
              _Spo2Tile(spo2: k.spo2),
            ],
            if (heart && breath) ...[
              const SizedBox(height: 10),
              _InStepCard(score: k.coherence),
            ],
            if (heart || breath) ...[
              const SizedBox(height: 10),
              _StressCard(
                stress: k.stress,
                heartPart: heart ? k.heartStress : null,
                breathPart: breath ? k.breathStress : null,
                calibrating: k.calibrating && !heart,
              ),
            ],
          ],
        );
      },
    );
  }
}

BoxDecoration _tileDecoration([Color? accent]) => BoxDecoration(
      color: VitalsPanel._card,
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: (accent ?? Colors.white).withValues(alpha: accent == null ? 0.08 : 0.35)),
    );

/// A vital's panel with its TRACK button inside: lit (panel and button) while the glasses' LEDs follow that signal
class _TrackPanel extends StatelessWidget {
  final bool on, missing, showButton;
  final Color color;
  final VoidCallback onTap;
  final Widget child;
  const _TrackPanel(
      {required this.on,
      required this.color,
      required this.missing,
      required this.onTap,
      required this.child,
      this.showButton = true});

  static const _amber = Color(0xFFFFB74D);

  @override
  Widget build(BuildContext context) {
    final edge = on ? color : (missing ? _amber.withValues(alpha: 0.4) : color.withValues(alpha: 0.35));
    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      decoration: BoxDecoration(
        color: on ? color.withValues(alpha: 0.16) : (missing ? _amber.withValues(alpha: 0.08) : VitalsPanel._card),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: edge, width: on ? 2 : 1),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(child: child),
          if (showButton) Padding(
            padding: const EdgeInsets.fromLTRB(12, 6, 12, 12),
            child: SizedBox(
              height: 44,
              child: on
                  ? FilledButton(
                      onPressed: onTap,
                      style: FilledButton.styleFrom(
                          backgroundColor: color,
                          foregroundColor: Colors.black,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))),
                      child: const FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text('TRACK', style: TextStyle(fontWeight: FontWeight.w800, letterSpacing: 1.6))),
                    )
                  : OutlinedButton(
                      onPressed: onTap,
                      style: OutlinedButton.styleFrom(
                          foregroundColor: Colors.white,
                          side: BorderSide(color: color.withValues(alpha: 0.6)),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))),
                      child: const FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text('TRACK', style: TextStyle(fontWeight: FontWeight.w800, letterSpacing: 1.6))),
                    ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Note extends StatelessWidget {
  final IconData icon;
  final String text;
  const _Note({required this.icon, required this.text});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 16),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, color: VitalsPanel._muted, size: 20),
          const SizedBox(width: 8),
          Text(text, style: const TextStyle(color: VitalsPanel._muted, fontSize: 15, fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }
}

/// Big number with its unit, for the vital tiles
class _Reading extends StatelessWidget {
  final String value;
  final String unit;
  const _Reading(this.value, this.unit);

  @override
  Widget build(BuildContext context) {
    return FittedBox(
      fit: BoxFit.scaleDown,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.baseline,
        textBaseline: TextBaseline.alphabetic,
        children: [
          Text(value,
              style: const TextStyle(color: Colors.white, fontSize: 40, fontWeight: FontWeight.w800, height: 1.0)),
          const SizedBox(width: 5),
          Text(unit,
              style: const TextStyle(
                  color: VitalsPanel._muted, fontSize: 13, fontWeight: FontWeight.w700, letterSpacing: 1)),
        ],
      ),
    );
  }
}

class _TileTitle extends StatelessWidget {
  final String text;
  const _TileTitle(this.text);

  @override
  Widget build(BuildContext context) => Text(text.toUpperCase(),
      style: const TextStyle(color: VitalsPanel._muted, fontSize: 11, fontWeight: FontWeight.w800, letterSpacing: 1.5));
}

class _MissingTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String hint;
  const _MissingTile({required this.icon, required this.title, required this.hint});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 4),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, color: const Color(0xFFFFB74D), size: 30),
          const SizedBox(height: 8),
          Text(title,
              textAlign: TextAlign.center,
              style: const TextStyle(color: Color(0xFFFFCC80), fontSize: 15, fontWeight: FontWeight.w800)),
          const SizedBox(height: 4),
          Text(hint,
              textAlign: TextAlign.center,
              style: const TextStyle(color: VitalsPanel._muted, fontSize: 12, fontWeight: FontWeight.w500)),
        ],
      ),
    );
  }
}

/// Heart rate with a heart beating at that rate (lub-dub), and HRV
class _HeartTile extends StatefulWidget {
  final int bpm;
  final int hrvMs;
  const _HeartTile({required this.bpm, required this.hrvMs});

  @override
  State<_HeartTile> createState() => _HeartTileState();
}

class _HeartTileState extends State<_HeartTile> with SingleTickerProviderStateMixin {
  static const Color _red = Color(0xFFFF5C7A);
  late final AnimationController _c = AnimationController(vsync: this);

  @override
  void initState() {
    super.initState();
    _start();
  }

  @override
  void didUpdateWidget(_HeartTile old) {
    super.didUpdateWidget(old);
    if (old.bpm != widget.bpm) _start();
  }

  void _start() {
    _c.duration = Duration(milliseconds: (60000 / widget.bpm.clamp(30, 220)).round());
    _c.repeat();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  /// Beat shape over one period: a main beat and a smaller second one
  static double _beat(double t) {
    double bump(double at, double w, double h) {
      final u = (t - at) / w;
      return u < 0 || u > 1 ? 0 : h * math.sin(u * math.pi);
    }

    return math.max(bump(0.0, 0.18, 1.0), bump(0.22, 0.16, 0.55));
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const _TileTitle('Heart'),
              const Spacer(),
              AnimatedBuilder(
                animation: _c,
                builder: (_, child) => Transform.scale(scale: 1 + 0.3 * _beat(_c.value), child: child),
                child: const Icon(Icons.favorite, color: _red, size: 24),
              ),
            ],
          ),
          const SizedBox(height: 10),
          _Reading('${widget.bpm}', 'BPM'),
          const SizedBox(height: 10),
          Row(
            children: [
              const Icon(Icons.show_chart, color: VitalsPanel._muted, size: 16),
              const SizedBox(width: 4),
              Flexible(
                child: Text(
                  widget.hrvMs > 0 ? 'HRV ${widget.hrvMs} ms' : 'HRV measuring...',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Colors.white70, fontSize: 13, fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Breath rate with a circle that swells and settles at that rate
class _BreathTile extends StatefulWidget {
  final double rate;
  const _BreathTile({required this.rate});

  @override
  State<_BreathTile> createState() => _BreathTileState();
}

class _BreathTileState extends State<_BreathTile> with SingleTickerProviderStateMixin {
  static const Color _teal = Color(0xFF4DD0E1);
  late final AnimationController _c = AnimationController(vsync: this);

  @override
  void initState() {
    super.initState();
    _start();
  }

  @override
  void didUpdateWidget(_BreathTile old) {
    super.didUpdateWidget(old);
    if ((old.rate - widget.rate).abs() > 0.05) _start();
  }

  void _start() {
    _c.duration = Duration(milliseconds: (60000 / widget.rate.clamp(2, 60)).round());
    _c.repeat();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final r = widget.rate;
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const _TileTitle('Breath'),
              const Spacer(),
              AnimatedBuilder(
                animation: _c,
                builder: (_, __) {
                  final s = 0.55 + 0.45 * (0.5 - 0.5 * math.cos(_c.value * 2 * math.pi));
                  return SizedBox(
                    width: 24,
                    height: 24,
                    child: Center(
                      child: Container(
                        width: 24 * s,
                        height: 24 * s,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: _teal.withValues(alpha: 0.25 + 0.5 * s),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ],
          ),
          const SizedBox(height: 10),
          _Reading(r < 10 ? r.toStringAsFixed(1) : r.round().toString(), '/MIN'),
          const SizedBox(height: 10),
          Row(
            children: [
              const Icon(Icons.timelapse, color: VitalsPanel._muted, size: 16),
              const SizedBox(width: 4),
              Flexible(
                child: Text(
                  'One breath ${(60 / r).toStringAsFixed(1)} s',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Colors.white70, fontSize: 13, fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Combined stress on a calm-to-tense bar, with the detected parts underneath
class _StressCard extends StatelessWidget {
  final int stress; // 0-100
  final int? heartPart; // null = heart not detected
  final int? breathPart;
  final bool calibrating;

  const _StressCard({required this.stress, this.heartPart, this.breathPart, required this.calibrating});

  static const List<Color> _scale = [Color(0xFF4DD0E1), Color(0xFF66BB6A), Color(0xFFFFCA28), Color(0xFFFF7043)];

  static Color colorAt(double k) {
    final x = k.clamp(0.0, 1.0) * (_scale.length - 1);
    final i = x.floor().clamp(0, _scale.length - 2);
    return Color.lerp(_scale[i], _scale[i + 1], x - i)!;
  }

  static String label(int s) {
    if (s < 20) return 'Serene';
    if (s < 40) return 'Calm';
    if (s < 60) return 'Balanced';
    if (s < 80) return 'Tense';
    return 'Stressed';
  }

  @override
  Widget build(BuildContext context) {
    final k = stress / 100.0;
    final color = calibrating ? VitalsPanel._muted : colorAt(k);
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
      decoration: _tileDecoration(calibrating ? null : color),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const _TileTitle('Stress'),
              const Spacer(),
              Text(
                calibrating ? 'Reading...' : label(stress),   // Calibration is silent (user, 23 Nov 2026)
                style: TextStyle(color: color, fontSize: 18, fontWeight: FontWeight.w800),
              ),
              if (!calibrating) ...[
                const SizedBox(width: 8),
                Text('$stress', style: const TextStyle(color: Colors.white70, fontSize: 14, fontWeight: FontWeight.w700)),
              ],
            ],
          ),
          const SizedBox(height: 10),
          LayoutBuilder(
            builder: (context, box) => SizedBox(
              height: 14,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  Positioned.fill(
                    top: 3,
                    bottom: 3,
                    child: Container(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(4),
                        gradient: LinearGradient(
                          colors: _scale
                              .map((c) => calibrating ? c.withValues(alpha: 0.25) : c.withValues(alpha: 0.85))
                              .toList(),
                        ),
                      ),
                    ),
                  ),
                  if (!calibrating)
                    AnimatedPositioned(
                      duration: const Duration(milliseconds: 600),
                      curve: Curves.easeOut,
                      left: (box.maxWidth - 14) * k.clamp(0.0, 1.0),
                      top: 0,
                      child: Container(
                        width: 14,
                        height: 14,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: Colors.white,
                          border: Border.all(color: color, width: 3),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 4),
          const Row(
            children: [
              Text('calm', style: TextStyle(color: VitalsPanel._muted, fontSize: 11)),
              Spacer(),
              Text('tense', style: TextStyle(color: VitalsPanel._muted, fontSize: 11)),
            ],
          ),
          if (!calibrating && (heartPart != null || breathPart != null)) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: [
                if (heartPart != null) _PartChip(icon: Icons.favorite, label: 'Heart', value: heartPart!),
                if (breathPart != null) _PartChip(icon: Icons.air, label: 'Breath', value: breathPart!),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _PartChip extends StatelessWidget {
  final IconData icon;
  final String label;
  final int value;
  const _PartChip({required this.icon, required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    final c = _StressCard.colorAt(value / 100.0);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: c.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: c.withValues(alpha: 0.4)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: c),
          const SizedBox(width: 5),
          Text('$label $value', style: TextStyle(color: c, fontSize: 12, fontWeight: FontWeight.w700)),
        ],
      ),
    );
  }
}

/// Blood oxygen: the headset's estimate, one reading every ~2 minutes (a 15 s window with the red LED up)
class _Spo2Tile extends StatelessWidget {
  final int spo2; // %, -1 = none yet
  const _Spo2Tile({required this.spo2});

  static const Color _color = Color(0xFFEF9A9A);

  @override
  Widget build(BuildContext context) {
    final known = spo2 > 0;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: _tileDecoration(known ? _color : null),
      child: Row(
        children: [
          Icon(Icons.water_drop_outlined, color: known ? _color : VitalsPanel._muted, size: 22),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const _TileTitle('Blood oxygen'),
                const SizedBox(height: 2),
                Text(
                  known ? 'An estimate, updated every 2 minutes' : 'Measuring: a reading every 2 minutes, keep still',
                  style: const TextStyle(color: VitalsPanel._muted, fontSize: 11),
                ),
              ],
            ),
          ),
          Text(known ? '$spo2' : '--',
              style: const TextStyle(color: Colors.white, fontSize: 28, fontWeight: FontWeight.w800, height: 1.0)),
          const SizedBox(width: 3),
          const Text('%', style: TextStyle(color: VitalsPanel._muted, fontSize: 13, fontWeight: FontWeight.w700)),
        ],
      ),
    );
  }
}

/// Coherence made visible (user, 15 Nov 2026: the bare score meant little): the last 30 s of breathing and of
/// beat-to-beat heart rate (real beats, E lines) on one chart. Breathing in speeds the heart up and breathing out
/// slows it; the more the two lines rise and fall together, the more heart and breath are in step. The headset's
/// coherence score gives the words.
class _InStepCard extends StatefulWidget {
  final int score; // 0-100, -1 = not known yet
  const _InStepCard({required this.score});

  @override
  State<_InStepCard> createState() => _InStepCardState();
}

class _InStepCardState extends State<_InStepCard> {
  static const Color _breathColor = Color(0xFF4DD0E1);
  static const Color _heartColor = Color(0xFFFF8A80);
  static const double windowS = 30;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(milliseconds: 250), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  (String, Color) _words() {
    final s = widget.score;
    if (s < 0) return ('Measuring...', VitalsPanel._muted);
    if (s >= 75) return ('Strongly in step', const Color(0xFF80CBC4));
    if (s >= 35) return ('Partly in step', const Color(0xFFFFE082));
    return ('Not in step', const Color(0xFFFFAB91));
  }

  @override
  Widget build(BuildContext context) {
    final ble = context.read<BleService>();
    final now = DateTime.now();
    final flow = ble.getFlowValues(300); // 10 per second: the last 30 s, newest last
    final beats = ble.beats.where((b) => now.difference(b.at).inMilliseconds < windowS * 1000 && b.ibiMs > 0).toList();
    final (words, wc) = _words();
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: _tileDecoration(widget.score >= 0 ? wc : null),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const _TileTitle('Heart & breath'),
              const Spacer(),
              Text(words, style: TextStyle(color: wc, fontSize: 14, fontWeight: FontWeight.w800)),
              if (widget.score >= 0) ...[
                const SizedBox(width: 6),
                Text('${widget.score}%', style: const TextStyle(color: VitalsPanel._muted, fontSize: 12)),
              ],
            ],
          ),
          const SizedBox(height: 8),
          SizedBox(
            height: 70,
            width: double.infinity,
            child: CustomPaint(painter: _InStepPainter(flow, beats, now, windowS, _breathColor, _heartColor)),
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              _key(_breathColor, 'breath'),
              const SizedBox(width: 12),
              _key(_heartColor, beats.length >= 2 ? 'heart rate' : 'heart rate (waiting for beats)'),
            ],
          ),
          const SizedBox(height: 6),
          const Text(
            'Breathing in speeds your heart up; breathing out slows it. When the two lines rise and fall together, '
            'your heart and breath are in step, a sign your body is settling. Slow, even breaths (about 6 a minute) '
            'help.',
            style: TextStyle(color: VitalsPanel._muted, fontSize: 11, height: 1.3),
          ),
        ],
      ),
    );
  }

  Widget _key(Color c, String text) => Row(
        children: [
          Container(width: 14, height: 3, color: c),
          const SizedBox(width: 5),
          Text(text, style: const TextStyle(color: VitalsPanel._muted, fontSize: 11)),
        ],
      );
}

class _InStepPainter extends CustomPainter {
  final List<double> flow; // Newest last, 10 per second
  final List<BeatEvent> beats;
  final DateTime now;
  final double windowS;
  final Color breathColor, heartColor;
  _InStepPainter(this.flow, this.beats, this.now, this.windowS, this.breathColor, this.heartColor);

  @override
  void paint(Canvas canvas, Size size) {
    final mid = size.height / 2;
    canvas.drawLine(Offset(0, mid), Offset(size.width, mid), Paint()..color = Colors.white.withValues(alpha: 0.06));
    double xAt(double ageS) => size.width * (1 - ageS / windowS);

    // Breath: in up, out down
    final bp = Path();
    final n = flow.length;
    for (var i = 0; i < n; i++) {
      final x = xAt((n - 1 - i) / 10.0);
      final y = mid - flow[i].clamp(-1.2, 1.2) / 1.2 * size.height * 0.45;
      i == 0 ? bp.moveTo(x, y) : bp.lineTo(x, y);
    }
    canvas.drawPath(
        bp,
        Paint()
          ..color = breathColor.withValues(alpha: 0.8)
          ..strokeWidth = 1.6
          ..style = PaintingStyle.stroke);

    // Heart rate per beat, scaled to its own range in the window (at least 6 bpm tall)
    if (beats.length >= 2) {
      final rates = beats.map((b) => b.bpm).toList();
      var lo = rates.reduce(math.min), hi = rates.reduce(math.max);
      if (hi - lo < 6) {
        final c = (hi + lo) / 2;
        lo = c - 3;
        hi = c + 3;
      }
      final hp = Path();
      for (var i = 0; i < beats.length; i++) {
        final x = xAt(now.difference(beats[i].at).inMilliseconds / 1000.0);
        final y = size.height * 0.95 - (rates[i] - lo) / (hi - lo) * size.height * 0.9;
        i == 0 ? hp.moveTo(x, y) : hp.lineTo(x, y);
        canvas.drawCircle(Offset(x, y), 1.8, Paint()..color = heartColor);
      }
      canvas.drawPath(
          hp,
          Paint()
            ..color = heartColor
            ..strokeWidth = 2
            ..style = PaintingStyle.stroke
            ..strokeJoin = StrokeJoin.round);
    }
  }

  @override
  bool shouldRepaint(_InStepPainter old) => true;
}
