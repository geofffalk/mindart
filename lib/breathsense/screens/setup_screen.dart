import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';
import 'package:file_selector/file_selector.dart' show openFile, XTypeGroup;
import 'package:share_plus/share_plus.dart';

import '../services/ble_service.dart';
import 'calibration_screen.dart';
import '../widgets/health_card.dart';
import '../services/record_db.dart';
import '../services/therapy_service.dart';
import '../theme.dart';

/// Setup and checks (THERAPY_PROPOSAL.md 2.1-2.3, 4.4, 5.1): what the lights mean, the fit check, the diagnosis and
/// baselines, the daily 60 s still check, the resonance test, and export / import of the record.
class SetupScreen extends StatelessWidget {
  const SetupScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Checks & settings')),
      body: ListView(padding: const EdgeInsets.all(16), children: const [
        HealthCard(),
        SizedBox(height: 14),
        _StillCheckCard(),
        SizedBox(height: 14),
        _LightsCard(),
        SizedBox(height: 14),
        _FitCard(),
        SizedBox(height: 14),
        _DiagCard(),
        SizedBox(height: 14),
        _ResonanceCard(),
        SizedBox(height: 14),
        _DataCard(),
        SizedBox(height: 24),
      ]),
    );
  }
}

class _Card extends StatelessWidget {
  final String title;
  final List<Widget> children;
  const _Card(this.title, this.children);
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(color: AppColors.card, borderRadius: BorderRadius.circular(14)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          ...children,
        ]),
      );
}

const _muted = TextStyle(color: AppColors.muted, fontSize: 13, height: 1.35);

/// One meaning per colour (proposal 4.4)
class _LightsCard extends StatelessWidget {
  const _LightsCard();
  @override
  Widget build(BuildContext context) {
    Widget row(Color c, String look, String meaning) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 5),
          child: Row(children: [
            Container(width: 14, height: 14, decoration: BoxDecoration(color: c, shape: BoxShape.circle)),
            const SizedBox(width: 10),
            SizedBox(width: 140, child: Text(look, style: const TextStyle(fontSize: 13))),
            Expanded(child: Text(meaning, style: _muted)),
          ]),
        );
    return _Card('What the lights mean', [
      row(const Color(0xFFFF2020), 'Red, fast double blink', 'You\'re holding your breath'),
      row(const Color(0xFFFF2020), 'Red, slow single throb', 'Nose sensor isn\'t picking up your breath: adjust the nose piece'),
      row(const Color(0xFFFF9800), 'Amber swell', 'Your body shows stress (one: noticed; two: a calm session is starting)'),
      row(const Color(0xFFFF4F9A), 'Pink, orange, then green', 'Calming session: pink breathe in, orange top up or hold, green (moving out) breathe out; dark = hold, lungs empty'),
      row(const Color(0xFF00C83C), 'Green fade', 'It worked / done'),
      row(const Color(0xFF0046FF), 'Blue fades and comets', 'Switching on or off, changing mode, pause over'),
    ]);
  }
}

class _FitCard extends StatelessWidget {
  const _FitCard();
  @override
  Widget build(BuildContext context) => const _Card('Fitting the nose sensor', [
        Text(
            'The bead sits just inside the right nostril\'s entrance, in the breath stream. Each time you put the glasses '
            'on they check it quietly for 20-40 s. If the outer light throbs slowly red, the bead isn\'t catching your '
            'breath: nudge the nose piece until it stops (it fades out once it finds your breath). It gives up after '
            'two minutes rather than nag, and stays quiet while you talk.',
            style: _muted),
      ]);
}

