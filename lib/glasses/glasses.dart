import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import 'breath_follower.dart';

/// What the glasses' lights do during a step.
enum GlassesLights { breath, dark, heart, guide }

/// A stretch of the day as the glasses saw it (The Day's Sky): [at], minutes
/// since midnight; [stir], 0 quiet .. 1 stirred up (null: worn, not known).
class DayMoment {
  final int at;
  final double? stir;
  const DayMoment(this.at, this.stir);
}

/// The glasses, as the rest of the app knows them (Inner Lands
/// only). The real one (lib/services/glasses_online.dart) uses
/// the shared glasses_kit package; this has no Bluetooth in it, so Mind Art,
/// Inner Beasties and the tests need none.
///
/// Listeners hear of connecting, losing the glasses, and a sensor starting
/// or stopping; the breath and beats are read each frame.
abstract class Glasses extends ChangeNotifier {
  /// This app's glasses; null = this app has none.
  static Glasses? instance;

  /// The person has turned the glasses on in Settings.
  bool get enabled;
  Future<void> setEnabled(bool on);

  /// The glasses are here now.
  bool get connected;

  /// The glasses' section shows: they're here, or were a moment ago (a
  /// dropped link shouldn't make the menu jump).
  bool get present => _present;
  bool _present = false;
  Timer? _leaving;
  @protected
  void updatePresence() {
    if (connected) {
      _leaving?.cancel();
      _leaving = null;
      _present = true;
    } else if (!enabled) {
      _leaving?.cancel();
      _leaving = null;
      _present = false;
    } else if (_present) {
      _leaving ??= Timer(const Duration(seconds: 90), () {
        _leaving = null;
        _present = connected;
        notifyListeners();
      });
    }
  }

  /// What they're doing, in a few words ("Looking for your glasses...").
  String get status;

  /// They can't be looked for: the phone's Bluetooth is off.
  bool get bluetoothOff => false;

  /// The pulse and nose sensors are picking something up.
  bool get heartSensed;
  bool get breathSensed;

  /// Something is following the breath, and the nose sensor is hardly in it:
  /// the person should move it ([moveNosePiece]).
  bool get nosePieceOff => false;

  /// The same, whether or not anything follows the breath.
  bool get nosePieceFaint => nosePieceOff;
  static const moveNosePiece = 'Move the end of the nose sensor closer to your nostril opening';
  int get bpm;

  /// Feeds [follower] with every breath line, until the returned function is
  /// called.
  VoidCallback follow(BreathFollower follower);

  /// Fine control: games and drawing steered by the raw sensor, moment by
  /// moment (a FineFollower given to [follow]). The person can turn it off.
  bool get fineControl => false;
  Future<void> setFineControl(bool on) async {}

  /// How much a breath moves things, 0.5 to 2 (1 = a usual breath goes all
  /// the way).
  double get fineGain => 1;
  Future<void> setFineGain(double v) async {}

  /// Tuning it to the wearer: learn their usual breath afresh, then keep it
  /// (or [forgetBreath], and it goes on learning by itself).
  void learnBreath() {}
  void stopLearning() {}
  Future<bool> keepBreath() async => false;
  Future<void> forgetBreath() async {}
  bool get breathKept => false;

  /// Real heartbeats lately, oldest first: when, and the interval before (ms).
  List<(DateTime, int)> get beats;

  /// A breath activity opens (a meditation, an exercise, art, a game): the
  /// glasses go to breath tracking, their lights following the breath, with
  /// none of their own signals. [minutes]: the longest any dark stretch may
  /// last if the phone goes away.
  Future<void> beginActivity(int minutes);

  /// How soon a hold is told, 0 (as everywhere) to 1, for an activity made of
  /// holds; back to 0 when it ends. The engine's own setting, and what it
  /// costs: FineBreath.holdSensitivity.
  set holdSensitivity(double v) {}

  /// Listen for a sigh's small second breath in, for an activity made of them;
  /// off again when it ends: FineBreath.topUps.
  set topUps(bool on) {}

  /// What the lights do for now.
  Future<void> lights(GlassesLights mode, {int seconds = 60});

  /// It closes: the glasses go back to the mode they were in before it.
  Future<void> endActivity();

  /// The day so far, and the times it was most stirred up (newest last).
  Future<List<DayMoment>> today();
  Future<List<DateTime>> stirredToday();

  /// Its pages: live readings, history, checks, settings.
  Widget monitor();
}
