import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

/// Inner Lands' Transformation (and the other meditations with a chosen
/// spot): the Before and After drawings beside the turning glass figure, at
/// the level of the chosen area, Before on the left and After on the right,
/// so the two can be compared. A newly made drawing starts large in the
/// middle and shrinks to its place; tapping a drawing brings it up large
/// again, tapping again sends it back.
class SideDrawings extends StatefulWidget {
  /// The drawings in order (Before, After).
  final List<ui.Image> drawings;

  /// Which of [drawings] was just made (starts large, then goes to its place).
  final int? fresh;

  /// The chosen area's height on the figure, as a fraction of the figure's
  /// box (0 top .. 1 bottom), kept up to date by the glass figure.
  final ValueListenable<double?> level;

  /// The figure's box aspect (width / height), centred in this area.
  final double figureAspect;

  /// The drawing tool's sheet colour (the cards are half see-through).
  final Color background;

  const SideDrawings({
    super.key,
    required this.drawings,
    required this.level,
    required this.figureAspect,
    required this.background,
    this.fresh,
  });

  @override
  State<SideDrawings> createState() => _SideDrawingsState();
}

class _SideDrawingsState extends State<SideDrawings> with TickerProviderStateMixin {
  int? _large;
  Timer? _settle;

  /// Per drawing: 0 = in its place beside the body, 1 = large in the middle.
  /// (A controller, not AnimatedPositioned: the place follows the chosen
  /// area's height, which moves every frame as the body turns, and restarting
  /// an implicit animation each frame made it crawl.)
  final _grow = <int, AnimationController>{};

  AnimationController _ctrl(int i) => _grow.putIfAbsent(
      i, () => AnimationController(vsync: this, duration: const Duration(milliseconds: 650))..addListener(() => setState(() {})));

  void _setLarge(int? i) {
    _large = i;
    for (var k = 0; k < widget.drawings.length; k++) {
      final c = _ctrl(k);
      if (k == i) {
        c.animateTo(1, curve: Curves.easeOutCubic);
      } else {
        c.animateBack(0, curve: Curves.easeInOutCubic);
      }
    }
  }

  @override
  void initState() {
    super.initState();
    _showFresh(widget.fresh);
  }

  @override
  void didUpdateWidget(SideDrawings old) {
    super.didUpdateWidget(old);
    if (widget.fresh != old.fresh) _showFresh(widget.fresh);
  }

  /// A new drawing: large first, then (after a moment) off to its place.
  void _showFresh(int? i) {
    if (i == null) return;
    _large = i;
    _ctrl(i).value = 1; // arrives large
    _settle?.cancel();
    _settle = Timer(const Duration(milliseconds: 1400), () {
      if (mounted && _large == i) _setLarge(null);
    });
  }

  @override
  void dispose() {
    _settle?.cancel();
    for (final c in _grow.values) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, c) {
      final w = c.maxWidth, h = c.maxHeight;
      return ValueListenableBuilder<double?>(
        valueListenable: widget.level,
        builder: (context, level, _) {
          // the figure's box, centred: the chosen area's height on screen
          final boxH = h < w / widget.figureAspect ? h : w / widget.figureAspect;
          final y = (h - boxH) / 2 + (level ?? 0.45) * boxH;
          // the largest on top
          final order = [for (var i = 0; i < widget.drawings.length; i++) i]
            ..sort((a, b) => _ctrl(a).value.compareTo(_ctrl(b).value));
          return Stack(children: [
            for (final i in order) _card(i, w, h, y),
          ]);
        },
      );
    });
  }

  Widget _card(int i, double w, double h, double y) {
    final img = widget.drawings[i];
    final aspect = img.width / img.height;
    // large in the middle
    final lw = (w * 0.86).clamp(0.0, h * 0.7 * aspect);
    final large = Rect.fromCenter(center: Offset(w / 2, h / 2), width: lw, height: lw / aspect);
    // beside the body: Before on the left, After on the right
    var cw = w * 0.3;
    var ch = cw / aspect;
    if (ch > h * 0.28) {
      ch = h * 0.28;
      cw = ch * aspect;
    }
    final cx = i == 0 ? w * 0.17 : w * 0.83;
    final cy = y.clamp(ch / 2 + 4, h - ch / 2 - 4);
    final place = Rect.fromCenter(center: Offset(cx, cy), width: cw, height: ch);
    final r = Rect.lerp(place, large, _ctrl(i).value)!;
    return Positioned(
      key: ValueKey(i),
      left: r.left,
      top: r.top,
      width: r.width,
      height: r.height,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          _settle?.cancel();
          _setLarge(_large == i ? null : i);
        },
        child: DecoratedBox(
          // only a light tint behind it (user: the drawing keeps its own
          // colours, just a little see-through)
          decoration: BoxDecoration(
            color: widget.background.withValues(alpha: 0.2),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Padding(
            padding: const EdgeInsets.all(5),
            child: RawImage(image: img, fit: BoxFit.contain, filterQuality: FilterQuality.medium, opacity: const AlwaysStoppedAnimation(0.88)),
          ),
        ),
      ),
    );
  }
}
