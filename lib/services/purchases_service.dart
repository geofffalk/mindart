import 'dart:async';
import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show PlatformException;
import 'package:purchases_flutter/purchases_flutter.dart';

import '../config/flavor.dart';
import 'ai_enhance_service.dart';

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
    if (!Flavor.aiEnhance) return;
    final key = kIsWeb ? '' : (Platform.isIOS ? kRevenueCatAppleKey : kRevenueCatGoogleKey);
    if (key.isEmpty) {
      if (kDebugMode || const bool.fromEnvironment('AI_STANDIN')) instance = FakePurchasesService();
      return;
    }
    try {
      await Purchases.configure(PurchasesConfiguration(key));
      final s = RevenueCatPurchases();
      s._followAccount();
      instance = s;
    } catch (e) {
      debugPrint('Purchases unavailable: $e');
    }
  }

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

/// The real thing: RevenueCat, with purchases made under the signed-in
/// person's account id, so they follow the person to any device.
class RevenueCatPurchases extends PurchasesService {
  String? _uid;

  void _followAccount() {
    final ai = AiEnhanceService.instance;
    if (ai == null) return;
    void sync() {
      final uid = ai.account.value?.uid;
      if (uid == _uid) return;
      _uid = uid;
      unawaited(_switchTo(uid));
    }

    ai.account.addListener(sync);
    sync();
  }

  /// Purchases under this account from now on (signed out: anonymous).
  Future<void> _switchTo(String? uid) async {
    try {
      if (uid != null) {
        await Purchases.logIn(uid);
      } else {
        await Purchases.logOut();
      }
    } catch (e) {
      debugPrint('Purchases account switch: $e'); // (logging out when already anonymous)
    }
  }

  Future<List<PlusProduct>> _offering(String id) async {
    final all = await Purchases.getOfferings();
    final o = all.getOffering(id) ?? (id == kPlusOffering ? all.current : null);
    if (o == null) return const [];
    return [
      for (final p in o.availablePackages)
        PlusProduct(
          id: p.storeProduct.identifier.split(':').first, // (Play: "id:base-plan")
          title: p.storeProduct.title,
          price: p.storeProduct.priceString,
          handle: p,
        ),
    ];
  }

  @override
  Future<List<PlusProduct>> plans() async =>
      (await _offering(kPlusOffering)).where((p) => p.isPlan).toList()..sort((a, b) => a.yearly ? 1 : (b.yearly ? -1 : 0));

  @override
  Future<List<PlusProduct>> topups() async => (await _offering(kTopupOffering)).where((p) => p.images != null).toList()
    ..sort((a, b) => a.images!.compareTo(b.images!));

  @override
  Future<BuyResult> buy(PlusProduct p) async {
    try {
      await Purchases.purchase(PurchaseParams.package(p.handle as Package));
      return BuyResult.bought;
    } on PlatformException catch (e) {
      final code = PurchasesErrorHelper.getErrorCode(e);
      if (code == PurchasesErrorCode.purchaseCancelledError) return BuyResult.cancelled;
      debugPrint('Purchase failed: $code ${e.message}');
      return BuyResult.failed;
    }
  }

  @override
  Future<bool> restore() async {
    final info = await Purchases.restorePurchases();
    return info.entitlements.active.containsKey('plus');
  }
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
}
