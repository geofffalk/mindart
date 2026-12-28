import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../models/minute.dart';
import '../services/longitudinal.dart';
import '../services/record_db.dart';
import '../theme.dart';
import '../widgets/therapy_controls.dart';
import 'journey_screen.dart';

/// One day (THERAPY_PROPOSAL.md 5.1): stress minute by minute with episodes, calm sessions and pacer prompts marked,
/// active and talking stretches greyed; the three parts' numbers; tags and check-ins; marking a stretch afterwards.
class DayScreen extends StatefulWidget {
  final DateTime day;
  const DayScreen({super.key, required this.day});
  @override
  State<DayScreen> createState() => _DayScreenState();
}

class _DayScreenState extends State<DayScreen> {
  DaySummary? _s;
  List<MinuteRow> _rows = [];
  List<Map<String, Object?>> _checkins = [];
  StressScale _scale = StressScale.fallback;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final from = PartTimes.startOf(widget.day), to = PartTimes.endOf(widget.day);
    final s = await Longitudinal.day(widget.day);
    final rows = await RecordDb.minutes(from, to);
    final c = await RecordDb.checkins(from, to);
    final sc = await Longitudinal.scale();
    if (!mounted) return;
    setState(() {
      _s = s;
      _rows = rows;
      _checkins = c;
      _scale = sc;
    });
  }

  @override
  Widget build(BuildContext context) {
    const wd = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday'];
    final d = widget.day;
    return Scaffold(
      appBar: AppBar(title: Text('${wd[d.weekday - 1]} ${d.day}/${d.month}')),
      body: _s == null
          ? const Center(child: CircularProgressIndicator())
          : ListView(padding: const EdgeInsets.all(14), children: [
              _chart(),
              const SizedBox(height: 4),
              const Text('Stress through the day on your own scale. Amber bands: stress episodes; blue: calm sessions; '
                  'grey: walking or talking (not judged).',
                  style: TextStyle(color: AppColors.muted, fontSize: 12)),
              if (_s!.still != null) ...[
                const SizedBox(height: 12),
                Text('Morning still check: HRV ${(_s!.still!['rmssd'] as num).round()} ms, heart ${(_s!.still!['hr'] as num).round()} bpm'),
              ],
              const SizedBox(height: 12),
              for (final p in DayPart.values) _PartCard(_s!.parts[p]!),
              const SizedBox(height: 12),
              if (_checkins.isNotEmpty)
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(color: AppColors.card, borderRadius: BorderRadius.circular(12)),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    const Text('Check-ins', style: TextStyle(fontWeight: FontWeight.w600)),
                    for (final c in _checkins)
                      Text('${_hm(DateTime.fromMillisecondsSinceEpoch((c['episode_unix'] as int) * 1000))}: ${c['answer']}',
                          style: const TextStyle(color: AppColors.muted)),
                  ]),
                ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(color: AppColors.card, borderRadius: BorderRadius.circular(12)),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Text('Tags (optional)', style: TextStyle(fontWeight: FontWeight.w600)),
                  const SizedBox(height: 6),
                  TagsEditor(day: widget.day),
                ]),
              ),
              const SizedBox(height: 12),
              OutlinedButton.icon(onPressed: _markStretch, icon: const Icon(Icons.flag_outlined), label: const Text('Note a moment in this day')),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: _notMe,
                icon: const Icon(Icons.person_off_outlined),
                label: const Text('Not me: someone else wore them'),
              ),
            ]),
    );
  }

  Widget _chart() {
    if (_rows.isEmpty) {
      return Container(
        height: 160,
        alignment: Alignment.center,
        decoration: BoxDecoration(color: AppColors.card, borderRadius: BorderRadius.circular(12)),
        child: const Text('Not worn this day', style: TextStyle(color: AppColors.muted)),
      );
    }
    final start = PartTimes.startOf(widget.day).millisecondsSinceEpoch ~/ 1000;
    double x(MinuteRow m) => (m.unix - start) / 3600.0;
    final spots = <FlSpot>[];
    MinuteRow? prev;
    for (final m in _rows) {
      if (prev != null && m.unix - prev.unix > 300) spots.add(FlSpot.nullSpot);
      if (m.stressOrNull != null) spots.add(FlSpot(x(m), _scale.load(m.stress.toDouble())));
      prev = m;
    }
    final bands = <VerticalRangeAnnotation>[];
    void band(bool Function(MinuteRow) f, Color c) {
      double? from;
      double last = 0;
      for (final m in _rows) {
        if (f(m)) {
          from ??= x(m);
          last = x(m) + 1 / 60;
        } else if (from != null) {
          bands.add(VerticalRangeAnnotation(x1: from, x2: last, color: c));
          from = null;
        }
      }
      if (from != null) bands.add(VerticalRangeAnnotation(x1: from, x2: last, color: c));
    }

    band((m) => m.has(MinuteRow.walking) || m.has(MinuteRow.talking), AppColors.faint.withValues(alpha: 0.25));
    band((m) => m.has(MinuteRow.episode), AppColors.warn.withValues(alpha: 0.25));
    band((m) => m.has(MinuteRow.calm), AppColors.info.withValues(alpha: 0.3));
    return Container(
      height: 180,
      padding: const EdgeInsets.fromLTRB(4, 12, 12, 4),
      decoration: BoxDecoration(color: AppColors.card, borderRadius: BorderRadius.circular(12)),
      child: LineChart(LineChartData(
        minX: 0,
        maxX: 24,
        minY: 0,
        maxY: 100,
        gridData: const FlGridData(show: false),
        borderData: FlBorderData(show: false),
        rangeAnnotations: RangeAnnotations(verticalRangeAnnotations: bands),
        titlesData: FlTitlesData(
          topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
          rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
          leftTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
          bottomTitles: AxisTitles(
            sideTitles: SideTitles(
              showTitles: true,
              interval: 4,
              getTitlesWidget: (v, _) => Text('${(v.toInt() + PartTimes.dayStartHour) % 24}:00',
                  style: const TextStyle(color: AppColors.muted, fontSize: 10)),
            ),
          ),
        ),
        lineBarsData: [
          LineChartBarData(spots: spots, color: AppColors.accent, barWidth: 1.5, dotData: const FlDotData(show: false)),
        ],
      )),
    );
  }

  /// Remove a stretch from this person's record (the glasses were worn by someone else without switching)
  Future<void> _notMe() async {
    final a = await showTimePicker(useRootNavigator: false, context: context, initialTime: const TimeOfDay(hour: 9, minute: 0), helpText: 'From');
    if (a == null || !mounted) return;
    final b = await showTimePicker(useRootNavigator: false, context: context, initialTime: TimeOfDay(hour: (a.hour + 1) % 24, minute: a.minute), helpText: 'To');
    if (b == null || !mounted) return;
    DateTime at(TimeOfDay t) {
      final base = DateTime(widget.day.year, widget.day.month, widget.day.day, t.hour, t.minute);
      return t.hour < PartTimes.dayStartHour ? base.add(const Duration(days: 1)) : base;
    }

    var from = at(a), to = at(b);
    if (to.isBefore(from)) to = to.add(const Duration(days: 1));
    final n = await RecordDb.deleteMinutes(from, to);
    Longitudinal.invalidate();
    await _load();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('Removed $n minutes from your record. (They aren\'t moved to the other person.)')));
  }

  Future<void> _markStretch() async {
    final a = await showTimePicker(useRootNavigator: false, context: context, initialTime: const TimeOfDay(hour: 9, minute: 0), helpText: 'From');
    if (a == null || !mounted) return;
    final b = await showTimePicker(useRootNavigator: false, context: context, initialTime: TimeOfDay(hour: (a.hour + 1) % 24, minute: a.minute), helpText: 'To');
    if (b == null || !mounted) return;
    DateTime at(TimeOfDay t) {
      final base = DateTime(widget.day.year, widget.day.month, widget.day.day, t.hour, t.minute);
      return t.hour < PartTimes.dayStartHour ? base.add(const Duration(days: 1)) : base;
    }

    final c = TextEditingController();
    final name = await showDialog<String>(
      useRootNavigator: false, context: context,
      builder: (d) => AlertDialog(
        title: const Text('Name it'),
        content: TextField(controller: c, autofocus: true, decoration: const InputDecoration(hintText: 'e.g. meeting')),
        actions: [TextButton(onPressed: () => Navigator.pop(d, c.text), child: const Text('Save'))],
      ),
    );
    if (name == null) return;
    var from = at(a), to = at(b);
    if (to.isBefore(from)) to = to.add(const Duration(days: 1));
    await RecordDb.addPeriod(name.trim().isEmpty ? 'Period' : name.trim(), from, to);
    final r = await periodRecord(from, to);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(r == null ? 'Saved (no readings in that stretch)' : 'Saved: see it under Journey > Periods')));
  }
}

