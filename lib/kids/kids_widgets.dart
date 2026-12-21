import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'beastie.dart';
import 'kids_app.dart';

/// Felt-tip pens: bright, easy to tell apart, none tied to a feeling.
const kidsPens = [
  Color(0xFFFF4D4D), Color(0xFFFF9F1C), Color(0xFFFFD23F), Color(0xFF3DDC84),
  Color(0xFF2EC4F1), Color(0xFF4D6BFF), Color(0xFFB45CFF), Color(0xFFFF6EC7),
];

/// The pen in the child's hand: the one they last chose (user), or at first
/// one at random (so no colour is suggested), so the first scribble works.
class KidsPenMemory {
  static const _key = 'kids_pen';

  static Future<Color> load() async {
    final saved = (await SharedPreferences.getInstance()).getInt(_key);
    for (final c in kidsPens) {
      if (c.toARGB32() == saved) return c;
    }
    return kidsPens[math.Random().nextInt(kidsPens.length)];
  }

  static Future<void> save(Color c) async => (await SharedPreferences.getInstance()).setInt(_key, c.toARGB32());
}

/// An exercise's screen: the beastie on a stage that never moves or changes
/// size, and below it a dock of fixed height: the words (at most two lines)
/// and the controls, each cross-fading and sliding gently when they change,
/// so nothing jumps between steps.
class KidsStage extends StatelessWidget {
  final String title;
  final Widget stage;
  final String words;
  /// The step's controls; [controlsKey] names the step (a change of key
  /// fades the old controls out and the new in).
  final Widget controls;
  final Object controlsKey;

  const KidsStage({
    super.key,
    required this.title,
    required this.stage,
    required this.words,
    required this.controls,
    required this.controlsKey,
    this.resizeForKeyboard = false,
    this.wiggle = 0,
    this.overlay,
  });

  /// Over the stage, touching it first (becoming the beastie's print).
  final Widget? overlay;

  /// The stage rocked by this angle (shaking out at the end).
  final double wiggle;

  /// The keyboard pushes the dock up (a step with typing).
  final bool resizeForKeyboard;

  static const wordsHeight = 62.0;
  static const controlsHeight = 162.0;

  static Widget _fadeUp(Widget child, Animation<double> a) => FadeTransition(
        opacity: a,
        child: SlideTransition(
          position: Tween(begin: const Offset(0, 0.06), end: Offset.zero).animate(a),
          child: child,
        ),
      );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      resizeToAvoidBottomInset: resizeForKeyboard,
      body: SafeArea(
        child: Column(children: [
          KidsTopBar(title),
          Expanded(child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Transform.rotate(angle: wiggle, alignment: Alignment.bottomCenter, child: Stack(fit: StackFit.expand, children: [stage, if (overlay != null) overlay!])))),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 6, 20, 0),
            child: SizedBox(
              height: wordsHeight,
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 220),
                switchInCurve: Curves.easeOutCubic,
                switchOutCurve: Curves.easeInCubic,
                transitionBuilder: _fadeUp,
                child: Center(
                  key: ValueKey(words),
                  child: Text(words,
                      textAlign: TextAlign.center, maxLines: 2, overflow: TextOverflow.ellipsis, style: kidsHeading(23)),
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
            child: SizedBox(
              height: controlsHeight,
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 260),
                switchInCurve: Curves.easeOutCubic,
                switchOutCurve: Curves.easeInCubic,
                transitionBuilder: _fadeUp,
                layoutBuilder: (current, previous) => Stack(
                  alignment: Alignment.bottomCenter,
                  children: [...previous, if (current != null) current],
                ),
                child: KeyedSubtree(key: ValueKey(controlsKey), child: controls),
              ),
            ),
          ),
        ]),
      ),
    );
  }
}

/// A simple emoji for each feeling, its main label (user), the word under
/// it. (No colour is tied to any feeling.)
const feelingEmoji = {
  Feeling.happy: '😀',
  Feeling.calm: '😌',
  Feeling.sad: '😢',
  Feeling.worried: '😟',
  Feeling.cross: '😠',
  Feeling.scared: '😨',
};

