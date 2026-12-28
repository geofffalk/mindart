import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:provider/provider.dart';

import '../services/ble_service.dart';

/// Real-time breath chart: inhales up, exhales down, coloured by out-breath length. Greyed out, with a note, while the
/// headset has no breath signal (nose pad off or not breathing for a while). The heart has its own HeartMonitor.
class BreathGraph extends StatefulWidget {
  final double height;

  const BreathGraph({super.key, this.height = 200});

  @override
  State<BreathGraph> createState() => _BreathGraphState();
}

class _BreathGraphState extends State<BreathGraph> with SingleTickerProviderStateMixin {
  static const int windowSize = 200; // Points to display
  static const double yLimit = 1.2; // Y-axis range
  static const int frameMs = 100; // Update interval

  late Ticker _ticker;
  DateTime _lastUpdate = DateTime.now();
  List<FlSpot> _spots = [];
  List<int> _phases = [];
  List<int> _depths = [];
  bool _active = false;
  int _xCounter = 0;

  @override
  void initState() {
    super.initState();

    _ticker = createTicker((_) {
      final now = DateTime.now();
      if (now.difference(_lastUpdate).inMilliseconds < frameMs) return;
      _lastUpdate = now;
      _updateGraph();
    });
    _ticker.start();
  }

  void _updateGraph() {
    if (!mounted) return; // Prevent context access after unmount

    final bleService = context.read<BleService>();
    final flowValues = bleService.getFlowValues(windowSize);
    final phases = bleService.getPhaseValues(windowSize);
    final depths = bleService.getDepthValues(windowSize);

    final newSpots = <FlSpot>[];
    for (int i = 0; i < flowValues.length; i++) {
      final x = (_xCounter - (windowSize - 1 - i)).toDouble();
      final y = flowValues[i].clamp(-yLimit, yLimit);
      newSpots.add(FlSpot(x, y));
    }

    _xCounter++;

    if (mounted) {
      setState(() {
        _spots = newSpots;
        _phases = phases;
        _depths = depths;
        _active = bleService.breathActive;
      });
    }
  }

  Color _getColorForPhase(int phase, int depth) {
    // Breath: the headset's exhale-length colour (0 red, 1 white, 2 light blue, 3 purple, 4 deep blue)
    switch (depth) {
      case 0:
        return Colors.redAccent;
      case 1:
        return Colors.white;
      case 2:
        return Colors.cyan[600]!;
      case 3:
        return Colors.purple[300]!;
      case 4:
        return const Color(0xFF2962FF); // Deep Blue (Brighter)
      default:
        return Colors.cyan[600]!;
    }
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }

  LinearGradient _lineGradient() {
    if (!_active) return LinearGradient(colors: [Colors.grey[500]!, Colors.grey[500]!]);
    if (_phases.length > 1) {
      return LinearGradient(
        colors: List.generate(_phases.length, (i) => _getColorForPhase(_phases[i], _depths[i])),
        stops: List.generate(_phases.length, (index) => index / (_phases.length - 1)),
      );
    }
    return const LinearGradient(colors: [Colors.cyan, Colors.cyan]);
  }

  @override
  Widget build(BuildContext context) {
    final minX = (_xCounter - windowSize).toDouble();
    final maxX = _xCounter.toDouble();

    return RepaintBoundary(
      child: Container(
        height: widget.height,
        padding: const EdgeInsets.fromLTRB(8, 16, 16, 8),
        decoration: BoxDecoration(
          color: Colors.grey[800], // Restored mid-dark grey for best contrast
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Colors.grey[300]!, width: 1),
          boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.05), blurRadius: 10, offset: const Offset(0, 4))],
        ),
        child: Stack(
          children: [
            Positioned.fill(
              child: Opacity(
                opacity: _active ? 1.0 : 0.35,
                child: LineChart(
                  LineChartData(
                    lineTouchData: const LineTouchData(enabled: false),
                    minY: -yLimit,
                    maxY: yLimit,
                    minX: minX,
                    maxX: maxX,
                    clipData: const FlClipData.all(),
                    gridData: FlGridData(
                      show: true,
                      drawVerticalLine: false,
                      horizontalInterval: 0.5,
                      getDrawingHorizontalLine: (value) => FlLine(
                        color: Colors.grey[400]!, // Darker grid lines for visibility on grey[800]
                        strokeWidth: 0.5,
                        dashArray: [5, 5],
                      ),
                    ),
                    titlesData: FlTitlesData(
                      show: true,
                      topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                      rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                      bottomTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                      leftTitles: AxisTitles(
                        sideTitles: SideTitles(
                          showTitles: true,
                          reservedSize: 34,
                          interval: 0.5,
                          getTitlesWidget: (value, meta) {
                            TextStyle style = TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                              color: Colors.grey[400],
                            );
                            if (value == 1) {
                              return Text('IN', style: style.copyWith(color: Colors.green[800]));
                            }
                            if (value == -1) {
                              return Text('OUT', style: style.copyWith(color: Colors.blue[800]));
                            }
                            return const Text('');
                          },
                        ),
                      ),
                    ),
                    borderData: FlBorderData(show: false),
                    lineBarsData: [
                      LineChartBarData(
                        spots: _spots.isEmpty ? [const FlSpot(0, 0)] : _spots,
                        isCurved: true,
                        curveSmoothness: 0.3,
                        preventCurveOverShooting: true,
                        shadow: const Shadow(color: Colors.black26, offset: Offset(0, 2), blurRadius: 3),
                        gradient: _lineGradient(),
                        barWidth: 1.5,
                        isStrokeCapRound: true,
                        dotData: const FlDotData(show: false),
                        belowBarData: BarAreaData(
                          show: true,
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [Colors.cyan.withOpacity(0.05), Colors.blue.withOpacity(0.01)],
                          ),
                        ),
                      ),
                    ],
                  ),
                  duration: Duration.zero,
                ),
              ),
            ),
            Positioned(
              left: 30,
              top: 0,
              child: Text(
                'BREATH',
                style: TextStyle(
                  color: _active ? Colors.cyan[200] : Colors.grey[500],
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                  letterSpacing: 1.2,
                ),
              ),
            ),
            if (!_active)
              Positioned(
                left: 30,
                bottom: 0,
                child: Text('No breath signal', style: TextStyle(color: Colors.grey[400], fontSize: 12)),
              ),
          ],
        ),
      ),
    );
  }
}
