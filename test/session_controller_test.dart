// The session on its own (no screen): moving between steps, drawing steps,
// a step waiting for its place, and the end.
import 'package:flutter_test/flutter_test.dart';
import 'package:mindart_flutter/models/meditation.dart';
import 'package:mindart_flutter/models/meditation_segment.dart';
import 'package:mindart_flutter/services/audio_service.dart';
import 'package:mindart_flutter/services/meditation_service.dart';
import 'package:mindart_flutter/session/session_controller.dart';

import 'support/player_harness.dart' show FakeAudio;

class _View implements SessionView {
  final List<String> log = [];
  bool waiting = false;
  @override
  Future<void> enterStep(MeditationSegment step) async => log.add('enter ${step.segmentType.name}');
  @override
  void leaveStep(StepExit how) => log.add('leave ${how.name}');
  @override
  void paused() => log.add('paused');
  @override
  void resumed(MeditationSegment step) => log.add('resumed');
  @override
  bool waitsHere(MeditationSegment step) => waiting;
  @override
  void finished() => log.add('finished');
}

Future<Meditation> _load(int id) async {
  TestWidgetsFlutterBinding.ensureInitialized();
  return MeditationService().loadMeditation(MeditationService.loaded!.byId(id)!);
}

void main() {
  setUp(() => AudioService.debugNoBell = true);
  tearDown(() => AudioService.debugNoBell = false);

  test('next and previous move one step, within the meditation', () async {
    final m = await _load(0); // Quick Scan: 5 steps
    final view = _View();
    final audio = FakeAudio();
    final s = SessionController(m, view, paperAudio: false, audio: audio);
    await s.play();
    expect(s.position, 0);
    expect(s.state, PlayerState.playing);
    s.previous(); // at the start: nothing
    expect(s.position, 0);
    s.next();
    await pumpEventQueue();
    expect(s.position, 1);
    expect(audio.played, ['relax1_1', 'relax1_2']);
    s.previous();
    await pumpEventQueue();
    expect(s.position, 0);
    expect(view.log, contains('leave previous'));
    s.dispose();
  });

  test('a drawing step waits: no voice, paused', () async {
    final m = await _load(7);
    final at = m.segments.indexWhere((x) => x.segmentType == SegmentType.recording);
    m.move(at);
    final audio = FakeAudio();
    final s = SessionController(m, _View(), paperAudio: false, audio: audio);
    await s.play();
    expect(s.state, PlayerState.paused);
    expect(audio.played, isEmpty);
    s.drawingDone();
    await pumpEventQueue();
    expect(s.position, at + 1);
    s.dispose();
  });

  test('a step waiting for its place does not end; then it does', () async {
    final m = await _load(7);
    final view = _View()..waiting = true;
    final s = SessionController(m, view, paperAudio: false, audio: FakeAudio());
    await s.play();
    s.complete();
    expect(s.position, 0);
    view.waiting = false;
    s.complete();
    await pumpEventQueue();
    expect(s.position, 1);
    expect(view.log, contains('leave completed'));
    s.dispose();
  });

  test('skipping past the last step finishes, once', () async {
    final m = await _load(0);
    m.move(m.totalSegments - 1);
    final view = _View();
    final s = SessionController(m, view, paperAudio: false, audio: FakeAudio());
    await s.play();
    s.next();
    expect(s.state, PlayerState.stopped);
    expect(view.log.where((e) => e == 'finished'), hasLength(1));
    s.dispose();
  });

  test('Inner Lands Paper plays its own recordings where it has them', () async {
    final m = await _load(0);
    final audio = FakeAudio();
    final s = SessionController(m, _View(), paperAudio: true, audio: audio);
    await s.play();
    expect(audio.played, [m.segments.first.audioFor(paper: true)]);
    s.dispose();
  });
}
