import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../config/theme.dart';
import '../models/visual_theme.dart';
import '../services/meditation_service.dart';
import 'meditation_player_screen.dart';

/// Second screen for meditations that come in versions (e.g. Relaxation):
/// one card per version, each with its length rounded to the minute.
class MeditationChoiceScreen extends StatelessWidget {
  final String title;
  final IconData icon;
  /// A null label means "N minute session", from the meditation's length.
  final List<(String? label, MeditationInfo info)> options;

  const MeditationChoiceScreen({
    super.key,
    required this.title,
    required this.icon,
    required this.options,
  });

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: AppTheme.getBackgroundGradient(AppTheme.current),
        image: AppTheme.paperTextureFor(context),
      ),
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          foregroundColor: AppTheme.inkText,
          systemOverlayStyle: AppTheme.statusBarStyle,
          elevation: 0,
          scrolledUnderElevation: 0,
        ),
        body: SafeArea(
          top: false,
          child: LayoutBuilder(builder: (context, box) {
            final header = [
              Icon(icon, size: 44, color: AppTheme.inkText),
              const SizedBox(height: 12),
              Text(
                title,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.displayMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                      color: AppTheme.inkText,
                    ),
              ),
            ];
            final cards = [
              for (final (label, info) in options) ...[
                _OptionCard(label: label, info: info),
                const SizedBox(height: 16),
              ],
            ];
            if (box.maxWidth > box.maxHeight) {
              // landscape: title on the left, the choices on the right
              return Padding(
                padding: const EdgeInsets.fromLTRB(24, 0, 24, 12),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(mainAxisAlignment: MainAxisAlignment.center, children: header),
                    ),
                    const SizedBox(width: 24),
                    Expanded(
                      child: Center(
                        child: SingleChildScrollView(
                          child: Column(mainAxisSize: MainAxisSize.min, children: cards),
                        ),
                      ),
                    ),
                  ],
                ),
              );
            }
            return SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [...header, const SizedBox(height: 32), ...cards],
              ),
            );
          }),
        ),
      ),
    );
  }
}

class _OptionCard extends StatelessWidget {
  final String? label;
  final MeditationInfo info;
  const _OptionCard({required this.label, required this.info});

  Future<int> _minutes() async {
    final meditation = await MeditationService().loadMeditation(info);
    final seconds = meditation.segments.fold<int>(0, (a, s) => a + s.duration);
    return (seconds / 60).round();
  }

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppTheme.surface,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: () => Navigator.of(context).push(MaterialPageRoute(
          builder: (_) => MeditationPlayerScreen(meditationInfo: info),
        )),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 20),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            border: AppTheme.isNeon
                ? Border.all(color: AppTheme.primary.withValues(alpha: 0.7), width: 1.5)
                : Border.all(color: AppTheme.inkText.withValues(alpha: 0.18)),
            boxShadow: AppTheme.isNeon
                ? [BoxShadow(color: AppTheme.primary.withValues(alpha: 0.3), blurRadius: 16)]
                : null,
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (label != null) ...[
                      Text(
                        label!,
                        style: Theme.of(context).textTheme.titleLarge?.copyWith(
                              fontWeight: FontWeight.w600,
                              color: AppTheme.inkText,
                            ),
                      ),
                      const SizedBox(height: 4),
                    ],
                    FutureBuilder<int>(
                      future: _minutes(),
                      builder: (context, snap) => label == null
                          // the length is the label
                          ? Text(
                              snap.hasData ? '${snap.data} minute session' : ' ',
                              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                                    fontWeight: FontWeight.w600,
                                    color: AppTheme.inkText,
                                  ),
                            )
                          : Text(
                              snap.hasData ? '${snap.data} minutes' : ' ',
                              style: Theme.of(context)
                                  .textTheme
                                  .bodyMedium
                                  ?.copyWith(color: AppTheme.inkTextSoft),
                            ),
                    ),
                  ],
                ),
              ),
              Icon(Icons.play_circle_outline, size: 34, color: AppTheme.inkText),
            ],
          ),
        ),
      ),
    );
  }
}
