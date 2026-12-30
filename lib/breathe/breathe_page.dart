import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../config/flavor.dart';
import '../config/theme.dart';
import '../glasses/fine_follower.dart';
import '../glasses/glasses.dart';
import '../models/visual_theme.dart';
import '../widgets/space_backdrop.dart';
import 'breath_cue.dart';

Color get pageInk => Look.light ? AppTheme.inkText : Colors.white;
Color get onAccent => Look.light ? Colors.white : const Color(0xFF06202B);

/// What's behind a page: the look's paper. (Inner Beasties' pages stand on
/// their own, kids_paper.dart.)
BoxDecoration? pageBack(BuildContext context) => Flavor.isKids
    ? null
    : BoxDecoration(
        gradient: AppTheme.getBackgroundGradient(AppVisualTheme.pencil),
        image: AppTheme.paperTextureFor(context),
      );

/// A page led by the breath: follows the glasses while it's open (they go to
/// breath tracking, and back to their own mode after), keeps the phone awake, and tells the page the breath's
/// direction each frame.
mixin BreathLed<T extends StatefulWidget> on State<T>, SingleTickerProviderStateMixin<T> {
  final breath = FineFollower();
  VoidCallback? _unfollow;
  Ticker? _ticker;
  Duration _last = Duration.zero;
  bool paused = false;

  /// The wearer's own breath is being read now.
  bool get sensed => breath.live;

  /// [breathingIn]: null when no breath is sensed.
  void onBreath(double dt, bool? breathingIn);

  /// Where nothing is asked for: the breath as it is, and [note] what it does.
  BreathCue ownBreath(String note) => !sensed
      ? const BreathCue(BreathCue.waiting, compact: true)
      : BreathCue(!breath.moving ? 'Holding' : (breath.breathingIn ? 'Breathing in' : 'Breathing out'), compact: true, note: note);

  /// A heartbeat, [ms] after the one before.
  void onHeartbeat(double ms) {}

  /// How soon a hold is told (0 to 1): only an activity made of holds asks for
  /// it sooner, as it is then a little less sure.
  double get holdSensitivity => 0;

  /// It is made of sighs: a breath in, a small one more, and out.
  bool get topUps => false;

  /// What the glasses' lights do while this is open.
  GlassesLights get glassesLights => GlassesLights.breath;

  /// 1 at a heartbeat, falling away after it.
  double beatGlow = 0;
  bool get heartSensed => Glasses.instance?.heartSensed ?? false;
  DateTime? _lastBeat;

  void _hearts(double dt) {
    beatGlow *= math.exp(-dt / 0.22);
    final beats = Glasses.instance?.beats ?? const [];
    if (beats.isEmpty) return;
    final last = _lastBeat;
    _lastBeat = beats.last.$1;
    if (last == null) return; // (those from before it opened aren't its own)
    for (final (at, ms) in beats) {
      if (!at.isAfter(last)) continue;
      beatGlow = 1;
      if (!paused) onHeartbeat(ms.toDouble());
    }
  }

  @override
  void initState() {
    super.initState();
    WakelockPlus.enable();
    _unfollow = Glasses.instance?.follow(breath);
    Glasses.instance?.beginActivity(45).then((_) {
      if (mounted && glassesLights != GlassesLights.breath) Glasses.instance?.lights(glassesLights);
    });
    if (holdSensitivity > 0) Glasses.instance?.holdSensitivity = holdSensitivity;
    if (topUps) Glasses.instance?.topUps = true;
    _ticker = createTicker((e) {
      final dt = math.min(0.1, (e - _last).inMicroseconds / 1e6);
      _last = e;
      breath.tick(dt);
      _hearts(dt);
      if (!paused) onBreath(dt, breath.live ? breath.breathingIn : null);
      if (mounted) setState(() {});
    })
      ..start();
  }

  @override
  void dispose() {
    _ticker?.dispose();
    _unfollow?.call();
    if (_unfollow != null) Glasses.instance?.endActivity();
    WakelockPlus.disable();
    super.dispose();
  }
}

/// A plain page in the look in use: a title, a way back, and the rest.
class BreathePage extends StatelessWidget {
  final String title;
  final Widget? trailing;
  final Widget child;
  const BreathePage({super.key, required this.title, this.trailing, required this.child});

  @override
  Widget build(BuildContext context) {
    final page = Scaffold(
      backgroundColor: Colors.transparent,
      body: Container(
        decoration: pageBack(context),
        child: SafeArea(
          child: Column(children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 4, 18, 4),
              child: Row(children: [
                BackButton(color: pageInk),
                Expanded(
                    child: Text(title,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context)
                            .textTheme
                            .titleLarge
                            ?.copyWith(color: pageInk, fontWeight: FontWeight.w600))),
                if (trailing != null) trailing!,
              ]),
            ),
            Expanded(child: child),
          ]),
        ),
      ),
    );
    return Look.glass ? SpaceBackdrop(child: page) : page;
  }
}

/// A picture with its controls under it; on its side, beside it (scrolling if
/// they must).
class PictureAndControls extends StatelessWidget {
  final Widget picture;
  final List<Widget> controls;
  const PictureAndControls({super.key, required this.picture, required this.controls});

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
        if (box.maxWidth > box.maxHeight) {
          return Row(children: [
            Expanded(child: picture),
            SizedBox(
              width: box.maxWidth * 0.46,
              child: Center(child: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: controls))),
            ),
          ]);
        }
        return Column(children: [Expanded(child: picture), ...controls]);
      });
}
