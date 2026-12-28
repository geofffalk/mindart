import 'package:flutter/material.dart';

import '../config/theme.dart';
import '../glasses/glasses.dart';

/// Opens BreathSense: live readings, history, checks and settings.
Future<void> openMonitor(BuildContext context) => Navigator.of(context)
    .push(MaterialPageRoute<void>(builder: (_) => Glasses.instance?.monitor() ?? const SizedBox.shrink()));

/// At the top of the glasses' section: what they pick up now, and the way in
/// to the readings and checks.
class GlassesCard extends StatelessWidget {
  const GlassesCard({super.key});

  static String line(Glasses g) {
    if (!g.connected) return g.status;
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
      builder: (context, _) => Material(
        color: AppTheme.isNeon ? const Color(0x5C0B1426) : AppTheme.surface,
        borderRadius: BorderRadius.circular(22),
        child: InkWell(
          key: const ValueKey('glasses-readings'),
          borderRadius: BorderRadius.circular(22),
          onTap: () => openMonitor(context),
          child: Container(
            padding: const EdgeInsets.fromLTRB(16, 14, 10, 14),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(22),
              border: Border.all(color: AppTheme.isNeon ? AppTheme.primary.withValues(alpha: 0.45) : AppTheme.inkText.withValues(alpha: 0.18)),
            ),
            child: Row(children: [
              Icon(Icons.monitor_heart_outlined, color: AppTheme.isNeon ? AppTheme.primary : AppTheme.inkText, size: 30),
              const SizedBox(width: 14),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Live readings',
                      style: Theme.of(context)
                          .textTheme
                          .titleMedium
                          ?.copyWith(fontWeight: FontWeight.w600, color: AppTheme.inkText)),
                  const SizedBox(height: 2),
                  Text(line(g), style: Theme.of(context).textTheme.bodySmall?.copyWith(color: AppTheme.inkTextSoft)),
                ]),
              ),
              Icon(Icons.chevron_right, color: AppTheme.inkTextSoft),
            ]),
          ),
        ),
      ),
    );
  }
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
