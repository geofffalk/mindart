import 'dart:async';
import 'break_screen.dart';
import 'kids_voice.dart';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../widgets/puffy.dart';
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
  /// A word in [words] shown in a colour: a feeling, in the colour of the
  /// beastie it's about (never a colour of the feeling's own: no colour is
  /// tied to a feeling).
  final (String, Color)? highlight;
  /// The step's controls; [controlsKey] names the step (a change of key
  /// fades the old controls out and the new in).
  final Widget controls;
  final Object controlsKey;

  const KidsStage({
    super.key,
    required this.title,
    required this.stage,
    required this.words,
    this.highlight,
    required this.controls,
    required this.controlsKey,
    this.resizeForKeyboard = false,
    this.wiggle = 0,
    this.overlay,
    this.say,
    this.pauser,
  });

  /// The exercise's pause (its timers, animations and voice): a Pause button
  /// in the top bar while it runs. None (null) on choosers, finished steps
  /// and the calming screen: nothing to pause there.
  final KidsPauser? pauser;

  /// What the voice says, when it isn't [words] as shown (a worry the child
  /// named is said as "your worry monster": a name can't be recorded ahead).
  final String? say;

  /// Over the stage, touching it first (becoming the beastie's print).
  final Widget? overlay;

  /// The stage rocked by this angle (shaking out at the end).
  final double wiggle;

  /// The keyboard pushes the dock up (a step with typing).
  final bool resizeForKeyboard;

  static const wordsHeight = 62.0;

  /// The words' style: as big as fits in two lines across [width], from
  /// 23 down to [smallest] (a long line is never cut off mid-word).
  static const smallest = 18.0;
  static TextStyle wordsStyle(String words, double width, [TextScaler scaler = TextScaler.noScaling]) {
    for (var size = 23.0; size > smallest; size -= 1) {
      final style = kidsHeading(size);
      final tp = TextPainter(
        text: TextSpan(text: words, style: style),
        textAlign: TextAlign.center,
        textDirection: TextDirection.ltr,
        maxLines: 2,
        textScaler: scaler,
      )..layout(maxWidth: width);
      final fits = !tp.didExceedMaxLines;
      tp.dispose();
      if (fits) return style;
    }
    return kidsHeading(smallest);
  }
  // (two rows of big feeling buttons: the beastie keeps about half)
  static const controlsHeight = 188.0;

  TextSpan _spoken() {
    final h = highlight;
    final at = h == null ? -1 : words.indexOf(h.$1);
    if (h == null || at < 0) return TextSpan(text: words);
    final c = HSLColor.fromColor(h.$2);
    return TextSpan(children: [
      TextSpan(text: words.substring(0, at)),
      // (a little deeper than the beastie, to read well)
      TextSpan(text: h.$1, style: TextStyle(color: c.withLightness((c.lightness * 0.85).clamp(0.2, 0.42)).toColor())),
      TextSpan(text: words.substring(at + h.$1.length)),
    ]);
  }

  static Widget _fadeUp(Widget child, Animation<double> a) => FadeTransition(
        opacity: a,
        child: SlideTransition(
          position: Tween(begin: const Offset(0, 0.06), end: Offset.zero).animate(a),
          child: child,
        ),
      );

  @override
  Widget build(BuildContext context) {
    return _Speaker(line: say ?? words, pauser: pauser, child: _page(context));
  }

  Widget _page(BuildContext context) {
    return Scaffold(
      resizeToAvoidBottomInset: resizeForKeyboard,
      body: SafeArea(
        child: Stack(children: [
          _column(context),
          // told once, the first time there's a Pause to press
          if (pauser != null) const Positioned(top: 62, right: 10, child: PauseTip()),
        ]),
      ),
    );
  }

  Widget _column(BuildContext context) {
    return Column(children: [
          KidsTopBar(title, trailing: pauser == null ? null : PauseButton(pauser: pauser!)),
          Expanded(child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Transform.rotate(angle: wiggle, alignment: Alignment.bottomCenter, child: Stack(fit: StackFit.expand, children: [stage, if (overlay != null) overlay!])))),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 6, 20, 0),
            child: SizedBox(
              height: wordsHeight,
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 360),
                // the old line has gone before the new one comes (two lines
                // over each other were unreadable)
                switchInCurve: const Interval(0.5, 1, curve: Curves.easeOutCubic),
                switchOutCurve: const Interval(0.5, 1, curve: Curves.easeInCubic),
                transitionBuilder: _fadeUp,
                child: Center(
                  key: ValueKey(words),
                  // a long line is set a little smaller rather than cut off
                  child: LayoutBuilder(
                    builder: (context, box) => Text.rich(_spoken(),
                        textAlign: TextAlign.center,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: wordsStyle(words, box.maxWidth, MediaQuery.textScalerOf(context))),
                  ),
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
            // (a tablet: no wider than a hand can take in)
            child: Center(heightFactor: 1, child: SizedBox(
              height: controlsHeight,
              width: 560,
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
            )),
          ),
        ]);
  }
}

