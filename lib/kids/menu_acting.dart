import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'beastie_arms.dart';

/// On the menu each beastie acts out its exercise in a slow loop (user: all
/// standing alike "looks lame"), so a child sees what a card is before
/// reading it. None is a feeling's pose (no hands on hips, none on the
/// head), and the faces stay as they are. [t]: seconds into the menu's
/// 5-second loop; every motion repeats a whole number of times in it.
enum MenuAct { wave, pat, belly, sway, rise, squeeze, branches, present }

const _loop = 5.0;

double _wave(double t, int times) => math.sin(2 * math.pi * times * t / _loop);

ArmPose _p(double ax, double ay, double bx, double by, double cx, double cy) =>
    ArmPose(Offset(ax, ay), Offset(bx, by), Offset(cx, cy));

ArmPose _shift(ArmPose p, Offset by) => ArmPose(p.c1 + by * 0.3, p.c2 + by * 0.7, p.end + by);

/// At ease, a little out from the sides (as [ArmsPose.ease]).
final _ease = _p(24, 16, 46, 34, 64, 26);

ArmsPose menuArms(MenuAct act, double t) {
  switch (act) {
    // Check-in: one arm up, waving hello
    case MenuAct.wave:
      final up = _shift(_p(30, 4, 52, -30, 44, -82), Offset(18 * _wave(t, 4), 0));
      return ArmsPose(_ease, up);
    // Where does it live?: a hand patting its own tummy
    case MenuAct.pat:
      final rest = _p(70, 30, 66, 50, 4, 62);
      return ArmsPose(rest, _shift(rest, Offset(0, -9 * math.max(0, _wave(t, 5)))), front: 0.3);
    // Balloon belly: both hands on its belly
    case MenuAct.belly:
      final on = _shift(_p(60, 40, 70, 60, 22, 70), Offset(8 * (0.5 - 0.5 * math.cos(2 * math.pi * t / _loop)), 0));
      return ArmsPose(on, on, front: 0.25);
    // Calm place: arms loose and low, swaying gently
    case MenuAct.sway:
      final s = 9 * _wave(t, 1);
      final low = _p(20, 14, 36, 44, 56, 66);
      return ArmsPose(_shift(low, Offset(-s, 0)), _shift(low, Offset(s, 0)));
    // Glow scan: arms slowly rising, as the glow rises, and down again
    case MenuAct.rise:
      final up = 0.5 - 0.5 * math.cos(2 * math.pi * t / _loop);
      final p = ArmPose.lerp(_p(20, 14, 36, 44, 56, 66), _p(30, 8, 62, -2, 92, -10), up);
      return ArmsPose.both(p);
    // Squeeze and flop: arms pulled in tight and shaking, then let go floppy
    case MenuAct.squeeze:
      final phase = (t % _loop) / _loop;
      final loose = Curves.easeInOut.transform(((phase - 0.45) / 0.15).clamp(0.0, 1.0)) *
          (1 - Curves.easeInOut.transform(((phase - 0.9) / 0.1).clamp(0.0, 1.0)));
      final tight = _shift(_p(14, 8, 18, 26, 8, 48), Offset(3 * _wave(t, 30), 0));
      final flop = _shift(_p(18, 20, 30, 70, 26, 116), Offset(10 * _wave(t, 3), 0));
      return ArmsPose.both(ArmPose.lerp(tight, flop, loose));
    // Tree feet: arms up like branches, swaying in the wind together
    case MenuAct.branches:
      final s = 12 * _wave(t, 1);
      final up = _p(28, -6, 46, -44, 62, -90);
      return ArmsPose(_shift(up, Offset(-s, 0)), _shift(up, Offset(s, 0)));
    // Before and after: holding up one arm, then the other ("this... and that")
    case MenuAct.present:
      final phase = (t % _loop) / _loop;
      double lift(double from) =>
          math.sin(math.pi * ((phase - from) / 0.45).clamp(0.0, 1.0));
      final up = _p(32, 2, 56, -26, 60, -60);
      return ArmsPose(ArmPose.lerp(_ease, up, lift(0)), ArmPose.lerp(_ease, up, lift(0.5)));
  }
}
