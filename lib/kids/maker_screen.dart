import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import 'beastie.dart';
import 'beastie_figure.dart';
import 'beastie_arms.dart';
import 'beastie_parts.dart';
import 'kids_app.dart';
import 'kids_widgets.dart';

/// Make a beastie: a body shape, something on top, arms, legs, a tail and a
/// colour, from big picture buttons (each shows the beastie with that
/// choice), or Surprise me. The parts melt into one smooth silhouette, so
/// every exercise works on it. No name is asked for. Returns the beastie
/// (null: nothing made, or it was let go).
class MakerScreen extends StatefulWidget {
  /// One to change (null: a new one).
  final BeastieRecipe? editing;
  const MakerScreen({super.key, this.editing});

  static const title = 'Make a beastie';

  @override
  State<MakerScreen> createState() => _MakerScreenState();
}

enum _Part { body, edge, top, eyes, arms, legs, tail, colour }

class _MakerScreenState extends State<MakerScreen> {
  late BeastieRecipe _r = widget.editing ??
      BeastieRecipe(id: 'm${DateTime.now().millisecondsSinceEpoch}');
  Beastie? _shown;
  _Part _part = _Part.body;
  Map<String, BodyShape> _shapes = const {};

  @override
  void initState() {
    super.initState();
    BodyShape.load().then((s) {
      if (!mounted) return;
      setState(() => _shapes = s);
      _show();
    });
  }

  Future<void> _show() async {
    final b = await Beastie.prepare(_r);
    if (mounted && b != null && b.recipe == _r) setState(() => _shown = b);
  }

  void _set(BeastieRecipe r) {
    setState(() => _r = r);
    _show();
  }

  Future<void> _done() async {
    await Beastie.keepMade(_r);
    if (!mounted) return;
    Navigator.of(context).pop(_shown);
  }

  Future<void> _letGo() async {
    final sure = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: KidsColours.page,
        title: Text('Say goodbye to this beastie?', style: kidsHeading(22)),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text('Keep it', style: kidsBody(18))),
          TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text('Goodbye', style: kidsBody(18))),
        ],
      ),
    );
    if (sure != true || !mounted) return;
    await Beastie.keepMade(_r, remove: true);
    if (mounted) Navigator.of(context).pop();
  }

  static String _label(_Part p) => switch (p) {
        _Part.body => 'Body',
        _Part.edge => 'Fur',
        _Part.top => 'Head',
        _Part.eyes => 'Eyes',
        _Part.arms => 'Arms',
        _Part.legs => 'Legs',
        _Part.tail => 'Tail',
        _Part.colour => 'Colour',
      };

  /// The choices for [p], each as the recipe it would make.
  List<BeastieRecipe> _choices(_Part p) => switch (p) {
        _Part.body => [
            for (final v in BeastieRecipe.bodies) _r.copyWith(body: v)
          ],
        _Part.edge => [
            for (final v in BeastieRecipe.edges) _r.copyWith(edge: v)
          ],
        _Part.top => [for (final v in BeastieRecipe.tops) _r.copyWith(top: v)],
        _Part.eyes => [
            for (final v in BeastieRecipe.eyeCounts) _r.copyWith(eyes: v)
          ],
        _Part.arms => [
            for (final v in BeastieRecipe.armsOptions) _r.copyWith(arms: v)
          ],
        _Part.legs => [
            for (final v in BeastieRecipe.legsOptions) _r.copyWith(legs: v)
          ],
        _Part.tail => [
            for (final v in BeastieRecipe.tails) _r.copyWith(tail: v)
          ],
        _Part.colour => [
            for (final v in BeastieRecipe.colours) _r.copyWith(colour: v)
          ],
      };

  @override
  Widget build(BuildContext context) {
    final shown = _shown;
    return Scaffold(
      body: SafeArea(
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 4, 8, 0),
            child: Row(children: [
              IconButton(
                tooltip: 'Close',
                iconSize: 30,
                icon: const Icon(Icons.close_rounded, color: KidsColours.ink),
                onPressed: () => Navigator.of(context).pop(),
              ),
              Expanded(
                child: Text(MakerScreen.title,
                    textAlign: TextAlign.center,
                    style: kidsBody(17, colour: KidsColours.soft)),
              ),
              widget.editing == null
                  ? const SizedBox(width: 48)
                  : IconButton(
                      tooltip: 'Say goodbye',
                      iconSize: 28,
                      icon: const Icon(Icons.delete_outline_rounded,
                          color: KidsColours.ink),
                      onPressed: _letGo,
                    ),
            ]),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
              child: shown == null
                  ? const SizedBox()
                  : BeastieFigure(beastie: shown),
            ),
          ),
          // which part
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Wrap(
              alignment: WrapAlignment.center,
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final p in _Part.values)
                  ChoiceChip(
                    key: ValueKey('part-${p.name}'),
                    label: Text(_label(p),
                        style: kidsBody(17,
                            colour: p == _part ? Colors.white : KidsColours.ink,
                            weight: FontWeight.w700)),
                    selected: p == _part,
                    showCheckmark: false,
                    selectedColor: KidsColours.ink,
                    backgroundColor: KidsColours.glass,
                    side: const BorderSide(color: KidsColours.ink, width: 2),
                    shape: const StadiumBorder(),
                    onSelected: (_) => setState(() => _part = p),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          // its choices, each showing the beastie with it
          SizedBox(
            height: 118,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              children: [
                for (final (i, choice) in _choices(_part).indexed)
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 5),
                    child: _ChoiceButton(
                      key: ValueKey('choice-${_part.name}-$i'),
                      recipe: choice,
                      shape: _shapes[choice.body],
                      chosen: choice == _r,
                      colourOnly: _part == _Part.colour,
                      onTap: () => _set(choice),
                    ),
                  ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
            child: Row(children: [
              Expanded(
                child: KidsButton(
                  label: 'Surprise me',
                  quiet: true,
                  onTap: () => _set(BeastieRecipe.random(_r.id)),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                  child: KidsButton(
                      label: 'Done', onTap: shown == null ? null : _done)),
            ]),
          ),
        ]),
      ),
    );
  }
}

