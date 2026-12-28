import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../services/ble_service.dart';
import '../services/therapy_service.dart';
import '../theme.dart';

/// The optional 10-minute calibration sit (Checks & settings > Recalibrate now). The glasses take the resting heart
/// rate, HRV and calm breathing from it; coaching then starts, gently at first.
class CalibrationScreen extends StatelessWidget {
  const CalibrationScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final t = context.watch<TherapyService>();
    final ble = context.watch<BleService>();
    final running = t.stillRunning && t.stillKind == 2;
    final result = t.lastStill?.kind == 2 ? t.lastStill : null;
    final left = running ? t.stillLeftNow : 600;
    Widget live(bool ok, String text, String value) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Row(children: [
            Icon(ok ? Icons.check_circle : Icons.radio_button_unchecked, color: ok ? AppColors.good : AppColors.muted),
            const SizedBox(width: 10),
            Expanded(child: Text(text)),
            Text(value, style: const TextStyle(color: AppColors.muted)),
          ]),
        );
    return Scaffold(
      appBar: AppBar(title: const Text('Calibration sit')),
      body: ListView(padding: const EdgeInsets.all(20), children: [
        const Text(
            'Sit comfortably and still, glasses on, and breathe normally. Don\'t try to breathe slowly: the glasses '
            'are learning your usual calm. Ten minutes; you can shift a little.',
            style: TextStyle(color: AppColors.muted, height: 1.4)),
        const SizedBox(height: 24),
        Center(
          child: Text('${left ~/ 60}:${(left % 60).toString().padLeft(2, '0')}',
              style: const TextStyle(fontSize: 54, fontWeight: FontWeight.w300)),
        ),
        const SizedBox(height: 8),
        LinearProgressIndicator(value: running ? 1 - left / 600 : 0, color: AppColors.accent, backgroundColor: AppColors.cardHi),
        const SizedBox(height: 20),
        live(ble.heartDetected, 'Heart', ble.heartDetected ? '${ble.liveBpm} bpm' : 'finding your pulse...'),
        live(ble.liveHrv > 0, 'Heart rate variability', ble.liveHrv > 0 ? '${ble.liveHrv} ms' : 'needs ~15 clean beats'),
        live(ble.breathDetected, 'Breathing',
            ble.breathDetected ? '${ble.breathRate.toStringAsFixed(1)} /min' : 'not detected: check the nose piece'),
        const SizedBox(height: 24),
        if (result != null)
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
                color: (result.ok ? AppColors.good : AppColors.warn).withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(12)),
            child: Text(result.ok
                ? 'Calibrated: resting heart ${result.hr.round()} bpm, HRV ${result.rmssd.round()} ms'
                    '${result.breathRate > 0 ? ', ${result.breathRate.toStringAsFixed(1)} breaths a minute' : ''}. '
                    'Coaching is on, gently at first.'
                : result.message),
          ),
        const SizedBox(height: 12),
        if (running)
          OutlinedButton(onPressed: t.cancelStillCheck, child: const Text('Cancel'))
        else if (result?.ok == true)
          ElevatedButton(onPressed: () => Navigator.pop(context), child: const Text('Done'))
        else
          ElevatedButton.icon(
            onPressed: t.connected && !t.stillRunning ? t.startCalibrationSit : null,
            icon: const Icon(Icons.play_arrow),
            label: Text(result == null ? 'Start' : 'Try again'),
          ),
      ]),
    );
  }
}