/// The feelings, each an emoji with its word under it, all alike, in an
/// even grid of three by two that never reflows: one already placed leaves
/// its place empty.
class FeelingChips extends StatelessWidget {
  final Feeling? selected;
  final ValueChanged<Feeling> onPick;
  /// Feelings already placed: not offered again.
  final Set<Feeling> hidden;
  /// Feelings already picked where several can be: dimmed, with a tick;
  /// tapped again, they're let go (user).
  final Set<Feeling> ticked;
  const FeelingChips(
      {super.key, required this.selected, required this.onPick, this.hidden = const {}, this.ticked = const {}});

  @override
  Widget build(BuildContext context) {
    Widget chip(Feeling f) => Expanded(
          child: Padding(
            padding: const EdgeInsets.all(5),
            child: Visibility(
              visible: !hidden.contains(f),
              maintainSize: true,
              maintainAnimation: true,
              maintainState: true,
              child: Semantics(
                button: true,
                selected: selected == f || ticked.contains(f),
                label: f.name,
                excludeSemantics: true,
                child: _Pressable(
                  onTap: () {
                    HapticFeedback.selectionClick();
                    onPick(f);
                  },
                  child: _Ticked(
                    on: ticked.contains(f),
                    child: AnimatedContainer(
                    duration: const Duration(milliseconds: 160),
                    height: 66,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: selected == f ? KidsColours.ink : KidsColours.card,
                      borderRadius: BorderRadius.circular(20),
                      boxShadow: [
                        BoxShadow(color: selected == f ? Colors.transparent : KidsColours.edge, offset: const Offset(0, 4)),
                      ],
                    ),
                    child: Column(mainAxisSize: MainAxisSize.min, children: [
                      Text(feelingEmoji[f]!, style: const TextStyle(fontSize: 28, height: 1.1)),
                      Text(f.name,
                          style: kidsBody(14, colour: selected == f ? Colors.white : KidsColours.ink, weight: FontWeight.w700)),
                    ]),
                  ),
                  ),
                ),
              ),
            ),
          ),
        );
    final all = Feeling.values;
    return Column(mainAxisSize: MainAxisSize.min, children: [
      Row(children: [for (final f in all.take(3)) chip(f)]),
      Row(children: [for (final f in all.skip(3)) chip(f)]),
    ]);
  }
}

/// A chip already picked: dimmed, a tick on its corner.
class _Ticked extends StatelessWidget {
  final bool on;
  final Widget child;
  const _Ticked({required this.on, required this.child});

  @override
  Widget build(BuildContext context) => Stack(clipBehavior: Clip.none, children: [
        AnimatedOpacity(opacity: on ? 0.45 : 1, duration: const Duration(milliseconds: 160), child: child),
        Positioned(
          top: -4,
          right: -4,
          child: AnimatedScale(
            scale: on ? 1 : 0,
            duration: const Duration(milliseconds: 200),
            curve: Curves.easeOutBack,
            child: Container(
              width: 26,
              height: 26,
              decoration: BoxDecoration(
                color: KidsColours.ink,
                shape: BoxShape.circle,
                border: Border.all(color: Colors.white, width: 2),
              ),
              child: const Icon(Icons.check_rounded, color: Colors.white, size: 16),
            ),
          ),
        ),
      ]);
}

/// Anything tappable that dips a little when pressed and springs back.
class _Pressable extends StatefulWidget {
  final Widget child;
  final VoidCallback? onTap;
  const _Pressable({required this.child, required this.onTap});

  @override
  State<_Pressable> createState() => _PressableState();
}

class _PressableState extends State<_Pressable> {
  bool _down = false;

  @override
  Widget build(BuildContext context) => GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: widget.onTap == null ? null : (_) => setState(() => _down = true),
        onTapCancel: () => setState(() => _down = false),
        onTapUp: (_) => setState(() => _down = false),
        onTap: widget.onTap,
        child: AnimatedScale(
          scale: _down ? 0.95 : 1,
          duration: Duration(milliseconds: _down ? 90 : 220),
          curve: _down ? Curves.easeOut : Curves.easeOutBack,
          child: widget.child,
        ),
      );
}

