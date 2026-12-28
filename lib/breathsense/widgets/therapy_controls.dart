import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../screens/journey_screen.dart';
import '../screens/setup_screen.dart';
import '../services/ble_service.dart';
import '../services/record_db.dart';
import '../services/therapy_service.dart';
import '../theme.dart';

/// The main screen's therapy block (THERAPY_PROPOSAL.md 5, 5.2): check-ins, the diagnosis banner, the big Pause /
/// Start Calming Session button, then Note a moment, Your history, Checks & settings.
class TherapyControls extends StatelessWidget {
  const TherapyControls({super.key});

  @override
  Widget build(BuildContext context) {
    return Consumer2<TherapyService, BleService>(builder: (context, t, ble, _) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          for (final c in t.checkins) _CheckinCard(c),
          if (t.askWearer != null) _WearerCard(t.askWearer!.$2),
          if (t.offerRestore) _RestoreCard(),

          if (ble.hasBatteryReading && !ble.batteryOnUsb && ble.batteryMv > 0 && ble.batteryMv < 3750)
            _Banner(Icons.battery_alert, 'Battery low (${(ble.batteryMv / 1000).toStringAsFixed(2)} V): charge soon',
                AppColors.warn),
          // User, 23 Nov 2026: the big button starts a calming session (the Pause button went: the "Show lights on
          // headset" switch does that job)
          _CalmButton(),
          const SizedBox(height: 12),
          // Plain names with a line each (user, 23 Nov 2026: "Calm now", "Mark a period", "Journey" meant nothing to a
          // new user)
          Container(
            decoration: BoxDecoration(color: AppColors.card, borderRadius: BorderRadius.circular(14)),
            child: Column(children: [
              _Action(
                icon: t.marking ? Icons.bookmark : Icons.bookmark_add_outlined,
                title: t.marking ? 'End "${t.markedName ?? 'moment'}"' : 'Note a moment',
                subtitle: t.marking
                    ? 'Noting since ${TimeOfDay.fromDateTime(t.markedSince ?? DateTime.now()).format(context)}'
                    : 'Tag a meeting, commute or workout to look back on it later',
                onTap: () => t.marking ? t.stopMarking() : _askMark(context, t),
              ),
              const Divider(height: 1),
              _Action(
                icon: Icons.calendar_month,
                title: 'Your history',
                subtitle: t.syncing
                    ? 'Fetching minutes from the glasses (${t.syncedRows})...'
                    : 'Stress and breathing day by day, and how you\'re progressing',
                onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const JourneyScreen())),
              ),
              const Divider(height: 1),
              _Action(
                icon: Icons.tune,
                title: 'Checks & settings',
                subtitle: 'How the glasses are doing, morning check, your baselines',
                onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const SetupScreen())),
              ),
            ]),
          ),
          if (t.lastCalm != null && DateTime.now().difference(t.lastCalm!.at).inMinutes < 10) _CalmResultCard(t.lastCalm!),
        ]),
      );
    });
  }

  Future<void> _askMark(BuildContext context, TherapyService t) async {
    final ctrl = TextEditingController();
    final name = await showDialog<String>(
      useRootNavigator: false, context: context,
      builder: (c) => AlertDialog(
        title: const Text('Note a moment'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          decoration: const InputDecoration(hintText: 'What is it? e.g. meeting, commute'),
          onSubmitted: (v) => Navigator.pop(c, v),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(c, ctrl.text), child: const Text('Start')),
        ],
      ),
    );
    if (name != null) await t.startMarking(name.trim().isEmpty ? 'Moment' : name.trim());
  }
}