/// A simple emoji for each feeling, its main label (user), the word under
/// it. (No colour is tied to any feeling.)
const feelingEmoji = {
  Feeling.happy: '😀',
  Feeling.excited: '🤩',
  Feeling.calm: '😌',
  Feeling.sad: '😢',
  Feeling.lonely: '😔',
  Feeling.worried: '😟',
  Feeling.cross: '😠',
  Feeling.scared: '😨',
};

/// After these, at the end of an exercise, the app says once that telling
/// someone helps (user; as the worry monster always does).
const tenderFeelings = [Feeling.lonely, Feeling.sad, Feeling.scared];

/// Those words, if any of [felt] calls for them.
String? grownUpWords(Iterable<Feeling?> felt) {
  for (final f in tenderFeelings) {
    if (felt.contains(f)) return 'Feeling ${f.name}? Telling a grown-up you trust can really help.';
  }
  return null;
}

/// The feelings, each an emoji with its word under it, all alike, in an
/// even grid of four by two that never reflows: one already placed leaves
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
                    child: Puffy(
                    colour: selected == f ? KidsColours.go : KidsColours.card,
                    radius: 24,
                    depth: 6,
                    press: selected == f ? 0.8 : 0,
                    child: SizedBox(height: 78, width: double.infinity, child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                      Text(feelingEmoji[f]!, style: const TextStyle(fontSize: 34, height: 1.1)),
                      // (one line, a little smaller where it must be)
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(f.name,
                              maxLines: 1,
                              style: kidsBody(16, colour: selected == f ? Colors.white : KidsColours.ink, weight: FontWeight.w700)),
                        ),
                      ),
                    ])),
                  ),
                  ),
                ),
              ),
            ),
          ),
        );
    final all = Feeling.values;
    return Column(mainAxisSize: MainAxisSize.min, children: [
      Row(children: [for (final f in all.take(4)) chip(f)]),
      Row(children: [for (final f in all.skip(4)) chip(f)]),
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

  /// Round, lit from the left.
  static LinearGradient _round(Color c) => LinearGradient(
      colors: [Puffy.lighter(c, 0.25), Puffy.lighter(c, 0.6), c, Puffy.darker(c, 0.28)], stops: const [0, 0.22, 0.55, 1]);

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
                    decoration: BoxDecoration(gradient: _round(colour), borderRadius: const BorderRadius.vertical(top: Radius.circular(5))),
                  ),
                  Container(
                    width: 24,
                    height: 48,
                    alignment: Alignment.bottomCenter,
                    padding: const EdgeInsets.only(bottom: 5),
                    decoration: BoxDecoration(
                      gradient: _round(const Color(0xFFF4EFF7)),
                      borderRadius: BorderRadius.circular(8),
                      boxShadow: const [BoxShadow(color: Color(0x40302040), blurRadius: 4, offset: Offset(1, 2))],
                    ),
                    child: Container(width: 24, height: 8, decoration: BoxDecoration(gradient: _round(colour))),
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
                      gradient: _round(colour),
                      borderRadius: const BorderRadius.vertical(top: Radius.circular(10), bottom: Radius.circular(3)),
                      boxShadow: const [BoxShadow(color: Color(0x40302040), blurRadius: 3, offset: Offset(1, 1.5))],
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
          // one line, shrinking a little if the button is narrow
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(label,
                  maxLines: 1,
                  style: kidsPop(20, colour: quiet ? KidsColours.ink : Colors.white)),
            ),
          ),
        ),
      ),
    );
  }
}

