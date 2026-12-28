// Boxes drawn with the breath, and the standard exercises' timing.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:mindart_flutter/breathe/boxes.dart';
import 'package:mindart_flutter/breathe/boxes_screen.dart';
import 'package:mindart_flutter/breathe/canvas_art.dart';
import 'package:mindart_flutter/breathe/canvas_screen.dart';
import 'package:mindart_flutter/breathe/exercise_screen.dart';
import 'package:mindart_flutter/breathe/exercises.dart';

/// Breathes: [halves] are seconds in-and-held, out-and-held, in turn.
BoxDrawing breathe(List<double> halves, {double side = 4}) {
  final d = BoxDrawing(side: side);
  d.tick(0.1, false);
  var way = true;
  for (final h in halves) {
    for (var i = 0; i < (h * 60).round(); i++) {
      d.tick(1 / 60, way);
    }
    way = !way;
  }
  d.tick(1 / 60, way);
  return d;
}

void main() {
  test('even sides make a square: full marks, and it closes', () {
    final d = breathe([8, 8, 8, 8]);
    expect(d.done, hasLength(2));
    expect(d.done.map((b) => b.square), everyElement(100));
    final o = BoxDrawing.outline(d.done.first);
    expect((o.last - o.first).distance, lessThan(0.02));
  });

  test("a turn's own unsteadiness in the glasses costs nothing; a real one shows and costs", () {
    expect(breathe([8.3, 7.7]).done.single.square, 100);
    final early = breathe([6, 8]).done.single;
    expect(early.square, inInclusiveRange(70, 85));
    expect(early.top, closeTo(0.5, 0.02), reason: 'a narrow box');
    final late = breathe([8, 11]).done.single;
    expect(late.square, lessThan(75));
    expect(late.bottom, greaterThan(1.5), reason: 'it overshoots');
  });

  test('ordinary breathing draws no boxes; a sniff starts it again', () {
    expect(breathe([2.3, 2.5, 2.3, 2.5, 2.4, 2.6]).done, isEmpty);
  });

  test('size is chosen box by box, within limits', () {
    final d = BoxDrawing(side: 4);
    for (var i = 0; i < 10; i++) {
      d.bigger();
    }
    expect(d.side, 6);
    for (var i = 0; i < 10; i++) {
      d.smaller();
    }
    expect(d.side, 3);
    d.tick(0.1, false);
    d.tick(0.1, true); // begins at 3
    d.bigger();
    expect(d.sideNow, 3, reason: 'the one being drawn keeps its size');
  });

  test('good boxes in a row are worth more', () {
    expect(breathe([8, 8]).score, 100);
    expect(breathe([8, 8, 8, 8, 8, 8]).score, 330);
  });

  test('the exercises: parts add up, fullness runs smoothly from empty to full and back', () {
    for (final e in breathExercises) {
      expect(e.parts.fold<double>(0, (a, p) => a + p.$2), closeTo(e.length, 1e-9));
      var last = e.at(0).$3, most = 0.0;
      for (var t = 0.0; t < e.length * 2; t += 0.02) {
        final f = e.at(t).$3;
        expect((f - last).abs(), lessThan(0.03), reason: '${e.name} at $t');
        last = f;
        if (f > most) most = f;
      }
      expect(most, closeTo(1, 0.02));
      expect(e.full, lessThanOrEqualTo(7));
      expect(60 / e.length, lessThan(7), reason: 'none is quick');
    }
  });

  test('Comfortable Pause: four easy breaths, then the time beyond a usual breath out', () {
    final r = PauseRounds();
    void go(bool way, double s) {
      for (var i = 0; i < s * 60; i++) {
        r.tick(1 / 60, way);
      }
    }

    go(true, 2);
    for (var i = 0; i < 4; i++) {
      go(false, 2.5);
      go(true, 2);
    }
    expect(r.armed, isTrue);
    expect(r.pauses, isEmpty);
    go(false, 11);
    expect(r.pausing, closeTo(8.5, 0.1));
    go(true, 2);
    expect(r.pauses.single, closeTo(8.5, 0.1));
    expect(r.armed, isFalse, reason: 'easy breaths before the next');
  });

  test('Breath Canvas: a real minute of breathing makes one mark a breath, each coloured by its breath out', () {
    final c = BreathCanvas();
    final lines = [for (final l in File('test/fixtures/breathe_normal.txt').readAsLinesSync()) int.parse(l.split(',')[2])];
    for (final p in lines) {
      c.tick(0.1, p == 0 ? null : p == 1);
    }
    expect(c.marks.length, inInclusiveRange(10, 12));
    for (final m in c.marks) {
      expect(m.outFor, inInclusiveRange(1.8, 3.8));
    }
    expect(c.marks.any((m) => m.even), isTrue);
    expect(breathColour(2, paper: false), isNot(breathColour(4, paper: false)));
  });

  test('Stained Glass: the panes fill each shape, one breath each, and then it is full', () {
    for (final s in GlassShape.values) {
      expect(CanvasPainter.panes(s), hasLength(BreathCanvas.glassPanes));
    }
    final c = BreathCanvas(style: CanvasStyle.glass);
    for (var i = 0; i < 60; i++) {
      for (var k = 0; k < 40; k++) {
        c.tick(0.1, k < 20);
      }
    }
    expect(c.marks, hasLength(BreathCanvas.glassPanes));
    expect(c.full, isTrue);
  });

  for (final (name, page) in <(String, Widget)>[
    ('Breath Canvas', const CanvasScreen()),
    ('Breath Boxes', const BoxesScreen()),
    ('Comfortable Pause', const PauseScreen()),
    ('Box Breathing', ExerciseScreen(exercise: breathExercises[3])),
  ]) {
    for (final size in const [Size(360, 640), Size(640, 360)]) {
      testWidgets('$name fits a small phone ${size.width > size.height ? 'on its side' : 'upright'}', (tester) async {
        SharedPreferences.setMockInitialValues({});
        tester.binding.defaultBinaryMessenger.setMockMessageHandler(
            'dev.flutter.pigeon.wakelock_plus_platform_interface.WakelockPlusApi.toggle',
            (m) async => const StandardMessageCodec().encodeMessage(<Object?>[]));
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(MaterialApp(home: page));
        for (var i = 0; i < 10; i++) {
          await tester.pump(const Duration(milliseconds: 100));
        }
        expect(find.text(name), findsWidgets);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox());
      });
    }
  }
}
