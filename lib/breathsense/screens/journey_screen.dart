import 'dart:convert';

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../models/minute.dart';
import '../models/session_record.dart';
import '../services/assessment.dart';
import '../services/longitudinal.dart';
import '../services/record_db.dart';
import '../services/report_store.dart';
import '../theme.dart';
import 'day_screen.dart';
import 'reports_screen.dart';
import 'session_report_screen.dart';

/// The longitudinal record (THERAPY_PROPOSAL.md 5.1): calendar, trends, progress since diagnosis, marked periods, and
/// the weekly / monthly assessment.
class JourneyScreen extends StatelessWidget {
  const JourneyScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 4,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Your history'),
          actions: [
            PopupMenuButton<String>(
              icon: const Icon(Icons.auto_awesome),
              tooltip: 'Assessment',
              onSelected: (k) => Navigator.push(context, MaterialPageRoute(builder: (_) => AssessmentPage(kind: k))),
              itemBuilder: (_) => const [
                PopupMenuItem(value: 'week', child: Text('This week\'s assessment')),
                PopupMenuItem(value: 'month', child: Text('This month\'s assessment')),
              ],
            ),
          ],
          bottom: const TabBar(isScrollable: true, tabs: [
            Tab(text: 'Calendar'),
            Tab(text: 'Trends'),
            Tab(text: 'Progress'),
            Tab(text: 'Moments'),
          ]),
        ),
        body: const TabBarView(children: [_CalendarTab(), _TrendsTab(), _ProgressTab(), _PeriodsTab()]),
      ),
    );
  }
}

Color loadColor(double? load, {bool faded = false}) {
  if (load == null) return AppColors.cardHi;
  final c = load < 33
      ? Color.lerp(AppColors.good, AppColors.warn, load / 33)!
      : Color.lerp(AppColors.warn, AppColors.bad, ((load - 33) / 67).clamp(0, 1))!;
  return faded ? c.withValues(alpha: 0.3) : c;
}

// ================================================================ calendar

class _CalendarTab extends StatefulWidget {
  const _CalendarTab();
  @override
  State<_CalendarTab> createState() => _CalendarTabState();
}

class _CalendarTabState extends State<_CalendarTab> {
  DateTime _month = DateTime(DateTime.now().year, DateTime.now().month);
  Map<int, DaySummary> _days = {};
  bool _loading = true;
  int _undated = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final next = DateTime(_month.year, _month.month + 1);
    final out = <int, DaySummary>{};
    for (var d = _month; d.isBefore(next) && !d.isAfter(DateTime.now()); d = d.add(const Duration(days: 1))) {
      out[d.day] = await Longitudinal.day(d);
    }
    final undated = await RecordDb.undatedMinutes();
    if (!mounted) return;
    setState(() {
      _days = out;
      _undated = undated;
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final first = _month.weekday - 1;
    final daysIn = DateTime(_month.year, _month.month + 1, 0).day;
    const months = ['January', 'February', 'March', 'April', 'May', 'June', 'July', 'August', 'September', 'October',
      'November', 'December'];
    return ListView(padding: const EdgeInsets.all(12), children: [
      Row(children: [
        IconButton(
            icon: const Icon(Icons.chevron_left),
            onPressed: () {
              _month = DateTime(_month.year, _month.month - 1);
              _load();
            }),
        Expanded(
            child: Text('${months[_month.month - 1]} ${_month.year}',
                textAlign: TextAlign.center, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700))),
        IconButton(
            icon: const Icon(Icons.chevron_right),
            onPressed: DateTime(_month.year, _month.month + 1).isAfter(DateTime.now())
                ? null
                : () {
                    _month = DateTime(_month.year, _month.month + 1);
                    _load();
                  }),
      ]),
      Row(children: [
        for (final d in const ['M', 'T', 'W', 'T', 'F', 'S', 'S'])
          Expanded(child: Center(child: Text(d, style: const TextStyle(color: AppColors.muted)))),
      ]),
      const SizedBox(height: 4),
      if (_loading)
        const Padding(padding: EdgeInsets.all(40), child: Center(child: CircularProgressIndicator()))
      else
        GridView.count(
          crossAxisCount: 7,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          childAspectRatio: 0.8,
          children: [
            for (var i = 0; i < first; i++) const SizedBox(),
            for (var d = 1; d <= daysIn; d++) _DayCell(DateTime(_month.year, _month.month, d), _days[d]),
          ],
        ),
      const SizedBox(height: 12),
      const Text('Each day: morning, afternoon, evening, coloured by stress against your own scale (green calm, amber '
          'raised, red high). Faded: under an hour worn. Dot: a calm session.',
          style: TextStyle(color: AppColors.muted, fontSize: 12)),
      if (_undated > 0)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Text('$_undated minutes from times the phone never connected can\'t be placed on a day.',
              style: const TextStyle(color: AppColors.faint, fontSize: 12)),
        ),
    ]);
  }
}

