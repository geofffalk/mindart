import 'package:shared_preferences/shared_preferences.dart';
import '../config/plus_access.dart';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';

import '../config/flavor.dart';
import 'online.dart';

/// Inner Lands Plus, through RevenueCat (Inner Lands only; Mind Art has no
/// purchases). Plus: 40 images a month, monthly or yearly; top-ups (20 or
/// 60 images that never expire) for subscribers. The server's webhook gives
/// the credits; the app only offers, buys and restores.
///
/// RevenueCat's public SDK keys (they're meant to be in the app). Empty:
/// purchases are off (a debug build gets the stand-in instead).
const kRevenueCatAppleKey = '';
const kRevenueCatGoogleKey = '';

/// The offerings set up in RevenueCat: Plus's plans, and the top-ups.
const kPlusOffering = 'default';
const kTopupOffering = 'topups';

/// Something to buy, as the store presents it.
class PlusProduct {
  final String id; // plus_monthly, plus_yearly, topup_20, topup_60
  final String title;
  final String price; // in the person's own currency, from the store
  /// Kept for buying it (the store's own package).
  final Object? handle;
  const PlusProduct({required this.id, required this.title, required this.price, this.handle});

  bool get isPlan => id.startsWith('plus_');
  bool get yearly => id == 'plus_yearly';
  int? get images => switch (id) { 'topup_20' => 20, 'topup_60' => 60, _ => null };
}

enum BuyResult { bought, cancelled, failed }

abstract class PurchasesService {
  /// The service in use, or null (Mind Art; or no keys in a release build).
  static PurchasesService? instance;

  static Future<void> init() async {
    instance = null;
    PlusAccess.sellable = false;
    if (!Flavor.aiEnhance) return;
    final key = kIsWeb ? '' : (Platform.isIOS ? kRevenueCatAppleKey : kRevenueCatGoogleKey);
    if (key.isEmpty) {
      if (kDebugMode || const bool.fromEnvironment('AI_STANDIN')) instance = FakePurchasesService();
    } else {
      instance = await startOnlinePurchases(key);
    }
    PlusAccess.sellable = instance != null;
    if (instance == null) return;
    // the last answer first (no flash of the free look while the store is
    // asked), then the store's (from its cache when offline; never holds
    // up start)
    PlusAccess.subscribed.value = (await SharedPreferences.getInstance()).getBool(_lastKey) ?? false;
    refreshPlus().timeout(const Duration(seconds: 4), onTimeout: () {});
  }

  static const _lastKey = 'plus_active';

  /// Asks the store whether Plus is active (after buying or restoring too).
  static Future<void> refreshPlus() async {
    final shop = instance;
    if (shop == null) return;
    try {
      final on = await shop.active();
      PlusAccess.subscribed.value = on;
      await (await SharedPreferences.getInstance()).setBool(_lastKey, on);
    } catch (e) {
      debugPrint('Plus status unavailable: $e');
    }
  }

  /// Whether Plus is active (the store's "plus" entitlement).
  Future<bool> active();

  /// Plus's plans (monthly, yearly), with their prices.
  Future<List<PlusProduct>> plans();

  /// The top-up packs.
  Future<List<PlusProduct>> topups();

  Future<BuyResult> buy(PlusProduct p);

  /// Restores earlier purchases (a new phone); true if Plus is active.
  Future<bool> restore();

  /// The store's own page for managing (or cancelling) the subscription.
  String get manageUrl => defaultTargetPlatform == TargetPlatform.iOS
      ? 'https://apps.apple.com/account/subscriptions'
      : 'https://play.google.com/store/account/subscriptions';
}

/// A stand-in for trying the screens without the stores (debug builds).
class FakePurchasesService extends PurchasesService {
  FakePurchasesService({this.delay = const Duration(milliseconds: 600)});
  final Duration delay;
  final bought = <String>[];

  @override
  Future<List<PlusProduct>> plans() async => const [
        PlusProduct(id: 'plus_monthly', title: 'Plus monthly', price: '£3.99'),
        PlusProduct(id: 'plus_yearly', title: 'Plus yearly', price: '£34.99'),
      ];

  @override
  Future<List<PlusProduct>> topups() async => const [
        PlusProduct(id: 'topup_20', title: '20 images', price: '£1.99'),
        PlusProduct(id: 'topup_60', title: '60 images', price: '£4.99'),
      ];

  @override
  Future<BuyResult> buy(PlusProduct p) async {
    await Future<void>.delayed(delay);
    bought.add(p.id);
    return BuyResult.bought;
  }

  @override
  Future<bool> restore() async {
    await Future<void>.delayed(delay);
    return bought.any((id) => id.startsWith('plus_'));
  }

  @override
  Future<bool> active() async => bought.any((id) => id.startsWith('plus_'));
}
