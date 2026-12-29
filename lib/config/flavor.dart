import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show appFlavor;

/// The two apps built from this code (`flutter build ... --flavor <name>`):
/// Mind Art, free, exactly as it always was; and InnerLands, which adds AI
/// enhance, accounts and payments (and later a community showcase and
/// extra content). Every InnerLands-only feature asks here.
enum AppFlavor { mindart, innerlands, kids }

class Flavor {
  static AppFlavor? _override;

  /// From `--flavor`; Mind Art when none is given (e.g. `flutter test`).
  static AppFlavor get current =>
      _override ??
      switch (appFlavor) {
        'innerlands' => AppFlavor.innerlands,
        'kids' => AppFlavor.kids,
        _ => AppFlavor.mindart,
      };

  @visibleForTesting
  static set debugOverride(AppFlavor? flavor) => _override = flavor;

  static bool get isInnerLands => current == AppFlavor.innerlands;

  /// Inner Beasties: the children's app (offline, no accounts, no AI).
  static bool get isKids => current == AppFlavor.kids;

  static String get appName => switch (current) {
        AppFlavor.innerlands => 'Inner Lands',
        AppFlavor.kids => 'Inner Beasties',
        AppFlavor.mindart => 'Mind Art',
      };

  /// AI enhance (Firebase + Gemini, credits). InnerLands only.
  static bool get aiEnhance => isInnerLands;
}

/// Inner Lands' look, chosen in Settings: Space (the glass figure in deep
/// space, mist, nebulae) or Paper (Mind Art's dotted figure on handmade
/// paper, watercolour washes). Features stay on [Flavor.isInnerLands]; only
/// how things look asks here. Mind Art never does.
enum InnerLandsLook { space, paper, water }

class Look {
  /// Set from Settings at start-up and when it's changed (main.dart).
  static InnerLandsLook current = InnerLandsLook.space;

  /// Inner Lands in deep space (the glass figure, mist, the space backdrop).
  static bool get space => Flavor.isInnerLands && current == InnerLandsLook.space;

  /// Inner Lands on paper.
  static bool get paper => Flavor.isInnerLands && current == InnerLandsLook.paper;

  /// The breath games and drawings in dark ink on a pale page: Inner Lands on
  /// paper, and Inner Beasties on its pale sky.
  static bool get light => paper || Flavor.isKids;

  /// Inner Lands' Deep Blue look (stored as 'water'): the glass figure as in
  /// Space, in deep, clear blue water (shaders/deep_water.frag) in place of
  /// space.
  static bool get water => Flavor.isInnerLands && current == InnerLandsLook.water;

  /// The glass figure's looks (Space and Water): the glass body, its mist,
  /// the dark theme and a living backdrop behind every page.
  static bool get glass => space || water;
}
