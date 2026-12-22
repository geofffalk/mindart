import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../services/database_service.dart';
import 'calm_screen.dart';
import 'kids_widgets.dart';

/// "I need a break" (from any exercise): a quiet screen to breathe on, in
/// front of the child's own calm place if they've drawn one (the newest),
/// else a soft sky. Back when ready, to where they were. Nothing is asked.
class BreakScreen extends StatefulWidget {
  /// Their calm place, if they've drawn one (tests give it; else looked up).
  final Uint8List? place;
  final bool lookUp;
  const BreakScreen({super.key, this.place, this.lookUp = true});

  @override
  State<BreakScreen> createState() => _BreakScreenState();
}

/// The newest calm place in My book, if there is one.
Future<Uint8List?> latestCalmPlace() async {
  try {
    final sessions = await DatabaseService().getAllSessions();
    final calm = sessions.where((s) => s.meditationId == CalmPlaceScreen.exerciseId && s.drawings.isNotEmpty).toList()
      ..sort((a, b) => b.sessionTime.compareTo(a.sessionTime));
    return calm.isEmpty ? null : calm.first.drawings.first;
  } catch (_) {
    return null;
  }
}

class _BreakScreenState extends State<BreakScreen> with SingleTickerProviderStateMixin {
  late Uint8List? _place = widget.place;
  late final AnimationController _breath = AnimationController(vsync: this, duration: const Duration(seconds: 9))
    ..repeat();

  @override
  void initState() {
    super.initState();
    if (_place == null && widget.lookUp) {
      latestCalmPlace().then((p) {
        if (mounted && p != null) setState(() => _place = p);
      });
    }
  }

  @override
  void dispose() {
    _breath.dispose();
    super.dispose();
  }

  // The words, all in one place (to be voiced): in for 4, out for 5.
  String get _words => _breath.value < 4 / 9 ? 'Take a break. Breathe in…' : 'And out…';

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _breath,
        builder: (context, _) {
          final t = _breath.value;
          final full = t < 4 / 9 ? Curves.easeInOut.transform(t * 9 / 4) : 1 - Curves.easeInOut.transform((t - 4 / 9) * 9 / 5);
          return KidsStage(
            title: 'Break',
            breakButton: false,
            words: _words,
            controlsKey: 'back',
            stage: Stack(fit: StackFit.expand, children: [
              if (_place != null)
                ClipRRect(
                  borderRadius: BorderRadius.circular(24),
                  child: ColoredBox(
                    color: Colors.white,
                    child: Image.memory(_place!, key: const ValueKey('break-place'), fit: BoxFit.contain, gaplessPlayback: true),
                  ),
                )
              else
                DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(24),
                    gradient: const LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [Color(0xFFCFE6FA), Color(0xFFF3F8FD)],
                    ),
                  ),
                ),
              // a soft glow breathing in and out
              Center(
                child: IgnorePointer(
                  child: Container(
                    key: const ValueKey('break-glow'),
                    width: 120 + 120 * full,
                    height: 120 + 120 * full,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: RadialGradient(colors: [
                        Colors.white.withValues(alpha: 0.75),
                        const Color(0xFFBFD9F5).withValues(alpha: 0.35 + 0.2 * math.sin(t * math.pi)),
                        const Color(0x00BFD9F5),
                      ]),
                    ),
                  ),
                ),
              ),
            ]),
            controls: Align(
              alignment: Alignment.bottomCenter,
              child: KidsButton(label: "I'm ready", onTap: () => Navigator.of(context).pop()),
            ),
          );
        },
      );
}
