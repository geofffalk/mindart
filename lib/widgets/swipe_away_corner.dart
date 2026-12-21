import 'package:flutter/material.dart';

/// What's shown in a page's top-right corner (Inner Beasties' beastie, on
/// the drawing screen and in My book):
/// swiped off to the side for more room, leaving a small tab at the edge;
/// the tab (tapped, or swiped back) brings it back.
class SwipeAwayCorner extends StatefulWidget {
  final Widget child;
  /// The tab's arrow colour.
  final Color inkColour;
  const SwipeAwayCorner({super.key, required this.child, this.inkColour = const Color(0xFF2A2433)});

  @override
  State<SwipeAwayCorner> createState() => _SwipeAwayCornerState();
}

class _SwipeAwayCornerState extends State<SwipeAwayCorner> with SingleTickerProviderStateMixin {
  late final AnimationController _away = AnimationController(vsync: this, duration: const Duration(milliseconds: 260));
  double _travel = 1;

  @override
  void dispose() {
    _away.dispose();
    super.dispose();
  }

  void _drag(DragUpdateDetails d) => _away.value += d.delta.dx / _travel;

  void _let(DragEndDetails d) {
    final v = d.primaryVelocity ?? 0;
    final go = v > 300 || (v > -300 && _away.value > 0.35);
    go ? _away.forward() : _away.reverse();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
        final w = box.maxWidth * 0.3, h = box.maxHeight * 0.3;
        _travel = w + 8;
        return AnimatedBuilder(
          animation: _away,
          builder: (context, _) {
            final t = Curves.easeOut.transform(_away.value.clamp(0.0, 1.0));
            return Stack(children: [
              Positioned(
                top: 0,
                right: -t * _travel,
                width: w,
                height: h,
                child: IgnorePointer(
                  ignoring: _away.value > 0.98,
                  child: GestureDetector(
                    key: const ValueKey('corner-figure'),
                    behavior: HitTestBehavior.opaque,
                    onHorizontalDragUpdate: _drag,
                    onHorizontalDragEnd: _let,
                    child: widget.child,
                  ),
                ),
              ),
              // the tab to bring it back
              Positioned(
                top: h / 2 - 28,
                right: 0,
                child: IgnorePointer(
                  ignoring: _away.value < 0.5,
                  child: Opacity(
                    opacity: t,
                    child: GestureDetector(
                      key: const ValueKey('corner-tab'),
                      behavior: HitTestBehavior.opaque,
                      onTap: _away.reverse,
                      onHorizontalDragUpdate: (d) {
                        if (d.delta.dx < -2) _away.reverse();
                      },
                      child: Container(
                        width: 30,
                        height: 56,
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.9),
                          borderRadius: const BorderRadius.horizontal(left: Radius.circular(14)),
                          boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.12), blurRadius: 6)],
                        ),
                        child: Icon(Icons.chevron_left, color: widget.inkColour),
                      ),
                    ),
                  ),
                ),
              ),
            ]);
          },
        );
      });
}