/// A big puffy button: pressed, it squashes down.
class _ChunkyPress extends StatefulWidget {
  final VoidCallback? onTap;
  final Color face;
  final Widget child;
  const _ChunkyPress({required this.onTap, required this.face, required this.child});

  @override
  State<_ChunkyPress> createState() => _ChunkyPressState();
}

class _ChunkyPressState extends State<_ChunkyPress> {
  bool _down = false;

  @override
  Widget build(BuildContext context) {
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
      child: Puffy(
        colour: widget.face,
        radius: 30,
        press: _down ? 1 : 0,
        child: SizedBox(height: 58, width: double.infinity, child: Center(child: widget.child)),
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
        padding: const EdgeInsets.fromLTRB(14, 6, 14, 2),
        child: Row(children: [
          SizedBox(
            width: 72,
            child: Align(
              alignment: Alignment.centerLeft,
              child: PuffyButton.icon(Icons.close_rounded, label: 'Close', onTap: () => Navigator.of(context).pop()),
            ),
          ),
          Expanded(child: Text(title, textAlign: TextAlign.center, maxLines: 1, overflow: TextOverflow.ellipsis, style: kidsPop(17, colour: KidsColours.soft))),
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
  Widget build(BuildContext context) => Stack(clipBehavior: Clip.none, children: [
        const Positioned.fill(child: Puffy(colour: KidsColours.card, radius: 26, depth: 6)),
        SizedBox(height: 70, child: Container(
        height: 70,
        padding: const EdgeInsets.symmetric(horizontal: 8),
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
      )),
      ]);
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
            child: const Puffy(
              colour: KidsColours.card,
              radius: 30,
              child: SizedBox(width: 58, height: 58, child: Icon(Icons.undo_rounded, color: KidsColours.ink, size: 28)),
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

/// Says its [line] whenever it changes (and stops when it goes); quiet
/// while paused, and says the line again when the exercise carries on.
class _Speaker extends StatefulWidget {
  final String line;
  final KidsPauser? pauser;
  final Widget child;
  const _Speaker({required this.line, required this.pauser, required this.child});

  @override
  State<_Speaker> createState() => _SpeakerState();
}

class _SpeakerState extends State<_Speaker> {
  bool _wasPaused = false;

  void _say() {
    if (widget.pauser?.paused ?? false) return;
    KidsVoice.say(widget.line);
  }

  void _pauseChanged() {
    final p = widget.pauser!.paused;
    if (_wasPaused && !p) KidsVoice.say(widget.line);
    _wasPaused = p;
  }

  @override
  void initState() {
    super.initState();
    widget.pauser?.addListener(_pauseChanged);
    _wasPaused = widget.pauser?.paused ?? false;
    _say();
  }

  @override
  void didUpdateWidget(_Speaker old) {
    super.didUpdateWidget(old);
    if (old.pauser != widget.pauser) {
      old.pauser?.removeListener(_pauseChanged);
      widget.pauser?.addListener(_pauseChanged);
    }
    if (old.line != widget.line) _say();
  }

  @override
  void dispose() {
    widget.pauser?.removeListener(_pauseChanged);
    KidsVoice.hush();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// Pause (user: "Break" didn't make sense, and it never paused anything):
/// a round button with the pause sign and its word under it. Pressed, the
/// exercise freezes (its timers, its animations, the voice) and a sheet
/// says "Paused. That's OK." with Carry on / Something calming / Stop for now.
class PauseButton extends StatelessWidget {
  final KidsPauser pauser;
  const PauseButton({super.key, required this.pauser});

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: 'Pause',
        excludeSemantics: true,
        child: GestureDetector(
          key: const ValueKey('pause'),
          behavior: HitTestBehavior.opaque,
          onTap: () {
            HapticFeedback.lightImpact();
            showKidsPause(context, pauser);
          },
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Puffy(
              colour: Colors.white,
              radius: 19,
              depth: 4,
              child: SizedBox(width: 38, height: 38, child: Icon(Icons.pause_rounded, color: KidsColours.ink, size: 26)),
            ),
            const SizedBox(height: 1),
            Text('Pause', style: kidsBody(12, colour: KidsColours.soft, weight: FontWeight.w700)),
          ]),
        ),
      );
}

/// "You can press Pause whenever you like.": shown once, under the button,
/// the first time an exercise has one (then remembered).
class PauseTip extends StatefulWidget {
  const PauseTip({super.key});

  static const words = 'You can press Pause whenever you like.';
  static const _pref = 'kids_pause_told';

  @override
  State<PauseTip> createState() => _PauseTipState();
}

class _PauseTipState extends State<PauseTip> {
  bool _shown = false;
  Timer? _hide;

  @override
  void initState() {
    super.initState();
    SharedPreferences.getInstance().then((p) {
      if (!mounted || (p.getBool(PauseTip._pref) ?? false)) return;
      p.setBool(PauseTip._pref, true);
      setState(() => _shown = true);
      _hide = Timer(const Duration(seconds: 6), () {
        if (mounted) setState(() => _shown = false);
      });
    });
  }

  @override
  void dispose() {
    _hide?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => IgnorePointer(
        child: AnimatedOpacity(
          opacity: _shown ? 1 : 0,
          duration: const Duration(milliseconds: 300),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 200),
            child: Puffy(
              colour: Colors.white,
              radius: 16,
              depth: 4,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                child: Text(PauseTip.words, key: const ValueKey('pause-tip'), style: kidsBody(15, weight: FontWeight.w700)),
              ),
            ),
          ),
        ),
      );
}

/// The pause itself: everything stops, then the child chooses.
Future<void> showKidsPause(BuildContext context, KidsPauser pauser) async {
  pauser.pause();
  final choice = await showModalBottomSheet<String>(
    context: context,
    backgroundColor: Colors.transparent,
    isScrollControlled: true,
    builder: (_) => const _PauseSheet(),
  );
  if (!context.mounted) return;
  switch (choice) {
    case 'calm':
      await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const BreakScreen()));
      if (context.mounted) pauser.resume();
    case 'stop':
      Navigator.of(context).pop();
    default:
      pauser.resume();
  }
}

class _PauseSheet extends StatefulWidget {
  const _PauseSheet();

