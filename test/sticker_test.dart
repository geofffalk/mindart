// Inner Beasties' stickers, in place of the Shapes tool: tap Stickers, pick
// one (the panel closes), tap the paper to put it down; it resizes by its
// corners, and one with an outline fills like a shape.
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:mindart_flutter/config/flavor.dart';
import 'package:mindart_flutter/models/brush_settings.dart';
import 'package:mindart_flutter/models/canvas_items.dart';
import 'package:mindart_flutter/models/drawing_level.dart';
import 'package:mindart_flutter/models/stickers.dart';
import 'package:mindart_flutter/screens/paint_screen.dart';
import 'package:mindart_flutter/widgets/paint_canvas.dart';

void main() {
  test('every sticker draws something, and only stickers are offered as stickers', () {
    const r = Rect.fromLTWH(0, 0, 100, 60);
    for (final (_, kinds) in stickerGroups) {
      for (final k in kinds) {
        final p = stickerParts(k, r);
        expect(p.lines.isNotEmpty || p.solids.isNotEmpty, isTrue, reason: k.name);
        for (final path in [...p.lines, ...p.solids]) {
          expect(r.inflate(2).contains(path.getBounds().topLeft) && r.inflate(2).contains(path.getBounds().bottomRight), isTrue,
              reason: '${k.name} stays in its box');
        }
      }
    }
    expect([for (final (_, ks) in stickerGroups) ...ks].where((k) => k.isLine), isEmpty);
    expect(ShapeKind.circle.isSticker, isFalse);
    expect(ShapeKind.eyesRound.isSticker, isTrue);
  });

  testWidgets('Inner Beasties: Stickers opens at once, a pick closes it, a tap puts it down, it fills', (tester) async {
    SharedPreferences.setMockInitialValues({});
    Flavor.debugOverride = AppFlavor.kids;
    addTearDown(() => Flavor.debugOverride = null);
    tester.view.physicalSize = const Size(1080, 2220);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      home: DefaultAssetBundle(
        bundle: _WithPaper(),
        child: const PaintScreen(meditationId: 1001, meditationTitle: 't', sessionTime: 1, drawingIndex: 1, level: DrawingLevel.basic),
      ),
    ));
    await tester.pumpAndSettle();
    final st = tester.state<PaintCanvasState>(find.byType(PaintCanvas));
    expect(find.text('Stickers'), findsOneWidget);
    expect(find.text('Shapes'), findsNothing);
    await tester.tap(find.byKey(const ValueKey('basic-shapes')));
    await tester.pumpAndSettle();
    expect(find.text('Mouths'), findsOneWidget, reason: 'open at the first tap');
    await tester.tap(find.byKey(const ValueKey('basic-shape-heart')));
    await tester.pumpAndSettle();
    expect(find.text('Mouths'), findsNothing, reason: 'closed by the pick');
    expect(st.brushSettings.style, BrushStyle.shape);

    final r = tester.getRect(find.byType(PaintCanvas));
    await tester.tapAt(r.center);
    await tester.pumpAndSettle();
    final placed = st.debugItems.whereType<ShapeItem>().single;
    expect(placed.kind, ShapeKind.heart);
    expect(placed.rect.width, greaterThan(20));
    // a tap off it ends the selection; the next one puts another down
    await tester.tapAt(r.center + const Offset(0, 250));
    await tester.pumpAndSettle();
    expect(st.debugItems.whereType<ShapeItem>(), hasLength(1));
    await tester.tapAt(r.center + const Offset(0, 250));
    await tester.pumpAndSettle();
    expect(st.debugItems.whereType<ShapeItem>(), hasLength(2));

    // filled inside, like a shape
    st.brushSettings = BrushSettings.forStyle(BrushStyle.fill).copyWith(color: Colors.orange, opacity: 1);
    await tester.pump();
    await tester.runAsync(() async {
      await tester.tapAt(r.center);
      await Future<void>.delayed(const Duration(milliseconds: 900));
    });
    await tester.pumpAndSettle();
    final heart = st.debugItems.whereType<ShapeItem>().first;
    expect(heart.hasInsideFill, isTrue);
    expect(heart.fillColor, Colors.orange);
  });
}

/// The app's assets, with a stand-in for the kids' paper texture (only in
/// Inner Beasties builds).
class _WithPaper extends CachingAssetBundle {
  static final _png = base64Decode('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==');

  @override
  Future<ByteData> load(String key) async {
    if (key.startsWith('assets/kids/')) return ByteData.sublistView(_png);
    return rootBundle.load(key);
  }
}