/// START CALMING SESSION (user, 23 Nov 2026), styled as the old Pause button. The session opens as a dialog
class _CalmButton extends StatelessWidget {
  /// Which exercise (user, 23 Nov 2026): cyclic sighing (recommended) or box breathing; the last choice highlighted
  Future<void> _choose(BuildContext context, TherapyService t) async {
    Widget option(BuildContext c, bool box, String title, String line) {
      final last = t.lastChoiceBox == box;
      return ListTile(
        leading: Icon(box ? Icons.crop_square : Icons.air, color: last ? AppColors.accent : AppColors.muted),
        title: Text(title, style: TextStyle(fontWeight: last ? FontWeight.w800 : FontWeight.w600)),
        subtitle: Text(line, style: const TextStyle(color: AppColors.muted, fontSize: 12.5)),
        trailing: last ? const Text('last used', style: TextStyle(color: AppColors.accent, fontSize: 11)) : null,
        onTap: () => Navigator.pop(c, box),
      );
    }

    final box = await showModalBottomSheet<bool>(
      useRootNavigator: false, context: context,
      backgroundColor: AppColors.card,
      builder: (c) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 16, 16, 4),
            child: Text('3 minutes, following the lights. It starts easy and gets longer as you follow well.',
                style: TextStyle(color: AppColors.muted)),
          ),
          option(c, false, 'Cyclic sighing (recommended)',
              'In, a short top-up, then a long slow out. The strongest evidence for easing anxiety and lifting mood'),
          option(c, true, 'Box breathing', 'In, hold, out, hold, all the same length. Steadying; the holds give your mind a focus'),
          const SizedBox(height: 8),
        ]),
      ),
    );
    if (box != null) await t.startCalm(box: box);
  }

  @override
  Widget build(BuildContext context) {
    final t = context.watch<TherapyService>();
    return ElevatedButton.icon(
      onPressed: t.connected && !t.sessionActive ? () => _choose(context, t) : null,
      icon: const Icon(Icons.air, size: 30),
      label: const Text('START CALMING SESSION',
          style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, letterSpacing: 1.5)),
      style: ElevatedButton.styleFrom(
        backgroundColor: AppColors.cardHi,
        foregroundColor: AppColors.text,
        disabledBackgroundColor: AppColors.card,
        padding: const EdgeInsets.symmetric(vertical: 18),
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14), side: const BorderSide(color: AppColors.accent, width: 1.5)),
      ),
    );
  }
}

class _Action extends StatelessWidget {
  final IconData icon;
  final String title, subtitle;
  final VoidCallback? onTap;
  const _Action({required this.icon, required this.title, required this.subtitle, required this.onTap});
  @override
  Widget build(BuildContext context) => ListTile(
        enabled: onTap != null,
        leading: Icon(icon, color: onTap == null ? AppColors.faint : AppColors.accent),
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
        subtitle: Text(subtitle, style: const TextStyle(color: AppColors.muted, fontSize: 12.5)),
        trailing: const Icon(Icons.chevron_right, color: AppColors.faint),
        onTap: onTap,
      );
}

class _Banner extends StatelessWidget {
  final IconData icon;
  final String text;
  final Color color;
  const _Banner(this.icon, this.text, this.color);
  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(12)),
        child: Row(children: [
          Icon(icon, color: color),
          const SizedBox(width: 10),
          Expanded(child: Text(text)),
        ]),
      );
}

class _RestoreCard extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final t = context.read<TherapyService>();
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: AppColors.infoBg, borderRadius: BorderRadius.circular(12)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('New glasses', style: TextStyle(fontWeight: FontWeight.w700)),
        const Text('These glasses start learning from scratch. Carry over the baselines your previous glasses learned '
            '(resting heart, HRV, calm breathing, slow target)?', style: TextStyle(color: AppColors.muted, fontSize: 13)),
        Row(mainAxisAlignment: MainAxisAlignment.end, children: [
          TextButton(onPressed: t.declineRestore, child: const Text('Start fresh')),
          TextButton(onPressed: t.restoreBaselines, child: const Text('Carry over')),
        ]),
      ]),
    );
  }
}

class _CheckinCard extends StatelessWidget {
  final PendingCheckin c;
  const _CheckinCard(this.c);
  @override
  Widget build(BuildContext context) {
    final t = context.read<TherapyService>();
    final time = TimeOfDay.fromDateTime(c.at).format(context);
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: AppColors.warnBg, borderRadius: BorderRadius.circular(12)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(
              child: Text('Your body showed stress at $time. How did you feel?',
                  style: const TextStyle(fontWeight: FontWeight.w600))),
          IconButton(icon: const Icon(Icons.close, size: 18), onPressed: () => t.dismissCheckin(c)),
        ]),
        Wrap(spacing: 8, children: [
          for (final a in const ['calm', 'bit tense', 'stressed', 'exercising'])
            ActionChip(label: Text(a), onPressed: () => t.answerCheckin(c, a)),
        ]),
      ]),
    );
  }
}