  @override
  State<_PauseSheet> createState() => _PauseSheetState();
}

class _PauseSheetState extends State<_PauseSheet> {
  bool _stopping = false;

  @override
  Widget build(BuildContext context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Puffy(
            colour: KidsColours.card,
            radius: 30,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 22, 20, 18),
              child: AnimatedSize(
                duration: const Duration(milliseconds: 220),
                child: Column(mainAxisSize: MainAxisSize.min, children: _stopping ? _stop() : _choose()),
              ),
            ),
          ),
        ),
      );

  List<Widget> _choose() => [
        Text("Paused. That's OK.", textAlign: TextAlign.center, style: kidsHeading(24)),
        const SizedBox(height: 18),
        KidsButton(key: const ValueKey('pause-carry-on'), label: 'Carry on', onTap: () => Navigator.of(context).pop('on')),
        const SizedBox(height: 12),
        KidsButton(key: const ValueKey('pause-calm'), label: 'Something calming', quiet: true, onTap: () => Navigator.of(context).pop('calm')),
        const SizedBox(height: 6),
        KidsLink(key: const ValueKey('pause-stop'), label: 'Stop for now', onTap: () => setState(() => _stopping = true)),
      ];

  // (stopping is never scolded; nothing unsaved is kept)
  List<Widget> _stop() => [
        Text('Well done for listening to yourself.', textAlign: TextAlign.center, style: kidsHeading(22)),
        const SizedBox(height: 6),
        Text('You can come back any time.', textAlign: TextAlign.center, style: kidsBody(18)),
        const SizedBox(height: 18),
        KidsButton(key: const ValueKey('pause-home'), label: 'Back home', onTap: () => Navigator.of(context).pop('stop')),
      ];
}

