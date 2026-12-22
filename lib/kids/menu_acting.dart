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
      final up = _shift(_p(30, 4, 52, -30, 44, -82), Offset(46 * _wave(t, 4), -10 * _wave(t, 8).abs()));
      return ArmsPose(_ease, up);
    // Where does it live?: a hand patting its own tummy
    case MenuAct.pat:
      final rest = _p(70, 30, 66, 50, 4, 62);
      return ArmsPose(rest, _shift(rest, Offset(0, -26 * math.max(0, _wave(t, 5)))), front: 0.3);
    // Balloon belly: both hands on its belly
    case MenuAct.belly:
      final on = _shift(_p(60, 40, 70, 60, 22, 70), Offset(22 * (0.5 - 0.5 * math.cos(2 * math.pi * 2 * t / _loop)), 0));
      return ArmsPose(on, on, front: 0.25);
    // Calm place: arms loose and low, swaying gently
    case MenuAct.sway:
      final s = 24 * _wave(t, 1);
      final low = _p(20, 14, 36, 44, 56, 66);
      return ArmsPose(_shift(low, Offset(-s, 0)), _shift(low, Offset(s, 0)));
    // Glow scan: arms slowly rising, as the glow rises, and down again
    case MenuAct.rise:
      final up = 0.5 - 0.5 * math.cos(2 * math.pi * t / _loop);
      final p = ArmPose.lerp(_p(20, 14, 36, 44, 56, 66), _p(30, -4, 50, -50, 40, -108), up);
      return ArmsPose.both(p);
    // Squeeze and flop: arms pulled in tight and shaking, then let go floppy
    case MenuAct.squeeze:
      final phase = (t % _loop) / _loop;
      final loose = Curves.easeInOut.transform(((phase - 0.45) / 0.15).clamp(0.0, 1.0)) *
          (1 - Curves.easeInOut.transform(((phase - 0.9) / 0.1).clamp(0.0, 1.0)));
      final tight = _shift(_p(14, 8, 18, 26, 8, 48), Offset(7 * _wave(t, 30), 0));
      final flop = _shift(_p(18, 20, 30, 70, 26, 116), Offset(30 * _wave(t, 3), 0));
      return ArmsPose.both(ArmPose.lerp(tight, flop, loose));
    // Tree feet: arms up like branches, swaying in the wind together
    case MenuAct.branches:
      final s = 32 * _wave(t, 1);
      final up = _p(28, -6, 46, -44, 62, -90);
      return ArmsPose(_shift(up, Offset(-s, 0)), _shift(up, Offset(s, 0)));
    // Before and after: holding up one arm, then the other ("this... and that")
    case MenuAct.present:
      final phase = (t % _loop) / _loop;
      double lift(double from) =>
          math.sin(math.pi * ((phase - from) / 0.45).clamp(0.0, 1.0));
      final up = _p(30, -4, 52, -50, 46, -104);
      return ArmsPose(ArmPose.lerp(_ease, up, lift(0)), ArmPose.lerp(_ease, up, lift(0.5)));
  }
}

/// The whole beastie moving with its act (the arms alone were too small a
/// motion to notice, user): a bounce, a rock, a lean, a squash. As
/// (lift as a share of its height, tilt in radians, width, height).
({double lift, double tilt, double sx, double sy}) menuBody(MenuAct act, double t) {
  final phase = (t % _loop) / _loop;
  switch (act) {
    case MenuAct.wave:
      return (lift: 0.04 * _wave(t, 4).abs(), tilt: 0.05 * _wave(t, 2), sx: 1, sy: 1);
    case MenuAct.pat:
      return (lift: 0, tilt: 0.04 * _wave(t, 5), sx: 1, sy: 1 - 0.03 * math.max(0, _wave(t, 5)));
    case MenuAct.belly:
      final full = 0.5 - 0.5 * math.cos(2 * math.pi * 2 * t / _loop);
      return (lift: 0, tilt: 0, sx: 1 + 0.08 * full, sy: 1 + 0.04 * full);
    case MenuAct.sway:
      return (lift: 0, tilt: 0.1 * _wave(t, 1), sx: 1, sy: 1);
    case MenuAct.rise:
      final up = 0.5 - 0.5 * math.cos(2 * math.pi * t / _loop);
      return (lift: 0.05 * up, tilt: 0, sx: 1 - 0.03 * up, sy: 1 + 0.06 * up);
    case MenuAct.squeeze:
      final loose = phase > 0.45 && phase < 0.95;
      return loose
          ? (lift: 0.05 * math.max(0, _wave(t, 3)), tilt: 0.08 * _wave(t, 3), sx: 0.98, sy: 1.03)
          : (lift: 0, tilt: 0.02 * _wave(t, 30), sx: 1.12, sy: 0.84);
    case MenuAct.branches:
      return (lift: 0, tilt: 0.09 * _wave(t, 1), sx: 1, sy: 1);
    case MenuAct.present:
      return (lift: 0.03 * _wave(t, 2).abs(), tilt: 0.08 * (phase < 0.5 ? -1 : 1) * math.sin(2 * math.pi * phase).abs(), sx: 1, sy: 1);
  }
}
