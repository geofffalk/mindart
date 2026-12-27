// Inner Lands on Paper: every named area (areas.json) has its own soft mask
// on both flat figures, and each lies where Body Scan always put it.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

void main() {
  final names = (jsonDecode(File('assets/meditations/areas.json').readAsStringSync())['areas'] as Map).keys;

  test('a mask for every area, for both figures', () {
    for (final who in ['woman', 'man']) {
      for (final n in names) {
        expect(File('assets/innerlands/paper/areas/${who}_$n.png').existsSync(), isTrue, reason: '$who $n');
      }
    }
  });

  test('from the feet up: each Body Scan area sits above the one before', () {
    for (final who in ['woman', 'man']) {
      double middle(String n) {
        final m = img.decodePng(File('assets/innerlands/paper/areas/${who}_$n.png').readAsBytesSync())!;
        var sy = 0.0, sw = 0.0;
        for (final p in m) {
          final v = p.r / 255;
          sy += p.y * v;
          sw += v;
        }
        return sy / sw / m.height; // 0 top .. 1 bottom
      }

      for (final order in [
        ['feet', 'base', 'sacral', 'solarplexus', 'heart', 'throat', 'head', 'crown'],
        // Full Body Scan's plain areas (chestarms left out: its hanging arms
        // pull its middle down beside the tummy)
        ['feetlegs', 'hips', 'tummy', 'neckjaw', 'facehead'],
      ]) {
        for (var i = 1; i < order.length; i++) {
          expect(middle(order[i]), lessThan(middle(order[i - 1])), reason: '$who: ${order[i]} above ${order[i - 1]}');
        }
      }
    }
  });
}
