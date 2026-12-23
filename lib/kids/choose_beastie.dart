import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'beastie.dart';
import 'beastie_carousel.dart';
import 'beastie_figure.dart';
import 'beastie_parts.dart';
import 'kids_widgets.dart';
import 'maker_screen.dart';

/// Picking a beastie (Balloon belly's breathing buddy): the carousel, last
/// time's in front; swipe, then "This one". (No becoming any more: review
/// §3·0, 23 Dec 2026; the beasties play feelings, the child is themselves.)
class ChooseBeastie extends StatefulWidget {
  final String title;
  final Widget Function(Beastie beastie) exercise;
  /// The share of the stage's height the exercise draws it in.
  final double heightFactor;
  /// Tests: the cast (else the app's, and the child's own).
  final List<Beastie>? cast;
  final String pickWords;

  const ChooseBeastie({
    super.key,
    required this.title,
    required this.exercise,
    this.heightFactor = 1,
    this.cast,
    this.pickWords = 'Pick your beastie for today.',
  });

  @override
  State<ChooseBeastie> createState() => _ChooseBeastieState();
}

class _ChooseBeastieState extends State<ChooseBeastie> {
  static const _pref = 'kids_buddy';
  List<Beastie> _cast = const [];
  String? _id;
  /// The place at the front (the last place is Make one).
  int _front = 0;
  Beastie? _become;


  Beastie? get _chosen => _front < _cast.length ? _cast[_front] : null;

  @override
  void initState() {
    super.initState();
    _load();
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
    final chosen = _chosen;
    return KidsStage(
      title: widget.title,
      words: chosen == null && _cast.isNotEmpty ? 'Make a beastie of your own.' : widget.pickWords,
      controlsKey: chosen?.id ?? 'make',
      controls: chosen == null
          ? const SizedBox.shrink()
          : Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              if (chosen.recipe != null) KidsLink(label: 'Change it', onTap: () => _make(chosen.recipe)),
              SizedBox(
                width: 200,
                child: KidsButton(key: const ValueKey('this-one'), label: 'This one', onTap: () => setState(() => _become = chosen)),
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
              locked: () => false,
              heightFactor: widget.heightFactor,
              front: (b) => BeastieFigure(beastie: b),
            ),
    );
  }
}
