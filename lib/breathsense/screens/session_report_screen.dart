import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/session_record.dart';
import '../services/assessment.dart';
import '../services/ble_service.dart';
import '../services/report_store.dart';
import '../theme.dart';
import '../widgets/metric_chart.dart';

/// A session's results (user, 15 Nov 2026): every heart and breath reading recorded in it, summarised, charted
/// minute by minute, with findings. For the current session it offers "Save report" (which starts a new session)
/// and "Back to monitoring"; for a saved report, deleting it.
class SessionReportScreen extends StatefulWidget {
  final SessionRecord record;
  final bool saved;
  const SessionReportScreen({super.key, required this.record, this.saved = false});

  @override
  State<SessionReportScreen> createState() => _SessionReportScreenState();
}

class _SessionReportScreenState extends State<SessionReportScreen> {
  Assessment? _ai;
  bool _asking = false;
  bool _saved = false;

  SessionRecord get r => widget.record;

  @override
  void initState() {
    super.initState();
    _saved = widget.saved;
  }

  Future<void> _save() async {
    final ble = context.read<BleService>();
    await ReportStore.save(r);
    ble.restartSession();
    if (!mounted) return;
    setState(() => _saved = true);
    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Report saved. A new session has started.')));
  }

  Future<void> _delete() async {
    final ok = await showDialog<bool>(
      useRootNavigator: false, context: context,
      builder: (c) => AlertDialog(
        title: const Text('Delete this report?'),
        content: const Text('It will be removed from your saved reports.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('Delete', style: TextStyle(color: AppColors.bad))),
        ],
      ),
    );
    if (ok != true) return;
    await ReportStore.delete(r);
    if (mounted) Navigator.pop(context, true);
  }

