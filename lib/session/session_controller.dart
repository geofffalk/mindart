import 'dart:async';

import 'package:flutter/foundation.dart';

import '../config/flavor.dart';
import '../models/meditation.dart';
import '../models/meditation_segment.dart';
import '../services/audio_service.dart';
import '../widgets/paint_canvas.dart' show CanvasSnapshot;

enum PlayerState { loading, playing, paused, stopped }

/// Why the player is leaving a step (the view tidies its animations).
enum StepExit { completed, next, previous }

/// What the screen showing a session does at each turn of it. The session
/// keeps time, plays the voice and moves between steps; how a step looks is
/// the view's business.
abstract class SessionView {
  /// A step begins (also going back to it): reset what it shows and get it
  /// ready (load its paths, start its animations). Drawing steps get ready
  /// too, but their time and voice wait for the drawing.
  Future<void> enterStep(MeditationSegment step);

  /// The current step is being left.
  void leaveStep(StepExit how);

  /// Playback paused or resumed.
  void paused();
  void resumed(MeditationSegment step);

  /// This step can't end by itself yet (a place still to be chosen).
  bool waitsHere(MeditationSegment step);

  /// The last step has ended.
  void finished();
}

/// The drawings made in one session, by drawing number.
class SessionDrawings {
  /// The finished picture of each drawing (PNG, cropped).
  final Map<int, Uint8List> saved = {};
  final Map<int, String> names = {};
  /// The step each drawing was made at.
  final Map<int, int> step = {};
  /// The editable canvas, to carry on with it when its step comes again.
  final Map<int, CanvasSnapshot> canvas = {};
  final Map<int, List<Uint8List>> notes = {};

  /// Drawings to show over the body at [here]: made at an earlier drawing
  /// step, and no later drawing step reached yet. Worked out from the
  /// position, so going back brings a faded-out drawing back. Not on the
  /// drawing's own step: a drawing shows only where the meditation shows it
  /// (its paintbrush reopens it for editing).
  List<int> shownAt(Meditation m, int here) {
    final shown = <int>[];
    for (final k in saved.keys) {
      final made = step[k];
      if (made == null || made >= here) continue;
      final laterDrawingStep = Iterable.generate(here - made, (i) => made + 1 + i)
          .any((i) => m.segments[i].segmentType == SegmentType.recording);
      if (!laterDrawingStep) shown.add(k);
    }
    return shown..sort();
  }
}

/// The recording to play for a step's [name], or '' for none: Inner Lands
/// ships only its own recordings (assets/audio/innerlands/), so the original
/// meditations' (an old Journal entry's 0-8) are not asked for there - their
/// steps keep their words on screen and run their time.
String playableAudio(String name) =>
    Flavor.isInnerLands && name.isNotEmpty && !name.startsWith('innerlands/') ? '' : name;

/// One run through a meditation, with no UI: the step clock, the voice,
/// moving on when both the voice and the step's time are done, going back
/// and forward, pausing, and the drawings made on the way.
class SessionController extends ChangeNotifier {
  SessionController(this.meditation, this.view, {required this.paperAudio, this.waterAudio = false, AudioService? audio})
      : audio = audio ?? AudioService(),
        sessionTime = DateTime.now().millisecondsSinceEpoch;

  final Meditation meditation;
  final SessionView view;
  final AudioService audio;

  /// Inner Lands' Paper look plays its own recordings where it has them.
  final bool paperAudio;

  /// Its Deep Blue look the same.
  final bool waterAudio;

  /// Saved with the session's drawings.
  final int sessionTime;

  PlayerState _state = PlayerState.paused;
  PlayerState get state => _state;

  bool _hasStarted = false;
  bool get hasStarted => _hasStarted;

  int get position => meditation.cursorPosition;
  MeditationSegment get step => meditation.currentSegment;

  /// The one clock for the current step: paused and resumed with playback.
  /// Everything shown (countdown, progress bar) and the step's minimum
  /// duration are read from it, so nothing fights over the time.
  final Stopwatch _clock = Stopwatch();
  double get elapsed => _clock.elapsedMilliseconds / 1000.0;

  Timer? _timer;
  /// A step the person paces ([MeditationSegment.waitsForTap]): done, it
  /// waits for Continue, or the grace to run out.
  bool _waiting = false, _released = false;
  Timer? _grace;
  static Duration grace = const Duration(seconds: 60);
  bool get waitingForTap => _waiting;
  bool _audioFinished = false;
  bool _timerFinished = false;

  /// Each start of a step; callbacks from an earlier one are ignored.
  int _transaction = 0;
  bool _disposed = false;

