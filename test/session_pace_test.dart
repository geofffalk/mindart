// A step the person paces (review #24; Inner Lands' Explore and Envision):
// done, it waits for Continue, and goes on by itself only after the grace.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mindart_flutter/models/meditation.dart';
import 'package:mindart_flutter/models/meditation_segment.dart';
import 'package:mindart_flutter/session/session_controller.dart';
import 'package:mindart_flutter/services/meditation_service.dart';

import 'support/player_harness.dart' show FakeAudio;

class _View implements SessionView {
  final entered = <String>[];
  @override
  Future<void> enterStep(MeditationSegment step) async => entered.add(step.description);
  @override
  void leaveStep(StepExit how) {}
  @override
  void paused() {}
  @override
  void resumed(MeditationSegment step) {}
  @override
  bool waitsHere(MeditationSegment step) => false;
  @override
  void finished() {}
}

Map<String, dynamic> _step(String words, {bool tap = false}) =>
    {'description': words, 'segmentName': 'focusing', 'duration': 0, if (tap) 'advance': 'tap'};

void main() {
  Meditation meditation() => Meditation.fromJson({
        'id': 99,
        'title': 'Test',
        'segments': [_step('one', tap: true), _step('two'), _step('three')],
      });

  testWidgets('a paced step waits for Continue', (tester) async {
    final view = _View();
    final s = SessionController(meditation(), view, paperAudio: false, audio: FakeAudio());
    addTearDown(s.dispose);
    await s.play();
    await tester.pump(const Duration(seconds: 5));
    expect(s.position, 0, reason: 'waits, though its time is done');
    expect(s.waitingForTap, isTrue);
    s.carryOn();
    await tester.pump(const Duration(milliseconds: 300));
    expect(s.position, greaterThanOrEqualTo(1));
    expect(view.entered.take(2), ['one', 'two']);
  });

  testWidgets('a paced step goes on by itself after the grace; paused, the grace waits too', (tester) async {
    final was = SessionController.grace;
    SessionController.grace = const Duration(seconds: 3);
    addTearDown(() => SessionController.grace = was);
    final s = SessionController(meditation(), _View(), paperAudio: false, audio: FakeAudio());
    addTearDown(s.dispose);
    await s.play();
    await tester.pump(const Duration(seconds: 1));
    expect(s.waitingForTap, isTrue);
    s.pause();
    await tester.pump(const Duration(seconds: 10));
    expect(s.position, 0, reason: 'paused: no grace running');
    s.resume();
    await tester.pump(const Duration(seconds: 4));
    expect(s.position, greaterThanOrEqualTo(1));
  });

  test('paced steps: reflective ones in Explore/Envision only; breathing, the originals and timed protocols stay timed', () {
    var paced = 0;
    for (final info in MeditationService.loaded!.meditations) {
      final m = Meditation.fromJson(jsonDecode(File(info.assetPath).readAsStringSync()) as Map<String, dynamic>);
      for (final step in m.segments.where((s) => s.waitsForTap)) {
        paced++;
        expect(info.id, greaterThanOrEqualTo(9), reason: '${info.title}: the originals are never paced');
        expect([SegmentType.scanning, SegmentType.focusing, SegmentType.opening], contains(step.segmentType),
            reason: '${info.title}: ${step.description}');
      }
      if ({13, 17, 18, 19, 21}.contains(info.id)) {
        expect(m.segments.where((s) => s.waitsForTap), isEmpty, reason: '${info.title} stays timed');
      }
    }
    expect(paced, greaterThan(50));
  });
}