  Future<void> _assess() async {
    setState(() => _asking = true);
    final a = await AssessmentService.assess([r]);
    if (mounted) setState(() {
      _ai = a;
      _asking = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    String minLabel(double x) => '${x.round()} min';
    List<FlSpot> spots(double? Function(MinuteStat) f) =>
        [for (final m in r.minutes) if (f(m) != null) FlSpot(m.minute.toDouble(), f(m)!)];
    return Scaffold(
      appBar: AppBar(
        title: Text(_saved ? 'Report' : 'Session so far'),
        actions: [
          if (widget.saved) IconButton(icon: const Icon(Icons.delete_outline), onPressed: _delete),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text(_when(r.start), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
            const SizedBox(height: 4),
            Text('${_dur(r.duration)} · heart detected ${_dur(Duration(seconds: r.heartSeconds.round()))} · '
                'breath detected ${_dur(Duration(seconds: r.breathSeconds.round()))}',
                style: const TextStyle(color: AppColors.muted, fontSize: 13)),
            const SizedBox(height: 14),
            _tiles(),
            const SizedBox(height: 16),
            _section('Findings'),
            _textCard(AssessmentService.rules([r]), 'BreathSense (rules)'),
            const SizedBox(height: 10),
            if (_ai != null) _textCard(_ai!.text, _ai!.source, note: _ai!.note),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: _asking ? null : _assess,
                icon: _asking
                    ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.auto_awesome, size: 18),
                label: Text(_ai == null ? 'Ask the AI for an assessment' : 'Ask again'),
              ),
            ),
            const SizedBox(height: 8),
            _section('Minute by minute'),
            MetricChart(title: 'Heart rate', unit: 'bpm', points: spots((m) => m.bpm), color: const Color(0xFFFF8A80), xLabel: minLabel),
            const SizedBox(height: 10),
            MetricChart(title: 'HRV', unit: 'ms', points: spots((m) => m.hrv), color: const Color(0xFFCE93D8), xLabel: minLabel),
            const SizedBox(height: 10),
            MetricChart(title: 'Breathing rate', unit: '/min', points: spots((m) => m.breathRate), color: AppColors.accent, xLabel: minLabel),
            const SizedBox(height: 10),
            MetricChart(title: 'Stress', unit: 'of 100', points: spots((m) => m.stress), color: const Color(0xFFFFB74D), xLabel: minLabel),
            const SizedBox(height: 10),
            MetricChart(title: 'Heart & breath in step', unit: 'of 100', points: spots((m) => m.coherence), color: const Color(0xFF80CBC4), xLabel: minLabel),
            const SizedBox(height: 10),
            MetricChart(title: 'Blood oxygen (estimate)', unit: '%', points: spots((m) => m.spo2), color: const Color(0xFFEF9A9A), xLabel: minLabel, dots: true),
            const SizedBox(height: 20),
            if (!_saved) ...[
              ElevatedButton.icon(
                onPressed: _save,
                icon: const Icon(Icons.save_alt),
                label: const Text('Save report and start a new session'),
                style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.accent, foregroundColor: Colors.black, padding: const EdgeInsets.all(14)),
              ),
              const SizedBox(height: 8),
            ],
            OutlinedButton.icon(
              onPressed: () => Navigator.popUntil(context, (route) => route.isFirst),
              icon: const Icon(Icons.monitor_heart_outlined),
              label: const Text('Back to monitoring'),
              style: OutlinedButton.styleFrom(padding: const EdgeInsets.all(14)),
            ),
          ],
        ),
      ),
    );
  }

  Widget _tiles() {
    String n(double? v, {int dp = 0}) => v == null ? '--' : v.toStringAsFixed(dp);
    String range(Stat s) => s.known ? '${n(s.min)}–${n(s.max)}' : '';
    String pct(double share) => share < 0 ? '' : '${(share * 100).round()}%';
    final tiles = [
      _Tile('Heart rate', n(r.bpm.mean), 'bpm', range(r.bpm)),
      _Tile('HRV', n(r.hrv.mean), 'ms', range(r.hrv)),
      _Tile('Breathing', n(r.breathRate.mean, dp: 1), '/min', r.breathRate.known ? '${n(r.breathRate.min, dp: 1)}–${n(r.breathRate.max, dp: 1)}' : ''),
      _Tile('Stress', n(r.stress.mean), 'of 100', r.calmShare < 0 ? '' : 'calm ${pct(r.calmShare)} · tense ${pct(r.tenseShare)}'),
      _Tile('In step', pct(r.inStepShare).isEmpty ? '--' : pct(r.inStepShare), 'of the time', r.coherence.known ? 'average ${n(r.coherence.mean)}' : ''),
      _Tile('Blood oxygen', n(r.spo2.mean), '%', r.spo2.known ? 'lowest ${n(r.spo2.min)}% · estimate' : 'estimate'),
      _Tile('Warnings', '${r.holdWarnings + r.shallowWarnings}', '', '${r.holdWarnings} holds · ${r.shallowWarnings} shallow'),
      _Tile('Heartbeats', '${r.beats}', '', 'detected beats'),
    ];
    return GridView.count(
      crossAxisCount: 2,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      mainAxisSpacing: 10,
      crossAxisSpacing: 10,
      childAspectRatio: 1.9,
      children: tiles,
    );
  }

  Widget _section(String t) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Text(t, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
      );

  Widget _textCard(String text, String source, {String? note}) => Container(
        width: double.infinity,
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
            color: AppColors.card, borderRadius: BorderRadius.circular(14), border: Border.all(color: AppColors.border)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(text, style: const TextStyle(height: 1.4, fontSize: 14)),
          const SizedBox(height: 8),
          Text(source, style: const TextStyle(color: AppColors.faint, fontSize: 11)),
          if (note != null) Text(note, style: const TextStyle(color: AppColors.warn, fontSize: 11)),
        ]),
      );
}

class _Tile extends StatelessWidget {
  final String title, value, unit, sub;
  const _Tile(this.title, this.value, this.unit, this.sub);

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
            color: AppColors.card, borderRadius: BorderRadius.circular(14), border: Border.all(color: AppColors.border)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title.toUpperCase(),
              style: const TextStyle(color: AppColors.muted, fontSize: 10, fontWeight: FontWeight.w800, letterSpacing: 1.2)),
          const Spacer(),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
              Text(value, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800)),
              const SizedBox(width: 4),
              Text(unit, style: const TextStyle(color: AppColors.muted, fontSize: 11)),
            ]),
          ),
          if (sub.isNotEmpty)
            Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: AppColors.muted, fontSize: 11)),
        ]),
      );
}

String _dur(Duration d) => d.inMinutes >= 60 ? '${d.inHours} h ${d.inMinutes % 60} min' : '${d.inMinutes} min';

String _when(DateTime t) {
  const days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
  const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  String two(int v) => v.toString().padLeft(2, '0');
  return '${days[t.weekday - 1]} ${t.day} ${months[t.month - 1]} ${t.year}, ${two(t.hour)}:${two(t.minute)}';
}

String whenLabel(DateTime t) => _when(t);
String durLabel(Duration d) => _dur(d);