  void _set(PlayerState s) {
    _state = s;
    notifyListeners();
  }

  void _resetClock() {
    _clock
      ..stop()
      ..reset();
  }

  /// Starts the current step.
  Future<void> play() async {
    _hasStarted = true;
    final segment = step;
    final id = ++_transaction;
    final drawing = segment.segmentType == SegmentType.recording;
    _endWait();
    _audioFinished = false;
    _timerFinished = false;
    // drawing steps wait for the drawing: no clock, no voice
    _set(drawing ? PlayerState.paused : PlayerState.playing);
    await view.enterStep(segment);
    if (drawing || _disposed) return;

    _startClock();
    final name = playableAudio(segment.audioFor(paper: paperAudio, water: waterAudio));
    if (name.isEmpty) {
      _audioDone();
      return;
    }
    audio.playAsset(name).then((ok) {
      if (_disposed || id != _transaction) return;
      if (!ok) {
        debugPrint('⚠️ Audio failed to load for segment ${segment.id}, proceeding without audio.');
        _audioDone();
      }
    });
    audio.onComplete(() {
      if (_disposed || id != _transaction) return;
      _audioDone();
    });
  }

  void _audioDone() {
    _audioFinished = true;
    notifyListeners();
    _checkDone();
  }

  void _checkDone() {
    if (_audioFinished && _timerFinished) complete();
  }

  void _startClock() {
    _timer?.cancel();
    _resetClock();
    _timerFinished = false;
    _clock.start();
    _watchClock();
  }

  /// Checks the clock for the end of the step's minimum duration.
  void _watchClock() {
    final duration = step.duration;
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(milliseconds: 200), (t) {
      if (_disposed) {
        t.cancel();
        return;
      }
      if (!_timerFinished && elapsed >= duration) {
        t.cancel();
        _clock.stop();
        _timerFinished = true;
        _checkDone();
      }
    });
  }

  /// The current step has ended: on to the next, or the end.
  void complete() {
    if (_disposed) return;
    // a choosing step waits for its place
    if (view.waitsHere(step)) return;
    // a step the person paces waits for them (or the long grace)
    if (step.waitsForTap && !_released) {
      if (!_waiting) {
        _waiting = true;
        _startGrace();
        notifyListeners();
      }
      return;
    }
    _endWait();
    view.leaveStep(StepExit.completed);
    _resetClock();
    _advance();
  }

  void _startGrace() {
    _grace?.cancel();
    _grace = Timer(grace, carryOn);
  }

  void _endWait() {
    _grace?.cancel();
    _grace = null;
    _waiting = false;
    _released = false;
  }

  /// Continue (a step the person paces): on to the next.
  void carryOn() {
    if (_disposed || !_waiting) return;
    _grace?.cancel();
    _released = true;
    complete();
  }

  void _advance() {
    if (meditation.move(1)) {
      play();
    } else {
      _set(PlayerState.stopped);
      // Quick Scan's recording carries its own bell (left to play out if the
      // last step was skipped); every other meditation ends with the bell,
      // after the voice is stopped
      // (Inner Lands has none of those recordings: it always rings its own)
      if (!meditation.audioEndsWithBell || Flavor.isInnerLands) {
        audio.stop();
        AudioService.playBell();
      }
      view.finished();
    }
  }

  /// Skip to the next step (from the last: the end).
  void next() {
    if (position >= meditation.totalSegments - 1) {
      complete();
      return;
    }
    audio.stop();
    _timer?.cancel();
    _endWait();
    view.leaveStep(StepExit.next);
    _resetClock();
    meditation.move(1);
    notifyListeners();
    play();
  }

  /// Back one step.
  void previous() {
    if (position <= 0) return;
    audio.stop();
    _timer?.cancel();
    _endWait();
    view.leaveStep(StepExit.previous);
    _resetClock();
    meditation.move(-1);
    notifyListeners();
    play();
  }

  void pause() {
    _timer?.cancel();
    _grace?.cancel();
    _clock.stop();
    audio.pause();
    view.paused();
    _set(PlayerState.paused);
  }

  void resume() {
    audio.resume();
    if (_waiting) _startGrace();
    if (!_timerFinished) {
      _clock.start();
      _watchClock();
    }
    view.resumed(step);
    _set(PlayerState.playing);
  }

  /// The drawing step's drawing was saved: on to the next step.
  void drawingDone() => _advance();

  @override
  void dispose() {
    _disposed = true;
    _timer?.cancel();
    _grace?.cancel();
    audio.dispose();
    super.dispose();
  }
}
