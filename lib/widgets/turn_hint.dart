import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// "Swipe to turn the body", with a hand going to and fro: shown the first time
/// the glass body is ever seen, and never again (user, 28 Dec 2026).
class TurnHint extends StatefulWidget {
  final Color ink;
  const TurnHint({super.key, required this.ink});

  static const shownKey = 'body_turn_hint_shown';

  @override
  State<TurnHint> createState() => TurnHintState();
}

class TurnHintState extends State<TurnHint> with SingleTickerProviderStateMixin {
  AnimationController? _sway;
  Timer? _timer;
  bool _on = false;

  @override
  void initState() {
    super.initState();
    SharedPreferences.getInstance().then((p) {
      if (!mounted || (p.getBool(TurnHint.shownKey) ?? false)) return;
      p.setBool(TurnHint.shownKey, true);
      setState(() {
        _on = true;
        _sway = AnimationController(vsync: this, duration: const Duration(milliseconds: 1800))..repeat();
      });
      _timer = Timer(const Duration(seconds: 8), done);
    });
  }

  /// They have turned it, or it has been up long enough.
  void done() {
    _timer?.cancel();
    if (mounted && _on) setState(() => _on = false);
  }

  @override
  void dispose() {
    _timer?.cancel();
    _sway?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final sway = _sway;
    if (sway == null) return const SizedBox.shrink();
    return AnimatedOpacity(
      opacity: _on ? 1 : 0,
      duration: const Duration(milliseconds: 700),
      onEnd: () {
        if (!_on) sway.stop();
      },
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        AnimatedBuilder(
          animation: sway,
          builder: (_, child) => Transform.translate(offset: Offset(22 * math.sin(2 * math.pi * sway.value), 0), child: child),
          child: Icon(Icons.swipe_outlined, size: 30, color: widget.ink.withValues(alpha: 0.9)),
        ),
        const SizedBox(height: 4),
        Text('Swipe to turn the body',
            style: TextStyle(color: widget.ink.withValues(alpha: 0.9), fontSize: 15, shadows: const [Shadow(blurRadius: 8, color: Colors.black54)])),
      ]),
    );
  }
}