class _CalmResultCard extends StatelessWidget {
  final CalmResult r;
  const _CalmResultCard(this.r);
  @override
  Widget build(BuildContext context) {
    final text = switch (r.outcome) {
      1 => 'Calm session worked: heart ${r.hrBefore} -> ${r.hrAfter} bpm, HRV ${r.rmssdBefore} -> ${r.rmssdAfter} ms.',
      2 => 'Calm session stopped: the breathing didn\'t follow the lights. That\'s fine; try again later.',
      _ => 'Calm session done: heart ${r.hrBefore} -> ${r.hrAfter} bpm, HRV ${r.rmssdBefore} -> ${r.rmssdAfter} ms.',
    };
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: _Banner(r.outcome == 1 ? Icons.check_circle_outline : Icons.info_outline, text,
          r.outcome == 1 ? AppColors.good : AppColors.info),
    );
  }
}

/// Today's tags row (sleep, caffeine, alcohol, exercise, note): optional, skippable
class TagsEditor extends StatefulWidget {
  final DateTime day;
  const TagsEditor({super.key, required this.day});
  @override
  State<TagsEditor> createState() => _TagsEditorState();
}

class _TagsEditorState extends State<TagsEditor> {
  DayTags _t = const DayTags();
  final _note = TextEditingController();

  @override
  void initState() {
    super.initState();
    RecordDb.tags(widget.day).then((t) {
      if (t != null && mounted) {
        setState(() => _t = t);
        _note.text = t.note;
      }
    });
  }

  Future<void> _save(DayTags t) async {
    setState(() => _t = t);
    await RecordDb.setTags(widget.day, t);
  }

  @override
  Widget build(BuildContext context) {
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Wrap(spacing: 6, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
        const Text('Sleep:', style: TextStyle(color: AppColors.muted)),
        for (final s in const [(1, 'poor'), (2, 'ok'), (3, 'good')])
          ChoiceChip(label: Text(s.$2), selected: _t.sleep == s.$1, onSelected: (v) => _save(_t.copyWith(sleep: v ? s.$1 : 0))),
      ]),
      const SizedBox(height: 6),
      Wrap(spacing: 6, children: [
        FilterChip(label: const Text('caffeine'), selected: _t.caffeine, onSelected: (v) => _save(_t.copyWith(caffeine: v))),
        FilterChip(label: const Text('alcohol'), selected: _t.alcohol, onSelected: (v) => _save(_t.copyWith(alcohol: v))),
        FilterChip(label: const Text('exercise'), selected: _t.exercise, onSelected: (v) => _save(_t.copyWith(exercise: v))),
      ]),
      TextField(
        controller: _note,
        decoration: const InputDecoration(hintText: 'Note (optional)'),
        onSubmitted: (v) => _save(_t.copyWith(note: v.trim())),
        onTapOutside: (_) {
          if (_note.text.trim() != _t.note) _save(_t.copyWith(note: _note.text.trim()));
        },
      ),
    ]);
  }
}

/// The glasses already belong to somebody's record: is it this person's? (Inner Lands' first meeting with them)
class _WearerCard extends StatelessWidget {
  final String name;
  const _WearerCard(this.name);

  @override
  Widget build(BuildContext context) {
    final t = context.read<TherapyService>();
    final who = name.isEmpty || name == 'Me' ? 'someone' : name;
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
          color: AppColors.infoBg,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.info.withValues(alpha: 0.5))),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('These glasses already know $who', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
        const SizedBox(height: 6),
        const Text(
            'If that is you, carry on: your calibration stays, and the last weeks still held in the glasses come over.',
            style: TextStyle(color: AppColors.muted)),
        const SizedBox(height: 10),
        Wrap(spacing: 10, runSpacing: 6, children: [
          FilledButton(onPressed: t.wearerIsMe, child: const Text("That's me")),
          OutlinedButton(onPressed: t.wearerIsNew, child: const Text("I'm someone new")),
        ]),
      ]),
    );
  }
}