class _DayCell extends StatelessWidget {
  final DateTime day;
  final DaySummary? s;
  const _DayCell(this.day, this.s);
  @override
  Widget build(BuildContext context) {
    final today = RecordDb.dayKey(day) == RecordDb.dayKey(DateTime.now());
    final calm = s?.parts.values.fold<int>(0, (a, p) => a + p.calmSessions) ?? 0;
    return InkWell(
      onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => DayScreen(day: day))),
      child: Container(
        margin: const EdgeInsets.all(2),
        padding: const EdgeInsets.all(3),
        decoration: BoxDecoration(
          color: AppColors.card,
          borderRadius: BorderRadius.circular(6),
          border: today ? Border.all(color: AppColors.accent) : null,
        ),
        child: Column(children: [
          Text('${day.day}', style: const TextStyle(fontSize: 11)),
          const SizedBox(height: 2),
          for (final p in DayPart.values)
            Expanded(
              child: Container(
                margin: const EdgeInsets.symmetric(vertical: 1),
                decoration: BoxDecoration(
                  color: s == null || s!.parts[p]!.wornMin == 0
                      ? AppColors.cardHi
                      : loadColor(s!.parts[p]!.stressLoad, faded: !s!.parts[p]!.enough),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
          SizedBox(
              height: 6,
              child: calm > 0
                  ? Container(width: 4, height: 4, decoration: const BoxDecoration(color: AppColors.accent, shape: BoxShape.circle))
                  : null),
        ]),
      ),
    );
  }
}

// ================================================================ trends

class _TrendsTab extends StatefulWidget {
  const _TrendsTab();
  @override
  State<_TrendsTab> createState() => _TrendsTabState();
}

class _TrendsTabState extends State<_TrendsTab> {
  String _key = 'stress';
  int _span = 14; // days; 0 = all
  List<DaySummary> _days = [];
  bool _loading = true;
  double? _baseline;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final now = DateTime.now();
    final first = await RecordDb.firstDay();
    var from = _span == 0 ? (first ?? now) : now.subtract(Duration(days: _span - 1));
    if (first != null && from.isBefore(first)) from = first;
    final days = await Longitudinal.days(PartTimes.dayOf(from), now.add(const Duration(days: 1)));
    double? base;
    if (first != null) {
      final diagDays = await Longitudinal.days(PartTimes.dayOf(first), PartTimes.dayOf(first).add(const Duration(days: 3)));
      base = Longitudinal.meanOf(diagDays, _key);
    }
    if (!mounted) return;
    setState(() {
      _days = days;
      _baseline = base;
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final values = _days.map((d) => Longitudinal.measure(d, _key)).toList();
    // 7-day rolling mean
    final spots = <FlSpot>[];
    for (var i = 0; i < values.length; i++) {
      final w = values.sublist((i - 6).clamp(0, i), i + 1).whereType<double>().toList();
      if (w.isNotEmpty && values[i] != null) spots.add(FlSpot(i.toDouble(), w.reduce((a, b) => a + b) / w.length));
    }
    return ListView(padding: const EdgeInsets.all(12), children: [
      DropdownButton<String>(
        value: _key,
        isExpanded: true,
        items: [for (final e in Longitudinal.measures.entries) DropdownMenuItem(value: e.key, child: Text(e.value))],
        onChanged: (v) {
          _key = v!;
          _load();
        },
      ),
      SegmentedButton<int>(
        segments: const [
          ButtonSegment(value: 14, label: Text('2 weeks')),
          ButtonSegment(value: 90, label: Text('3 months')),
          ButtonSegment(value: 0, label: Text('All')),
        ],
        selected: {_span},
        onSelectionChanged: (s) {
          _span = s.first;
          _load();
        },
      ),
      const SizedBox(height: 12),
      if (_loading)
        const Padding(padding: EdgeInsets.all(40), child: Center(child: CircularProgressIndicator()))
      else if (spots.isEmpty)
        const Padding(padding: EdgeInsets.all(30), child: Text('No days with enough wear yet.', textAlign: TextAlign.center))
      else ...[
        SizedBox(
          height: 200,
          child: LineChart(LineChartData(
            minX: 0,
            maxX: (values.length - 1).toDouble().clamp(1, double.infinity),
            gridData: const FlGridData(show: false),
            borderData: FlBorderData(show: false),
            titlesData: const FlTitlesData(
              topTitles: AxisTitles(sideTitles: SideTitles(showTitles: false)),
              rightTitles: AxisTitles(sideTitles: SideTitles(showTitles: false)),
              bottomTitles: AxisTitles(sideTitles: SideTitles(showTitles: false)),
            ),
            extraLinesData: ExtraLinesData(horizontalLines: [
              if (_baseline != null)
                HorizontalLine(
                    y: _baseline!,
                    color: AppColors.muted,
                    dashArray: [4, 4],
                    label: HorizontalLineLabel(show: true, labelResolver: (_) => 'baseline', style: const TextStyle(color: AppColors.muted, fontSize: 10))),
            ]),
            lineBarsData: [
              LineChartBarData(spots: spots, isCurved: true, color: AppColors.accent, barWidth: 2.5, dotData: const FlDotData(show: false)),
            ],
          )),
        ),
        const Text('7-day rolling mean. Dashed: your first three days.', style: TextStyle(color: AppColors.muted, fontSize: 12)),
        const SizedBox(height: 16),
        _Breakdowns(days: _days, keyName: _key),
      ],
    ]);
  }
}

class _Breakdowns extends StatefulWidget {
  final List<DaySummary> days;
  final String keyName;
  const _Breakdowns({required this.days, required this.keyName});
  @override
  State<_Breakdowns> createState() => _BreakdownsState();
}

class _BreakdownsState extends State<_Breakdowns> {
  @override
  Widget build(BuildContext context) {
    final rows = <(String, double?)>[];
    // By day part: stress load per part
    for (final p in DayPart.values) {
      final v = widget.days.map((d) => d.parts[p]!).where((x) => x.enough && x.stressLoad != null).map((x) => x.stressLoad!).toList();
      rows.add(('${p.label} stress', v.isEmpty ? null : v.reduce((a, b) => a + b) / v.length));
    }
    final wk = widget.days.where((d) => d.day.weekday <= 5).toList(), we = widget.days.where((d) => d.day.weekday > 5).toList();
    rows.add(('Weekdays', Longitudinal.meanOf(wk, widget.keyName)));
    rows.add(('Weekends', Longitudinal.meanOf(we, widget.keyName)));
    for (final s in const [(1, 'poor'), (2, 'ok'), (3, 'good')]) {
      rows.add(('After ${s.$2} sleep', Longitudinal.meanOf(widget.days.where((d) => d.tags?.sleep == s.$1).toList(), widget.keyName)));
    }
    rows.add(('Caffeine days', Longitudinal.meanOf(widget.days.where((d) => d.tags?.caffeine == true).toList(), widget.keyName)));
    rows.add(('Alcohol days', Longitudinal.meanOf(widget.days.where((d) => d.tags?.alcohol == true).toList(), widget.keyName)));
    rows.add(('Exercise days', Longitudinal.meanOf(widget.days.where((d) => d.tags?.exercise == true).toList(), widget.keyName)));
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: AppColors.card, borderRadius: BorderRadius.circular(12)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Breakdown (${Longitudinal.measures[widget.keyName]}; day parts show stress load)',
            style: const TextStyle(fontWeight: FontWeight.w600)),
        const SizedBox(height: 6),
        for (final r in rows.where((r) => r.$2 != null))
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 3),
            child: Row(children: [
              Expanded(child: Text(r.$1, style: const TextStyle(color: AppColors.muted))),
              Text(r.$2!.toStringAsFixed(1)),
            ]),
          ),
      ]),
    );
  }
}

