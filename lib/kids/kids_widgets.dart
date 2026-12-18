import 'package:flutter/material.dart';

import 'beastie.dart';
import 'kids_app.dart';

/// Felt-tip pens: bright, easy to tell apart, none tied to a feeling.
const kidsPens = [
  Color(0xFFFF4D4D), Color(0xFFFF9F1C), Color(0xFFFFD23F), Color(0xFF3DDC84),
  Color(0xFF2EC4F1), Color(0xFF4D6BFF), Color(0xFFB45CFF), Color(0xFFFF6EC7),
];

/// The feelings as words, all alike: no colours that would suggest one.
class FeelingChips extends StatelessWidget {
  final Feeling? selected;
  final ValueChanged<Feeling> onPick;
  /// Feelings already placed: not offered again.
  final Set<Feeling> hidden;
  const FeelingChips({super.key, required this.selected, required this.onPick, this.hidden = const {}});

  @override
  Widget build(BuildContext context) {
    return Wrap(
      alignment: WrapAlignment.center,
      spacing: 10,
      runSpacing: 10,
      children: [
        for (final f in Feeling.values)
          if (!hidden.contains(f))
          Semantics(
            button: true,
            selected: selected == f,
            child: GestureDetector(
              onTap: () => onPick(f),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                constraints: const BoxConstraints(minHeight: 52, minWidth: 96),
                padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                decoration: BoxDecoration(
                  color: selected == f ? KidsColours.ink : KidsColours.card,
                  borderRadius: BorderRadius.circular(26),
                  border: Border.all(color: KidsColours.ink, width: 2.5),
                ),
                child: Text(f.name, textAlign: TextAlign.center,
                    style: kidsBody(19, colour: selected == f ? Colors.white : KidsColours.ink, weight: FontWeight.w700)),
              ),
            ),
          ),
      ],
    );
  }
}

/// A felt-tip pen: its coloured cap and a white barrel; lifted when chosen.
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
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          transform: Matrix4.translationValues(0, chosen ? -10 : 0, 0),
          width: 36,
          height: 72,
          child: Column(children: [
            Container(
              width: 22,
              height: 12,
              decoration: BoxDecoration(
                color: colour,
                borderRadius: const BorderRadius.vertical(top: Radius.circular(11)),
                border: Border.all(color: KidsColours.ink, width: 2),
              ),
            ),
            Container(
              width: 34,
              height: 56,
              decoration: BoxDecoration(
                color: colour,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: KidsColours.ink, width: chosen ? 3.5 : 2),
              ),
            ),
          ]),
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
    return SizedBox(
      width: double.infinity,
      height: 58,
      child: FilledButton(
        onPressed: onTap,
        style: FilledButton.styleFrom(
          backgroundColor: quiet ? KidsColours.card : KidsColours.go,
          foregroundColor: quiet ? KidsColours.ink : Colors.white,
          disabledBackgroundColor: const Color(0xFFEDE3D3),
          side: quiet ? const BorderSide(color: KidsColours.ink, width: 2) : null,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(29)),
        ),
        child: Text(label, style: kidsBody(20, colour: quiet ? KidsColours.ink : Colors.white, weight: FontWeight.w700)),
      ),
    );
  }
}

/// An exercise's top bar: close on the left, its title in the middle.
class KidsTopBar extends StatelessWidget {
  final String title;
  const KidsTopBar(this.title, {super.key});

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
          const SizedBox(width: 48),
        ]),
      );
}

/// The felt-tip pens in a row, none chosen until the child picks one.
class PenRow extends StatelessWidget {
  final Color? chosen;
  final ValueChanged<Color> onPick;
  const PenRow({super.key, required this.chosen, required this.onPick});

  @override
  Widget build(BuildContext context) => Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
        for (final c in kidsPens) PenButton(colour: c, chosen: chosen == c, onTap: () => onPick(c)),
      ]);
}
