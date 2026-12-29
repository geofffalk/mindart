import 'package:flutter/material.dart';

import '../config/theme.dart';
import '../games/cave_screen.dart';
import '../glasses/glasses.dart';

/// Opens live readings, history, checks and settings.
Future<void> openMonitor(BuildContext context) => Navigator.of(context)
    .push(MaterialPageRoute<void>(builder: (_) => Glasses.instance?.monitor() ?? const SizedBox.shrink()));

/// At the top of the glasses' section: what they pick up now, and the way in
/// to the readings and checks.
class GlassesCard extends StatelessWidget {
  const GlassesCard({super.key});

  static String line(Glasses g) {
    if (!g.connected) return g.status;
    if (g.nosePieceFaint) return Glasses.moveNosePiece;
    return switch ((g.heartSensed, g.breathSensed)) {
      (true, true) => 'Heart and breath sensed',
      (true, false) => 'Heart sensed. No breath yet: check the nose piece',
      (false, true) => 'Breath sensed. No pulse yet: check the heart sensor',
      _ => 'Connected. Waiting for your heart and breath',
    };
  }

  @override
  Widget build(BuildContext context) {
    final g = Glasses.instance;
    if (g == null) return const SizedBox.shrink();
    return ListenableBuilder(
      listenable: g,
      builder: (context, _) => WideCard(
        key: const ValueKey('glasses-readings'),
        icon: Icons.monitor_heart_outlined,
        title: 'Live readings',
        words: line(g),
        onTap: () => openMonitor(context),
      ),
    );
  }
}

/// Breath games: Cave Flight, steered by breathing.
class CaveCard extends StatelessWidget {
  final bool drift, beasties;
  const CaveCard({super.key, this.drift = false, this.beasties = false});

  @override
  Widget build(BuildContext context) => WideCard(
        icon: beasties ? Icons.pets_outlined : drift ? Icons.rocket_launch_outlined : Icons.sailing_outlined,
        title: beasties ? 'Beastie Drift' : drift ? 'Star Drift' : 'Cave Flight',
        words: beasties
            ? 'Fly by box breathing, and send light: turn the hard feelings happy, and pick them up'
            : drift
            ? 'Fly by box breathing, slowly longer and deeper, all the way home'
            : 'Harder: fly through caves in the shape of a breathing pattern',
        onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => CaveScreen(drift: drift, beasties: beasties))),
      );
}

/// A card across the page: an icon, a name and a line about it.
class WideCard extends StatelessWidget {
  final IconData icon;
  final String title, words;
  final VoidCallback onTap;
  const WideCard({super.key, required this.icon, required this.title, required this.words, required this.onTap});

  @override
  Widget build(BuildContext context) => Material(
        color: AppTheme.isNeon ? const Color(0x5C0B1426) : AppTheme.surface,
        borderRadius: BorderRadius.circular(22),
        child: InkWell(
          borderRadius: BorderRadius.circular(22),
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.fromLTRB(16, 14, 10, 14),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(22),
              border: Border.all(
                  color: AppTheme.isNeon ? AppTheme.primary.withValues(alpha: 0.45) : AppTheme.inkText.withValues(alpha: 0.18)),
            ),
            child: Row(children: [
              Icon(icon, color: AppTheme.isNeon ? AppTheme.primary : AppTheme.inkText, size: 30),
              const SizedBox(width: 14),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(title,
                      style: Theme.of(context)
                          .textTheme
                          .titleMedium
                          ?.copyWith(fontWeight: FontWeight.w600, color: AppTheme.inkText)),
                  const SizedBox(height: 2),
                  Text(words, style: Theme.of(context).textTheme.bodySmall?.copyWith(color: AppTheme.inkTextSoft)),
                ]),
              ),
              Icon(Icons.chevron_right, color: AppTheme.inkTextSoft),
            ]),
          ),
        ),
      );
}

/// Settings: turn the glasses on (which is when the phone asks about
/// Bluetooth), and open their readings and checks, connected or not.
class GlassesSettings extends StatelessWidget {
  const GlassesSettings({super.key});

  @override
  Widget build(BuildContext context) {
    final g = Glasses.instance!;
    final soft = TextStyle(color: AppTheme.inkTextSoft, fontSize: 12);
    return ListenableBuilder(
      listenable: g,
      builder: (context, _) => Column(children: [
        SwitchListTile(
          key: const ValueKey('glasses-switch'),
          title: Text('Use my glasses', style: TextStyle(color: AppTheme.inkText)),
          subtitle: Text(g.enabled ? GlassesCard.line(g) : 'Meditations that follow your own breath and heartbeat', style: soft),
          value: g.enabled,
          activeThumbColor: AppTheme.primary,
          onChanged: g.setEnabled,
        ),
        if (g.enabled) ...[
          Divider(height: 1, color: AppTheme.divider),
          ListTile(
            key: const ValueKey('glasses-monitor'),
            leading: Icon(Icons.monitor_heart_outlined, color: AppTheme.primary),
            title: Text('Readings, history and checks', style: TextStyle(color: AppTheme.inkText)),
            subtitle: Text('Live heart and breath, your days, and how the glasses are doing', style: soft),
            trailing: Icon(Icons.chevron_right, color: AppTheme.inkTextSoft),
            onTap: () => openMonitor(context),
          ),
        ],
      ]),
    );
  }
}
