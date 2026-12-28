import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../services/therapy_service.dart';
import '../theme.dart';

/// Opens the session dialog when a guided session starts (from the app or the glasses) and closes it when it ends
/// (user, 23 Nov 2026: a card at the top of the list was easy to miss; starting and stopping weren't clear)
class SessionDialogHost extends StatefulWidget {
  final Widget child;
  const SessionDialogHost({super.key, required this.child});
  @override
  State<SessionDialogHost> createState() => _SessionDialogHostState();
}

class _SessionDialogHostState extends State<SessionDialogHost> {
  bool _open = false;
  TherapyService? _t;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final t = context.read<TherapyService>();
    if (t != _t) {
      _t?.removeListener(_check);
      _t = t..addListener(_check);
    }
  }

  @override
  void dispose() {
    _t?.removeListener(_check);
    super.dispose();
  }

  void _check() {
    final t = _t!;
    if ((t.sessionActive || t.showSummary) && !_open) {
      _open = true;
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        if (!mounted) return;
        await showDialog<void>(
          useRootNavigator: false, context: context,
          barrierDismissible: false,
          builder: (_) => ChangeNotifierProvider.value(value: t, child: const SessionDialog()),
        );
        _open = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// The session: a traffic light in step with the glasses (pink INHALE, orange TOP UP, green EXHALE), what to do,
/// seconds left, and STOP. After a completed calming session: "How was the out-breath?"
class SessionDialog extends StatelessWidget {
  const SessionDialog({super.key});

  // The glasses' colours (config.h PACER_*), a little lighter to read on a dark screen
  static const pink = Color(0xFFFF4F9A), orange = Color(0xFFFF8A1F), green = Color(0xFF22D44A);
  static const grey = Color(0xFF8A90A6);
  // Step codes from the glasses: 0 in, 1 top up, 2 out, 3 hold (full), 4 hold (empty)
  static const _stepInfo = {
    0: ('INHALE', 'Breathe in slowly through your nose', pink),
    1: ('TOP UP', 'One more short sip of air through your nose', orange),
    2: ('EXHALE', 'Breathe out slowly, all the way', green),
    3: ('HOLD', 'Hold gently, lungs full', orange),
    4: ('HOLD', 'Hold gently, lungs empty', grey),
  };

  @override
  Widget build(BuildContext context) {
    final t = context.watch<TherapyService>();
    if (!t.sessionActive && !t.showSummary) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (Navigator.of(context).canPop()) Navigator.of(context).pop();
      });
      return const SizedBox.shrink();
    }
    if (!t.sessionActive) return _Summary(t);
    final guide = t.guideActive && !t.calmActive;
    final step = t.sessionStep;
    final left = t.sessionLeftS;
    final lv = t.sessionLevel.clamp(1, TherapyService.sessionLevels);
    final s = TherapyService.levelSigh[lv - 1];
    final box = t.sessionBox;
    final order = guide ? const [0, 2] : (box ? const [0, 3, 2, 4] : const [0, 1, 2]);
    final levelUp = t.levelUpAt != null && DateTime.now().difference(t.levelUpAt!).inSeconds < 6;
    return Dialog(
      backgroundColor: AppColors.card,
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 40),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Expanded(
                child: Text(guide ? 'Resonance test' : (box ? 'Box breathing' : 'Cyclic sighing'),
                    style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800))),
            Text('${left ~/ 60}:${(left % 60).toString().padLeft(2, '0')}',
                style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w300)),
          ]),
          if (!guide) ...[
            const SizedBox(height: 6),
            Row(children: [
              // The current level, large (user, 23 Nov 2026), and the minute it's in
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                    color: levelUp ? green.withValues(alpha: 0.25) : AppColors.cardHi,
                    borderRadius: BorderRadius.circular(8)),
                child: Text(levelUp ? 'LEVEL UP: $lv of ${TherapyService.sessionLevels}' : 'LEVEL $lv of ${TherapyService.sessionLevels}',
                    style: TextStyle(fontWeight: FontWeight.w800, letterSpacing: 1, color: levelUp ? green : AppColors.text)),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(box
                    ? 'minute ${t.sessionPeriod} of 3 · ${TherapyService.levelBox[lv - 1]} s each side'
                    : 'minute ${t.sessionPeriod} of 3 · ${s[0]} s in, ${s[1]} s top up, ${s[2]} s out',
                    style: const TextStyle(color: AppColors.muted, fontSize: 12)),
              ),
            ]),
            const SizedBox(height: 4),
            Text(box
                ? 'Follow the lights and keep still through the holds, and the next minute goes a level longer.'
                : 'Follow the lights well, without running out of breath, and the next minute goes a level longer.',
                style: TextStyle(color: AppColors.faint, fontSize: 11.5)),
          ],
          const SizedBox(height: 18),
          for (final i in order)
            _Lamp(_stepInfo[i]!, on: step == i, secondsLeft: step == i ? t.sessionStepLeftS : null),
          if (step < 0)
            const Padding(
              padding: EdgeInsets.only(top: 4),
              child: Text('Starting...', textAlign: TextAlign.center, style: TextStyle(color: AppColors.muted)),
            ),
          const SizedBox(height: 8),
          const Text('Follow the lights on your glasses too: they show the same colours.',
              textAlign: TextAlign.center, style: TextStyle(color: AppColors.muted, fontSize: 12.5)),
          const SizedBox(height: 16),
          SizedBox(
            height: 54,
            child: FilledButton.icon(
              onPressed: t.stopSession,
              icon: const Icon(Icons.stop_rounded, size: 28),
              label: const Text('STOP', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, letterSpacing: 2)),
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.bad,
                foregroundColor: Colors.black,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
            ),
          ),
        ]),
      ),
    );
  }
}

