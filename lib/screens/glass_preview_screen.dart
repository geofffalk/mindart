import 'dart:ui' show FramePhase, FrameTiming;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../config/theme.dart';
import '../widgets/glass_figure.dart';
import '../widgets/space_backdrop.dart';
import '../config/region_colours.dart';
import '../services/settings_service.dart';

/// Temporary (InnerLands): the glass figure turning, with mist filling the
/// heart region, to judge the look before it goes into the meditations.
class GlassPreviewScreen extends StatefulWidget {
  const GlassPreviewScreen({super.key});

  @override
  State<GlassPreviewScreen> createState() => _GlassPreviewScreenState();
}

class _GlassPreviewScreenState extends State<GlassPreviewScreen> {
  bool _filled = false;

  /// Which figure: from Settings (Biological Form), switchable here.
  late String _who = SettingsService().getGender();

  // live readout: frames per second, and GPU time per frame
  String _perf = '';
  final _times = <FrameTiming>[];
  late final TimingsCallback _onTimings = (t) {
    _times.addAll(t);
    if (_times.length < 20 || !mounted) return;
    final span = _times.last.timestampInMicroseconds(FramePhase.rasterFinish) -
        _times.first.timestampInMicroseconds(FramePhase.buildStart);
    final fps = (_times.length - 1) / (span / 1e6);
    final raster = _times.map((f) => f.rasterDuration.inMicroseconds).reduce((a, b) => a + b) / _times.length / 1000;
    final build = _times.map((f) => f.buildDuration.inMicroseconds).reduce((a, b) => a + b) / _times.length / 1000;
    _times.clear();
    setState(() => _perf = '${fps.toStringAsFixed(0)} fps · GPU ${raster.toStringAsFixed(1)} ms · UI ${build.toStringAsFixed(1)} ms');
  };

  @override
  void initState() {
    super.initState();
    SchedulerBinding.instance.addTimingsCallback(_onTimings);
  }

  @override
  void dispose() {
    SchedulerBinding.instance.removeTimingsCallback(_onTimings);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // as in the meditations: the full scene, nebula and horizon
    return SpaceBackdrop(landscape: true, child: _page(context));
  }

  Widget _page(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.transparent,
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        iconTheme: IconThemeData(color: AppTheme.inkText),
        title: Text('Glass figure', style: TextStyle(color: AppTheme.inkText)),
      ),
      body: Container(
        decoration: BoxDecoration(image: AppTheme.paperTextureFor(context)),
        child: SafeArea(
          child: Column(
            children: [
              Expanded(
                child: Center(
                  child: GlassFigure(
                    key: ValueKey(_who),
                    folder: 'assets/innerlands/figures/$_who',
                    frames: 240,
                    region: 'heart',
                    mistA: RegionColours.of('heart').main,
                    mistB: RegionColours.of('heart').second,
                    fill: _filled ? 1 : 0,
                  ),
                ),
              ),
              SegmentedButton<String>(
                segments: const [
                  ButtonSegment(value: 'woman', label: Text('Woman')),
                  ButtonSegment(value: 'man', label: Text('Man')),
                ],
                selected: {_who},
                showSelectedIcon: false,
                onSelectionChanged: (v) => setState(() => _who = v.first),
              ),
              const SizedBox(height: 8),
              Text(_perf, style: TextStyle(color: AppTheme.inkTextSoft, fontSize: 12)),
              Padding(
                padding: const EdgeInsets.all(20),
                child: FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: AppTheme.accent,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 14),
                  ),
                  onPressed: () => setState(() => _filled = !_filled),
                  child: Text(_filled ? 'Clear the mist' : 'Fill the heart with mist'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
