import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../config/flavor.dart';
import '../config/theme.dart';
import 'breath_art.dart';
import 'breathe_page.dart';
import 'heart_art.dart';

/// Heart Art: a slow picture, made a beat at a time.
class HeartScreen extends StatefulWidget {
  const HeartScreen({super.key});

  @override
  State<HeartScreen> createState() => _HeartScreenState();
}

class _HeartScreenState extends State<HeartScreen> with SingleTickerProviderStateMixin, BreathLed {
  final _a = HeartArt();

  @override
  void onBreath(double dt, bool? breathingIn) {}

  @override
  void onHeartbeat(double ms) {
    // (Rings and Weave wait for a breath to be sensed: it is half of them)
    if (_a.style.needsBreath && !sensed) return;
    _a.beat(ms, breathingIn: _a.style.needsBreath ? breath.breathingIn : null, at: breath.phase);
  }

  Future<void> _change(HeartStyle to) async {
    if (_a.beats > 20 && !await startNew(context)) return;
    if (mounted) {
      setState(() {
        _a.clear();
        _a.style = to;
      });
    }
  }

  Future<void> _complete() async {
    paused = true;
    const side = 1200.0;
    final rec = ui.PictureRecorder();
    HeartPainter(_a, paper: Look.paper, art: true).paint(Canvas(rec), const Size(side, side));
    final pic = rec.endRecording();
    final img = await pic.toImage(side.round(), side.round());
    pic.dispose();
    if (!mounted) return img.dispose();
    final kept = await completeDrawing(context, img, 'Heart ${_a.style.label}');
    img.dispose();
    if (!mounted) return;
    kept ? Navigator.of(context).pop() : setState(() => paused = false);
  }

  @override
  Widget build(BuildContext context) {
    final ink = pageInk;
    final waiting = !heartSensed
        ? 'Waiting for your heartbeat'
        : (_a.style.needsBreath && !sensed ? 'Waiting for your breath' : null);
    return BreathePage(
      title: 'Heart Art',
      child: PictureAndControls(
        picture: Padding(
          padding: const EdgeInsets.all(12),
          child: RepaintBoundary(
            child: CustomPaint(
              size: Size.infinite,
              painter: HeartPainter(_a, paper: Look.paper, glow: beatGlow, breath: sensed ? breath.phase : null),
            ),
          ),
        ),
        controls: [
          Wrap(alignment: WrapAlignment.center, spacing: 8, children: [
            for (final s in HeartStyle.values)
              ChoiceChip(
                label: Text(s.label),
                selected: _a.style == s,
                onSelected: (_) => _a.style == s ? null : _change(s),
                labelStyle: TextStyle(color: _a.style == s ? onAccent : ink),
                selectedColor: AppTheme.primary,
                backgroundColor: ink.withValues(alpha: 0.08),
                side: BorderSide.none,
                showCheckmark: false,
              ),
          ]),
          const SizedBox(height: 8),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: Text(_a.full ? 'It is finished' : waiting ?? _a.style.words,
                textAlign: TextAlign.center, style: TextStyle(color: ink, fontSize: 16)),
          ),
          const SizedBox(height: 4),
          Text(_a.beats == 0 ? 'This one is slow. Give it five minutes or so' : '${_a.beats} beats',
              style: TextStyle(color: ink.withValues(alpha: 0.65), fontSize: 13)),
          const SizedBox(height: 12),
          completeButton(_a.beats < 20 ? null : _complete),
          const SizedBox(height: 16),
        ],
      ),
    );
  }
}
