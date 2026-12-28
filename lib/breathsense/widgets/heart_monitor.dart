import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:provider/provider.dart';

import '../services/ble_service.dart';

/// Hospital-monitor style heart trace (user, 15 Nov 2026): a sweep that draws one P-QRS-T complex at every REAL
/// heartbeat the sensor accepts (E lines, placed at the headset's beat time, so the spacing shows beat-to-beat
/// variation and a missed beat leaves a gap), with the actual pulse wave (H) as a thin trace beneath, as monitors show
/// the oximeter's wave under the ECG. The glasses sense pulse optically, not an ECG: the spike's SHAPE is a drawn
/// template and its height is fixed (the optical pulse's size follows the sensor's fit, not the heart's strength).
/// Older firmware without E: spikes follow the LED rhythm (H's beat count). Greyed with flat lines without a pulse.
class HeartMonitor extends StatefulWidget {
  final double height;

  const HeartMonitor({super.key, this.height = 160});

  @override
  State<HeartMonitor> createState() => _HeartMonitorState();
}

class _HeartMonitorState extends State<HeartMonitor> with SingleTickerProviderStateMixin {
  static const int hz = 100; // Trace samples per second
  static const int samples = 500; // 5 s across the screen at hz
  static const double gapSeconds = 0.3; // Blank gap ahead of the writing head (the sweep "erases" old trace)
  Color _traceColor = const Color(0xFF4F8BFF);   // The glasses' heart LED colour for the current stress

  late final Ticker _ticker;
  final List<double> _trace = List.filled(samples, 0.0);
  final List<bool> _written = List.filled(samples, false);
  final List<double> _pleth = List.filled(samples, 0.0);   // The pulse wave, sample-and-hold from H (25/s)
  DateTime? _wallAtZero;   // Wall-clock time of the ticker's zero (maps beat times onto the sweep)
  int _seenEvents = -1;
  double _plethLp = 0;   // The pulse wave smoothed between its 25/s samples (they arrive as steps)
  final List<double> _beats = []; // Beat start times (s, app clock)
  double _lastT = 0;
  int _seenBeatCount = -1;
  double _rr = 1.0; // Beat-to-beat interval (s), scales the complex
  bool _active = false;
  int _bpm = 0;
  double _flash = 0; // Heart icon flash on each beat, 1 -> 0

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_tick)..start();
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }

  void _tick(Duration elapsed) {
    if (!mounted) return;
    final ble = context.read<BleService>();
    final t = elapsed.inMicroseconds / 1e6;
    _active = ble.heartActive;
    _bpm = ble.heartBpm;
    _traceColor = heartLedColor(ble.heartStress / 100.0);
    if (_bpm > 0) _rr = 60.0 / _bpm;

    _wallAtZero ??= DateTime.now().subtract(elapsed);
    if (ble.beatEventsLive) {   // Real beats, at their own times
      final events = ble.beats;
      final fresh = _seenEvents < 0 ? 0 : math.min(ble.beatEventCount - _seenEvents, events.length);
      for (final ev in events.sublist(events.length - fresh)) {
        if (!_active) break;
        _beats.add(ev.at.difference(_wallAtZero!).inMicroseconds / 1e6);
        if (ev.ibiMs > 0) _rr = ev.ibiMs / 1000.0;
        _flash = 1.0;
      }
      _seenEvents = ble.beatEventCount;
      _seenBeatCount = ble.heartBeatCount;
    } else {                    // Older firmware: the LED rhythm
      _seenEvents = ble.beatEventCount;
      final count = ble.heartBeatCount;
      if (count != _seenBeatCount) {
        if (_seenBeatCount >= 0 && _active) {
          _beats.add(t);
          _flash = 1.0;
        }
        _seenBeatCount = count;
      }
    }
    final wave = _active ? ble.latestWave.clamp(-1.5, 1.5) : 0.0;
    _beats.removeWhere((b) => t - b > 2.0);
    _flash = math.max(0, _flash - 0.06);

    // Write every 10 ms step since the last frame at the sweep's head
    var s = (_lastT * hz).floor() + 1;
    final end = (t * hz).floor();
    if (end - s > samples) s = end - samples; // After a pause: one sweep's worth is enough
    for (; s <= end; s++) {
      final ts = s / hz;
      final i = s % samples;
      _trace[i] = _active ? _ecg(ts) : 0.0;
      _plethLp += 0.2 * (wave - _plethLp);
      _pleth[i] = _plethLp;
      _written[i] = true;
      // Blank the gap ahead of the head
      final g = ((s + (gapSeconds * hz).round()) % samples);
      _written[g] = false;
    }
    _lastT = t;
    setState(() {});
  }

  /// The trace at time t: the sum of a P-QRS-T complex starting at each recent beat. Phases scale gently with the
  /// interval (a fast heart has a shorter complex), as on a monitor.
  double _ecg(double t) {
    var v = 0.0;
    final k = (_rr / 1.0).clamp(0.6, 1.2);
    for (final b in _beats) {
      final u = (t - b) / k;
      if (u < 0 || u > 0.6) continue;
      v += 0.12 * _bump(u, 0.06, 0.025); // P
      v += -0.12 * _bump(u, 0.155, 0.008); // Q
      v += 1.0 * _bump(u, 0.175, 0.010); // R
      v += -0.28 * _bump(u, 0.195, 0.010); // S
      v += 0.25 * _bump(u, 0.40, 0.045); // T
    }
    return v;
  }

  static double _bump(double x, double c, double w) => math.exp(-((x - c) * (x - c)) / (2 * w * w));

  @override
  Widget build(BuildContext context) {
    final head = ((_lastT * hz).floor()) % samples;
    return RepaintBoundary(
      child: Container(
        height: widget.height,
        decoration: BoxDecoration(
          color: Colors.grey[800], // As the breath graph
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Colors.grey[300]!, width: 1),
        ),
        child: Stack(
          children: [
            Positioned.fill(
              child: CustomPaint(
                painter: _MonitorPainter(
                  trace: _trace,
                  pleth: _pleth,
                  written: _written,
                  head: head,
                  color: _active ? _traceColor : Colors.grey[500]!,
                ),
              ),
            ),
            Positioned(
              left: 10,
              top: 6,
              child: Text('HEART',
                  style: TextStyle(
                      color: _active ? _traceColor : Colors.grey[500],
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 1.2)),
            ),
            Positioned(
              right: 12,
              top: 6,
              child: Row(
                children: [
                  Icon(Icons.favorite,
                      size: 16,
                      color: _active
                          ? Color.lerp(_traceColor.withValues(alpha: 0.35), _traceColor, _flash)
                          : Colors.grey[600]),
                  const SizedBox(width: 6),
                  Text(_active && _bpm > 0 ? '$_bpm' : '--',
                      style: TextStyle(
                          color: _active ? Colors.white : Colors.grey[500],
                          fontSize: 26,
                          fontWeight: FontWeight.w600,
                          fontFeatures: const [FontFeature.tabularFigures()])),
                  const SizedBox(width: 4),
                  Text('bpm', style: TextStyle(color: _active ? Colors.grey[300] : Colors.grey[500], fontSize: 11)),
                ],
              ),
            ),
            if (!_active)
              Positioned(
                left: 10,
                bottom: 8,
                child: Text('No pulse signal', style: TextStyle(color: Colors.grey[400], fontSize: 12)),
              ),
          ],
        ),
      ),
    );
  }
}