// ================================================================ progress

class _ProgressTab extends StatefulWidget {
  const _ProgressTab();
  @override
  State<_ProgressTab> createState() => _ProgressTabState();
}

class _ProgressTabState extends State<_ProgressTab> {
  List<DaySummary>? _first, _last;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final first = await RecordDb.firstDay();
    if (first == null) {
      setState(() => _loading = false);
      return;
    }
    final all = await Longitudinal.days(PartTimes.dayOf(first), DateTime.now().add(const Duration(days: 1)));
    final enough = all.where((d) => d.parts.values.any((p) => p.enough)).toList();
    if (!mounted) return;
    setState(() {
      _loading = false;
      if (enough.length >= 7) {
        _first = enough.take(7).toList();
        _last = enough.skip(enough.length - 7).toList();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_first == null) {
      return const Padding(
        padding: EdgeInsets.all(24),
        child: Text('Progress shows after 7 days with at least an hour of wear. Keep wearing them; the calendar fills in meanwhile.',
            textAlign: TextAlign.center, style: TextStyle(color: AppColors.muted)),
      );
    }
    final items = <Widget>[];
    for (final e in Longitudinal.measures.entries) {
      final a = Longitudinal.meanOf(_first!, e.key), b = Longitudinal.meanOf(_last!, e.key);
      if (a == null || b == null) continue;
      final better = Longitudinal.lowerIsBetter.contains(e.key) ? b < a : b > a;
      final same = (b - a).abs() < 0.05 * (a.abs() + 1);
      items.add(ListTile(
        title: Text(e.value),
        subtitle: Text('${a.toStringAsFixed(1)} -> ${b.toStringAsFixed(1)}'),
        trailing: Icon(same ? Icons.remove : (better ? Icons.trending_up : Icons.trending_down),
            color: same ? AppColors.muted : (better ? AppColors.good : AppColors.warn)),
      ));
    }
    return ListView(children: [
      const Padding(
        padding: EdgeInsets.fromLTRB(16, 16, 16, 4),
        child: Text('Your first 7 days of wear against your latest 7. A personal trend, not a medical reading.',
            style: TextStyle(color: AppColors.muted)),
      ),
      ...items,
    ]);
  }
}

// ================================================================ periods (replaces the session reports)

class _PeriodsTab extends StatefulWidget {
  const _PeriodsTab();
  @override
  State<_PeriodsTab> createState() => _PeriodsTabState();
}

class _PeriodsTabState extends State<_PeriodsTab> {
  List<Period> _p = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final p = await RecordDb.periods();
    if (mounted) setState(() => _p = p);
  }

