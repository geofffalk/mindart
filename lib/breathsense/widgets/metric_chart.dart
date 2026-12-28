import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../theme.dart';

/// A small dark line chart of one measure (minutes of a session, or reports over days), with its title and unit.
/// xLabel turns an x value into an axis label.
class MetricChart extends StatelessWidget {
  final String title;
  final String unit;
  final List<FlSpot> points;
  final Color color;
  final String Function(double x) xLabel;
  final bool dots;

  const MetricChart({
    super.key,
    required this.title,
    required this.unit,
    required this.points,
    required this.color,
    required this.xLabel,
    this.dots = false,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 14, 6),
      decoration: BoxDecoration(
        color: AppColors.card,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Text(title.toUpperCase(),
                style: const TextStyle(color: AppColors.muted, fontSize: 11, fontWeight: FontWeight.w800, letterSpacing: 1.3)),
            const Spacer(),
            Text(unit, style: const TextStyle(color: AppColors.muted, fontSize: 11)),
          ]),
          const SizedBox(height: 6),
          SizedBox(
            height: 110,
            child: points.isEmpty
                ? const Center(child: Text('Not detected', style: TextStyle(color: AppColors.faint, fontSize: 12)))
                : LineChart(_data()),
          ),
        ],
      ),
    );
  }

  LineChartData _data() {
    final ys = points.map((p) => p.y);
    var lo = ys.reduce((a, b) => a < b ? a : b), hi = ys.reduce((a, b) => a > b ? a : b);
    final pad = ((hi - lo) * 0.15).clamp(1.0, double.infinity);
    lo -= pad;
    hi += pad;
    final minX = points.first.x, maxX = points.length > 1 ? points.last.x : points.first.x + 1;
    return LineChartData(
      minY: lo,
      maxY: hi,
      minX: minX,
      maxX: maxX,
      lineTouchData: LineTouchData(
        touchTooltipData: LineTouchTooltipData(
          getTooltipColor: (_) => AppColors.cardHi,
          getTooltipItems: (spots) => spots
              .map((s) => LineTooltipItem('${xLabel(s.x)}\n${s.y.toStringAsFixed(s.y >= 20 ? 0 : 1)} $unit',
                  const TextStyle(color: AppColors.text, fontSize: 11)))
              .toList(),
        ),
      ),
      gridData: FlGridData(
        drawVerticalLine: false,
        getDrawingHorizontalLine: (_) => FlLine(color: AppColors.border, strokeWidth: 0.6, dashArray: [4, 4]),
      ),
      borderData: FlBorderData(show: false),
      titlesData: FlTitlesData(
        topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
        rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
        leftTitles: AxisTitles(
          sideTitles: SideTitles(
            showTitles: true,
            reservedSize: 32,
            getTitlesWidget: (v, meta) => (v == meta.min || v == meta.max)
                ? const SizedBox.shrink()
                : Text(v.toStringAsFixed(v.abs() >= 20 ? 0 : 1),
                    style: const TextStyle(color: AppColors.faint, fontSize: 9)),
          ),
        ),
        bottomTitles: AxisTitles(
          sideTitles: SideTitles(
            showTitles: true,
            reservedSize: 18,
            interval: ((maxX - minX) / 3).clamp(1, double.infinity),
            getTitlesWidget: (v, meta) => (v == meta.max && v != minX)
                ? const SizedBox.shrink()
                : Text(xLabel(v), style: const TextStyle(color: AppColors.faint, fontSize: 9)),
          ),
        ),
      ),
      lineBarsData: [
        LineChartBarData(
          spots: points,
          isCurved: points.length > 2,
          preventCurveOverShooting: true,
          color: color,
          barWidth: 2,
          dotData: FlDotData(show: dots || points.length < 3),
          belowBarData: BarAreaData(show: true, color: color.withValues(alpha: 0.08)),
        ),
      ],
    );
  }
}
