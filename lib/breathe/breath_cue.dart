import 'package:flutter/material.dart';

import '../config/flavor.dart';
import '../config/theme.dart';
import 'breathe_page.dart';

/// What to do with the breath, read at a glance: this breath, a countdown of
/// its own where there is one to keep, and what comes next, each in a panel.
/// First in Rose Window (user, 29 Dec 2026), then in everything that is
/// breathed (30 Dec 2026: "a panel with current breath, a next up panel, and
/// clear countdown if required, not embedded in sentence").
class BreathCue extends StatelessWidget {
  /// This breath: a word or two.
  final String now;

  /// The countdown, and what it counts when that isn't seconds.
  final int? count;
  final String? unit;
  final String? next;

  /// A line under the panels: how it went, or why.
  final String? note;

  /// Lit: it is time to change, or (for [next]) it matters that it is coming.
  final bool change, changeNext;

  /// Over a picture (always dark glass), and all in one low row.
  final bool onPicture, compact;

  /// The panels' keys begin with it.
  final String id;
  const BreathCue(this.now,
      {super.key,
      this.count,
      this.unit,
      this.next,
      this.note,
      this.change = false,
      this.changeNext = false,
      this.onPicture = false,
      this.compact = false,
      this.id = 'cue'});

  /// The words for a breath, one way everywhere: short ones for a glance, and
  /// a child's own for children.
  static String say(String word) => Flavor.isKids
      ? switch (word) { 'Inhale' => 'Breathe in', 'Exhale' => 'Breathe out', _ => word }
      : switch (word) { 'Breathe in' => 'Inhale', 'Breathe out' => 'Exhale', _ => word };

  static const free = 'Breathe freely', waiting = 'Waiting for your breath';

  @override
  Widget build(BuildContext context) {
    final ink = onPicture ? Colors.white : pageInk, high = compact ? 46.0 : 64.0;
    final back = onPicture ? const Color(0xB3182044) : ink.withValues(alpha: 0.08);
    Widget panel(String key, Widget child, {required bool lit, double? height}) => AnimatedContainer(
          key: ValueKey('$id-$key'),
          duration: const Duration(milliseconds: 150),
          height: height ?? high,
          padding: EdgeInsets.symmetric(horizontal: compact ? 9 : 12),
          alignment: Alignment.center,
          decoration: BoxDecoration(
              color: lit ? AppTheme.primary : back,
              // (over a dark picture the glass needs an edge)
              border: onPicture ? Border.all(color: Colors.white.withValues(alpha: lit ? 0.7 : 0.28)) : null,
              borderRadius: BorderRadius.circular(compact ? 13 : 16)),
          child: FittedBox(fit: BoxFit.scaleDown, child: child),
        );
    // (the words change with their panel, or they'd be lost on it for a moment)
    Widget text(String s, double size, {required bool lit, double fade = 1, FontWeight weight = FontWeight.w700}) => AnimatedDefaultTextStyle(
        duration: const Duration(milliseconds: 150),
        style: DefaultTextStyle.of(context).style.copyWith(color: (lit ? onAccent : ink).withValues(alpha: fade), fontSize: size, fontWeight: weight, height: 1.15),
        child: Text(s));
    final word = Semantics(liveRegion: true, child: panel('word', text(say(now), compact ? 23 : 32, lit: change), lit: change));
    final seconds = count == null
        ? null
        : panel(
            'seconds',
            unit == null
                ? text('$count', compact ? 27 : 38, lit: change)
                : Row(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.center, children: [
                    text('$count', compact ? 27 : 38, lit: change),
                    const SizedBox(width: 5),
                    text(unit!, compact ? 13 : 15, lit: change, weight: FontWeight.w500),
                  ]),
            lit: change);
    Widget coming(double height) => panel(
        'next',
        Row(mainAxisSize: MainAxisSize.min, children: [
          text('Next', compact ? 13 : 14, lit: changeNext, fade: 0.75, weight: FontWeight.w500),
          const SizedBox(width: 7),
          text(say(next!), compact ? 17 : 18, lit: changeNext, weight: FontWeight.w600),
        ]),
        lit: changeNext,
        height: height);
    final wide = unit == null ? (compact ? 48.0 : 84.0) : (compact ? 84.0 : 112.0), gap = compact ? 6.0 : 10.0;
    return ConstrainedBox(
      constraints: BoxConstraints(maxWidth: compact ? 440 : 340),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Expanded(flex: 5, child: word),
          if (seconds != null) ...[SizedBox(width: gap), SizedBox(width: wide, child: seconds)],
          if (compact && next != null) ...[SizedBox(width: gap), Expanded(flex: 4, child: coming(high))],
        ]),
        if (!compact && next != null) ...[const SizedBox(height: 8), coming(38)],
        if (note != null)
          Padding(
            padding: const EdgeInsets.only(top: 5),
            child: Text(note!,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: TextStyle(
                    color: ink.withValues(alpha: onPicture ? 1 : 0.75),
                    fontSize: 15,
                    shadows: onPicture ? const [Shadow(blurRadius: 8, color: Color(0xCC070C20))] : null)),
          ),
      ]),
    );
  }
}
