// Rose Window: a pane takes the light its breath deserves; pale ones come round again; nothing is ever broken.
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:glasses_kit/glasses_kit.dart' show FineBreath;
import 'package:mindart_flutter/breathe/rose.dart';
import 'package:mindart_flutter/breathe/rose_screen.dart';
import 'package:mindart_flutter/games/breath_way.dart';
import 'package:mindart_flutter/glasses/air_of.dart';
import 'package:mindart_flutter/glasses/fine_follower.dart';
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
  test('followed well, every pane is lit, at every level, holds or none; and the sun comes up', () {
    for (final holds in [true, false]) {
      for (var n = 1; n <= JourneyLevel.levels; n++) {
        final w = window(n, holds: holds), r = math.Random(n), named = <String>[];
        w.tick(f, false, held: false, since: 1);
        for (var i = 0; i < RoseWindow.total; i++) {
          final p = next(w);
          if (named.isEmpty || named.last != w.nameOf(p)) named.add(w.nameOf(p));
          breathe(w, [for (final s in w.asks(p)) s * (0.92 + 0.16 * r.nextDouble())], late: 0.7);
          // (the next breath in closes it)
        }
        breathe(w, [2, 0, 2, 0]);
        expect(w.finished, isTrue);
        expect(w.again, isFalse, reason: 'nothing pale');
        expect(w.score, greaterThan(90), reason: 'level $n, holds $holds');
        expect(named, w.level.stages.map((s) => s.$1), reason: 'each ring its own way of breathing');
        for (var i = 0; i < 60 * 6; i++) {
          w.tick(f, null);
        }
        expect(w.dawn, 1);
      }
    }
  });

  test('light follows skill: hurried breaths are pale, near ones half lit; a longer breath out is forgiven more', () {
    const box = [4.0, 4.0, 4.0, 4.0];
    double light(List<double> got, [List<double> asks = box]) => RoseWindow.lightOf(got, asks);
    expect(light(box), 1);
    expect(light([4.3, 3.7, 4.2, 4.3]), 1, reason: 'a tenth out is nothing');
    expect(light([5, 5, 5, 5]), inInclusiveRange(0.7, 0.9));
    expect(light([1.5, 0.2, 1.5, 0.2]), lessThan(0.35));
    expect(light([4, 0, 4, 0]), closeTo(0.5, 0.01), reason: 'no holds: half of it');
    expect(light([4, 0, 9, 0], [4, 0, 6, 0]), greaterThan(light([4, 0, 3, 0], [4, 0, 6, 0]) + 0.1));
    expect(light([4, 0.8, 6, 1.2], [4, 0, 6, 0]), 1, reason: 'a moment of rest is not a hold');
    expect(RoseWindow.lightOf([8, 0, 8, 0], box, holdsKnown: false), 1, reason: 'older glasses: by the turns alone');
  });

  test('told by its cues, each taken up a second or two late, as people do: every pane shines (4-7-8 went dull)', () {
    for (var n = 1; n <= JourneyLevel.levels; n++) {
      for (final slow in [0.8, 1.5, 1.9]) {
        final w = window(n);
        // what the wearer does, and since when; the glasses tell it a second later
        final did = <(double, int)>[(0, 0)];
        double? cued;
        for (var t = 0.0; !w.finished && t < 1500; t += f) {
          final (from, part) = did.lastWhere((d) => d.$1 + 1 <= t, orElse: () => (0, 0));
          w.tick(f, part < 2, held: part.isOdd, since: t - from);
          final c = w.cue, i = did.last.$2;
          if (c == null || t < 1) continue;
          final next = c.word == 'Inhale' ? 0 : c.word == 'Exhale' ? 2 : i < 2 ? 1 : 3;
          if (next == i || t - did.last.$1 < 2) {
            cued = null;
            continue;
          }
          cued ??= t;
          if (t - cued >= slow) {
            did.add((t, next));
            cued = null;
          }
        }
        expect(w.finished, isTrue, reason: 'level $n, $slow s late');
        expect(w.again, isFalse);
        expect([for (final l in w.lights) l!], everyElement(greaterThanOrEqualTo(RoseWindow.right)), reason: 'level $n, $slow s late');
      }
    }
    // but skipping the hold is still seen
    final w = window(4);
    w.tick(f, false, since: 1);
    for (var i = 0; i < 11; i++) {
      breathe(w, w.pane! < 10 && next(w) < 10 ? w.asks(next(w)) : [4, 0.9, 8, 0]);
    }
    breathe(w, [1, 0, 0, 0]);
    expect(w.lights[10]!, lessThan(RoseWindow.right));
  });

  test('pale panes come round once more, and only ever get brighter', () {
    final w = window(1);
    w.tick(f, false, since: 1);
    for (var i = 0; i < RoseWindow.total; i++) {
      breathe(w, i % 3 == 0 ? [1.5, 0, 1.6, 0] : w.asks(next(w)));
    }
    breathe(w, [0.01, 0, 0, 0]);
    expect(w.again, isTrue);
    expect(w.toGo, 6);
    expect(w.pane, 0);
    final before = [...w.lights];
    for (var i = 0; i < 6; i++) {
      breathe(w, i == 2 ? [1.2, 0, 1.2, 0] : w.asks(next(w)));
    }
    breathe(w, [1, 0, 0, 0]);
    expect(w.finished, isTrue, reason: 'once more, not for ever');
    for (var i = 0; i < RoseWindow.total; i++) {
      expect(w.lights[i]!, greaterThanOrEqualTo(before[i]!));
    }
    expect(w.lights[0]!, greaterThan(0.95));
  });

  test('the line follows the breath: on past the corner while it lasts, short of it if it stops; and glides', () {
    final w = window(1);
    w.tick(f, false, since: 1);
    var last = 0.0;
    breathe(w, [8, 4, 2, 4], late: 0.7, each: () {
      expect((w.shown[0] - last).abs(), lessThan(0.25));
      last = w.shown[0];
    });
    expect(w.last, isNull);
    final p = RoseShapes.panes[0], sides = p.sides(w.asks(0));
    expect((RosePane.along(sides[0], 1.5).last - sides[0].last).distance, greaterThan(0.05), reason: 'past the corner');
    expect((RosePane.along(sides[2], 0.5).last - sides[2].last).distance, greaterThan(0.05), reason: 'short of it');
    // (two seconds of it were only the change to the hold)
    expect(w.got[0], closeTo(6, 0.1));
    expect(w.got[1], closeTo(4, 0.1));
    // (a breath out of two, and the tail of the hold)
    expect(w.got[2], inInclusiveRange(1.9, 4.1));
  });

  test('a sniff begins the pane again; a breath that only paused goes on', () {
    final w = window(1);
    w.tick(f, false, since: 1);
    breathe(w, [0.4, 0, 0.4, 0]);
    breathe(w, [4, 4, 4, 4]);
    expect(w.lit, 0);
    breathe(w, [1, 0, 0, 0]);
    expect(w.lights[0], 1);
    // in, a pause, and in again
    final v = window(1);
    v.tick(f, false, since: 1);
    void go(int part, double s) {
      for (var t = 0.0; t < s; t += f) {
        v.tick(f, part < 2, held: part.isOdd, since: t);
      }
    }

    go(0, 2);
    go(1, 0.5);
    go(0, 1.5);
    go(1, 4);
    go(2, 4);
    go(3, 4);
    go(0, 0.1);
    expect(v.lights[0]!, greaterThan(0.95));
  });

  test('the panes: in their places, none over another, all within the window', () {
    expect(RoseShapes.panes, hasLength(RoseWindow.total));
    for (final (i, p) in RoseShapes.panes.indexed) {
      for (final v in [...p.up, ...p.arch, ...p.down, ...p.foot]) {
        expect(v.distance, inInclusiveRange(0.14, 0.97));
      }
      for (final (j, q) in RoseShapes.panes.indexed) {
        if (i != j) expect(q.path.contains(p.middle), isFalse, reason: '$i in $j');
      }
      for (final asks in const [[4.0, 4.0, 4.0, 4.0], [4.0, 0.0, 6.0, 0.0], [3.0, 5.0, 6.0, 0.0]]) {
        final sides = p.sides(asks);
        for (var s = 0; s < 4; s++) {
          expect(sides[s].isNotEmpty, asks[s] > 0);
        }
      }
    }
  });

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

  test('a real wearer, box breathing to a voice: the first panes well lit', () {
    final e = FineBreath()..holdSensitivity = 0.5, b = FineFollower(), w = window(1);
    var part = '';
    double? last;
    for (final l in File('test/fixtures/raw_cued.txt').readAsLinesSync()) {
      if (l.startsWith('#')) {
        part = l.substring(1);
        continue;
      }
      final p = l.split(','), t = int.parse(p[0]) / 1000;
      e.add(t, int.parse(p[1]) / 100);
      b.air(airOf(e));
      final n = last == null ? 2 : ((t - last) * 60).round();
      last = t;
      for (var i = 0; i < n; i++) {
        b.tick(f);
        if (part == 'box' || part == 'end') w.tick(f, b.breathingIn, held: b.held, since: b.since, fine: b.fine);
      }
    }
    expect(w.lit, greaterThanOrEqualTo(2));
    for (var i = 0; i < 2; i++) {
      expect(w.lights[i]!, greaterThan(0.85), reason: 'pane $i');
    }
  });

  test('the cue: one word and its seconds, then the next one until it is taken up', () {
    final w = window(1);
    void go(double secs, bool way, {bool held = false}) {
      for (var t = 0.0; t < secs; t += 0.02) {
        w.tick(0.02, way, held: held, since: t);
      }
    }

    final a = w.asks(w.pane!);
    expect(w.cue, (word: 'Inhale', seconds: a[0].ceil(), change: false, next: 'Hold'));
    go(1.5, true);
    expect(w.cue, (word: 'Inhale', seconds: (a[0] - 1.5).ceil(), change: false, next: 'Hold'));
    go(a[0] - 1.2, true);
    expect(w.cue, (word: 'Hold', seconds: a[1].ceil(), change: true, next: 'Exhale'), reason: '${w.got}');
    // (it counts from its cue, before the hold is told and after)
    go(1.4, true);
    expect(w.cue, (word: 'Hold', seconds: a[1].ceil() - 1, change: false, next: 'Exhale'));
    go(0.5, true, held: true);
    expect(w.cue!.word, 'Hold');
    expect(w.cue!.change, isFalse);
    expect(w.cue!.seconds, inInclusiveRange(a[1].ceil() - 3, a[1].ceil() - 1));
    go(a[1] - 2, true, held: true);
    expect(w.cue, (word: 'Exhale', seconds: a[2].ceil(), change: true, next: 'Hold'));
    go(a[2] + 0.1, false);
    expect(w.cue!.word, 'Hold');
    go(a[3] + 0.1, false, held: true);
    expect(w.cue!.word, 'Inhale');
    expect(w.cue!.change, isTrue);
    expect(w.cue!.next, 'Hold');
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
