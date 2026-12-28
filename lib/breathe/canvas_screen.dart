import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import '../config/flavor.dart';
import '../config/theme.dart';
import 'breath_art.dart';
import 'breathe_page.dart';
import 'canvas_art.dart';

/// Breath Canvas: a picture made only by breathing, one mark a breath. No
/// score: every breath belongs in it.
class CanvasScreen extends StatefulWidget {
  const CanvasScreen({super.key});

  @override
  State<CanvasScreen> createState() => _CanvasScreenState();
}

class _CanvasScreenState extends State<CanvasScreen> with SingleTickerProviderStateMixin, BreathLed {
  final _c = BreathCanvas();
  double _time = 0;

  @override
  void onBreath(double dt, bool? breathingIn) {
    _time += dt;
    if (_c.tick(dt, breathingIn, pace: breath.pace)) HapticFeedback.selectionClick();
  }

  /// Another style or shape: a picture under way isn't thrown out unasked.
  Future<void> _change(VoidCallback to) async {
    if (_c.marks.length > 2) {
      paused = true;
      final sure = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          backgroundColor: AppTheme.surface,
          title: Text('Start a new picture?', style: TextStyle(color: AppTheme.inkText)),
          content: Text('This one has not been kept.', style: TextStyle(color: AppTheme.inkTextSoft)),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: Text('Stay', style: TextStyle(color: AppTheme.inkText))),
            TextButton(onPressed: () => Navigator.pop(c, true), child: Text('Start new', style: TextStyle(color: AppTheme.primary))),
          ],
        ),
      );
      paused = false;
      if (sure != true || !mounted) return;
    }
    setState(() {
      _c.clear();
      to();
    });
  }

  Future<void> _complete() async {
    paused = true;
    const side = 1200.0;
    final rec = ui.PictureRecorder();
    CanvasPainter(_c, paper: Look.paper, art: true).paint(Canvas(rec), const Size(side, side));
    final pic = rec.endRecording();
    final img = await pic.toImage(side.round(), side.round());
    pic.dispose();
    if (!mounted) return img.dispose();
    final kept = await completeDrawing(context, img, 'Breath ${_c.style.label}');
    img.dispose();
    if (!mounted) return;
    kept ? Navigator.of(context).pop() : setState(() => paused = false);
  }

  @override
  Widget build(BuildContext context) {
    final ink = pageInk;
    Widget chip(String label, bool on, VoidCallback tap) => Padding(
          padding: const EdgeInsets.only(right: 8),
          child: ChoiceChip(
            label: Text(label),
            selected: on,
            onSelected: (_) => on ? null : _change(tap),
            labelStyle: TextStyle(color: on ? onAccent : ink),
            selectedColor: AppTheme.primary,
            backgroundColor: ink.withValues(alpha: 0.08),
            side: BorderSide.none,
            showCheckmark: false,
          ),
        );
    Widget row(List<Widget> chips) => SizedBox(
        height: 48,
        child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 18), children: chips));
    return BreathePage(
      title: 'Breath Canvas',
      trailing: IconButton(
          tooltip: 'Take back the last breath',
          onPressed: _c.marks.isEmpty ? null : () => setState(_c.undo),
          icon: Icon(Icons.undo, color: ink.withValues(alpha: _c.marks.isEmpty ? 0.3 : 0.9))),
      child: PictureAndControls(
        picture: Padding(
          padding: const EdgeInsets.all(12),
          child: RepaintBoundary(
            child: CustomPaint(size: Size.infinite, painter: CanvasPainter(_c, paper: Look.paper, time: _time)),
          ),
        ),
        controls: [
        row([
          for (final s in CanvasStyle.values) chip(s.label, _c.style == s, () => _c.style = s),
        ]),
        if (_c.style == CanvasStyle.glass)
          row([
            for (final s in GlassShape.values) chip(s.label, _c.shape == s, () => _c.shape = s),
          ]),
        const SizedBox(height: 8),
        // the colours a breath out can be, short to long
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Row(children: [
            Flexible(child: Text('short', overflow: TextOverflow.ellipsis, style: TextStyle(color: ink.withValues(alpha: 0.65), fontSize: 12))),
            const SizedBox(width: 8),
            Expanded(
              flex: 3,
              child: Container(
                height: 8,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(4),
                  gradient: LinearGradient(colors: [for (final s in const [1.5, 2.5, 3.5, 4.5, 6.0, 8.0]) breathColour(s, paper: Look.paper)]),
                ),
              ),
            ),
            const SizedBox(width: 8),
            Flexible(child: Text('long', overflow: TextOverflow.ellipsis, style: TextStyle(color: ink.withValues(alpha: 0.65), fontSize: 12))),
          ]),
        ),
        const SizedBox(height: 10),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: Text(
            _c.full
                ? 'The canvas is full'
                : !sensed
                    ? 'Waiting for your breath'
                    : _c.marks.length < 2
                        ? 'Breathe in to grow a mark, out to colour it'
                        : _c.style.words,
            textAlign: TextAlign.center,
            style: TextStyle(color: ink, fontSize: 16),
          ),
        ),
        const SizedBox(height: 12),
        FilledButton.icon(
          key: const ValueKey('complete-drawing'),
          style: FilledButton.styleFrom(backgroundColor: AppTheme.primary, foregroundColor: onAccent),
          onPressed: _c.marks.length < 3 ? null : _complete,
          icon: const Icon(Icons.brush_outlined, size: 18),
          label: const Text('Complete the drawing'),
        ),
        const SizedBox(height: 16),
      ]),
    );
  }
}
