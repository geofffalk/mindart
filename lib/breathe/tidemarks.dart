import 'dart:ui' as ui;

import 'package:breath_activities/art.dart';
import 'package:flutter/rendering.dart';

import 'canvas_art.dart' show breathColour;

// (how the water moves is the shared package's: change it there, never here)
export 'package:breath_activities/art.dart' show Stain, Tidemarks;

/// A stain's colour here.
extension StainColour on Stain {
  Color colourOn({required bool paper}) => breathColour(long, paper: paper, at: Tidemarks.colours);
}

/// Paints a sheet of [Tidemarks]: what has dried is a picture ([sheet]); the
/// last few are wet and alive.
class TidemarksPainter extends CustomPainter {
  final Tidemarks t;
  final ui.FragmentProgram? program;
  final ui.Image? sheet;

  /// Where on the page [sheet] lies (as it was when it was begun).
  final Rect sheetAt;
  /// The paper under it (null: clear, for the drawing tools' own sheet).
  final Color? paper;
  final ui.Image? grain;

  /// Colours that sink into paper; else light, on a dark look.
  final bool onPaper;

  /// The part of the picture to paint (null: what is on show).
  final Rect? view;
  const TidemarksPainter(this.t, this.program, this.sheet, {this.paper, this.grain, required this.onPaper, this.sheetAt = const Rect.fromLTWH(0, 0, 1, 1), this.view});

  @override
  void paint(Canvas canvas, Size size) {
    // (as many pixels to a side of the page as the part on show allows)
    final look = view ?? t.view, s = size.width / look.width;
    final page = Offset.zero & size;
    canvas.save();
    canvas.clipRRect(RRect.fromRectAndRadius(page, Radius.circular(paper == null ? 0 : size.shortestSide * 0.02)));
    if (paper != null) canvas.drawRect(page, Paint()..color = paper!);
    final g = grain;
    if (g != null) {
      canvas.drawRect(
          page,
          Paint()
            ..shader = ui.ImageShader(g, TileMode.repeated, TileMode.repeated, Matrix4.identity().storage));
    }
    canvas.translate(-look.left * s, -look.top * s);
    final whole = Rect.fromLTWH(look.left * s, look.top * s, size.width, size.height);
    final img = sheet;
    if (img != null) {
      canvas.drawImageRect(img, Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble()), Rect.fromLTWH(sheetAt.left * s, sheetAt.top * s, sheetAt.width * s, sheetAt.height * s),
          Paint()
            ..blendMode = onPaper ? BlendMode.multiply : BlendMode.screen
            ..filterQuality = FilterQuality.medium);
    }
    final p = program;
    if (p != null) wash(canvas, s, p, [for (final d in t.stains) if (d.baked < 1) d], time: t.time, onPaper: onPaper, over: whole);
    canvas.restore();
  }

  /// [drops] (the last six at most), wet, on a sheet of side [s].
  static void wash(Canvas canvas, double s, ui.FragmentProgram program, List<Stain> drops,
      {required double time, required bool onPaper, bool whole = false, Rect? over}) {
    final list = drops.length > Tidemarks.wet ? drops.sublist(drops.length - Tidemarks.wet) : drops;
    final sh = program.fragmentShader();
    var i = 0;
    void f(double v) => sh.setFloat(i++, v);
    f(s);
    f(s);
    f(time);
    f(onPaper ? 0 : 1);
    for (var k = 0; k < Tidemarks.wet; k++) {
      final d = k < list.length ? list[k] : null;
      f((d?.at.dx ?? 0) * s);
      f((d?.at.dy ?? 0) * s);
      f((d?.shown ?? 0) * s);
      f(d?.dry ?? 0);
    }
    for (var k = 0; k < Tidemarks.wet; k++) {
      final d = k < list.length ? list[k] : null;
      final c = d?.colourOn(paper: onPaper) ?? const Color(0xFFFFFFFF);
      f(c.r);
      f(c.g);
      f(c.b);
      // (going into the sheet, it fades from the wet as the sheet takes it)
      f(d == null ? 0 : d.pigment * (whole ? 1 : 1 - d.baked));
    }
    for (var k = 0; k < Tidemarks.wet; k++) {
      final d = k < list.length ? list[k] : null;
      f((d?.radius ?? 0) * s);
      f(d == null ? 0 : d.mark);
      f(d?.drawn ?? 0);
      f(0);
    }
    canvas.drawRect(over ?? Rect.fromLTWH(0, 0, s, s), Paint()
      ..shader = sh
      ..blendMode = onPaper ? BlendMode.multiply : BlendMode.screen);
  }

  /// [stain] dried into [sheet] (or a new one), [side] pixels to the page's
  /// shorter side, lying at [at].
  static ui.Image dryInto(ui.Image? sheet, Stain stain, ui.FragmentProgram program, int side, double time,
      {required bool onPaper, Rect at = const Rect.fromLTWH(0, 0, 1, 1)}) {
    final rec = ui.PictureRecorder();
    final canvas = Canvas(rec);
    final page = Rect.fromLTWH(0, 0, side * at.width, side * at.height);
    // (multiplied stain on stain: on white, taken clear again by the caller)
    if (onPaper) canvas.drawRect(page, Paint()..color = const Color(0xFFFFFFFF));
    if (sheet != null) canvas.drawImageRect(sheet, Rect.fromLTWH(0, 0, sheet.width.toDouble(), sheet.height.toDouble()), page, Paint());
    canvas.translate(-at.left * side, -at.top * side);
    wash(canvas, side.toDouble(), program, [stain], time: time, onPaper: onPaper, whole: true, over: page.shift(at.topLeft * side.toDouble()));
    final pic = rec.endRecording();
    final img = pic.toImageSync(page.width.round(), page.height.round());
    pic.dispose();
    return img;
  }

  @override
  bool shouldRepaint(TidemarksPainter old) => true;
}