  Future<void> _open(Period p) async {
    SessionRecord? r;
    if (p.reportId != null) {
      final all = await ReportStore.all();
      r = all.where((x) => x.id == p.reportId).firstOrNull;
    }
    r ??= await periodRecord(p.start, p.end ?? DateTime.now());
    if (!mounted) return;
    if (r == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('No readings in that period')));
      return;
    }
    Navigator.push(context, MaterialPageRoute(builder: (_) => SessionReportScreen(record: r!)));
  }

  @override
  Widget build(BuildContext context) {
    if (_p.isEmpty) {
      return const Padding(
        padding: EdgeInsets.all(24),
        child: Text('Note a moment from the main screen (or on a day in the calendar) to see and compare it here. '
            'Pauses are saved here too.',
            textAlign: TextAlign.center, style: TextStyle(color: AppColors.muted)),
      );
    }
    return ListView(children: [
      ListTile(
        leading: const Icon(Icons.compare_arrows),
        title: const Text('Compare detailed reports'),
        subtitle: const Text('Periods marked live keep a second-by-second report'),
        onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ReportsScreen())),
      ),
      const Divider(),
      for (final p in _p)
        ListTile(
          leading: Icon(p.name == 'Paused' ? Icons.pause_circle_outline : Icons.flag_outlined),
          title: Text(p.name),
          subtitle: Text('${_fmt(p.start)} - ${p.end == null ? 'now' : _fmt(p.end!)}'),
          onTap: () => _open(p),
          trailing: PopupMenuButton<String>(
            onSelected: (v) async {
              if (v == 'rename') {
                final c = TextEditingController(text: p.name);
                final n = await showDialog<String>(
                    useRootNavigator: false, context: context,
                    builder: (d) => AlertDialog(
                          title: const Text('Rename'),
                          content: TextField(controller: c, autofocus: true),
                          actions: [TextButton(onPressed: () => Navigator.pop(d, c.text), child: const Text('Save'))],
                        ));
                if (n != null && n.trim().isNotEmpty) await RecordDb.renamePeriod(p.id, n.trim());
              } else {
                await RecordDb.deletePeriod(p.id);
              }
              _load();
            },
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'rename', child: Text('Rename')),
              PopupMenuItem(value: 'delete', child: Text('Delete')),
            ],
          ),
        ),
    ]);
  }
}

