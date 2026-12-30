import 'package:glasses_kit/breath.dart' show FineBreath;

import 'fine_follower.dart';

/// The engine's answer, as the games and drawings hear it. The only way from
/// one to the other: which way, and whether it's held, are the engine's gates
/// (the glasses' own rule); nothing here works them out again.
AirNow airOf(FineBreath e, {bool turned = false}) {
  final going = !e.held && e.gate != 0;
  // (air the other way that hasn't opened its gate yet isn't a breath)
  final flow = going && e.flow * e.breathing > 0 ? e.flow : 0.0;
  return AirNow(flow, e.breathing,
      turned: turned, clear: e.clear && e.gate != 0, going: going, since: e.held ? e.stoppedFor : e.gateFor, rate: e.rate, usualIn: e.usualIn, usualOut: e.usualOut, rested: e.rested);
}
