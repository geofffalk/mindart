import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import '../config/flavor.dart';
import '../config/paper_stock.dart';
import 'breath_art.dart';
import 'breathe_page.dart';
import 'tidemarks.dart';

/// Tidemarks: wet watercolour, painted by breathing. On paper in the Paper look; in the
/// others the water is light, on the look's own background.
class TidemarksScreen extends StatefulWidget {
  const TidemarksScreen({super.key});

  @override
  State<TidemarksScreen> createState() => _TidemarksScreenState();
}

class _TidemarksScreenState extends State<TidemarksScreen> with SingleTickerProviderStateMixin, BreathLed {
  static const _side = 900;
  Rect _sheetAt = const Rect.fromLTWH(0, 0, 1, 1);
  var _t = Tidemarks();
  ui.FragmentProgram? _program;
  ui.Image? _sheet;

  @override
  void initState() {
    super.initState();
    ui.FragmentProgram.fromAsset('shaders/tidemarks.frag').then((p) {
      if (mounted) setState(() => _program = p);
    });
  }

  @override
  void dispose() {
    _sheet?.dispose();
    super.dispose();
  }

  void _dry(Stain s, ui.FragmentProgram p) {
    s.dry = 1;
    // (with room all round for water that runs past the page)
    if (_sheet == null) _sheetAt = _t.sheet.inflate(0.42);
    final next = TidemarksPainter.dryInto(_sheet, s, p, _side, _t.time, onPaper: Look.paper, at: _sheetAt);
    _sheet?.dispose();
    _sheet = next;
    s.baked = 1;
  }

  @override
  void onBreath(double dt, bool? breathingIn) {
    if (_t.tick(dt, breathingIn, pace: breath.pace)) HapticFeedback.selectionClick();
    // the oldest wet drops, once dry, become part of the sheet
    final p = _program;
    if (p == null) return;
    final wet = [for (final s in _t.stains) if (s.baked < 1) s];
    if (wet.length >= Tidemarks.wet) _dry(wet.first, p);
  }

  Future<void> _complete() async {
    final p = _program;
    if (p == null) return;
    paused = true;
    for (final s in [..._t.stains]) {
      if (s.baked < 1) _dry(s, p);
    }
    // (with its paper, in that look: those stains only live on it)
    final rec = ui.PictureRecorder(), all = _t.sheet.expandToInclude(_t.reachOf), size = all.size * _side.toDouble();
    TidemarksPainter(_t, null, _sheet, paper: Look.paper ? ThemePaper.colour : null, onPaper: Look.paper, sheetAt: _sheetAt, view: all).paint(Canvas(rec), size);
    final pic = rec.endRecording();
    final img = await pic.toImage(size.width.round(), size.height.round());
    pic.dispose();
    if (!mounted) return img.dispose();
    final kept = await completeDrawing(context, img, 'Tidemarks');
    img.dispose();
    if (!mounted) return;
    kept ? Navigator.of(context).pop() : setState(() => paused = false);
  }

  Future<void> _new() async {
    if (_t.breaths > 1 && !await startNew(context)) return;
    if (!mounted) return;
    setState(() {
      _t = Tidemarks();
      _sheet?.dispose();
      _sheet = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final ink = pageInk;
    return BreathePage(
      title: 'Tidemarks',
      trailing: IconButton(tooltip: 'New sheet', onPressed: _t.breaths == 0 ? null : _new, icon: Icon(Icons.note_add_outlined, color: ink)),
      child: PictureAndControls(
        picture: Padding(
          // (paper has its margin; on a dark look the water runs to the edge)
          padding: EdgeInsets.all(Look.paper ? 12 : 0),
          child: LayoutBuilder(builder: (context, box) {
            // (the whole of the space there is)
            final s = box.biggest.shortestSide;
            if (s > 0 && box.biggest.isFinite) _t.page = box.biggest / s; // (only its shape, once it's begun)
            return RepaintBoundary(
                child: CustomPaint(
                    size: Size.infinite,
                    painter: TidemarksPainter(_t, _program, _sheet,
                        paper: Look.paper ? ThemePaper.colour : null, onPaper: Look.paper, sheetAt: _sheetAt)));
          }),
        ),
        controls: [
          breathColourKey(paper: Look.paper, at: Tidemarks.colours),
          const SizedBox(height: 10),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: Text(
              _t.full
                  ? 'The sheet is full. Let it dry'
                  : !sensed
                      ? 'Waiting for your breath'
                      : _t.breaths < 3
                          ? (breath.breathingIn ? 'In: the colour spreads' : 'Out: it draws back from its mark')
                          : '${_t.breaths} breaths',
              textAlign: TextAlign.center,
              style: TextStyle(color: ink, fontSize: 16),
            ),
          ),
          const SizedBox(height: 12),
          completeButton(_t.breaths < 2 || paused ? null : _complete),
          const SizedBox(height: 16),
        ],
      ),
    );
  }
}