class _DiagCard extends StatelessWidget {
  const _DiagCard();
  @override
  Widget build(BuildContext context) {
    final t = context.watch<TherapyService>();
    final d = t.diag;
    String n(double v, [int f = 0]) => v > 0 ? v.toStringAsFixed(f) : '--';
    return _Card('Your baselines', [
      if (d == null)
        const Text('Connect the glasses to see what they have learned.', style: _muted)
      else ...[
        Text(
            d.done
                ? (d.settle >= 1
                    ? 'Settled. The glasses keep adjusting these slowly from calm, still minutes and your still checks.'
                    : 'Calibrated; settling: day ${_settleDay(t)} of 7. Coaching starts gently and tightens as these '
                        'refine from calm, still minutes and your morning still checks.')
                : 'Learning quietly: ${d.calmMin} of 10 calm minutes of wear. Coaching already runs, gently, meanwhile.',
            style: _muted),
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: OutlinedButton.icon(
            onPressed: t.connected && !t.stillRunning
                ? () => Navigator.push(context, MaterialPageRoute(builder: (_) => const CalibrationScreen()))
                : null,
            icon: const Icon(Icons.self_improvement),
            label: const Text('Recalibrate now (10-minute sit)'),
          ),
        ),
        const Text('For a clean reading, e.g. after the nose piece has moved: sit still and breathe normally.',
            style: TextStyle(color: AppColors.faint, fontSize: 12)),
        const SizedBox(height: 10),
        Wrap(spacing: 16, runSpacing: 8, children: [
          _Num('Resting heart', n(d.restBpm), 'bpm'),
          _Num('HRV', n(d.rmssd), 'ms'),
          _Num('Calm breathing', n(d.calmRate, 1), '/min'),
          _Num('Out-breath', n(d.calmExhale, 1), 's'),
          _Num('In : out', d.ie > 0 ? '1 : ${(1 / d.ie).toStringAsFixed(1)}' : '--', ''),
          _Num('Slow target', n(d.resonance, 1), '/min'),
          _Num('Still checks', '${d.stillChecks}', ''),
          if (d.roomC > 0) _Num('Room', n(d.roomC, 1), '°C'),
        ]),
        const SizedBox(height: 10),
        Row(children: [
          if (!d.done)
            TextButton(onPressed: t.connected ? t.finishDiagnosis : null, child: const Text('Skip calibration')),
          TextButton(
            onPressed: !t.connected
                ? null
                : () async {
                    final ok = await showDialog<bool>(
                      useRootNavigator: false, context: context,
                      builder: (c) => AlertDialog(
                        title: const Text('Recalibrate?'),
                        content: const Text('The glasses relearn your calm breathing over the next 10 calm minutes of '
                            'wear (or the sit). Coaching carries on, gently. Heart baselines and still checks are kept.'),
                        actions: [
                          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
                          TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('Restart')),
                        ],
                      ),
                    );
                    if (ok == true) await t.restartDiagnosis();
                  },
            child: const Text('Recalibrate over 10 minutes of wear'),
          ),
        ]),
      ],
    ]);
  }
}

class _Num extends StatelessWidget {
  final String label, value, unit;
  const _Num(this.label, this.value, this.unit);
  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(label, style: const TextStyle(color: AppColors.muted, fontSize: 11)),
        Text('$value${unit.isEmpty ? '' : ' $unit'}', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
      ]);
}

/// The daily 60 s still check (proposal 2.3)
class _StillCheckCard extends StatelessWidget {
  const _StillCheckCard();
  @override
  Widget build(BuildContext context) {
    final t = context.watch<TherapyService>();
    final r = t.lastStill?.kind == 1 ? t.lastStill : null;
    final running = t.stillRunning && t.stillKind == 1;
    final left = running ? t.stillLeftNow : 0;
    return _Card('Morning still check (60 s)', [
      const Text(
          'Once a day, ideally soon after waking: sit still and breathe normally for a minute. It gives the HRV and '
          'resting heart rate for your progress, measured the same way each day.',
          style: _muted),
      const SizedBox(height: 10),
      if (running) ...[
        Text(left > 0 ? 'Sit still... $left s' : 'Finishing...', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
        const SizedBox(height: 6),
        LinearProgressIndicator(value: 1 - left / 60, color: AppColors.accent, backgroundColor: AppColors.cardHi),
        TextButton(onPressed: t.cancelStillCheck, child: const Text('Cancel')),
      ] else
        ElevatedButton.icon(
          onPressed: t.connected && !t.stillRunning ? t.startStillCheck : null,
          icon: const Icon(Icons.self_improvement),
          label: const Text('Start still check'),
        ),
      if (r != null && !running) ...[
        const SizedBox(height: 8),
        Text(
            r.ok
                ? 'HRV ${r.rmssd.toStringAsFixed(0)} ms · heart ${r.hr.toStringAsFixed(0)} bpm'
                    '${r.breathRate > 0 ? ' · ${r.breathRate.toStringAsFixed(1)} breaths/min' : ''}'
                : r.message,
            style: TextStyle(color: r.ok ? AppColors.good : AppColors.warn)),
      ],
    ]);
  }
}

/// Resonance test (proposal 2.2): the glasses guide 7, 6.5 ... 4.5 breaths a minute, ~1.5 min each; the rate with the
/// largest heart-rate swing per breath is the wearer's slow target
class _ResonanceCard extends StatefulWidget {
  const _ResonanceCard();
  @override
  State<_ResonanceCard> createState() => _ResonanceCardState();
}

class _ResonanceCardState extends State<_ResonanceCard> {
  static const rates = [7.0, 6.5, 6.0, 5.5, 5.0, 4.5];
  static const stepS = 90, settleS = 30;
  int _step = -1;
  final Map<double, double> _swing = {};
  Timer? _timer;
  DateTime? _stepAt;
  String? _result;

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _start(TherapyService t, BleService ble) async {
    setState(() {
      _step = 0;
      _swing.clear();
      _result = null;
    });
    await _runStep(t, ble);
  }

  Future<void> _runStep(TherapyService t, BleService ble) async {
    final rate = rates[_step];
    _stepAt = DateTime.now();
    await t.runGuide(rate, stepS);
    _timer?.cancel();
    _timer = Timer(const Duration(seconds: stepS), () async {
      _swing[rate] = _measure(ble, rate);
      if (!mounted) return;
      if (_step + 1 < rates.length) {
        setState(() => _step++);
        await _runStep(t, ble);
      } else {
        _finish(t);
      }
    });
    if (mounted) setState(() {});
  }

