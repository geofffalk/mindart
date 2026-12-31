// Rose Window: a pane takes the light its breath deserves; pale ones come round again; nothing is ever broken.
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mindart_flutter/breathe/rose.dart';
import 'package:mindart_flutter/breathe/rose_screen.dart';
import 'package:mindart_flutter/games/breath_way.dart';
import 'package:shared_preferences/shared_preferences.dart';

const f = 1 / 60;

/// Breathes [sides] (in, held, out, held), each part told [late] seconds after it began, as the glasses do.
void breathe(RoseWindow w, List<double> sides, {double late = 0, void Function()? each}) {
  final told = [for (final s in sides) s];
  var t = 0.0;
  final starts = <(double, int)>[];
  for (var i = 0; i < 4; i++) {
    if (told[i] <= 0) continue;
    starts.add((t, i));
    t += told[i];
  }
  final all = t;
  for (var now = _over.remove(w) ?? 0.0; now < all + late; now += f) {
    final (from, part) = starts.lastWhere((s) => s.$1 + late <= now, orElse: () => (-1, _before[w] ?? 3));
    if (from < 0) {
      w.tick(f, part < 2, held: part.isOdd, since: now + 0.5);
    } else {
      w.tick(f, part < 2, held: part.isOdd, since: now - from);
    }
    each?.call();
  }
  _before[w] = starts.last.$2;
  _over[w] = late;
}

final _before = <RoseWindow, int>{};
final _over = <RoseWindow, double>{};

RoseWindow window(int level, {bool holds = true}) => RoseWindow(JourneyLevel.of(level, holds: holds));

/// The pane the next breath will be for.
int next(RoseWindow w) => (w.part == null ? w.pane : w.coming) ?? 0;

void main() {

  test('told apart at a glance: a missed pane is flat and lets no light through, even at sunrise beside bright ones', () async {
    final w = window(1);
    for (var i = 0; i < RoseWindow.total; i++) {
      w.lights[i] = i.isEven ? 1 : 0.4;
    }
    w.lights[17] = 0.7;
    w.dawn = 1;
    const side = 600.0;
    final rec = ui.PictureRecorder(), c = Canvas(rec)..drawColor(const Color(0xFF0B2A4E), BlendMode.src);
    RosePainter(w, time: 3, paper: false).paint(c, const Size(side, side));
    final px = (await (await rec.endRecording().toImage(600, 600)).toByteData())!;
    (double, double) at(Offset v) {
      final o = v * side * 0.485 + const Offset(side / 2, side / 2), i = (o.dy.round() * 600 + o.dx.round()) * 4;
      final rgb = [for (var k = 0; k < 3; k++) px.getUint8(i + k) / 255]..sort();
      return (rgb[2], rgb[2] - rgb[0]); // brightness, colour
    }

    for (final (i, p) in RoseShapes.panes.indexed) {
      final (bright, colour) = at(p.middle);
      if (i == 17) {
        expect(bright, inInclusiveRange(0.3, 0.75), reason: 'nearly: its colour, unlit');
        expect(colour, greaterThan(0.15));
      } else if (i.isEven) {
        expect(bright, greaterThan(0.9), reason: 'pane $i shines');
      } else {
        for (final v in [p.middle, Offset.lerp(p.middle, p.arch[12], 0.8)!, Offset.lerp(p.middle, p.foot[6], 0.8)!]) {
          expect(at(v).$1, lessThan(0.25), reason: 'pane $i is dull');
          expect(at(v).$2, lessThan(0.08), reason: 'and has no colour');
        }
      }
    }
  });

  for (final size in const [Size(360, 640), Size(640, 360)]) {
    testWidgets('it fits a small phone ${size.width > size.height ? 'on its side' : 'upright'}; levels can be changed, and holds are always there', (tester) async {
      SharedPreferences.setMockInitialValues({});
      tester.binding.defaultBinaryMessenger.setMockMessageHandler(
          'dev.flutter.pigeon.wakelock_plus_platform_interface.WakelockPlusApi.toggle',
          (m) async => const StandardMessageCodec().encodeMessage(<Object?>[]));
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(const MaterialApp(home: RoseScreen()));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.textContaining('Box Breathing'), findsOneWidget);
      await tester.ensureVisible(find.byKey(const ValueKey('rose-harder')));
      await tester.tap(find.byKey(const ValueKey('rose-harder')));
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('Level 2'), findsOneWidget);
      expect(find.byKey(const ValueKey('rose-holds')), findsNothing);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    });
  }

}
