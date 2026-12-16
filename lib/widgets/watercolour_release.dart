import 'dart:ui' as ui;

import 'package:flutter/material.dart';

/// Letting a drawing go on paper (Inner Lands' Paper look; Space bursts it
/// into a nebula): its marks soften and run into a watercolour wash of its
/// own colours that spreads, glistens while wet, dries pale to a tide line
/// and fades into the paper (shaders/watercolour_release.frag). Used by
/// Envision's ending, Body Scan's fading drawing and the Paper preview.
class WatercolourRelease {
  static ui.FragmentProgram? _program;
  static Future<ui.FragmentProgram> load() async =>
      _program ??= await ui.FragmentProgram.fromAsset('shaders/watercolour_release.frag');
  static ui.FragmentProgram? get program => _program;

  /// How long it takes from its first running to gone (seconds).
  static const seconds = 14.0;

  /// The drawing's colours, blurred and small: what the wash is made of
  /// (drawn at 60% in a margin, so the wash can spread past its edges).
  static Future<ui.Image> soften(ui.Image d) {
    const w = 160.0;
    final h = w * d.height / d.width;
    final r = ui.PictureRecorder();
    final c = Canvas(r);
    final dst = Rect.fromLTWH(w * 0.2, h * 0.2, w * 0.6, h * 0.6);
    c.saveLayer(null, Paint()..imageFilter = ui.ImageFilter.blur(sigmaX: 5, sigmaY: 5));
    c.drawImageRect(d, Rect.fromLTWH(0, 0, d.width.toDouble(), d.height.toDouble()), dst,
        Paint()..filterQuality = FilterQuality.medium);
    c.restore();
    return r.endRecording().toImage(w.round(), h.round());
  }

  static double _ease(double x) => Curves.easeInOut.transform(x.clamp(0.0, 1.0));

  /// Paints [drawing] in [rect], [t] seconds into letting it go (< 0: still
  /// itself), [now] the clock (for the moving water). The wash may spread
  /// well beyond [rect].
  static void paint(Canvas canvas, Size size, ui.Image drawing, ui.Image soft, Rect rect, double t, double now,
      {double opacity = 1}) {
    final program = _program;
    final run = _ease(t / 2.5); // its marks soften and run
    // becomes wash, then fades away slowly
    final wash = _ease((t - 0.3) / 2.2) * (1 - _ease((t - 9.0) / 5.0));
    final dry = _ease((t - 4.5) / 4.5);
    final spread = 1 + 0.55 * Curves.easeOutCubic.transform((t / 9).clamp(0.0, 1.0));
    if (run < 1) {
      final paint = Paint()
        ..color = Colors.white.withValues(alpha: (1 - run) * opacity)
        ..filterQuality = FilterQuality.medium;
      if (run > 0.02) paint.imageFilter = ui.ImageFilter.blur(sigmaX: 8 * run, sigmaY: 8 * run);
      canvas.saveLayer(null, paint);
      canvas.drawImageRect(drawing, Rect.fromLTWH(0, 0, drawing.width.toDouble(), drawing.height.toDouble()), rect, Paint());
      canvas.restore();
    }
    if (wash <= 0 || program == null) return;
    final soakRect = Rect.fromCenter(center: rect.center, width: rect.width / 0.6, height: rect.height / 0.6);
    for (final pass in [0.0, 1.0]) {
      final shader = program.fragmentShader();
      var i = 0;
      void f(double v) => shader.setFloat(i++, v);
      f(size.width);
      f(size.height);
      f(now);
      f(soakRect.left);
      f(soakRect.top);
      f(soakRect.width);
      f(soakRect.height);
      f(spread);
      f(wash * opacity);
      f(dry);
      f(pass);
      shader.setImageSampler(0, soft, filterQuality: FilterQuality.medium);
      canvas.drawRect(Offset.zero & size, Paint()
        ..shader = shader
        ..blendMode = pass == 0 ? BlendMode.multiply : BlendMode.screen);
    }
  }
}
