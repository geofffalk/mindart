import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Body Map's feelings, all one neutral colour (user, 27 Dec 2026: no
/// colour stands for a feeling): each mark's word as a small quiet label
/// beside it, so the marks can be told apart on the whole-map step. Each
/// label sits on the outer side of its mark (left half: to its left), on a
/// soft pill so it reads over the body; labels on one side that would touch
/// are moved apart.
///
/// The top right corner is kept clear (the player's close button sits over
/// it): a label that would land there goes to the mark's other side.
void paintMarkLabels(Canvas canvas, Size size, List<(Offset centre, double radius, String label)> marks,
    {required Color text, required Color background, double fontSize = 13}) {
  final corner = Rect.fromLTWH(size.width - 84, 0, 84, 72);
  if (marks.isEmpty) return;
  final placed = <(Rect, Offset, bool, TextPainter)>[];
  for (final (c, r, label) in marks) {
    final tp = TextPainter(
      text: TextSpan(
          text: label, style: TextStyle(color: text, fontSize: fontSize, fontWeight: FontWeight.w500, letterSpacing: 0.3)),
      textDirection: TextDirection.ltr,
    )..layout();
    var left = c.dx < size.width / 2;
    const padX = 7.0, padY = 3.0, gap = 6.0;
    final w = tp.width + padX * 2, h = tp.height + padY * 2;
    Rect at(bool left) {
      final double x = (left ? c.dx - r - gap - w : c.dx + r + gap).clamp(2.0, math.max(2.0, size.width - w - 2)).toDouble();
      return Rect.fromLTWH(x, c.dy - h / 2, w, h);
    }

    var rect = at(left);
    if (rect.overlaps(corner)) {
      left = !left;
      rect = at(left);
      if (rect.overlaps(corner)) rect = rect.shift(Offset(0, corner.bottom - rect.top));
    }
    placed.add((rect, c, left, tp));
  }
  // one side at a time, top to bottom: none overlapping
  for (final side in [true, false]) {
    final mine = placed.indexed.where((e) => e.$2.$3 == side).toList()
      ..sort((a, b) => a.$2.$1.top.compareTo(b.$2.$1.top));
    double? bottom;
    for (final (i, p) in mine) {
      var rect = p.$1;
      if (bottom != null && rect.top < bottom + 3) rect = rect.shift(Offset(0, bottom + 3 - rect.top));
      bottom = rect.bottom;
      placed[i] = (rect, p.$2, p.$3, p.$4);
    }
  }
  for (final (rect, c, left, tp) in placed) {
    // a faint line from the mark to its label, when it had to move away
    final anchor = Offset(left ? rect.right : rect.left, rect.center.dy);
    if ((anchor - c).distance > 28) {
      canvas.drawLine(c, anchor, Paint()
        ..color = text.withValues(alpha: 0.35)
        ..strokeWidth = 1);
    }
    canvas.drawRRect(RRect.fromRectAndRadius(rect, Radius.circular(rect.height / 2)), Paint()..color = background);
    tp.paint(canvas, Offset(rect.left + 7, rect.top + 3));
    tp.dispose();
  }
}
