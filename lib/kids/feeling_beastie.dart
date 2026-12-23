import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../widgets/puffy.dart';
import 'beastie.dart';
import 'beastie_figure.dart';
import 'body_marks.dart';
import 'child_body.dart';

/// Beasties PLAY the feelings (review §3·0, 23 Dec 2026; the child no longer
/// becomes one): the child names the feeling first, then a beastie arrives
/// to be it, drawn at random from the cast and the child's own; never a
/// fixed beastie per feeling (that would tie a look and a colour to a
/// feeling), never saved as "this one is sad", and the child can swap it.
class FeelingCast {
  final List<Beastie> all;
  final math.Random _rnd;
  FeelingCast(this.all, [math.Random? rnd]) : _rnd = rnd ?? math.Random();

  /// The cast and the child's own beasties.
  static Future<List<Beastie>> load() async => [...await Beastie.load(), ...await Beastie.loadMade()];

  /// One to play [feeling]: not one already playing another ([taken]), not
  /// [not] (swapping), not one that looks like a film's character for it.
  Beastie? pick(Feeling feeling, {Iterable<Beastie> taken = const [], Beastie? not}) {
    if (all.isEmpty) return null;
    final free = [
      for (final b in all)
        if (!taken.contains(b) && b != not) b
    ]..shuffle(_rnd);
    return free.where((b) => !lookAlike(b, feeling)).firstOrNull ?? free.firstOrNull ?? not ?? all.first;
  }
}

/// A beastie playing a feeling, standing small beside the child's body;
/// with [drawing], it holds the child's drawing up in its hands (the drawing
/// is the child's, kept: the beastie only shows it; it isn't fed to anyone).
class FeelingBeastie extends StatelessWidget {
  final Beastie beastie;
  final Feeling feeling;
  final ui.Image? drawing;
  /// The drawing coming up into its hands (0..1).
  final double hold;
  const FeelingBeastie({super.key, required this.beastie, required this.feeling, this.drawing, this.hold = 1});

  /// The paper's place in the beastie's picture (its own pixels).
  static Rect paperOf(Beastie b) {
    const wide = 300.0, tall = 320.0;
    return Rect.fromLTWH(b.mouth.dx - wide / 2, b.mouth.dy + b.mouthSize.height * 0.9, wide, tall);
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, c) {
        final d = drawing;
        final paper = paperOf(beastie);
        // (until its outline is measured: the whole picture, fitted)
        final fig = CornerBeastie.place(beastie, feeling, c.biggest, Alignment.bottomCenter) ??
            Alignment.bottomCenter.inscribe(applyBoxFit(BoxFit.contain, beastie.size, c.biggest).destination, Offset.zero & c.biggest);
        return Stack(clipBehavior: Clip.none, children: [
          Positioned.fill(
            child: CornerBeastie(
              key: ValueKey('feeling-beastie-${beastie.id}'),
              beastie: beastie,
              feeling: feeling,
              alignment: Alignment.bottomCenter,
              holding: d == null ? null : paper,
            ),
          ),
          if (d != null)
            Builder(builder: (context) {
              final k = fig.width / beastie.size.width;
              return Positioned.fromRect(
                key: const ValueKey('held-drawing'),
                rect: Rect.fromLTWH(fig.left + paper.left * k, fig.top + paper.top * k, paper.width * k, paper.height * k),
                child: Transform.scale(
                  scale: Curves.easeOutBack.transform(hold.clamp(0.0, 1.0)),
                  child: CustomPaint(painter: HeldPaperPainter(d, beastie.colour)),
                ),
              );
            }),
        ]);
      });
}

/// A drawing on its sheet of paper, with the hands that hold it: fingers
/// over its two sides.
class HeldPaperPainter extends CustomPainter {
  final ui.Image image;
  final Color colour;
  HeldPaperPainter(this.image, this.colour);

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final paper = RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(w * 0.07));
    canvas.drawRRect(
        paper.shift(Offset(0, w * 0.04)),
        Paint()
          ..color = const Color(0x55302030)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, w * 0.05));
    canvas.drawRRect(paper, Paint()..color = Colors.white);
    final room = Rect.fromLTRB(w * 0.12, w * 0.1, w * 0.88, size.height - w * 0.1);
    final fit = applyBoxFit(BoxFit.contain, Size(image.width.toDouble(), image.height.toDouble()), room.size);
    canvas.drawImageRect(image, Offset.zero & fit.source, Alignment.center.inscribe(fit.destination, room),
        Paint()..filterQuality = FilterQuality.medium);
    for (final side in [-1.0, 1.0]) {
      for (var i = 0; i < 3; i++) {
        final y = size.height * 0.5 + (i - 1) * w * 0.095;
        final out = Offset(w / 2 + side * w * 0.53, y), tip = Offset(w / 2 + side * w * 0.43, y + w * 0.01);
        final line = Paint()
          ..strokeCap = StrokeCap.round
          ..strokeWidth = w * 0.095;
        canvas.drawLine(out, tip, line..color = Puffy.darker(colour, 0.3));
        canvas.drawLine(out - Offset(0, w * 0.012), tip - Offset(w * 0.005, w * 0.012), line
          ..strokeWidth = w * 0.06
          ..color = Puffy.lighter(colour, 0.12));
      }
    }
  }

  @override
  bool shouldRepaint(HeldPaperPainter old) => old.image != image || old.colour != colour;
}

/// The child's body with the marks they made, and the beastie(s) playing
/// their feelings beside it, small: the drawing screen's corner and a My
/// book page's corner.
class BodyCorner extends StatelessWidget {
  final List<BodyMark> marks;
  final List<(Beastie, Feeling)> feelings;
  const BodyCorner({super.key, required this.marks, this.feelings = const []});

  @override
  Widget build(BuildContext context) => Stack(children: [
        Positioned.fill(child: ChildBodyFigure(marks: marks, alignment: Alignment.centerLeft)),
        for (final (i, (b, f)) in feelings.indexed)
          Positioned.fill(
            child: FractionallySizedBox(
              alignment: Alignment(1, 1 - i * 0.7),
              widthFactor: 0.45,
              heightFactor: 0.4,
              child: CornerBeastie(beastie: b, feeling: f, still: true, alignment: Alignment.bottomCenter),
            ),
          ),
      ]);
}

/// A beastie that would look like a famous film's character for [feeling]
/// (IP care, review #30): the spiky orange one is never the worried one by
/// itself.
bool lookAlike(Beastie b, Feeling feeling) => b.id == 'spiky' && feeling == Feeling.worried;
