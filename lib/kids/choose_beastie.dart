import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'beastie.dart';
import 'beastie_carousel.dart';
import 'beastie_figure.dart';
import 'beastie_parts.dart';
import 'kids_ritual.dart';
import 'kids_widgets.dart';
import 'maker_screen.dart';

/// The start of every exercise about the child's own body (user: the choice
/// belongs in these, not on the menu: the worry and the head have no
/// beastie to be): "Who are you today?" The carousel, last time's in front,
/// a fingerprint on it. Choosing and becoming are one step: swipe, then hold.
/// The others slip away, the chosen one fills the stage, and the exercise
/// carries on with it in the same place.
class ChooseBeastie extends StatefulWidget {
  final String title;
  final Widget Function(Beastie beastie) exercise;
  /// Breaths together while becoming (see [KidsRitual.breaths]).
  final int breaths;
  /// The share of the stage's height the exercise draws it in.
  final double heightFactor;
  /// Tests: the cast (else the app's, and the child's own).
  final List<Beastie>? cast;

  const ChooseBeastie({
    super.key,
    required this.title,
    required this.exercise,
    this.breaths = 2,
    this.heightFactor = 1,
    this.cast,
    this.become = true,
    this.pickWords = 'Pick your beastie for today.',
  });

  /// Become it (a fingerprint held), or only pick it (a tap on This one:
  /// the breathing buddy).
  final bool become;
  final String pickWords;

  @override
  State<ChooseBeastie> createState() => _ChooseBeastieState();
}

class _ChooseBeastieState extends State<ChooseBeastie> with TickerProviderStateMixin {
  static const _pref = 'kids_buddy';
  List<Beastie> _cast = const [];
  String? _id;
  /// The place at the front (the last place is Make one).
  int _front = 0;
  Beastie? _become;

  late final KidsRitual _ritual = KidsRitual(this, breaths: widget.breaths, onBecome: () {
    if (mounted) setState(() => _become = _chosen);
  });

  Beastie? get _chosen => _front < _cast.length ? _cast[_front] : null;

  @override
  void initState() {
    super.initState();
    if (widget.become) _ritual.startBecome();
    _load();
  }

  @override
  void dispose() {
    _ritual.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final cast = widget.cast ?? [...await Beastie.load(), ...await Beastie.loadMade()];
    final saved = _id ?? (await SharedPreferences.getInstance()).getString(_pref);
    if (!mounted) return;
    setState(() {
      _cast = cast;
      _front = math.max(0, cast.indexWhere((b) => b.id == saved));
      _id = cast.isEmpty ? null : cast[_front].id;
    });
  }

  void _toFront(int i) {
    if (i == _front) return;
    setState(() => _front = i);
    final b = _chosen;
    if (b == null) return;
    _id = b.id;
    _ritual.startBecome(); // (another one: from the start)
    SharedPreferences.getInstance().then((p) => p.setString(_pref, b.id));
  }

  Future<void> _make(BeastieRecipe? editing) async {
    final made = await Navigator.of(context).push<Beastie>(MaterialPageRoute(builder: (_) => MakerScreen(editing: editing)));
    if (made != null) {
      _id = made.id;
      (await SharedPreferences.getInstance()).setString(_pref, made.id);
    }
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final b = _become;
    if (b != null) return widget.exercise(b);
    return AnimatedBuilder(
      animation: _ritual.changes,
      builder: (context, _) {
        final chosen = _chosen;
        return KidsStage(
          title: widget.title,
          words: chosen == null && _cast.isNotEmpty
              ? 'Make a beastie of your own.'
              : widget.become
                  ? _ritual.becomeWords
                  : widget.pickWords,
          controlsKey: chosen?.id ?? 'make',
          controls: chosen == null
              ? const SizedBox.shrink()
              : Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                  if (chosen.recipe != null)
                    KidsLink(label: 'Change it', onTap: () => _make(chosen.recipe)),
                  if (widget.become)
                    RitualSkip(_ritual)
                  else
                    SizedBox(
                      width: 200,
                      child: KidsButton(
                          key: const ValueKey('this-one'), label: 'This one', onTap: () => setState(() => _become = chosen)),
                    ),
                ]),
          stage: _cast.isEmpty
              ? const SizedBox.shrink()
              : BeastieCarousel(
                  // (a new one made: laid out afresh, with it in front)
                  key: ValueKey('${_cast.length} ${_cast.map((b) => b.bodyAsset).join()}'),
                  beasties: _cast,
                  selected: _front.clamp(0, _cast.length - 1),
                  onFront: _toFront,
                  onMake: () => _make(null),
                  locked: () => _ritual.holding || _ritual.arrived,
                  focus: _ritual.focus,
                  heightFactor: widget.heightFactor,
                  front: (b) => !widget.become ? BeastieFigure(beastie: b) : Stack(fit: StackFit.expand, clipBehavior: Clip.none, children: [
                    BeastieFigure(
                      beastie: b,
                      belly: _ritual.belly,
                      swell: _ritual.spring,
                      touch: beastieTummy(b),
                      touchSpread: _ritual.lit,
                      touchLight: _ritual.light,
                    ),
                    BecomePrint(ritual: _ritual, beastie: b),
                  ]),
                ),
        );
      },
    );
  }
}
