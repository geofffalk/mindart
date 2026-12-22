import 'package:flutter/foundation.dart';

import 'flavor.dart';

/// Inner Lands Plus as a content subscription (user, 22 Dec 2026). Free:
/// the original meditations, Standard drawing, the Space look, the Journal
/// and story videos (they're how people hear of the app) with Space's
/// backgrounds. Plus opens the Explore and Envision meditations (index
/// groups marked "plus"), the Paper and Deep Blue looks (and Paper's story
/// background), Advanced drawing, and a monthly allowance of AI images.
///
/// Nothing is locked where Plus can't be bought (Mind Art, Inner Beasties,
/// and Inner Lands builds without the store set up): a lock with no way to
/// open it would only take things away.
class PlusAccess {
  /// The store can sell Plus here (set by PurchasesService.init).
  static bool sellable = false;

  /// Plus is active for this person (the store's "plus" entitlement).
  static final ValueNotifier<bool> subscribed = ValueNotifier(false);

  /// Whether Plus's content is open: subscribed, or nothing to buy.
  static bool get open => !Flavor.isInnerLands || !sellable || subscribed.value;

  @visibleForTesting
  static void debugReset() {
    sellable = false;
    subscribed.value = false;
  }
}
