import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/services.dart';

import 'beastie.dart';
import 'beastie_figure.dart';
import 'kids_app.dart';

/// The home's carousel (user: "a 3D carousel of monsters", "not so
/// clunky"): cover-flow, the chosen beastie big in the middle, a neighbour
/// each side smaller and turned a little away, the rest out of sight. Swipe
/// to glide round (it springs to the nearest, with a tick as each passes
/// and a little hop as one arrives); tap a neighbour to bring it round; the
/// last place is a card to make a beastie.
class BeastieCarousel extends StatefulWidget {
  final List<Beastie> beasties;
  /// Which one is at the front.
  final int selected;
  final ValueChanged<int> onSelect;
  final VoidCallback onMake;
  /// Held: a made one, to change it.
  final ValueChanged<Beastie>? onHold;

  const BeastieCarousel({
    super.key,
    required this.beasties,
    required this.selected,
    required this.onSelect,
    required this.onMake,
    this.onHold,
  });

  @override
  State<BeastieCarousel> createState() => _BeastieCarouselState();
}

class _BeastieCarouselState extends State<BeastieCarousel> with TickerProviderStateMixin {
  late final AnimationController _hop = AnimationController(vsync: this, duration: const Duration(milliseconds: 380));
  /// Where the ring is turned to, in places (0 = the first at the front).
  late final AnimationController _turn = AnimationController.unbounded(vsync: this, value: widget.selected.toDouble())
    ..addListener(_tick);
  int _front = 0;
  static const _pxPerPlace = 160.0;

  int get _n => widget.beasties.length + 1;

  @override
  void initState() {
    super.initState();
    // a little nudge to one side and back, showing it can be swiped
    Future.delayed(const Duration(milliseconds: 700), () {
      if (!mounted || _turn.isAnimating) return;
      final from = _turn.value;
      _turn
          .animateTo(from + 0.22, duration: const Duration(milliseconds: 360), curve: Curves.easeOut)
          .then((_) {
        if (mounted) _spinTo(from);
      });
    });
  }

  @override
  void didUpdateWidget(BeastieCarousel old) {
    super.didUpdateWidget(old);
    if (old.selected != widget.selected && !_turn.isAnimating && _place(_turn.value) != widget.selected) {
      _spinTo(widget.selected.toDouble());
    }
  }

  @override
  void dispose() {
    _hop.dispose();
    _turn.dispose();
    super.dispose();
  }

  int _place(double v) => ((v.round() % _n) + _n) % _n;

  // a tick as each one comes to the front
  void _tick() {
    final f = _place(_turn.value);
    if (f != _front) {
      _front = f;
      HapticFeedback.selectionClick();
    }
  }

  void _spinTo(double target, [double velocity = 0]) {
    _turn
        .animateWith(SpringSimulation(const SpringDescription(mass: 1, stiffness: 140, damping: 20), _turn.value, target, velocity))
        .whenComplete(_settled);
  }

  void _settled() {
    if (!mounted) return;
    if ((_turn.value - _turn.value.roundToDouble()).abs() < 0.01 && _place(_turn.value) == _front) _hop.forward(from: 0);
    final i = _place(_turn.value);
    if (i < widget.beasties.length && i != widget.selected) widget.onSelect(i);
  }

