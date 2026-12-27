// Inner Lands' looks from the configs: defaults match the app as it was,
// and the breath's options change what's drawn.
import 'dart:io';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:mindart_flutter/models/body_model.dart';
import 'package:mindart_flutter/models/look.dart';
import 'package:mindart_flutter/widgets/breath_flow.dart';

void main() {
  test('an empty look is the app as it was', () {
    final m = MeditationLook.fromJson(const {});
    expect(m.turning, isTrue);
    expect(m.turnSeconds, 36);
    expect(m.mist, [const Color(0xFF2EE6FF), const Color(0xFF3D7BFF)]);
    expect(m.orb.size, 0.3);
    expect(m.orb.growSeconds, 1.25);
    expect(m.orb.holdCycles, isTrue);
    expect(m.breathSeconds, 10);
    expect(StepLook.fromJson(null).breath, isNull);
    const b = BreathLook();
    expect((b.enter, b.lungs, b.then, b.inColour, b.outColour), ('nostrils', true, 'body', 'chosen', 'place'));
  });

  test('a step look overrides only what it states', () {
    final s = StepLook.fromJson(const {
      'area': 'arms',
      'turning': false,
      'breath': {'then': 'place', 'enter': 'mouth'},
    });
    expect(s.area, 'arms');
    expect(s.turning, isFalse);
    expect(s.breath!.then, 'place');
    expect(s.breath!.enter, 'mouth');
    expect(s.breath!.lungs, isTrue, reason: 'unstated: default');
  });

  group('the breath', () {
    final body = BodyModel.fromJson(File('assets/innerlands/figures/woman/body.json').readAsStringSync());
    final place = Vec3(0, 0, 0.55 * body.top);
    BreathFrame at(double phase, BreathLook look, {Color? out = const Color(0xFFFF0000)}) => BreathFlow(
          phaseOf: () => phase,
          soothe: const Color(0xFF00FF00),
          old: const Color(0xFFFF0000),
          outColour: out,
          changeOf: () => 0,
          look: look,
        ).frame(body, 0, place);

    test("'body' diffuses through the whole body; 'place' flows to the place instead", () {
      expect(at(0.4, const BreathLook()).diffuse, isNotNull);
      final toPlace = at(0.4, const BreathLook(then: 'place'));
      expect(toPlace.diffuse, isNull);
      expect(toPlace.residual, 0);
      expect(toPlace.inside.whereType<BreathThread>(), isNotEmpty);
    });

    test('in at both nostrils, or one thread from the mouth', () {
      int threads(BreathLook l) => at(0.05, l).inside.whereType<BreathThread>().length;
      expect(threads(const BreathLook()), 2);
      expect(threads(const BreathLook(enter: 'mouth')), 1);
    });

    test('no lungs: no bronchial tree', () {
      expect(at(0.3, const BreathLook()).inside.whereType<BreathTree>(), isNotEmpty);
      expect(at(0.3, const BreathLook(lungs: false)).inside.whereType<BreathTree>(), isEmpty);
    });

    test("out 'none': nothing leaves on the breath out", () {
      expect(at(0.92, const BreathLook()).outside, isNotEmpty);
      expect(at(0.92, const BreathLook(outColour: 'none'), out: null).outside, isEmpty);
    });
  });

  test('the breathing guide: as long in as out by default; a longer out-breath when the look says (Breath: 4 in, 6 out)', () {
    const even = MeditationLook();
    expect(even.breathScale(0), closeTo(0.6, 1e-9));
    expect(even.breathScale(0.5), closeTo(1.4, 1e-9));
    expect(even.breathScale(1), closeTo(0.6, 1e-9));
    final longOut = MeditationLook.fromJson({'breathIn': 0.4});
    expect(longOut.breathIn, 0.4);
    expect(longOut.breathScale(0.4), closeTo(1.4, 1e-9), reason: 'full at 4 of 10 s');
    expect(longOut.breathScale(0.7), closeTo(1.0, 1e-9), reason: 'half way out at 7 s');
  });

  test('a step can make the chosen place answer its words: grow, and rise and fall with the breath (G4)', () {
    final l = StepLook.fromJson({'orb': {'grow': 1.3, 'pulse': 'breath'}});
    expect(l.orbGrow, 1.3);
    expect(l.orbPulse, isTrue);
    expect(StepLook.fromJson({}).orbGrow, 1);
    expect(StepLook.fromJson({}).orbPulse, isFalse);
  });

  test('rising mist: a part of the way per step (from, to), all of it by default', () {
    final whole = StepLook.fromJson({'rise': {'seconds': 10, 'delay': 2}});
    expect(whole.riseAt(0), 0);
    expect(whole.riseAt(7), closeTo(0.5, 1e-9));
    expect(whole.riseAt(30), 1);
    final part = StepLook.fromJson({'rise': {'seconds': 10, 'from': 0.2, 'to': 0.3}});
    expect(part.riseAt(0), closeTo(0.2, 1e-9));
    expect(part.riseAt(5), closeTo(0.25, 1e-9));
    expect(part.riseAt(10), closeTo(0.3, 1e-9));
  });

  test("Paper's wash follows a journey in parts where the glass mist is (neck after the hands)", () {
    expect(StepLook.onPaper(0.3), closeTo(0.396, 1e-9));
    expect(StepLook.onPaper(0.65), 0.8, reason: 'the mist leaving the hands: the wash waits');
    expect(StepLook.onPaper(0.75), closeTo(0.83, 1e-9));
    expect(StepLook.fromJson({'rise': {'seconds': 5, 'from': 0.2, 'to': 0.3}}).risesInParts, isTrue);
    expect(StepLook.fromJson({'rise': {'seconds': 5}}).risesInParts, isFalse);
  });
}