/// What an exercise can pause: its timers ([KidsTimers.after]) and the
/// animations it registered ([KidsTimers.pausable]); listeners hear when it
/// pauses and carries on (the voice is quiet while paused).
class KidsPauser extends ChangeNotifier {
  bool _paused = false;
  bool get paused => _paused;
  final _timers = <_PauseTimer>[];
  final _controllers = <AnimationController, ({bool repeat, bool reverse})>{};
  final _running = <AnimationController, AnimationStatus>{};
  Timer? _tick;
  static const _step = Duration(milliseconds: 20);

  void after(Duration d, VoidCallback then) {
    _timers.add(_PauseTimer(d, then));
    _ensureTick();
  }

  void _ensureTick() {
    if (_paused || _timers.isEmpty || _tick != null) return;
    _tick = Timer.periodic(_step, (_) {
      if (_paused) return;
      for (final t in [..._timers]) {
        t.left -= _step;
        if (t.left <= Duration.zero) {
          _timers.remove(t);
          t.then();
        }
      }
      if (_timers.isEmpty) {
        _tick?.cancel();
        _tick = null;
      }
    });
  }

  T add<T extends AnimationController>(T c, {bool repeat = false, bool reverse = false}) {
    _controllers[c] = (repeat: repeat, reverse: reverse);
    return c;
  }

  void pause() {
    if (_paused) return;
    _paused = true;
    _tick?.cancel();
    _tick = null;
    _running.clear();
    for (final c in _controllers.keys) {
      if (c.isAnimating) {
        _running[c] = c.status;
        c.stop();
      }
    }
    KidsVoice.hush();
    notifyListeners();
  }

  void resume() {
    if (!_paused) return;
    _paused = false;
    for (final MapEntry(key: c, value: status) in _running.entries) {
      final how = _controllers[c]!;
      if (how.repeat) {
        c.repeat(reverse: how.reverse);
      } else if (status == AnimationStatus.reverse) {
        c.reverse();
      } else {
        c.forward();
      }
    }
    _running.clear();
    _ensureTick();
    notifyListeners();
  }

  @override
  void dispose() {
    _tick?.cancel();
    _timers.clear();
    super.dispose();
  }
}

class _PauseTimer {
  Duration left;
  final VoidCallback then;
  _PauseTimer(this.left, this.then);
}

/// An exercise's steps to come, pausable: timers cancelled when it closes
/// (a child may leave part way), and frozen while it's paused, as are the
/// animations given to [pausable].
mixin KidsTimers<T extends StatefulWidget> on State<T> {
  final KidsPauser pauser = KidsPauser();

  /// [then], after [d] of running time (not paused), if still open.
  void after(Duration d, VoidCallback then) => pauser.after(d, () {
        if (mounted) then();
      });

  /// [c], frozen while paused ([repeat]: it was repeating, [reverse] too).
  C pausable<C extends AnimationController>(C c, {bool repeat = false, bool reverse = false}) =>
      pauser.add(c, repeat: repeat, reverse: reverse);

  bool get paused => pauser.paused;

  @override
  void dispose() {
    pauser.dispose();
    super.dispose();
  }
}
