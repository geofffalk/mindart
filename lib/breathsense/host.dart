import 'package:flutter/material.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import 'screens/main_screen.dart';
import 'screens/profiles_screen.dart';
import 'theme.dart';

/// BreathSense inside Inner Lands: its own dark look and its own pages (a navigator of its own, so every page and
/// dialog it opens finds its services). Back on its first page leaves it. The phone stays awake while it's open, to
/// keep the readings coming.
class BreathSenseHost extends StatefulWidget {
  const BreathSenseHost({super.key});

  @override
  State<BreathSenseHost> createState() => _BreathSenseHostState();
}

class _BreathSenseHostState extends State<BreathSenseHost> {
  final _nav = GlobalKey<NavigatorState>();

  @override
  void initState() {
    super.initState();
    WakelockPlus.enable();
  }

  @override
  void dispose() {
    WakelockPlus.disable();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Theme(
      data: AppColors.theme(),
      child: PopScope(
        canPop: false,
        onPopInvokedWithResult: (didPop, _) async {
          if (didPop) return;
          final leave = Navigator.of(context);
          if (!(await _nav.currentState?.maybePop() ?? false)) leave.pop();
        },
        child: ScaffoldMessenger(
          child: HeroControllerScope.none(
            child: Navigator(
              key: _nav,
              onGenerateRoute: (_) => MaterialPageRoute(
                builder: (_) => ProfileGate(child: MainScreen(onLeave: () => Navigator.of(context).pop())),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
