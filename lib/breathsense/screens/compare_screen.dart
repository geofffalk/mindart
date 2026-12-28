import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../models/session_record.dart';
import '../services/assessment.dart';
import '../theme.dart';
import '../widgets/metric_chart.dart';

/// Saved reports over a period compared (user, 15 Nov 2026): each measure's session averages across the period, and
/// an assessment, Gemini's when a key is set and it answers, the app's own rules otherwise.
class CompareScreen extends StatefulWidget {
  final List<SessionRecord> reports; // Oldest first
  final String period;
  const CompareScreen({super.key, required this.reports, required this.period});

  @override
  State<CompareScreen> createState() => _CompareScreenState();
}

class _CompareScreenState extends State<CompareScreen> {
  Assessment? _a;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _assess();
  }

  Future<void> _assess() async {
    setState(() => _busy = true);
    final a = await AssessmentService.assess(widget.reports);
    if (mounted) setState(() {
      _a = a;
      _busy = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final rs = widget.reports;
    final t0 = rs.first.start;
    double x(SessionRecord r) => r.start.difference(t0).inMinutes / 1440.0; // Days since the first report
    String dayLabel(double v) {
      final d = t0.add(Duration(minutes: (v * 1440).round()));
      return '${d.day}/${d.month}';
    }
    List<FlSpot> pts(Stat Function(SessionRecord) f) => [for (final r in rs) if (f(r).mean != null) FlSpot(x(r), f(r).mean!)];
    List<FlSpot> holds() => [
          for (final r in rs)
            if (r.duration.inSeconds > 60) FlSpot(x(r), r.holdWarnings / (r.duration.inSeconds / 3600))
        ];
    final total = rs.fold(Duration.zero, (d, r) => d + r.duration);
    return Scaffold(
      appBar: AppBar(title: const Text('Compare')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text('${rs.length} report${rs.length == 1 ? '' : 's'} in ${widget.period}',
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
            Text('${total.inHours} h ${total.inMinutes % 60} min recorded', style: const TextStyle(color: AppColors.muted)),
            const SizedBox(height: 14),
            const Text('Assessment', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                  color: AppColors.card, borderRadius: BorderRadius.circular(14), border: Border.all(color: AppColors.border)),
              child: _busy || _a == null
                  ? const Row(children: [
                      SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)),
                      SizedBox(width: 12),
                      Text('Assessing…', style: TextStyle(color: AppColors.muted)),
                    ])
                  : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(_a!.text, style: const TextStyle(height: 1.4, fontSize: 14)),
                      const SizedBox(height: 8),
                      Text(_a!.source, style: const TextStyle(color: AppColors.faint, fontSize: 11)),
                      if (_a!.note != null) Text(_a!.note!, style: const TextStyle(color: AppColors.warn, fontSize: 11)),
                    ]),
            ),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                  onPressed: _busy ? null : _assess, icon: const Icon(Icons.refresh, size: 18), label: const Text('Assess again')),
            ),
            const SizedBox(height: 4),
            const Text('Session averages', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            MetricChart(title: 'Heart rate', unit: 'bpm', points: pts((r) => r.bpm), color: const Color(0xFFFF8A80), xLabel: dayLabel, dots: true),
            const SizedBox(height: 10),
            MetricChart(title: 'HRV', unit: 'ms', points: pts((r) => r.hrv), color: const Color(0xFFCE93D8), xLabel: dayLabel, dots: true),
            const SizedBox(height: 10),
            MetricChart(title: 'Breathing rate', unit: '/min', points: pts((r) => r.breathRate), color: AppColors.accent, xLabel: dayLabel, dots: true),
            const SizedBox(height: 10),
            MetricChart(title: 'Stress', unit: 'of 100', points: pts((r) => r.stress), color: const Color(0xFFFFB74D), xLabel: dayLabel, dots: true),
            const SizedBox(height: 10),
            MetricChart(title: 'Heart & breath in step', unit: 'of 100', points: pts((r) => r.coherence), color: const Color(0xFF80CBC4), xLabel: dayLabel, dots: true),
            const SizedBox(height: 10),
            MetricChart(title: 'Blood oxygen (estimate)', unit: '%', points: pts((r) => r.spo2), color: const Color(0xFFEF9A9A), xLabel: dayLabel, dots: true),
            const SizedBox(height: 10),
            MetricChart(title: 'Breath-hold warnings', unit: 'per hour', points: holds(), color: AppColors.warn, xLabel: dayLabel, dots: true),
          ],
        ),
      ),
    );
  }
}