  /// Brings place [i] to the front the short way round.
  void _bring(int i) {
    final now = _turn.value;
    var d = (i - now) % _n;
    if (d > _n / 2) d -= _n;
    _spinTo((now + d).roundToDouble());
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, box) {
      final w = box.maxWidth, h = box.maxHeight;
      final itemH = h * 0.92, itemW = itemH * 0.66;
      return GestureDetector(
        behavior: HitTestBehavior.opaque,
        onHorizontalDragStart: (_) => _turn.stop(),
        onHorizontalDragUpdate: (d) => _turn.value -= d.delta.dx / _pxPerPlace,
        onHorizontalDragEnd: (d) {
          final v = -(d.primaryVelocity ?? 0) / _pxPerPlace;
          _spinTo((_turn.value + v * 0.25).roundToDouble(), v);
        },
        child: AnimatedBuilder(
          animation: Listenable.merge([_turn, _hop]),
          builder: (context, _) {
            final items = <(double, Widget)>[];
            for (var i = 0; i < _n; i++) {
              // how far from the front, -n/2 .. n/2 (the ring wraps)
              var o = (i - _turn.value) % _n;
              if (o > _n / 2) o -= _n;
              final ao = o.abs();
              if (ao > 2.6) continue; // round the back: out of sight
              final near = ao.clamp(0.0, 1.0);
              // cover-flow: the front one big in the middle, a neighbour
              // each side smaller and turned a little away, and the next
              // ones peeking in at the edges of the screen (so it's clear
              // there's more to swipe to: user)
              final x = o.sign * (w * 0.33 * near + w * 0.19 * (ao - near));
              final s = 1 - 0.4 * near - 0.12 * (ao - near);
              final fade = ao <= 1 ? 1 - 0.2 * near : (0.8 * (2.6 - ao) / 1.6).clamp(0.0, 1.0);
              final made = i < widget.beasties.length ? widget.beasties[i] : null;
              final front = ao < 0.05;
              // a little hop as one arrives at the front
              final hop = front ? math.sin(math.pi * _hop.value) : 0.0;
              items.add((
                -ao,
                Positioned(
                  left: w / 2 + x - itemW / 2,
                  top: (h - itemH) - hop * 18,
                  width: itemW,
                  height: itemH,
                  child: Transform(
                    alignment: Alignment.bottomCenter,
                    transform: Matrix4.identity()
                      ..setEntry(3, 2, 0.0012)
                      ..scaleByDouble(s, s, 1, 1)
                      ..rotateY(-o.clamp(-1.0, 1.0) * 0.45),
                    child: Opacity(
                      opacity: fade,
                      child: Semantics(
                        button: true,
                        selected: front,
                        label: made == null ? 'Make a beastie' : 'Beastie ${i + 1}',
                        child: GestureDetector(
                          key: made == null ? const ValueKey('make-beastie') : ValueKey('carousel-${made.id}'),
                          onTap: () => front ? (made == null ? widget.onMake() : null) : _bring(i),
                          onLongPress: made?.recipe != null && front ? () => widget.onHold?.call(made!) : null,
                          child: _Place(beastie: made, front: front),
                        ),
                      ),
                    ),
                  ),
                ),
              ));
            }
            items.sort((p, q) => p.$1.compareTo(q.$1));
            final at = _place(_turn.value);
            return Stack(clipBehavior: Clip.none, children: [
              for (final (_, item) in items) item,
              // where it is in the row: a dot for each
              Positioned(
                left: 0,
                right: 0,
                bottom: -14,
                child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                  for (var i = 0; i < _n; i++)
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      margin: const EdgeInsets.symmetric(horizontal: 3),
                      width: i == at ? 18 : 7,
                      height: 7,
                      decoration: BoxDecoration(
                        color: i == at ? KidsColours.go : KidsColours.edge,
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                ]),
              ),
            ]);
          },
        ),
      );
    });
  }
}

/// One place: a beastie, or the card to make one.
class _Place extends StatelessWidget {
  final Beastie? beastie;
  final bool front;
  const _Place({required this.beastie, required this.front});

  @override
  Widget build(BuildContext context) {
    final b = beastie;
    if (b != null) return IgnorePointer(child: BeastieFigure(beastie: b, idle: front));
    return Center(
      child: Container(
        width: 120,
        height: 150,
        decoration: BoxDecoration(
          color: KidsColours.card,
          borderRadius: BorderRadius.circular(28),
          boxShadow: const [BoxShadow(color: KidsColours.edge, offset: Offset(0, 5))],
        ),
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          const Icon(Icons.add_rounded, size: 48, color: KidsColours.ink),
          Text('Make one', style: kidsBody(16, weight: FontWeight.w700)),
        ]),
      ),
    );
  }
}
