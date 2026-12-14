// The Smudge nib: drags and blends the paint that's there; one undo step;
// saved and reopened.
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:mindart_flutter/models/brush_settings.dart';
import 'package:mindart_flutter/screens/paint_screen.dart';
import 'package:mindart_flutter/services/drawing_store.dart';
import 'package:mindart_flutter/widgets/paint_canvas.dart';
import 'package:mindart_flutter/widgets/smudge.dart';

void main() {
  test('the finger carries paint into the empty part, and reports only what it changed', () {
    const w = 40, h = 10;
    final rgba = Uint8List(w * h * 4);
    for (var y = 0; y < h; y++) {
      for (var x = 0; x < 20; x++) {
        rgba.setAll((y * w + x) * 4, [255, 0, 0, 255]); // red on the left
      }
    }
    final s = Smudge.fromRgba(rgba, w, h, const ui.Rect.fromLTWH(0, 0, 40, 10), 1);
    s.to(const ui.Offset(15, 5), 4);
    s.to(const ui.Offset(30, 5), 4);
    expect(s.px[(5 * w + 24) * 4 + 3], greaterThan(0.2)); // red dragged into the empty half
    final r = s.result()!;
    expect(r.rect.left, greaterThan(10));
    expect(r.rect.top, greaterThanOrEqualTo(0));
    expect(r.cut.where((v) => v == 255).length, greaterThan(0));
  });

  testWidgets('smudging a stroke spreads its paint; undo takes it back; it saves', (tester) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(1080, 2220);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const MaterialApp(
      home: PaintScreen(meditationId: 1, meditationTitle: 't', sessionTime: 1, drawingIndex: 0),
    ));
    await tester.pumpAndSettle();
    final st = tester.state<PaintCanvasState>(find.byType(PaintCanvas));
    final r = tester.getRect(find.byType(PaintCanvas));
    st.brushSettings = BrushSettings.forStyle(BrushStyle.pen).copyWith(size: 24, color: const Color(0xFFFF0000));
    await tester.pump();
    await tester.dragFrom(r.center - const Offset(0, 100), const Offset(0, 200)); // a thick red line, downwards
    await tester.pump(const Duration(milliseconds: 700));
    final beside = Offset(r.width / 2 + 45, r.height / 2); // off to the right of it
    expect(await tester.runAsync(() => st.debugColourAt(beside)), isNull);

    st.brushSettings = st.brushSettings.copyWith(nib: BrushNib.smudge);
    await tester.pump();
    await tester.runAsync(() async {
      final g = await tester.startGesture(r.center);
      for (var i = 0; i < 12; i++) {
        await g.moveBy(const Offset(6, 0));
        await Future<void>.delayed(const Duration(milliseconds: 16));
      }
      await g.up();
      await Future<void>.delayed(const Duration(milliseconds: 600));
    });
    await tester.pump();
    final c = await tester.runAsync(() => st.debugColourAt(beside));
    expect(c, isNotNull, reason: 'paint dragged to the side');
    expect(c!.r, greaterThan(c.b));
    expect(st.snapshot()!.fills.single.cut, isNotNull);

    // saved and reopened: still a smudge
    final tmp = (await tester.runAsync(() => Directory.systemTemp.createTemp('smudge')))!;
    addTearDown(() => tmp.deleteSync(recursive: true));
    final store = DrawingStore(base: () async => tmp);
    await tester.runAsync(() => store.save('d', st.snapshot()!));
    final back = (await tester.runAsync(() => store.load('d')))!;
    expect(back.fills.single.cut, isNotNull);

    st.undo();
    await tester.pump();
    expect(await tester.runAsync(() => st.debugColourAt(beside)), isNull);
    expect(st.snapshot()!.paths, hasLength(1), reason: 'the line itself is still there');
  });

  testWidgets('with Smudge chosen the pen panel shows no colour, only the brushes and thickness', (tester) async {
    SharedPreferences.setMockInitialValues({'pen_nib': 'smudge'});
    tester.view.physicalSize = const Size(1080, 2220);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const MaterialApp(
      home: PaintScreen(meditationId: 1, meditationTitle: 't', sessionTime: 1, drawingIndex: 0),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Smudge colour'));
    await tester.pumpAndSettle();
    expect(find.text('Thickness'), findsOneWidget);
    expect(find.text('Opacity'), findsNothing);
    expect(find.text('Hue'), findsNothing);
    expect(find.text('Smudge'), findsNWidgets(2)); // the heading and the nib
    // back to the pen: the colour returns
    await tester.tap(find.text('Pen'));
    await tester.pumpAndSettle();
    expect(find.text('Hue'), findsOneWidget);
  });
}
