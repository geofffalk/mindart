import 'dart:async';

import 'package:flutter/material.dart';

import '../glasses/glasses.dart';

/// Over every page: when something follows the breath but the nose sensor is
/// hardly in it, says so near the top. It comes for a while, then again now and
/// then while it lasts, so a meditation isn't spoilt; touches go through it.
class NosePieceHint extends StatefulWidget {
  final Widget child;
  const NosePieceHint({super.key, required this.child});

  static const shows = Duration(seconds: 12), rests = Duration(seconds: 45);

  @override
  State<NosePieceHint> createState() => _NosePieceHintState();
}

class _NosePieceHintState extends State<NosePieceHint> {
  final _glasses = Glasses.instance;
  Timer? _timer;
  bool _off = false, _shown = false;

  @override
  void initState() {
    super.initState();
    _glasses?.addListener(_changed);
    _off = _glasses?.nosePieceOff ?? false;
    if (_off) _turn(true);
  }

  @override
  void dispose() {
    _glasses?.removeListener(_changed);
    _timer?.cancel();
    super.dispose();
  }

  void _changed() {
    final off = _glasses!.nosePieceOff;
    if (off == _off) return;
    _off = off;
    _timer?.cancel();
    setState(() => off ? _turn(true) : _shown = false);
  }

  void _turn(bool shown) {
    _shown = shown;
    _timer = Timer(shown ? NosePieceHint.shows : NosePieceHint.rests, () => setState(() => _turn(!shown)));
  }

  @override
  Widget build(BuildContext context) => Stack(children: [
        widget.child,
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          child: IgnorePointer(
            child: SafeArea(
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 600),
                child: !_shown
                    ? const SizedBox.shrink()
                    : Padding(
                        padding: const EdgeInsets.fromLTRB(20, 56, 20, 0),
                        child: Center(
                          child: Container(
                            constraints: const BoxConstraints(maxWidth: 420),
                            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                            decoration:
                                BoxDecoration(color: const Color(0xE6101B30), borderRadius: BorderRadius.circular(18)),
                            child: Row(mainAxisSize: MainAxisSize.min, children: [
                              const Icon(Icons.air, color: Color(0xFF9FD8E8), size: 24),
                              const SizedBox(width: 12),
                              Flexible(
                                child: Text(Glasses.moveNosePiece,
                                    style: Theme.of(context)
                                        .textTheme
                                        .bodyMedium
                                        ?.copyWith(color: Colors.white, fontWeight: FontWeight.w600)),
                              ),
                            ]),
                          ),
                        ),
                      ),
              ),
            ),
          ),
        ),
      ]);
}
