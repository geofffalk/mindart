import 'package:flutter/material.dart';

import '../models/session_record.dart';
import '../services/report_store.dart';
import '../theme.dart';
import 'compare_screen.dart';
import 'session_report_screen.dart';

/// Saved reports, newest first, and the comparison over a period: the last 7 or 30 days, or a date range
/// (user, 15 Nov 2026).
class ReportsScreen extends StatefulWidget {
  const ReportsScreen({super.key});

  @override
  State<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends State<ReportsScreen> {
  List<SessionRecord>? _reports;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final r = await ReportStore.all();
    if (mounted) setState(() => _reports = r);
  }

  void _compare(DateTime from, DateTime to, String label) {
    final inRange = (_reports ?? [])
        .where((r) => !r.start.isBefore(from) && r.start.isBefore(to))
        .toList()
      ..sort((a, b) => a.start.compareTo(b.start));
    if (inRange.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('No saved reports in $label.')));
      return;
    }
    Navigator.push(context, MaterialPageRoute(builder: (_) => CompareScreen(reports: inRange, period: label)));
  }

  Future<void> _pickRange() async {
    final now = DateTime.now();
    final range = await showDateRangePicker(
      context: context,
      firstDate: DateTime(now.year - 3),
      lastDate: now,
      initialDateRange: DateTimeRange(start: now.subtract(const Duration(days: 14)), end: now),
    );
    if (range == null) return;
    final to = DateTime(range.end.year, range.end.month, range.end.day).add(const Duration(days: 1));
    _compare(range.start, to, '${range.start.day}/${range.start.month} – ${range.end.day}/${range.end.month}/${range.end.year}');
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final reports = _reports;
    return Scaffold(
      appBar: AppBar(title: const Text('Saved reports')),
      body: SafeArea(
        child: reports == null
            ? const Center(child: CircularProgressIndicator())
            : ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  const Text('Compare', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 8),
                  Wrap(spacing: 8, runSpacing: 8, children: [
                    _chip('Last 7 days', () => _compare(now.subtract(const Duration(days: 7)), now.add(const Duration(minutes: 1)), 'the last 7 days')),
                    _chip('Last 30 days', () => _compare(now.subtract(const Duration(days: 30)), now.add(const Duration(minutes: 1)), 'the last 30 days')),
                    _chip('Date range…', _pickRange),
                  ]),
                  const SizedBox(height: 20),
                  Text('${reports.length} saved', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 8),
                  if (reports.isEmpty)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 24),
                      child: Text('No reports yet. On the main screen, tap Report, then save it.',
                          style: TextStyle(color: AppColors.muted)),
                    ),
                  for (final r in reports) _row(r),
                ],
              ),
      ),
    );
  }

  Widget _chip(String label, VoidCallback onTap) => ActionChip(
        label: Text(label),
        onPressed: onTap,
        backgroundColor: AppColors.cardHi,
        side: const BorderSide(color: AppColors.border),
      );

  Widget _row(SessionRecord r) {
    String n(double? v, {int dp = 0}) => v == null ? '--' : v.toStringAsFixed(dp);
    return Card(
      color: AppColors.card,
      margin: const EdgeInsets.only(bottom: 8),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: const BorderSide(color: AppColors.border)),
      child: ListTile(
        title: Text(whenLabel(r.start), style: const TextStyle(fontWeight: FontWeight.w600)),
        subtitle: Text('${durLabel(r.duration)} · ${n(r.bpm.mean)} bpm · ${n(r.breathRate.mean, dp: 1)} breaths/min · '
            'stress ${n(r.stress.mean)}', style: const TextStyle(color: AppColors.muted, fontSize: 12)),
        trailing: const Icon(Icons.chevron_right, color: AppColors.muted),
        onTap: () async {
          final deleted = await Navigator.push<bool>(
              context, MaterialPageRoute(builder: (_) => SessionReportScreen(record: r, saved: true)));
          if (deleted == true) _load();
        },
      ),
    );
  }
}