/// A choice: the beastie as it would be with it (small), or for colour a
/// round swatch.
class _ChoiceButton extends StatefulWidget {
  final BeastieRecipe recipe;
  final BodyShape? shape;
  final bool chosen, colourOnly;
  final VoidCallback onTap;
  const _ChoiceButton({
    super.key,
    required this.recipe,
    required this.shape,
    required this.chosen,
    required this.colourOnly,
    required this.onTap,
  });

  @override
  State<_ChoiceButton> createState() => _ChoiceButtonState();
}

class _ChoiceButtonState extends State<_ChoiceButton> {
  ui.Image? _img;

  @override
  void initState() {
    super.initState();
    _render();
  }

  @override
  void didUpdateWidget(_ChoiceButton old) {
    super.didUpdateWidget(old);
    if (old.recipe != widget.recipe || old.shape != widget.shape) _render();
  }

  Future<void> _render() async {
    final s = widget.shape;
    if (s == null || widget.colourOnly) return;
    final r = widget.recipe;
    final img = await BeastieParts.render(r, s, scale: 0.25);
    if (mounted && widget.recipe == r) setState(() => _img = img);
  }

  @override
  Widget build(BuildContext context) {
    final colour = Color(widget.recipe.colour);
    return Semantics(
      button: true,
      selected: widget.chosen,
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          width: 92,
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: KidsColours.card,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
                color: widget.chosen ? KidsColours.go : const Color(0xFFF0DEC2),
                width: widget.chosen ? 4 : 2),
          ),
          child: widget.colourOnly
              ? Center(
                  child: Container(
                    width: 58,
                    height: 58,
                    decoration:
                        BoxDecoration(color: colour, shape: BoxShape.circle),
                  ),
                )
              : _img == null
                  ? const SizedBox()
                  : Stack(fit: StackFit.expand, children: [
                      RawImage(
                          image: _img,
                          color: BeastieArms.lit(colour),
                          colorBlendMode: BlendMode.modulate,
                          fit: BoxFit.contain),
                      // its face, so one eye or two shows
                      Image.asset(
                          'assets/kids/maker/${widget.recipe.body}_${widget.recipe.eyes}_neutral.png',
                          fit: BoxFit.contain,
                          errorBuilder: (context, error, stack) =>
                              const SizedBox()),
                    ]),
        ),
      ),
    );
  }
}