/// A felt-tip pen standing in the tray: a white barrel with a band of its
/// colour, its coloured tip and cap; the chosen one rises out of the tray
/// with its cap popped up above it.
class PenButton extends StatelessWidget {
  final Color colour;
  final bool chosen;
  final VoidCallback onTap;
  const PenButton({super.key, required this.colour, required this.chosen, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: chosen,
      label: 'Pen',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          HapticFeedback.selectionClick();
          onTap();
        },
        child: TweenAnimationBuilder<double>(
          tween: Tween(end: chosen ? 1 : 0),
          duration: const Duration(milliseconds: 320),
          curve: Curves.easeOutBack,
          builder: (context, lift, _) => SizedBox(
            width: 34,
            height: 76,
            child: Stack(clipBehavior: Clip.none, alignment: Alignment.bottomCenter, children: [
              // the pen: tip and barrel, rising when chosen
              Positioned(
                bottom: 4 + 12 * lift,
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Container(
                    width: 10,
                    height: 8,
                    decoration: BoxDecoration(color: colour, borderRadius: const BorderRadius.vertical(top: Radius.circular(5))),
                  ),
                  Container(
                    width: 24,
                    height: 48,
                    alignment: Alignment.bottomCenter,
                    padding: const EdgeInsets.only(bottom: 5),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(7),
                      border: Border.all(color: KidsColours.paperInk.withValues(alpha: 0.75), width: 1.8),
                    ),
                    child: Container(width: 16, height: 6, decoration: BoxDecoration(color: colour, borderRadius: BorderRadius.circular(3))),
                  ),
                ]),
              ),
              // the cap: on the tip; chosen, it pops up above its own pen
              Positioned(
                bottom: 46 + 12 * lift + 6 * lift,
                child: Transform.rotate(
                  angle: 0.35 * lift,
                  child: Container(
                    width: 18,
                    height: 20,
                    decoration: BoxDecoration(
                      color: colour,
                      borderRadius: const BorderRadius.vertical(top: Radius.circular(9), bottom: Radius.circular(3)),
                      border: Border.all(color: KidsColours.paperInk.withValues(alpha: 0.75), width: 1.8),
                    ),
                  ),
                ),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

class KidsButton extends StatelessWidget {
  final String label;
  final VoidCallback? onTap;
  final bool quiet;
  const KidsButton({super.key, required this.label, required this.onTap, this.quiet = false});

  @override
  Widget build(BuildContext context) {
    final face = quiet ? KidsColours.glass : KidsColours.go;
    final base = quiet ? KidsColours.edge : const Color(0xFFD24F33);
    return Semantics(
      button: true,
      enabled: onTap != null,
      label: label,
      excludeSemantics: true,
      child: AnimatedOpacity(
        opacity: onTap == null ? 0.4 : 1,
        duration: const Duration(milliseconds: 180),
        child: _ChunkyPress(
          onTap: onTap,
          face: face,
          base: base,
          // one line, shrinking a little if the button is narrow
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(label,
                  maxLines: 1,
                  style: kidsBody(20, colour: quiet ? KidsColours.ink : Colors.white, weight: FontWeight.w700)),
            ),
          ),
        ),
      ),
    );
  }
}

/// A chunky button: a face on a darker base; pressed, the face sinks onto it.
class _ChunkyPress extends StatefulWidget {
  final VoidCallback? onTap;
  final Color face, base;
  final Widget child;
  const _ChunkyPress({required this.onTap, required this.face, required this.base, required this.child});

  @override
  State<_ChunkyPress> createState() => _ChunkyPressState();
}

class _ChunkyPressState extends State<_ChunkyPress> {
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    const depth = 6.0;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: widget.onTap == null ? null : (_) => setState(() => _down = true),
      onTapCancel: () => setState(() => _down = false),
      onTapUp: (_) => setState(() => _down = false),
      onTap: widget.onTap == null
          ? null
          : () {
              HapticFeedback.lightImpact();
              widget.onTap!();
            },
      child: SizedBox(
        height: 58 + depth,
        width: double.infinity,
        child: Stack(children: [
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            height: 58,
            child: DecoratedBox(
              decoration: BoxDecoration(color: widget.base, borderRadius: BorderRadius.circular(22)),
            ),
          ),
          AnimatedPositioned(
            duration: Duration(milliseconds: _down ? 70 : 180),
            curve: _down ? Curves.easeOut : Curves.easeOutBack,
            left: 0,
            right: 0,
            top: _down ? depth - 1 : 0,
            height: 58,
            child: Container(
              alignment: Alignment.center,
              decoration: BoxDecoration(color: widget.face, borderRadius: BorderRadius.circular(22)),
              child: widget.child,
            ),
          ),
        ]),
      ),
    );
  }
}

