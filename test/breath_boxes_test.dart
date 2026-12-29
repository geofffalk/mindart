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
import 'package:mindart_flutter/breathe/fine_control_screen.dart';
import 'package:mindart_flutter/breathe/flame.dart';
import 'package:mindart_flutter/breathe/flame_screen.dart';
import 'package:mindart_flutter/breathe/heart_art.dart';
import 'package:mindart_flutter/breathe/heart_exercises.dart';
import 'package:mindart_flutter/breathe/heart_screen.dart';
import 'package:mindart_flutter/breathe/tidemarks.dart';
import 'package:mindart_flutter/breathe/tidemarks_screen.dart';
import 'package:mindart_flutter/games/breeze_screen.dart';
import 'package:mindart_flutter/glasses/breath_follower.dart';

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

  group('Breath Fractal', () {
    /// How different two pictures are, 0 (the same) .. 1.
    double apart(List<int> a, List<int> b) {
      var sum = 0.0, all = 0.0;
      for (var i = 3; i < a.length; i += 4) {
        sum += (a[i] - b[i]).abs();
        all += a[i] + b[i];
      }
      return all == 0 ? 0 : sum / all;
    }

    test('it moves with the breath being taken, all the way through it', () {
      final f = BreathFlame(paper: false, side: 160);
      for (final (i, o) in const [(3.0, 4.0), (2.5, 5.0), (3.5, 3.0)]) {
        f.add(BreathMark(i, o));
      }
      List<int> after(double seconds, void Function(double t) breathe) {
        for (var t = 0.0; t < seconds; t += 1 / 30) {
          breathe(t);
          f.run(1 / 30, 20000);
        }
        return f.pixels();
      }

      after(2, (_) => f.live(1, 0));
      var was = after(0.5, (_) => f.live(1, 0));
      // still: hardly changes
      final still = apart(was, after(0.7, (_) => f.live(1, 0)));
      was = f.pixels();
      for (var part = 0; part < 4; part++) {
        final now = after(0.7, (t) => f.live(1.2 + part * 0.7 + t, 0));
        expect(apart(was, now), greaterThan(still * 1.5), reason: 'in, part $part (still: $still)');
        was = now;
      }
      for (var part = 0; part < 5; part++) {
        final now = after(0.7, (t) => f.live(4, 1.3 + part * 0.7 + t));
        expect(apart(was, now), greaterThan(still * 1.5), reason: 'out, part $part (still: $still)');
        was = now;
      }
    });

    test('even breathing makes a whole figure, never a speck; near breaths make near figures', () {
      double covered(List<int> px) => [for (var i = 3; i < px.length; i += 4) if (px[i] > 20) 1].length / (px.length / 4);
      for (final (i, o) in const [(4.0, 6.0), (5.0, 5.0), (2.0, 2.5), (3.0, 8.0)]) {
        final px = BreathFlame.large((BreathFlame.recipeOf([for (var k = 0; k < 6; k++) BreathMark(i, o, even: k > 0)], paper: false), 6, false, 160));
        expect(covered(px), greaterThan(0.12), reason: 'in $i out $o');
      }
      List<int> made(double o) => BreathFlame.large(
          (BreathFlame.recipeOf([const BreathMark(3, 4), const BreathMark(3, 5), BreathMark(3, o)], paper: false), 3, false, 160));
      expect(apart(made(4), made(4.15)), lessThan(apart(made(4), made(6.5))));
    });

    test('completing keeps the figure on the screen, the breath under way included', () {
      final f = BreathFlame(paper: false, side: 160);
      for (final (i, o) in const [(3.0, 4.0), (2.5, 5.0), (3.5, 3.0), (4.0, 6.0)]) {
        f.add(BreathMark(i, o));
      }
      f.live(4, 5);
      for (var i = 0; i < 240; i++) {
        f.run(1 / 60, 8000);
      }
      final kept = BreathFlame.large((f.recipe, f.turns, false, 160));
      final other = BreathFlame.large((BreathFlame.recipeOf(const [BreathMark(2, 7), BreathMark(5, 2)], paper: false), f.turns, false, 160));
      expect(apart(f.pixels(), kept), lessThan(apart(f.pixels(), other) * 0.6));
    });

    test('real recorded breathing keeps it going, breath after breath', () {
      final f = BreathFlame(paper: true, side: 120);
      final c = BreathCanvas();
      for (final l in File('test/fixtures/breathe_normal.txt').readAsLinesSync()) {
        final p = int.parse(l.split(',')[2]);
        if (c.tick(0.1, p == 0 ? null : p == 1)) f.add(c.marks.last);
        if (c.now case (final i, final o)) f.live(i, o);
        f.run(0.1, 2000);
      }
      expect(f.marks.length, greaterThanOrEqualTo(10));
      expect(f.pixels().any((v) => v > 0), isTrue);
    });
  });

  test('Heart Art: four real minutes of heart and breath, a mark for every beat', () {
    for (final style in HeartStyle.values) {
      final a = HeartArt(style: style), f = BreathFollower();
      var now = 0.0, beats = 0;
      for (final l in File('test/fixtures/heart_and_breath.txt').readAsLinesSync()) {
        final x = l.split(',');
        while (now < double.parse(x[0])) {
          f.tick(1 / 60);
          now += 1 / 60;
        }
        if (x[1] == 'B') {
          f.line(phase: int.parse(x[2]), flow: 0, unworn: false);
        } else {
          beats++;
          a.beat(double.parse(x[2]), breathingIn: f.breathingIn, at: f.phase);
        }
      }
      expect(beats, greaterThan(200));
      expect(a.beats, beats, reason: '${style.label} has them all');
      expect(a.breaths, greaterThan(20));
      // its own usual: both quicker and slower ones show
      expect(a.paces.any((p) => p > 0.4) && a.paces.any((p) => p < -0.4), isTrue);
    }
  });

  test('Tidemarks: longer breaths in spread wider; every stain stays on the sheet; it fills', () {
    expect(Tidemarks.reach(5), greaterThan(Tidemarks.reach(2) * 1.3));
    final t = Tidemarks();
    for (var i = 0; i < 40; i++) {
      for (var k = 0; k < 25 + 10 * (i % 4); k++) {
        t.tick(0.1, true);
      }
      for (var k = 0; k < 20 + 12 * (i % 5); k++) {
        t.tick(0.1, false);
      }
    }
    expect(t.full, isTrue);
    expect(t.stains, hasLength(Tidemarks.most));
    for (final s in t.stains) {
      expect(s.at.dx, inInclusiveRange(0.1, 0.9));
      expect(s.at.dy, inInclusiveRange(0.1, 0.9));
    }
    expect({for (final s in t.stains) s.colourOn(paper: true)}.length, greaterThan(3));
  });

  test('Tidemarks: one breath, one colour; it spreads on the way in and draws back on the way out', () {
    final t = Tidemarks();
    void go(bool way, double s, [void Function()? each]) {
      for (var i = 0; i < s * 60; i++) {
        t.tick(1 / 60, way);
        each?.call();
      }
    }

    go(false, 1);
    go(true, 3);
    go(false, 6);
    var last = 0.0;
    go(true, 3, () {
      expect(t.stains.last.shown, greaterThanOrEqualTo(last - 1e-9));
      last = t.stains.last.shown;
    });
    final colour = t.stains.last.colourOn(paper: true), wide = last;
    go(false, 5, () {
      expect(t.stains.last.colourOn(paper: true), colour);
      expect(t.stains.last.shown, lessThanOrEqualTo(last + 1e-9));
      last = t.stains.last.shown;
    });
    expect(last, lessThan(wide * 0.45), reason: 'well back');
    expect(t.stains.last.radius, closeTo(wide, 1e-9), reason: 'the mark stays where the breath in ended');
    expect(t.stains.last.mark, inInclusiveRange(0.6, 1), reason: 'its line has come up');
  });

  test('Tidemarks: rose and yellow come of an easy shorter breath out, blue and violet of long ones, in both looks', () {
    for (final paper in [true, false]) {
      double hue(double out) {
        final t = Tidemarks();
        for (final (way, s) in [(true, 4.0), (false, out), (true, 1.0)]) {
          for (var x = 0.0; x < s; x += 1 / 60) {
            t.tick(1 / 60, way);
          }
        }
        return HSVColor.fromColor(t.stains.last.colourOn(paper: paper)).hue;
      }

      expect(hue(2.5), lessThan(20), reason: 'rose');
      expect(hue(3.4), inInclusiveRange(40, 55), reason: 'yellow');
      expect(hue(4.8), inInclusiveRange(125, 145), reason: 'green');
      expect(hue(7), inInclusiveRange(200, 215), reason: 'blue');
      expect(hue(9.2), inInclusiveRange(245, 260), reason: 'violet');
    }
  });

  test('Tidemarks: the line comes up slowly as the edge dries; and no water is ever cut off, however the phone is turned', () {
    final t = Tidemarks()..page = const Size(1, 1.6);
    void go(bool way, double s, [void Function(double)? each]) {
      for (var i = 0; i < s * 60; i++) {
        t.tick(1 / 60, way);
        each?.call(i / 60);
      }
    }

    go(false, 1);
    for (var n = 0; n < 12; n++) {
      go(true, 3 + (n * 1.7) % 5);
      var last = 0.0;
      go(false, 4, (s) {
        final now = t.stains.last.mark;
        expect(now - last, inInclusiveRange(-1e-9, 0.02), reason: 'never sudden');
        if (s < 0.6) expect(now, lessThan(0.15), reason: 'still wet at first');
        last = now;
      });
      expect(last, greaterThan(0.45));
      void seen(String how) {
        final v = t.view.inflate(0.03);
        for (final s in t.stains) {
          final all = Rect.fromCircle(center: s.at, radius: s.radius * 1.25);
          expect(v.contains(all.topLeft) && v.contains(all.bottomRight), isTrue, reason: '$how, breath $n: $all in $v');
        }
      }

      seen('upright');
      t.page = const Size(1.9, 1);
      go(false, 0.1);
      expect(t.view.width / t.view.height, closeTo(1.9, 0.01));
      seen('on its side');
      t.page = const Size(1, 1.6);
      go(false, 0.1);
    }
  });

  test('the shortest breaths a faint rose, never blood; no other red or orange', () {
    for (final paper in [true, false]) {
      for (var s = 0.0; s < 12; s += 0.1) {
        final c = HSVColor.fromColor(breathColour(s, paper: paper));
        if (s > 2.2) expect(c.hue, inInclusiveRange(40, 290), reason: '$s s');
        if (s <= 1.6) expect(c.saturation, lessThan(0.4), reason: '$s s');
      }
    }
  });

  test('Breathing by Heart counts four in and six out; Feeling the Beat allows for a missed beat', () {
    final h = ByHeart();
    final said = <String>[];
    for (var i = 0; i < 11; i++) {
      said.add('${h.inward ? 'in' : 'out'}${h.count}');
      h.add();
    }
    expect(said, ['in1', 'in2', 'in3', 'in4', 'out1', 'out2', 'out3', 'out4', 'out5', 'out6', 'in1']);
    final b = BeatCount()..start();
    for (var i = 1; i <= 250; i++) {
      if (i % 9 == 0 && i != 90) b.beat(900); // (one of them missed)
      b.tick(0.1);
    }
    expect(b.counting, isFalse);
    expect(b.truly, 28);
  });

  test('in the tunnel the box just closed goes well inside the one being drawn, and each before it further', () {
    expect(BoxesPainter.tunnelSize(0), 1);
    expect(BoxesPainter.tunnelSize(1), lessThan(0.65));
    for (var i = 0.0; i < 8; i += 0.1) {
      expect(BoxesPainter.tunnelSize(i + 0.1), lessThan(BoxesPainter.tunnelSize(i)));
    }
  });

  for (final (name, page) in <(String, Widget)>[
    ('Breath Fractal', const FlameScreen()),
    ('Tidemarks', const TidemarksScreen()),
    ('Fine control', const FineControlScreen()),
    ('Barely a Breeze', const BreezeScreen()),
    ('Heart Art', const HeartScreen()),
    ('Breathing by Heart', const ByHeartScreen()),
    ('Feeling the Beat', const FeelBeatScreen()),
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