String _hm(DateTime t) => '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

class _PartCard extends StatelessWidget {
  final PartSummary p;
  const _PartCard(this.p);
  @override
  Widget build(BuildContext context) {
    String n(double? v, [int f = 0]) => v == null ? '--' : v.toStringAsFixed(f);
    final items = <(String, String)>[
      ('Worn', '${p.wornMin} min'),
      ('Stress load', n(p.stressLoad)),
      ('Calm / raised / high', '${p.calmMin} / ${p.raisedMin} / ${p.highMin} min'),
      ('Episodes', p.episodes == 0 ? 'none' : '${p.episodes} (${p.episodeMin} min, longest ${p.longestEpisodeMin})'),
      if (p.recoveryMin != null) ('Recovery', '${n(p.recoveryMin)} min'),
      ('Heart (still)', '${n(p.hrStill)} bpm'),
      ('HRV (calm)', '${n(p.rmssdCalm)} ms'),
      ('Calm breathing', '${n(p.calmBreathRate, 1)} /min'),
      if (p.slowShare != null) ('Under 10 /min', '${(p.slowShare! * 100).round()}%'),
      ('Holds / sighs per hour', '${n(p.holdsPerHour, 1)} / ${n(p.sighsPerHour, 1)}'),
      ('Pacer', '${p.prompts} prompts, ${p.promptsFollowed} followed'),
      ('Calm sessions', '${p.calmSessions} (${p.calmWorked} worked)'),
      ('Walking / talking', '${p.activeMin} / ${p.talkingMin} min'),
    ];
    return Opacity(
      opacity: p.enough || p.wornMin == 0 ? 1 : 0.55,
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: AppColors.card, borderRadius: BorderRadius.circular(12)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Container(width: 10, height: 10, decoration: BoxDecoration(color: loadColor(p.stressLoad), shape: BoxShape.circle)),
            const SizedBox(width: 8),
            Text(p.part.label, style: const TextStyle(fontWeight: FontWeight.w700)),
            if (!p.enough && p.wornMin > 0)
              const Text('  not enough wear', style: TextStyle(color: AppColors.muted, fontSize: 12)),
          ]),
          if (p.wornMin == 0)
            const Text('Not worn', style: TextStyle(color: AppColors.muted))
          else
            for (final i in items)
              Padding(
                padding: const EdgeInsets.only(top: 3),
                child: Row(children: [
                  Expanded(child: Text(i.$1, style: const TextStyle(color: AppColors.muted, fontSize: 13))),
                  Text(i.$2, style: const TextStyle(fontSize: 13)),
                ]),
              ),
        ]),
      ),
    );
  }
}
