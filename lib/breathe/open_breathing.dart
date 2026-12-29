import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../config/flavor.dart';
import '../config/theme.dart';

const _kidsHolds = 'Sit down first. Keep it easy: if you feel dizzy or puffed out, stop and breathe how you like. '
    'You never have to hold for as long as it says.\n\n'
    'Grown-ups: never in water. If your child has asthma, or a heart, lung or seizure condition, or has fainted before, ask '
    'their doctor first. The dives and Barely a Breeze have no holds.';

/// Opens an exercise; before the first that [holds] the breath, a word on
/// who shouldn't.
Future<void> openBreathing(BuildContext context, {required bool holds, required Widget page}) async {
  if (holds) {
    final p = await SharedPreferences.getInstance();
    if (!context.mounted) return;
    if (!(p.getBool('breath_holds_told') ?? false)) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          backgroundColor: AppTheme.surface,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: Text('Before you hold your breath', style: TextStyle(color: AppTheme.inkText)),
          content: SingleChildScrollView(
            child: Text(
              Flavor.isKids ? _kidsHolds : 'Sit down, and never do this in water or while driving. Keep it easy: if you feel light-headed or short of '
              'air, stop and breathe as you like.\n\nIf you are pregnant, have fainted before, or have a heart, lung or '
              'seizure condition, ask your doctor first. The exercises without holds are gentler.',
              style: TextStyle(color: AppTheme.inkTextSoft, height: 1.4),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: Text('Not now', style: TextStyle(color: AppTheme.inkTextSoft))),
            TextButton(onPressed: () => Navigator.pop(c, true), child: Text(Flavor.isKids ? 'Got it' : 'I understand', style: TextStyle(color: AppTheme.primary))),
          ],
        ),
      );
      if (ok != true) return;
      await p.setBool('breath_holds_told', true);
      if (!context.mounted) return;
    }
  }
  await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => page));
}
