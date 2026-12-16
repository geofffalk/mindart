import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';

/// The colour of the drawing sheet (and the eraser).
const Color kSheetColor = Color(0xFFFFFDF8);

/// Turns an exported drawing (strokes on the sheet colour) into a transparent
/// image cropped to the drawn marks, so it can sit directly on the paper
/// background and fill the available space.
///
/// The sheet colour is removed by "un-blending": each pixel's alpha is how far
/// it is from the sheet colour, and its colour is recovered accordingly, so
/// soft edges and light colours are kept. Returns the original bytes if the
/// drawing is empty or anything fails.
Future<Uint8List> extractDrawing(Uint8List png, {int padding = 6}) async {
  try {
    final codec = await ui.instantiateImageCodec(png);
    final frame = await codec.getNextFrame();
    final img = frame.image;
    final data = await img.toByteData(format: ui.ImageByteFormat.rawStraightRgba);
    if (data == null) return png;
    final w = img.width, h = img.height;
    final src = data.buffer.asUint8List();
    final out = Uint8List(src.length);

    final br = (kSheetColor.r * 255).round();
    final bgc = (kSheetColor.g * 255).round();
    final bb = (kSheetColor.b * 255).round();
    // A transparent canvas (current), or one on a chosen paper (opaque, but
    // not the old cream sheet): keep pixels exactly as drawn and just crop.
    // Only the old opaque cream sheet has its colour removed (un-blending
    // a coloured paper against cream distorted every colour).
    bool cream(int i) =>
        src[i + 3] == 255 && (src[i] - br).abs() < 6 && (src[i + 1] - bgc).abs() < 6 && (src[i + 2] - bb).abs() < 6;
    final transparentCanvas = !(cream(0) && cream(src.length - 4));

    var minX = w, minY = h, maxX = -1, maxY = -1;
    for (var y = 0; y < h; y++) {
      for (var x = 0; x < w; x++) {
        final i = (y * w + x) * 4;
        final sa = src[i + 3];
        if (sa == 0) continue;
        if (transparentCanvas) {
          out.setRange(i, i + 4, src, i);
          if (sa > 10) {
            if (x < minX) minX = x;
            if (x > maxX) maxX = x;
            if (y < minY) minY = y;
            if (y > maxY) maxY = y;
          }
          continue;
        }
        final r = src[i], g = src[i + 1], b = src[i + 2];
        // how much ink: the largest drop below the sheet colour, per channel
        var a = 0.0;
        if (r < br) a = (br - r) / br;
        if (g < bgc) a = a > (bgc - g) / bgc ? a : (bgc - g) / bgc;
        if (b < bb) a = a > (bb - b) / bb ? a : (bb - b) / bb;
        if (a < 0.035) continue; // paper
        a = a > 1 ? 1 : a;
        // recover the stroke colour: c = sheet - (sheet - pixel) / a
        int un(int p, int s) => (s - (s - p) / a).round().clamp(0, 255);
        out[i] = un(r, br);
        out[i + 1] = un(g, bgc);
        out[i + 2] = un(b, bb);
        out[i + 3] = (a * sa).round();
        if (out[i + 3] > 10) {
          if (x < minX) minX = x;
          if (x > maxX) maxX = x;
          if (y < minY) minY = y;
          if (y > maxY) maxY = y;
        }
      }
    }
    if (maxX < 0) return png; // nothing drawn

    minX = (minX - padding).clamp(0, w - 1);
    minY = (minY - padding).clamp(0, h - 1);
    maxX = (maxX + padding).clamp(0, w - 1);
    maxY = (maxY + padding).clamp(0, h - 1);
    final cw = maxX - minX + 1, ch = maxY - minY + 1;
    final crop = Uint8List(cw * ch * 4);
    for (var y = 0; y < ch; y++) {
      final from = ((minY + y) * w + minX) * 4;
      crop.setRange(y * cw * 4, (y + 1) * cw * 4, out, from);
    }

    // decodeImageFromPixels takes PREMULTIPLIED pixels, and these are
    // straight: premultiply, or soft and see-through marks come out too
    // bright and over-coloured
    for (var i = 0; i < crop.length; i += 4) {
      final a = crop[i + 3];
      if (a == 255) continue;
      crop[i] = (crop[i] * a / 255).round();
      crop[i + 1] = (crop[i + 1] * a / 255).round();
      crop[i + 2] = (crop[i + 2] * a / 255).round();
    }
    final completer = Completer<ui.Image>();
    ui.decodeImageFromPixels(crop, cw, ch, ui.PixelFormat.rgba8888, completer.complete);
    final cropped = await completer.future;
    final encoded = await cropped.toByteData(format: ui.ImageByteFormat.png);
    return encoded?.buffer.asUint8List() ?? png;
  } catch (_) {
    return png;
  }
}