  /// Mean (max - min) heart rate per breath cycle over the step's last 60 s
  double _measure(BleService ble, double rate) {
    final from = _stepAt!.add(const Duration(seconds: settleS));
    final beats = ble.beats.where((b) => b.at.isAfter(from) && b.ibiMs > 300 && b.ibiMs < 2000).toList();
    if (beats.length < 20) return 0;
    final cycle = Duration(milliseconds: (60000 / rate).round());
    final swings = <double>[];
    for (var c = from; c.isBefore(DateTime.now()); c = c.add(cycle)) {
      final inC = beats.where((b) => !b.at.isBefore(c) && b.at.isBefore(c.add(cycle))).map((b) => 60000 / b.ibiMs);
      if (inC.length >= 3) swings.add(inC.reduce(math.max) - inC.reduce(math.min));
    }
    return swings.isEmpty ? 0 : swings.reduce((a, b) => a + b) / swings.length;
  }

  Future<void> _finish(TherapyService t) async {
    final best = _swing.entries.where((e) => e.value > 0).fold<MapEntry<double, double>?>(
        null, (a, e) => a == null || e.value > a.value ? e : a);
    setState(() {
      _step = -1;
      _result = best == null
          ? 'Not enough clean heartbeats to judge. Check the heart sensor touches the skin and try again.'
          : 'Your slow target: ${best.key} breaths a minute (heart rate swung ${best.value.toStringAsFixed(1)} bpm '
              'per breath there). Saved on the glasses.';
    });
    if (best != null) await t.setResonance(best.key);
  }

  Future<void> _stop(TherapyService t) async {
    _timer?.cancel();
    await t.stopSession();
    setState(() => _step = -1);
  }

  @override
  Widget build(BuildContext context) {
    final t = context.watch<TherapyService>();
    final ble = context.read<BleService>();
    final running = _step >= 0;
    return _Card('Resonance test (10 min, optional)', [
      const Text(
          'Finds the slow breathing rate where your heart rate rises and falls most with each breath. The glasses guide '
          'six rates, 1.5 minutes each: breathe in as the light fills, out as it runs back. Best after your first day '
          'of wear, sitting still. Without it the target is 6 a minute.',
          style: _muted),
      const SizedBox(height: 10),
      if (running) ...[
        Text('Rate ${rates[_step]} /min (${_step + 1} of ${rates.length})', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
        const SizedBox(height: 6),
        LinearProgressIndicator(value: (_step + 1) / rates.length, color: AppColors.accent, backgroundColor: AppColors.cardHi),
        TextButton(onPressed: () => _stop(t), child: const Text('Stop')),
      ] else
        ElevatedButton.icon(
          onPressed: t.connected ? () => _start(t, ble) : null,
          icon: const Icon(Icons.graphic_eq),
          label: const Text('Start resonance test'),
        ),
      if (_result != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(_result!)),
    ]);
  }
}

class _DataCard extends StatelessWidget {
  const _DataCard();
  @override
  Widget build(BuildContext context) {
    return _Card('Your record', [
      const Text(
          'Kept on this phone only: minute data for 90 days, day summaries, tags and marked periods for good. Export a '
          'copy to keep it or move it to a new phone.',
          style: _muted),
      const SizedBox(height: 8),
      Wrap(spacing: 10, children: [
        OutlinedButton.icon(
          icon: const Icon(Icons.ios_share),
          label: const Text('Export'),
          onPressed: () async {
            final f = await RecordDb.export();
            await SharePlus.instance.share(ShareParams(files: [XFile(f.path)], text: 'BreathSense record'));
          },
        ),
        OutlinedButton.icon(
          icon: const Icon(Icons.download),
          label: const Text('Import'),
          onPressed: () => _import(context),
        ),
      ]),
    ]);
  }

  /// Import a record file (e.g. exported from the BreathSense app)
  Future<void> _import(BuildContext context) async {
    final x = await openFile(acceptedTypeGroups: const [
      XTypeGroup(label: 'BreathSense record', extensions: ['json'], mimeTypes: ['application/json'], uniformTypeIdentifiers: ['public.json']),
    ]);
    if (x == null) return;
    final pick = File(x.path);
    try {
      final n = await RecordDb.import(pick);
      if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Imported $n rows')));
    } catch (e) {
      if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Import failed: $e')));
    }
  }
}

/// Day N of the week of settling, from when this profile was first seen calibrated (or the glasses' wear count)
int _settleDay(TherapyService t) {
  if (t.calibratedAt != null) return (DateTime.now().difference(t.calibratedAt!).inDays + 1).clamp(1, 7);
  return ((t.diag?.settle ?? 0) * 7).floor().clamp(0, 6) + 1;
}
