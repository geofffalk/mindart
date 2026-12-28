import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../config/theme.dart';
import '../games/breeze_screen.dart';
import '../games/diver_screen.dart';
import '../glasses/glasses.dart';
import '../screens/meditation_player_screen.dart';
import '../services/meditation_service.dart';
import '../widgets/glasses_card.dart';
import '../widgets/meditation_icons.dart';
import 'boxes_screen.dart';
import 'canvas_screen.dart';
import 'exercise_screen.dart';
import 'exercises.dart';
import 'fine_control_screen.dart';
import 'flame_screen.dart';
import 'heart_exercises.dart';
import 'heart_screen.dart';
import 'rose_screen.dart';
import 'tidemarks_screen.dart';

/// The Breathe tab: there while the glasses are. Everything led by the
/// breath: readings, exercises, Breath Art, games, and the meditations.
class BreatheTab extends StatelessWidget {
  const BreatheTab({super.key});

  static const ridgeLine = 39;

  @override
  Widget build(BuildContext context) {
    final led = [
      for (final g in MeditationService.loaded?.groups ?? const <MeditationGroup>[])
        if (g.needsGlasses) for (final (_, info) in g.options) info,
    ];
    void meditate(MeditationInfo m) =>
        Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => MeditationPlayerScreen(meditationInfo: m)));
    Widget heading(String text, String words) => Padding(
          padding: const EdgeInsets.fromLTRB(4, 26, 4, 10),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Semantics(
              header: true,
              child: Text(text,
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w600, color: AppTheme.inkText)),
            ),
            Text(words, style: Theme.of(context).textTheme.bodySmall?.copyWith(color: AppTheme.inkTextSoft)),
          ]),
        );
    Widget gap(Widget w) => Padding(padding: const EdgeInsets.only(bottom: 10), child: w);
    final art = [for (final m in led) if (m.id == ridgeLine) m];
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 680),
        child: ListView(
          key: const ValueKey('breathe-tab'),
          padding: const EdgeInsets.fromLTRB(24, 20, 24, 32),
          children: [
            Text('Breathe',
                style: Theme.of(context).textTheme.displaySmall?.copyWith(fontWeight: FontWeight.bold, color: AppTheme.inkText)),
            const SizedBox(height: 14),
            if (Glasses.instance != null) gap(const GlassesCard()),
            if (Glasses.instance != null)
              WideCard(
                  key: const ValueKey('fine-control'),
                  icon: Icons.tune,
                  title: 'Fine control',
                  words: 'How closely the games and drawings follow your breath, and tuning it to you',
                  onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const FineControlScreen()))),
            heading('Breath Art', 'Your breath draws the lines. You complete the picture'),
            gap(WideCard(
                icon: Icons.blur_circular,
                title: 'Breath Fractal',
                words: 'A figure of endless detail that moves with every moment of your breath',
                onTap: () => openBreathing(context, holds: false, page: const FlameScreen()))),
            gap(WideCard(
                icon: Icons.water_drop_outlined,
                title: 'Tidemarks',
                words: 'Wet watercolour: your breath in spreads the colour and leaves its mark, your breath out draws it back',
                onTap: () => openBreathing(context, holds: false, page: const TidemarksScreen()))),
            gap(WideCard(
                icon: Icons.favorite_border,
                title: 'Heart Art',
                words: 'Slow pictures from your heartbeat: tree rings, knitting and string',
                onTap: () => openBreathing(context, holds: false, page: const HeartScreen()))),
            gap(WideCard(
                icon: Icons.local_florist_outlined,
                title: 'Breath Canvas',
                words: 'Mandalas, rivers, gardens and stained glass, made only by breathing',
                onTap: () => openBreathing(context, holds: false, page: const CanvasScreen()))),
            gap(WideCard(
                icon: Icons.grid_4x4,
                title: 'Breath Boxes',
                words: 'Box breathing, drawn: a lattice or a tunnel, one breath at a time',
                onTap: () => openBreathing(context, holds: true, page: const BoxesScreen()))),
            gap(WideCard(
                icon: Icons.filter_vintage_outlined,
                title: 'Rose Window',
                words: 'Light a stained glass window, pane by pane. The better you follow the pattern, the brighter the glass',
                onTap: () => openBreathing(context, holds: true, page: const RoseScreen()))),
            for (final m in art)
              gap(WideCard(icon: meditationIcon(m.icon), title: m.title, words: m.description, onTap: () => meditate(m))),
            heading('Breath games', 'Steered by breathing, with your best scores'),
            gap(const CaveCard(drift: true)),
            gap(const CaveCard(beasties: true)),
            gap(WideCard(
                icon: Icons.air,
                title: 'Barely a Breeze',
                words: 'Breathe so softly that a feather hardly stirs',
                onTap: () => openBreathing(context, holds: false, page: const BreezeScreen()))),
            gap(WideCard(
                icon: Icons.scuba_diving,
                title: 'Treasure Dive',
                words: 'One long breath out takes you down. Each treasure lies a little deeper',
                onTap: () => openBreathing(context, holds: false, page: const DiverScreen()))),
            gap(WideCard(
                icon: Icons.bubble_chart_outlined,
                title: 'Beastie Rescue',
                words: 'Worried beasties in bubbles under the sea. Long breaths out reach the deep ones',
                onTap: () => openBreathing(context, holds: false, page: const DiverScreen(rescue: true)))),
            gap(const CaveCard()),
            heading('Exercises', 'The well-known ones, with your own breath shown beside them'),
            for (final e in breathExercises)
              gap(WideCard(
                  icon: Icons.air,
                  title: e.name,
                  words: '${e.words} · ${e.minutes} min',
                  onTap: () => openBreathing(context, holds: e.holds, page: ExerciseScreen(exercise: e)))),
            gap(WideCard(
                icon: Icons.monitor_heart_outlined,
                title: 'Breathing by Heart',
                words: 'In for four of your own heartbeats, out for six',
                onTap: () => openBreathing(context, holds: false, page: const ByHeartScreen()))),
            gap(WideCard(
                icon: Icons.hearing,
                title: 'Feeling the Beat',
                words: 'Count your heartbeats by feeling alone, then see',
                onTap: () => openBreathing(context, holds: false, page: const FeelBeatScreen()))),
            gap(WideCard(
                icon: Icons.pause_circle_outline,
                title: 'Comfortable Pause',
                words: 'Resting after a breath out, until your body asks for the next',
                onTap: () => openBreathing(context, holds: true, page: const PauseScreen()))),
            heading('Meditations', 'That follow your breath and heartbeat'),
            for (final m in led)
              if (m.id != ridgeLine)
                gap(WideCard(icon: meditationIcon(m.icon), title: m.title, words: m.description, onTap: () => meditate(m))),
          ],
        ),
      ),
    );
  }
}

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
              'Sit down, and never do this in water or while driving. Keep it easy: if you feel light-headed or short of '
              'air, stop and breathe as you like.\n\nIf you are pregnant, have fainted before, or have a heart, lung or '
              'seizure condition, ask your doctor first. The exercises without holds are gentler.',
              style: TextStyle(color: AppTheme.inkTextSoft, height: 1.4),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: Text('Not now', style: TextStyle(color: AppTheme.inkTextSoft))),
            TextButton(onPressed: () => Navigator.pop(c, true), child: Text('I understand', style: TextStyle(color: AppTheme.primary))),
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