class _Lamp extends StatelessWidget {
  final (String, String, Color) step;
  final bool on;
  final double? secondsLeft;
  const _Lamp(this.step, {required this.on, this.secondsLeft});

  @override
  Widget build(BuildContext context) {
    final (label, hint, color) = step;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 250),
      margin: const EdgeInsets.only(bottom: 10),
      padding: EdgeInsets.symmetric(horizontal: 14, vertical: on ? 14 : 8),
      decoration: BoxDecoration(
        color: on ? color.withValues(alpha: 0.18) : AppColors.cardHi.withValues(alpha: 0.4),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: on ? color : Colors.transparent, width: 2),
      ),
      child: Row(children: [
        AnimatedContainer(
          duration: const Duration(milliseconds: 250),
          width: on ? 34 : 20,
          height: on ? 34 : 20,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: on ? color : color.withValues(alpha: 0.18),
            boxShadow: on ? [BoxShadow(color: color.withValues(alpha: 0.7), blurRadius: 16)] : null,
          ),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(label,
                style: TextStyle(
                    fontSize: on ? 22 : 14,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1.5,
                    color: on ? AppColors.text : AppColors.faint)),
            if (on) Text(hint, style: const TextStyle(color: AppColors.muted, fontSize: 13)),
          ]),
        ),
        if (on && secondsLeft != null)
          Text('${secondsLeft!.ceil()}', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w300, color: color)),
      ]),
    );
  }
}

/// After a session: the level reached of the levels there are, and each minute's result
class _Summary extends StatelessWidget {
  final TherapyService t;
  const _Summary(this.t);
  @override
  Widget build(BuildContext context) {
    final r = t.periodResults;
    final top = t.summaryLevel;
    final kept = t.sessionBox ? 'holds steady' : 'out-breath held';
    final mastered = r.isNotEmpty && r.last.verdict == 1 && r.last.level == TherapyService.sessionLevels;
    String line(PeriodResult p) => switch (p.verdict) {
          2 => 'Minute ${p.period} (level ${p.level}): breath not picked up, couldn\'t judge',
          1 => 'Minute ${p.period} (level ${p.level}): followed ${p.follow}%, $kept ${p.sustain}%  ✓',
          _ => 'Minute ${p.period} (level ${p.level}): followed ${p.follow}%, $kept ${p.sustain}%',
        };
    return AlertDialog(
      title: Text(mastered
          ? 'Level ${TherapyService.sessionLevels} of ${TherapyService.sessionLevels}, mastered'
          : 'You reached level $top of ${TherapyService.sessionLevels}'),
      content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (r.isEmpty) const Text('Stopped before the first minute ended.'),
        for (final p in r) Padding(padding: const EdgeInsets.only(bottom: 6), child: Text(line(p))),
        const SizedBox(height: 6),
        Text(
            t.sessionBox
                ? 'Each session starts at level 1 (4 s a side). A minute followed well, keeping still through the holds, '
                    'moves the next minute up a level.'
                : 'Each session starts at level 1. A minute followed well, without running out of breath, moves the '
                    'next minute up a level.',
            style: const TextStyle(color: AppColors.muted, fontSize: 12.5)),
      ]),
      actions: [TextButton(onPressed: t.dismissSummary, child: const Text('Done'))],
    );
  }
}
