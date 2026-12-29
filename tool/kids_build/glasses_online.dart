import '../glasses/glasses.dart';
import 'breath_glasses.dart';

/// Inner Beasties' version of lib/services/glasses_online.dart: the breath
/// from the glasses and nothing else. No records of the child, no readings,
/// reports or AI (see build.sh beside this).
Future<Glasses?> startGlasses() => kidsGlasses();
