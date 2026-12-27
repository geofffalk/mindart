// CHARACTERISATION of the player's session rules (before refactoring it):
// when a step moves on, pausing, a choosing step waiting for its place, and
// which recording each step plays. The step clock is a real Stopwatch, so
// these tests wait in real time (runAsync) while fake time drives the timers.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mindart_flutter/config/flavor.dart';
import 'package:mindart_flutter/models/meditation_segment.dart';
import 'package:mindart_flutter/services/meditation_service.dart';
import 'package:mindart_flutter/session/session_controller.dart';

import 'support/player_harness.dart';

/// Lets [seconds] of real time pass, pumping frames and timers meanwhile.
Future<void> wait(WidgetTester tester, double seconds) async {
  final end = DateTime.now().add(Duration(milliseconds: (seconds * 1000).round()));
  while (DateTime.now().isBefore(end)) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
    await tester.pump(const Duration(milliseconds: 250));
  }
}

void main() {
  testWidgets('a step moves on only once its voice AND its time are done', (tester) async {
    // Emotions: step 1 lasts 9 s, step 2 11 s
    await openPlayer(tester, 6);
    expect(stepNumber(tester), 1);
    await wait(tester, 9.6); // time done, voice still speaking
    expect(stepNumber(tester), 1);
    FakeAudio.last!.finish(); // now both
    await settle(tester);
    expect(stepNumber(tester), 2);
    FakeAudio.last!.finish(); // voice done at once, time not yet
    await wait(tester, 1);
    expect(stepNumber(tester), 2);
  }, timeout: const Timeout(Duration(minutes: 2)));

  testWidgets('paused, the step clock and the voice stop', (tester) async {
    await openPlayer(tester, 6);
    FakeAudio.last!.finish();
    await tapIcon(tester, Icons.pause);
    expect(find.byIcon(Icons.play_arrow), findsWidgets);
    expect(FakeAudio.last!.paused, isTrue);
    await wait(tester, 9.6); // longer than the step: still there
    expect(stepNumber(tester), 1);
    await tapIcon(tester, Icons.play_arrow);
    expect(FakeAudio.last!.paused, isFalse);
    expect(find.byIcon(Icons.pause), findsWidgets);
    expect(stepNumber(tester), 1);
  }, timeout: const Timeout(Duration(minutes: 2)));

  testWidgets('a choosing step waits for its place, then moves on by itself', (tester) async {
    // Transformation - Short: step 2 is the locating step (22 s)
    await openPlayer(tester, 7);
    await tapIcon(tester, Icons.skip_next);
    expect(stepNumber(tester), 2);
    FakeAudio.last!.finish();
    await wait(tester, 22.6);
    expect(stepNumber(tester), 2, reason: 'no place chosen: it waits');
    await holdOnFigure(tester);
    expect(stepNumber(tester), 3);
  }, timeout: const Timeout(Duration(minutes: 2)));

  for (final (name, flavor, look) in [
    ('Mind Art', AppFlavor.mindart, InnerLandsLook.space),
    ('Inner Lands Paper', AppFlavor.innerlands, InnerLandsLook.paper),
    ('Inner Lands Space', AppFlavor.innerlands, InnerLandsLook.space),
  ]) {
    testWidgets('$name: each step plays its own recording', (tester) async {
      // (Inner Lands ships none of the originals' recordings: their steps
      // play nothing there; its own meditations play theirs)
      final il = flavor == AppFlavor.innerlands;
      for (final id in [0, 2, 7, if (il) 33]) {
        final info = MeditationService.loaded!.byId(id)!;
        final m = (await tester.runAsync(() => MeditationService().loadMeditation(info)))!;
        await openPlayer(tester, id, flavor: flavor, look: look);
        final audio = FakeAudio.last!;
        final paper = look == InnerLandsLook.paper && il;
        String voice(MeditationSegment s) => playableAudio(s.audioFor(paper: paper));
        if (voice(m.segments.first).isNotEmpty) {
          await settleUntil(tester, () => audio.played.isNotEmpty, step: const Duration(milliseconds: 16));
        }
        for (var i = 1; i < m.segments.length; i++) {
          final before = audio.played.length;
          await tapIcon(tester, Icons.skip_next);
          // its recording starts once the step is ready (drawing steps: none)
          if (m.segments[i].segmentType != SegmentType.recording && voice(m.segments[i]).isNotEmpty) {
            await settleUntil(tester, () => audio.played.length > before, step: const Duration(milliseconds: 16));
          } else {
            await settle(tester);
          }
        }
        // drawing steps wait for the brush: no recording is started there
        final want = [
          for (final s in m.segments)
            if (s.segmentType != SegmentType.recording && voice(s).isNotEmpty) voice(s),
        ];
        if (il && id < 9) expect(want, isEmpty);
        expect(audio.played, want);
        await tester.pumpWidget(const SizedBox());
      }
    }, timeout: const Timeout(Duration(minutes: 2)));
  }
}
