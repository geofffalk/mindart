import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/settings.dart';
import '../services/ble_service.dart';
import '../services/health.dart';
import '../services/therapy_service.dart';
import '../theme.dart';

/// Are the glasses all right? The battery, the link and each sensor, each with what to try if it isn't.
class HealthCard extends StatefulWidget {
  const HealthCard({super.key});

  @override
  State<HealthCard> createState() => _HealthCardState();
}

class _HealthCardState extends State<HealthCard> {
  late final GlassesHealth _health = GlassesHealth(context.read<BleService>());
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    _health;
    _tick = Timer.periodic(const Duration(seconds: 1), (_) => setState(() {}));
  }

  @override
  void dispose() {
    _tick?.cancel();
    _health.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ble = context.watch<BleService>();
    final t = context.watch<TherapyService>();
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: AppColors.card, borderRadius: BorderRadius.circular(14)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('How the glasses are doing', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
        const SizedBox(height: 8),
        if (!ble.isConnected) ...[
          Text(ble.statusMessage, style: const TextStyle(color: AppColors.muted)),
          const SizedBox(height: 4),
          const Text(
              'Not connecting? Press the button on the glasses to wake them, bring them close, and close any other app '
              'that uses them: they talk to one phone at a time.',
              style: TextStyle(color: AppColors.muted, fontSize: 13)),
          TextButton(onPressed: ble.startManualScan, child: const Text('Look again')),
        ] else
          for (final r in healthRows(ble, t, _health)) _row(r),
      ]),
    );
  }

  Widget _row(HealthRow r) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(
              switch (r.ok) {
                true => Icons.check_circle,
                false => Icons.error_outline,
                null => Icons.hourglass_empty,
              },
              size: 20,
              color: switch (r.ok) { true => AppColors.good, false => AppColors.warn, null => AppColors.muted }),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(r.name, style: const TextStyle(fontWeight: FontWeight.w600)),
              Text(r.reading, style: const TextStyle(color: AppColors.muted, fontSize: 13)),
              if (r.tryThis != null) Text(r.tryThis!, style: const TextStyle(color: AppColors.warn, fontSize: 13)),
            ]),
          ),
        ]),
      );
}

/// One thing checked: fine (true), not (false) or not known yet (null).
class HealthRow {
  final String name, reading;
  final bool? ok;
  final String? tryThis;
  const HealthRow(this.name, this.ok, this.reading, [this.tryThis]);
}

List<HealthRow> healthRows(BleService ble, TherapyService t, GlassesHealth h) {
  final off = ble.currentMode == BreathingMode.off;
  final mv = ble.batteryMv, percent = ble.batteryPercent;
  final volts = '${(mv / 1000).toStringAsFixed(2)} V';
  final link = (h.link * 100).round();
  final heart = ble.heartActive, k = ble.scores;
  String one(double? v, [int d = 1]) => v == null ? '--' : v.toStringAsFixed(d);
  final up = h.uptimeS;
  return [
    if (!ble.hasBatteryReading)
      const HealthRow('Battery', null, 'Waiting for a reading')
    else if (percent < 0)
      const HealthRow('Battery', false, 'No battery seen', 'Check its lead is plugged in')
    else
      HealthRow('Battery', mv >= 3650 || ble.batteryOnUsb, '$percent%, $volts${ble.batteryOnUsb ? ', on USB' : ''}',
          mv >= 3650 || ble.batteryOnUsb ? null : 'Charge them soon'),
    if (off)
      const HealthRow('Sensing', false, 'Paused', 'Press Resume on the readings page')
    else ...[
      HealthRow('Connection', h.kept < 40 ? null : link >= 80, '$link% of the live readings arriving',
          h.kept < 40 || link >= 80 ? null : 'Bring the phone nearer; a body in between weakens it'),
      HealthRow(
          'Heart sensor',
          heart,
          heart ? '${ble.liveBpm} bpm, steady rhythm' : (k.heartWorn ? 'On skin, finding your pulse' : 'No skin sensed'),
          heart || k.heartWorn ? null : 'Move it until it lies flat on bare skin, clear of hair'),
      if (t.tooWarm)
        HealthRow('Nose sensor', false, 'Too warm: ${one(t.beadC)} °C',
            'It reads the difference between your breath and the room. Move away from the heater or hot air')
      else
        HealthRow(
            'Nose sensor',
            ble.breathActive,
            [
              ble.breathActive ? 'Breath sensed' : 'No breath sensed',
              if (h.swing != null) 'warming and cooling by ${one(h.swing, 2)} °C (needs ${one(h.floor, 2)})',
              if (h.beadC != null && h.beadC! > 0) 'bead at ${one(h.beadC)} °C',
            ].join(', '),
            ble.breathActive ? null : 'Set the bead just inside the right nostril, and breathe through your nose'),
      if (h.onHead != null)
        HealthRow('Motion sensor', true, h.onHead! ? 'On your head' : 'Lying still, off your head'),
    ],
    HealthRow('Last switched on', up == null ? null : true,
        up == null ? 'Waiting for a reading' : '${up ~/ 3600} h ${up ~/ 60 % 60} min ago; start number ${h.starts ?? '--'}'),
  ];
}
