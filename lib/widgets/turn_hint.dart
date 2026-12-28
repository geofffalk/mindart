import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// A tip, as iOS gives them: "Swipe to turn the body", in a frosted bubble that
/// points up at it, with arrows going out to either side. Shown once ever, the
/// first time the body has come to rest; whoever has turned it before then
/// needn't be told (user, 28 Dec 2026).
class TurnHint extends StatefulWidget {
  const TurnHint({super.key});

  static const shownKey = 'body_turn_hint_shown';

  @override
  State<TurnHint> createState() => TurnHintState();
}

class TurnHintState extends State<TurnHint> with SingleTickerProviderStateMixin {
  late final AnimationController _sway = AnimationController(vsync: this, duration: const Duration(milliseconds: 1500));
  Timer? _timer;
  bool _on = false;

  @visibleForTesting
  bool get showing => _on;

  /// The body is still: now is the time, if it's the first.
  Future<void> show() async {
    final p = await SharedPreferences.getInstance();
    if (!mounted || (p.getBool(TurnHint.shownKey) ?? false)) return;
    p.setBool(TurnHint.shownKey, true);
    setState(() => _on = true);
    _sway.repeat();
    _timer = Timer(const Duration(seconds: 10), _hide);
  }

  /// They have turned it themselves.
  void known() {
    SharedPreferences.getInstance().then((p) => p.setBool(TurnHint.shownKey, true));
    _hide();
  }

  void _hide() {
    _timer?.cancel();
    if (mounted && _on) setState(() => _on = false);
  }

  @override
  void dispose() {
    _timer?.cancel();
    _sway.dispose();
    super.dispose();
  }

  Widget _arrow(int side) => AnimatedBuilder(
        animation: _sway,
        builder: (_, __) {
          // (out and gone, and out again, softly)
          final k = Curves.easeOut.transform(_sway.value), seen = math.sin(math.pi * _sway.value);
          return Transform.translate(
            offset: Offset(side * 9 * k, 0),
            child: Icon(side < 0 ? Icons.arrow_back_rounded : Icons.arrow_forward_rounded,
                size: 22, color: Colors.white.withValues(alpha: 0.25 + 0.75 * seen)),
          );
        },
      );

  @override
  Widget build(BuildContext context) => AnimatedScale(
        scale: _on ? 1 : 0.85,
        alignment: Alignment.topCenter,
        duration: const Duration(milliseconds: 380),
        curve: _on ? Curves.easeOutBack : Curves.easeIn,
        child: AnimatedOpacity(
          opacity: _on ? 1 : 0,
          duration: const Duration(milliseconds: 300),
          onEnd: () {
            if (!_on) _sway.stop();
          },
          child: !_on && !_sway.isAnimating
              ? const SizedBox.shrink()
              : ClipPath(
                  clipper: const _Bubble(),
                  child: BackdropFilter(
                    filter: ui.ImageFilter.blur(sigmaX: 18, sigmaY: 18),
                    child: Container(
                      color: const Color(0xB82C3446),
                      padding: const EdgeInsets.fromLTRB(22, 11 + _Bubble.point, 22, 11),
                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                        _arrow(-1),
                        const SizedBox(width: 14),
                        const Flexible(
                          child: Text('Swipe to turn the body',
                              textAlign: TextAlign.center,
                              style: TextStyle(color: Colors.white, fontSize: 15.5, fontWeight: FontWeight.w600)),
                        ),
                        const SizedBox(width: 14),
                        _arrow(1),
                      ]),
                    ),
                  ),
                ),
        ),
      );
}

/// A rounded bubble with a small point at the middle of its top.
class _Bubble extends CustomClipper<Path> {
  const _Bubble();
  static const point = 9.0;

  @override
  Path getClip(Size size) {
    final m = size.width / 2;
    return Path.combine(
        PathOperation.union,
        Path()..addRRect(RRect.fromLTRBR(0, point, size.width, size.height, const Radius.circular(16))),
        Path()
          ..moveTo(m - 13, point + 0.5)
          ..quadraticBezierTo(m - 6, point, m - 2.5, 2)
          ..quadraticBezierTo(m, -1, m + 2.5, 2)
          ..quadraticBezierTo(m + 6, point, m + 13, point + 0.5)
          ..close());
  }

  @override
  bool shouldReclip(_Bubble old) => false;
}