String _fmt(DateTime t) =>
    '${t.day}/${t.month} ${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

/// A period's report from the minute log (one sample a minute)
Future<SessionRecord?> periodRecord(DateTime from, DateTime to) async {
  final rows = await RecordDb.minutes(from, to);
  if (rows.isEmpty) return null;
  final t0 = rows.first.unix;
  final samples = [
    for (final m in rows)
      Sample((m.unix - t0).toDouble(), m.hr, m.rmssd, m.breathRate ?? 0, m.stressOrNull ?? 0, m.coherenceOrNull ?? -1,
          m.spo2 > 0 ? m.spo2 : -1, m.has(MinuteRow.heart), m.has(MinuteRow.nose)),
  ];
  return SessionRecord.build(
    start: rows.first.time!,
    end: rows.last.time!.add(const Duration(minutes: 1)),
    samples: samples,
    beats: rows.fold(0, (a, m) => a + m.hr),
    holdWarnings: rows.fold(0, (a, m) => a + m.holds),
    shallowWarnings: 0,
  );
}

// ================================================================ assessment

class AssessmentPage extends StatefulWidget {
  final String kind; // week, month
  const AssessmentPage({super.key, required this.kind});
  @override
  State<AssessmentPage> createState() => _AssessmentPageState();
}

class _AssessmentPageState extends State<AssessmentPage> {
  Assessment? _a;
  Map<String, Object?>? _data;

  @override
  void initState() {
    super.initState();
    _run();
  }

  Future<void> _run() async {
    final now = DateTime.now();
    final days = widget.kind == 'week' ? 7 : 30;
    final from = PartTimes.dayOf(now.subtract(Duration(days: days - 1)));
    final list = await Longitudinal.days(from, now.add(const Duration(days: 1)));
    final first = await RecordDb.firstDay();
    Map<String, Object?>? baseline;
    if (first != null) {
      final diag = await Longitudinal.days(PartTimes.dayOf(first), PartTimes.dayOf(first).add(const Duration(days: 3)));
      baseline = {
        for (final k in Longitudinal.measures.keys)
          if (Longitudinal.meanOf(diag, k) != null) k: (Longitudinal.meanOf(diag, k)! * 10).round() / 10,
      };
    }
    final data = <String, Object?>{
      'period': widget.kind,
      if (baseline != null) 'baseline': baseline,
      'days': [for (final d in list) if (d.wornMin > 0) d.toAi()],
    };
    final a = await AssessmentService.assessJourney(widget.kind, data);
    await RecordDb.put('assessment_${widget.kind}_${RecordDb.dayKey(now)}', a.text);
    if (!mounted) return;
    setState(() {
      _data = data;
      _a = a;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.kind == 'week' ? 'This week' : 'This month')),
      body: _a == null
          ? const Center(child: CircularProgressIndicator())
          : ListView(padding: const EdgeInsets.all(16), children: [
              Text(_a!.text, style: const TextStyle(height: 1.45)),
              const SizedBox(height: 10),
              Text(_a!.source, style: const TextStyle(color: AppColors.muted, fontSize: 12)),
              if (_a!.note != null) Text(_a!.note!, style: const TextStyle(color: AppColors.warn, fontSize: 12)),
              const SizedBox(height: 16),
              ExpansionTile(
                title: const Text('The numbers it was given'),
                children: [
                  SelectableText(const JsonEncoder.withIndent('  ').convert(_data),
                      style: const TextStyle(fontFamily: 'monospace', fontSize: 11)),
                ],
              ),
            ]),
    );
  }
}
