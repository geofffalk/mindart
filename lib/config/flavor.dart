import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show appFlavor;

/// The two apps built from this code (`flutter build ... --flavor <name>`):
/// Mind Art, free, exactly as it always was; and Mind Art Studio, which adds AI
/// enhance, accounts and payments (and later a community showcase and
/// extra content). Every Studio-only feature asks here.
enum AppFlavor { mindart, studio }

class Flavor {
  static AppFlavor? _override;

  /// From `--flavor`; Mind Art when none is given (e.g. `flutter test`).
  static AppFlavor get current =>
      _override ?? (appFlavor == 'studio' ? AppFlavor.studio : AppFlavor.mindart);

  @visibleForTesting
  static set debugOverride(AppFlavor? flavor) => _override = flavor;

  static bool get isStudio => current == AppFlavor.studio;

  static String get appName => isStudio ? 'Mind Art Studio' : 'Mind Art';

  /// AI enhance (Firebase + Gemini, credits). Studio only.
  static bool get aiEnhance => isStudio;
}
