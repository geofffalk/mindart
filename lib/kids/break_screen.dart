import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../services/database_service.dart';
import 'calm_screen.dart';
import 'kids_app.dart';
import 'kids_widgets.dart';

/// "Something calming" (from Pause, in any exercise): a quiet screen with a
/// soft glow breathing slowly, in front of the child's own calm place if
/// they've drawn one (the newest, labelled as theirs), else a soft sky. No
/// instructions at first (a child who wanted to stop isn't given more to
/// do); after a while only "Breathe with it if you like." Back, when ready,
/// to where they were: the exercise stayed paused underneath.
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

  /// A while in: the one gentle line.
  bool _invite = false;
  Timer? _later;

  @override
  void initState() {
    super.initState();
    _later = Timer(const Duration(seconds: 5), () {
      if (mounted) setState(() => _invite = true);
    });
    if (_place == null && widget.lookUp) {
      latestCalmPlace().then((p) {
        if (mounted && p != null) setState(() => _place = p);
      });
    }
  }

  @override
  void dispose() {
    _later?.cancel();
    _breath.dispose();
    super.dispose();
  }

  // The words, all in one place (to be voiced): none at first.
  String get _words => _invite ? 'Breathe with it if you like.' : '';

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _breath,
        builder: (context, _) {
          final t = _breath.value;
          final full = t < 4 / 9 ? Curves.easeInOut.transform(t * 9 / 4) : 1 - Curves.easeInOut.transform((t - 4 / 9) * 9 / 5);
          return KidsStage(
            title: 'Something calming',
            words: _words,
            controlsKey: 'back',
            stage: Stack(fit: StackFit.expand, children: [
              if (_place != null)
                ClipRRect(
                  borderRadius: BorderRadius.circular(24),
                  child: ColoredBox(
                    color: Colors.white,
                    child: Stack(fit: StackFit.expand, children: [
                      Image.memory(_place!, key: const ValueKey('break-place'), fit: BoxFit.contain, gaplessPlayback: true),
                      // (said whose it is: an unlabelled picture was a puzzle)
                      // (on its own little label, clear of the drawing's lines)
                      Positioned(
                        left: 0,
                        right: 0,
                        top: 10,
                        child: Center(
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(14),
                              boxShadow: const [BoxShadow(color: KidsColours.edge, offset: Offset(0, 2))],
                            ),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                              child: Text('Your calm place', style: kidsBody(16, colour: KidsColours.soft, weight: FontWeight.w700)),
                            ),
                          ),
                        ),
                      ),
                    ]),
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
