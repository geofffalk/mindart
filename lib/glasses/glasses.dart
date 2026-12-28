import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import 'breath_follower.dart';

/// What the glasses' lights do during a step.
enum GlassesLights { dark, heart, guide }

/// A stretch of the day as the glasses saw it (The Day's Sky): [at], minutes
/// since midnight; [stir], 0 quiet .. 1 stirred up (null: worn, not known).
class DayMoment {
  final int at;
  final double? stir;
  const DayMoment(this.at, this.stir);
}

/// The BreathSense glasses, as the rest of the app knows them (Inner Lands
/// only). The real one (lib/services/glasses_online.dart) is BreathSense
/// itself, in lib/breathsense/; this has no Bluetooth in it, so Mind Art,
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

  /// The pulse and nose sensors are picking something up.
  bool get heartSensed;
  bool get breathSensed;
  int get bpm;

  /// Feeds [follower] with every breath line, until the returned function is
  /// called.
  VoidCallback follow(BreathFollower follower);

  /// Real heartbeats lately, oldest first: when, and the interval before (ms).
  List<(DateTime, int)> get beats;

  /// A meditation begins: the glasses' own signals (stress, held breath,
  /// prompts) keep quiet for at most [minutes], while they go on sensing.
  Future<void> beginMeditation(int minutes);
  Future<void> lights(GlassesLights mode, {int seconds = 60});
  Future<void> endMeditation();

  /// The day so far, and the times it was most stirred up (newest last).
  Future<List<DayMoment>> today();
  Future<List<DateTime>> stirredToday();

  /// BreathSense's own screens: live readings, history, checks, settings.
  Widget monitor();
}
