import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import 'beastie.dart';
import 'beastie_figure.dart';
import '../widgets/puffy.dart';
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
            padding: const EdgeInsets.fromLTRB(14, 6, 14, 2),
            child: Row(children: [
              PuffyButton.icon(Icons.close_rounded, label: 'Close', onTap: () => Navigator.of(context).pop()),
              Expanded(
                child: Text(MakerScreen.title,
                    textAlign: TextAlign.center,
                    style: kidsPop(17, colour: KidsColours.soft)),
              ),
              widget.editing == null
                  ? const SizedBox(width: 48)
                  : PuffyButton.icon(Icons.delete_outline_rounded, label: 'Say goodbye', onTap: _letGo),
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
                  PuffyButton(
                    key: ValueKey('part-${p.name}'),
                    colour: p == _part ? KidsColours.go : KidsColours.card,
                    radius: 22,
                    depth: 5,
                    selected: p == _part,
                    label: _label(p),
                    onTap: () => setState(() => _part = p),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                      child: Text(_label(p),
                          style: kidsPop(17, colour: p == _part ? Colors.white : KidsColours.ink)),
                    ),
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
        child: SizedBox(width: 92, child: Puffy(
          colour: widget.chosen ? const Color(0xFFFFC9B8) : KidsColours.card,
          radius: 24,
          depth: 6,
          press: widget.chosen ? 0.7 : 0,
          child: Padding(padding: const EdgeInsets.all(8), child: widget.colourOnly
              ? Center(
                  child: SizedBox(width: 58, height: 62, child: Puffy(colour: colour, radius: 30, depth: 5)),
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
                    ]))),
        ),
      ),
    );
  }
}