/// The glasses' heart LED colour for stress k (0..1), as firmware_v2 config.h HEART_STOP_K / HEART_STOP_COLOR (v3,
/// 5 LEDs): blue at rest, through violet and magenta, to amber and red (user, 15 Nov 2026: the trace should match the
/// LEDs). Lightened a quarter toward white so the deep blue reads on the grey panel.
Color heartLedColor(double k) {
  const ks = [0.0, 0.12, 0.25, 0.45, 0.65, 0.85, 1.0];
  const cs = [
    Color(0xFF0046FF), Color(0xFF3C23FF), Color(0xFF8200FF), Color(0xFFFF00AA),
    Color(0xFFFF6E00), Color(0xFFFF0000), Color(0xFFFF0000),
  ];
  k = k.clamp(0.0, 1.0);
  var c = cs.last;
  for (var i = 1; i < ks.length; i++) {
    if (k <= ks[i]) {
      c = Color.lerp(cs[i - 1], cs[i], (k - ks[i - 1]) / (ks[i] - ks[i - 1]))!;
      break;
    }
  }
  return Color.lerp(c, Colors.white, 0.25)!;
}

class _MonitorPainter extends CustomPainter {
  final List<double> trace;
  final List<double> pleth;
  final List<bool> written;
  final int head;
  final Color color;

  _MonitorPainter({required this.trace, required this.pleth, required this.written, required this.head, required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    // Dashed horizontal lines, as the breath graph's
    final grid = Paint()
      ..color = const Color(0xFFBDBDBD) // grey[400]
      ..strokeWidth = 0.5;
    for (var k = 1; k <= 4; k++) {
      final y = size.height * k / 5;
      for (double x = 0; x < size.width; x += 10) {
        canvas.drawLine(Offset(x, y), Offset(math.min(x + 5, size.width), y), grid);
      }
    }

    // The ECG-style trace in the upper part (its R peaks clear of the rate in the top corner), the pulse wave thin
    // and faint along the bottom
    _series(canvas, size, trace, size.height * 0.58, size.height * 0.30, 1.8, color, true);
    _series(canvas, size, pleth, size.height * 0.87, size.height * 0.08, 1.2, color.withValues(alpha: 0.5), false);
  }

  void _series(Canvas canvas, Size size, List<double> v, double baseline, double amp, double width, Color c, bool dot) {
    final n = v.length;
    final paint = Paint()
      ..color = c
      ..strokeWidth = width
      ..style = PaintingStyle.stroke
      ..strokeJoin = StrokeJoin.round;
    Path? path;
    for (var i = 0; i < n; i++) {
      if (!written[i]) {
        if (path != null) canvas.drawPath(path, paint);
        path = null;
        continue;
      }
      final x = i / (n - 1) * size.width;
      final y = baseline - v[i] * amp;
      if (path == null) {
        path = Path()..moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
      if (i == head) {   // The writing head; nothing joins it to the old trace after the gap
        canvas.drawPath(path, paint);
        if (dot) canvas.drawCircle(Offset(x, y), 3, Paint()..color = c);
        path = null;
      }
    }
    if (path != null) canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant _MonitorPainter old) => true;
}
