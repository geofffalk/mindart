import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show appFlavor;

/// The two apps built from this code (`flutter build ... --flavor <name>`):
/// Mind Art, free, exactly as it always was; and InnerLands, which adds AI
/// enhance, accounts and payments (and later a community showcase and
/// extra content). Every InnerLands-only feature asks here.
enum AppFlavor { mindart, innerlands }

class Flavor {
  static AppFlavor? _override;

  /// From `--flavor`; Mind Art when none is given (e.g. `flutter test`).
  static AppFlavor get current =>
      _override ?? (appFlavor == 'innerlands' ? AppFlavor.innerlands : AppFlavor.mindart);

  @visibleForTesting
  static set debugOverride(AppFlavor? flavor) => _override = flavor;

  static bool get isInnerLands => current == AppFlavor.innerlands;

  static String get appName => isInnerLands ? 'Inner Lands' : 'Mind Art';

  /// AI enhance (Firebase + Gemini, credits). InnerLands only.
  static bool get aiEnhance => isInnerLands;
}
