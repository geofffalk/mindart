import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../config/plus_access.dart';
import '../config/theme.dart';
import '../models/visual_theme.dart';
import '../services/meditation_service.dart';
import '../widgets/meditation_icon.dart';
import '../widgets/meditation_icons.dart';
import 'meditation_player_screen.dart';
import 'plus_screen.dart';

/// Second screen for meditations that come in versions (e.g. Relaxation):
/// one card per version, each with its length rounded to the minute.
class MeditationChoiceScreen extends StatelessWidget {
  final String title;
  final MeditationIcon icon;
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
              icon(44, AppTheme.inkText),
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
                MeditationOptionCard(label: label, info: info, allLabels: [for (final (l, _) in options) if (l != null) l]),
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

/// One meditation to start: its label (or, with none, its length as the
/// label) and its length, and a play button. Also used for Inner Lands'
/// list of every meditation on its Meditate screen.
class MeditationOptionCard extends StatelessWidget {
  final String? label;
  final MeditationInfo info;
  /// Every card's label: all are drawn at the size that fits the widest,
  /// so they always match.
  final List<String> allLabels;
  /// A line about the meditation under its label (Inner Lands' list).
  final bool showDescription;
  const MeditationOptionCard(
      {super.key, required this.label, required this.info, required this.allLabels, this.showDescription = false});

  Future<int> _minutes() async {
    final meditation = await MeditationService().loadMeditation(info);
    final seconds = meditation.segments.fold<int>(0, (a, s) => a + s.duration);
    return (seconds / 60).round();
  }

  /// Part of Inner Lands Plus, and Plus isn't open: the card says so and
  /// opens Plus.
  bool get _locked => !PlusAccess.open && (MeditationService.loaded?.isPlus(info.id) ?? false);

  @override
  Widget build(BuildContext context) {
    // (follows Plus starting or ending)
    return ValueListenableBuilder<bool>(valueListenable: PlusAccess.subscribed, builder: (context, open, child) => _card(context));
  }

  Widget _card(BuildContext context) {
    final locked = _locked;
    return Material(
      color: AppTheme.surface,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: () => locked
            ? openPlus(context)
            : Navigator.of(context).push(MaterialPageRoute(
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
                      // shrink rather than wrap (narrow landscape, larger
                      // text), by the same amount on every card
                      LayoutBuilder(builder: (context, box) {
                        final base = Theme.of(context).textTheme.titleLarge!.copyWith(
                              fontWeight: FontWeight.w600,
                              color: AppTheme.inkText,
                            );
                        var widest = 0.0;
                        for (final l in allLabels) {
                          final tp = TextPainter(
                            text: TextSpan(text: l, style: base),
                            textDirection: TextDirection.ltr,
                            textScaler: MediaQuery.textScalerOf(context),
                          )..layout();
                          if (tp.width > widest) widest = tp.width;
                        }
                        final scale = widest > box.maxWidth ? box.maxWidth / widest : 1.0;
                        return Text(
                          label!,
                          maxLines: 1,
                          softWrap: false,
                          style: base.copyWith(fontSize: base.fontSize! * scale),
                        );
                      }),
                      const SizedBox(height: 4),
                    ],
                    if (showDescription && info.description.isNotEmpty) ...[
                      Text(
                        info.description,
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: AppTheme.inkText.withValues(alpha: 0.85)),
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
              if (locked)
                Container(
                  key: const ValueKey('plus-tag'),
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: AppTheme.accent.withValues(alpha: 0.8)),
                  ),
                  child: Text('Plus', style: TextStyle(color: AppTheme.accent, fontWeight: FontWeight.w600)),
                )
              else
                Icon(Icons.play_circle_outline, size: 34, color: AppTheme.inkText),
            ],
          ),
        ),
      ),
    );
  }
}

/// Inner Lands' Meditate grid: one meditation as a card of glass in space
/// (translucent, a soft glowing edge; on Paper, the paper card): its icon in
/// the app's cyan-to-violet glow, its title at the size every card shares
/// ([titleStyle], measured by the grid so no word breaks), and its length.
/// A Plus meditation, while Plus isn't open, shows the Plus tag and opens
/// Plus.
class MeditationGridCard extends StatelessWidget {
  final MeditationInfo info;
  final TextStyle titleStyle;
  final double iconSize;
  final int titleLines;
  const MeditationGridCard(
      {super.key, required this.info, required this.titleStyle, this.iconSize = 34, this.titleLines = 2});

  Future<int> _minutes() async {
    final meditation = await MeditationService().loadMeditation(info);
    final seconds = meditation.segments.fold<int>(0, (a, s) => a + s.duration);
    return (seconds / 60).round();
  }

  bool get _locked => !PlusAccess.open && (MeditationService.loaded?.isPlus(info.id) ?? false);

  /// The card's own padding, for the grid's measuring.
  static const padding = EdgeInsets.fromLTRB(14, 14, 14, 12);

  @override
  Widget build(BuildContext context) =>
      ValueListenableBuilder<bool>(valueListenable: PlusAccess.subscribed, builder: (context, open, child) => _card(context));

  Widget _card(BuildContext context) {
    final locked = _locked;
    final neon = AppTheme.isNeon;
    final radius = BorderRadius.circular(22);
    Widget icon = Icon(meditationIcon(info.icon), size: iconSize, color: Colors.white);
    icon = neon
        ? DecoratedBox(
            decoration: BoxDecoration(shape: BoxShape.circle, boxShadow: [
              BoxShadow(color: const Color(0xFF5CE8F7).withValues(alpha: 0.35), blurRadius: 18),
            ]),
            child: ShaderMask(
              blendMode: BlendMode.srcIn,
              shaderCallback: (r) => const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Color(0xFF7CF3FF), Color(0xFFB59BFF)],
              ).createShader(r),
              child: icon,
            ),
          )
        : Icon(meditationIcon(info.icon), size: iconSize, color: AppTheme.inkText);
    return Semantics(
      button: true,
      label: '${info.title}. ${info.description}',
      excludeSemantics: false,
      child: Material(
        color: neon ? const Color(0x5C0B1426) : AppTheme.surface,
        borderRadius: radius,
        child: InkWell(
          borderRadius: radius,
          onTap: () => locked
              ? openPlus(context)
              : Navigator.of(context).push(MaterialPageRoute(builder: (_) => MeditationPlayerScreen(meditationInfo: info))),
          child: Container(
            padding: padding,
            decoration: BoxDecoration(
              borderRadius: radius,
              border: neon
                  ? Border.all(color: AppTheme.primary.withValues(alpha: 0.45), width: 1.2)
                  : Border.all(color: AppTheme.inkText.withValues(alpha: 0.18)),
              boxShadow: neon ? [BoxShadow(color: AppTheme.primary.withValues(alpha: 0.16), blurRadius: 14)] : null,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    icon,
                    const Spacer(),
                    if (locked)
                      Container(
                        key: const ValueKey('plus-tag'),
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: AppTheme.accent.withValues(alpha: 0.8)),
                        ),
                        child: Text('Plus',
                            style: TextStyle(color: AppTheme.accent, fontWeight: FontWeight.w600, fontSize: 12)),
                      ),
                  ],
                ),
                const Spacer(),
                Text(info.title, style: titleStyle, maxLines: titleLines, softWrap: true),
                const SizedBox(height: 4),
                FutureBuilder<int>(
                  future: _minutes(),
                  builder: (context, snap) => Text(
                    snap.hasData ? '${snap.data} min' : ' ',
                    maxLines: 1,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(color: AppTheme.inkTextSoft),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