/// An exercise's top bar: close on the left, its title in the middle.
class KidsTopBar extends StatelessWidget {
  final String title;
  /// On the right (e.g. My book's Edit).
  final Widget? trailing;
  const KidsTopBar(this.title, {super.key, this.trailing});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(8, 4, 8, 0),
        child: Row(children: [
          IconButton(
            tooltip: 'Close',
            iconSize: 30,
            icon: const Icon(Icons.close_rounded, color: KidsColours.ink),
            onPressed: () => Navigator.of(context).pop(),
          ),
          Expanded(child: Text(title, textAlign: TextAlign.center, style: kidsBody(17, colour: KidsColours.soft))),
          SizedBox(width: 72, child: Align(alignment: Alignment.centerRight, child: trailing)),
        ]),
      );
}

/// The felt-tip pens standing in their tray, evenly spaced, the chosen one
/// lifted out; they rise in one after another as they appear.
class PenRow extends StatefulWidget {
  final Color? chosen;
  final ValueChanged<Color> onPick;
  const PenRow({super.key, required this.chosen, required this.onPick});

  @override
  State<PenRow> createState() => _PenRowState();
}

class _PenRowState extends State<PenRow> with SingleTickerProviderStateMixin {
  late final AnimationController _in = AnimationController(vsync: this, duration: const Duration(milliseconds: 560))
    ..forward();

  @override
  void dispose() {
    _in.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Container(
        height: 70,
        padding: const EdgeInsets.symmetric(horizontal: 8),
        decoration: BoxDecoration(
          color: KidsColours.card,
          borderRadius: BorderRadius.circular(22),
          boxShadow: const [BoxShadow(color: KidsColours.edge, offset: Offset(0, 4))],
        ),
        child: AnimatedBuilder(
          animation: _in,
          builder: (context, _) => Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              for (final (i, c) in kidsPens.indexed)
                Builder(builder: (context) {
                  final start = i * 0.06;
                  final t = Curves.easeOutBack.transform(((_in.value - start) / 0.5).clamp(0.0, 1.0));
                  return Opacity(
                    opacity: t.clamp(0.0, 1.0),
                    child: Transform.translate(
                      offset: Offset(0, 18 * (1 - t)),
                      child: PenButton(colour: c, chosen: widget.chosen == c, onTap: () => widget.onPick(c)),
                    ),
                  );
                }),
            ],
          ),
        ),
      );
}

/// Rub out the last scribble: a small round button beside the main one
/// (fewer big buttons to choose between).
class RubOutButton extends StatelessWidget {
  final VoidCallback? onTap;
  const RubOutButton({super.key, required this.onTap});

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        enabled: onTap != null,
        label: 'Rub out',
        excludeSemantics: true,
        child: AnimatedOpacity(
          opacity: onTap == null ? 0.4 : 1,
          duration: const Duration(milliseconds: 180),
          child: GestureDetector(
            key: const ValueKey('rub-out'),
            onTap: onTap == null
                ? null
                : () {
                    HapticFeedback.lightImpact();
                    onTap!();
                  },
            child: Container(
              width: 58,
              height: 58,
              margin: const EdgeInsets.only(bottom: 6),
              decoration: const BoxDecoration(
                color: KidsColours.card,
                shape: BoxShape.circle,
                boxShadow: [BoxShadow(color: KidsColours.edge, offset: Offset(0, 5))],
              ),
              child: const Icon(Icons.undo_rounded, color: KidsColours.ink, size: 28),
            ),
          ),
        ),
      );
}

/// A quiet way to do something less usual: just its words.
class KidsLink extends StatelessWidget {
  final String label;
  final VoidCallback? onTap;
  const KidsLink({super.key, required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) => TextButton(
        onPressed: onTap,
        child: Text(label, style: kidsBody(17, colour: KidsColours.soft, weight: FontWeight.w700)),
      );
}
