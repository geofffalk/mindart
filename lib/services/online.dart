import '../config/plus_access.dart';
import 'dart:async';
import 'dart:convert';

import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_app_check/firebase_app_check.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show PlatformException;
import 'package:google_sign_in/google_sign_in.dart';
import 'package:purchases_flutter/purchases_flutter.dart';

import '../firebase_options.dart';
import 'ai_enhance_service.dart';
import 'purchases_service.dart';

/// Everything that needs Firebase, Google sign-in or RevenueCat, and nothing
/// else may import them: Inner Beasties, for children, is built from a copy
/// of the code with this file swapped for tool/kids_build/online.dart, which
/// has none of it (tool/kids_build/build.sh).

/// The real AI service, or null when Firebase can't start.
Future<AiEnhanceService?> startOnlineAi() async {
  FirebaseOptions options;
  try {
    options = DefaultFirebaseOptions.currentPlatform;
  } catch (_) {
    return null; // a platform flutterfire didn't configure
  }
  try {
    await Firebase.initializeApp(options: options).timeout(const Duration(seconds: 5));
    unawaited(FirebaseAppCheck.instance
        .activate(
          providerAndroid: kDebugMode ? const AndroidDebugProvider() : const AndroidPlayIntegrityProvider(),
          providerApple:
              kDebugMode ? const AppleDebugProvider() : const AppleAppAttestWithDeviceCheckFallbackProvider(),
        )
        .catchError((Object e) => debugPrint('App Check: $e')));
    return FirebaseAiEnhanceService();
  } catch (e) {
    debugPrint('Firebase unavailable: $e');
    return null;
  }
}

/// The real purchases, or null when RevenueCat can't start.
Future<PurchasesService?> startOnlinePurchases(String key) async {
  try {
    await Purchases.configure(PurchasesConfiguration(key));
    final s = RevenueCatPurchases();
    s._followAccount();
    // Plus starting, renewing or ending (also bought on another device)
    Purchases.addCustomerInfoUpdateListener(
        (info) => PlusAccess.subscribed.value = info.entitlements.active.containsKey('plus'));
    return s;
  } catch (e) {
    debugPrint('Purchases unavailable: $e');
    return null;
  }
}

/// The real thing: Cloud Functions holding the Gemini key and the credits.
class FirebaseAiEnhanceService implements AiEnhanceService {
  FirebaseAiEnhanceService() {
    final auth = FirebaseAuth.instance;
    // an anonymous sign-in from an earlier test build doesn't count
    if (auth.currentUser?.isAnonymous == true) auth.signOut();
    _account.value = _toAccount(auth.currentUser);
    auth.userChanges().listen((u) => _account.value = _toAccount(u));
  }

  final _functions = FirebaseFunctions.instanceFor(region: 'europe-west2');
  final _account = ValueNotifier<AiAccount?>(null);
  bool _googleReady = false;

  static AiAccount? _toAccount(User? u) {
    if (u == null || u.isAnonymous) return null;
    final provider = u.providerData.isEmpty ? 'password' : u.providerData.first.providerId;
    return AiAccount(email: u.email, provider: provider, emailVerified: u.emailVerified, uid: u.uid);
  }

  @override
  ValueListenable<AiAccount?> get account => _account;

  @override
  bool get appleAvailable => defaultTargetPlatform == TargetPlatform.iOS;

  /// Firebase's sign-in errors, in plain words.
  static AiException _authError(FirebaseAuthException e) => AiException(
        e.code == 'network-request-failed' ? AiProblem.offline : AiProblem.signIn,
        switch (e.code) {
          'invalid-email' => 'That email address doesn\'t look right.',
          'user-not-found' || 'wrong-password' || 'invalid-credential' => 'Email or password not recognised.',
          'email-already-in-use' => 'There\'s already an account with that email. Sign in instead.',
          'weak-password' => 'Please choose a longer password (at least 8 characters).',
          'too-many-requests' => 'Too many tries. Please wait a moment.',
          'requires-recent-login' => 'Please sign in again, then try once more.',
          'network-request-failed' => 'No connection. Please try again.',
          _ => e.message ?? 'Couldn\'t sign in.',
        },
      );

  Future<T> _auth<T>(Future<T> Function() f) async {
    try {
      return await f();
    } on FirebaseAuthException catch (e) {
      throw _authError(e);
    }
  }

  /// Google's own sign-in on both platforms (account picker on Android,
  /// Google's sheet on iPhone), handed to Firebase.
  @override
  Future<void> signInWithGoogle() async {
    try {
      final google = GoogleSignIn.instance;
      if (!_googleReady) {
        await google.initialize();
        _googleReady = true;
      }
      final account = await google.authenticate();
      final idToken = account.authentication.idToken;
      if (idToken == null) throw const AiException(AiProblem.signIn, 'Google didn\'t sign you in. Please try again.');
      await _auth(() => FirebaseAuth.instance.signInWithCredential(GoogleAuthProvider.credential(idToken: idToken)));
    } on GoogleSignInException catch (e) {
      if (e.code == GoogleSignInExceptionCode.canceled) {
        throw const AiException(AiProblem.signIn, '');
      }
      final detail = e.description ?? e.code.name;
      // Android: Google sign-in needs a recent Google Play services
      if (detail.contains('no provider dependencies') || detail.contains('SERVICE_VERSION_UPDATE_REQUIRED')) {
        throw const AiException(AiProblem.signIn,
            'Google sign-in needs an up-to-date Google Play services. Update it from the Play Store, or continue with email.');
      }
      throw AiException(AiProblem.signIn, 'Google sign-in failed: $detail');
    }
  }

  @override
  Future<void> signInWithApple() =>
      _auth(() => FirebaseAuth.instance.signInWithProvider(AppleAuthProvider()..addScope('email')));

  @override
  Future<void> signInWithEmail(String email, String password) =>
      _auth(() => FirebaseAuth.instance.signInWithEmailAndPassword(email: email.trim(), password: password));

  @override
  Future<void> registerWithEmail(String email, String password) => _auth(() async {
        final cred = await FirebaseAuth.instance.createUserWithEmailAndPassword(email: email.trim(), password: password);
        await cred.user?.sendEmailVerification();
      });

  @override
  Future<void> sendPasswordReset(String email) =>
      _auth(() => FirebaseAuth.instance.sendPasswordResetEmail(email: email.trim()));

  @override
  Future<void> resendVerification() => _auth(() async => FirebaseAuth.instance.currentUser?.sendEmailVerification());

  @override
  Future<bool> refreshVerified() => _auth(() async {
        final u = FirebaseAuth.instance.currentUser;
        if (u == null) return false;
        await u.reload();
        final fresh = FirebaseAuth.instance.currentUser;
        // a new ID token carries email_verified to the server
        if (fresh?.emailVerified == true) await fresh!.getIdToken(true);
        _account.value = _toAccount(fresh);
        return fresh?.emailVerified ?? false;
      });

  @override
  Future<void> signOut() async {
    if (_googleReady) await GoogleSignIn.instance.signOut().catchError((_) {});
    await FirebaseAuth.instance.signOut();
  }

  @override
  Future<void> deleteAccount() async {
    final u = FirebaseAuth.instance.currentUser;
    if (u == null) return;
    // Apple asks apps to revoke its sign-in when the account goes: that
    // needs a fresh Apple confirmation
    if (u.providerData.any((p) => p.providerId == 'apple.com')) {
      final cred = await _auth(() => u.reauthenticateWithProvider(AppleAuthProvider()));
      final code = cred.additionalUserInfo?.authorizationCode;
      if (code != null) await _auth(() => FirebaseAuth.instance.revokeTokenWithAuthorizationCode(code));
    }
    await _call('aiDeleteAccount', {});
    await signOut();
  }

  Future<Map<String, dynamic>> _call(String name, Map<String, dynamic> data) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null || user.isAnonymous) throw const AiException(AiProblem.signIn, 'Please sign in first.');
    try {
      final result = await _functions
          .httpsCallable(name, options: HttpsCallableOptions(timeout: const Duration(seconds: 180)))
          .call<Map<String, dynamic>>(data);
      return Map<String, dynamic>.from(result.data);
    } on FirebaseFunctionsException catch (e) {
      throw AiException(
        switch (e.code) {
          'resource-exhausted' => AiProblem.noCredits,
          'failed-precondition' || 'invalid-argument' => AiProblem.rejected,
          'unauthenticated' || 'permission-denied' => AiProblem.signIn,
          'unavailable' || 'deadline-exceeded' => AiProblem.offline,
          _ => AiProblem.other,
        },
        e.message ?? 'Something went wrong',
      );
    } on FirebaseAuthException catch (e) {
      throw _authError(e);
    }
  }

  AiImage _image(Map<String, dynamic> m, {String? instruction}) => AiImage(
        jobId: m['jobId'] as String,
        image: base64Decode(m['image'] as String),
        brief: m['brief'] as String?,
        credits: (m['credits'] as num?)?.toInt(),
        instruction: instruction,
      );

  @override
  List<PreviousRule> previousRules = const [];

  @override
  bool unlimited = false;

  @override
  bool plus = false;

  @override
  Future<int> credits() async {
    if (_account.value?.ready != true) return 0;
    final m = await _call('aiCredits', {});
    previousRules = [
      for (final r in (m['previous'] as List? ?? const [])) PreviousRule.fromJson(Map<String, dynamic>.from(r as Map)),
    ];
    unlimited = m['unlimited'] == true;
    plus = m['plus'] == true;
    return (m['credits'] as num?)?.toInt() ?? 0;
  }

  @override
  Future<AiImage> create(AiRequest r) async {
    final bg = r.background;
    final drawing = await compute((Uint8List p) => flattenForAi(p, background: bg), r.drawing);
    final (w, h) = pngSize(drawing);
    // earlier images go smaller: they're for continuity, not detail
    Future<String?> small(Uint8List? png) async => png == null
        ? null
        : base64Encode(await compute((Uint8List p) => flattenForAi(p, maxSide: 1024, background: bg), png));
    final previousDrawing = await small(r.previousDrawing);
    final previousAiImage = await small(r.previousAiImage);
    final lastRound = await small(r.lastRound);
    return _image(await _call('aiCreate', {
      'image': base64Encode(drawing),
      'width': w,
      'height': h,
      if (r.voiceNotes.isNotEmpty) 'audios': [for (final a in r.voiceNotes) base64Encode(a)],
      if (r.voiceNotes.isNotEmpty) 'audioMimeType': 'audio/aac',
      if (r.text != null && r.text!.trim().isNotEmpty) 'text': r.text!.trim(),
      'follow': r.follow.name,
      'style': r.style.name,
      if (r.figure != null) 'figure': r.figure,
      if (r.meditationId != null) 'meditationId': r.meditationId,
      if (r.label != null) 'label': r.label,
      if (previousDrawing != null) 'previousDrawing': previousDrawing,
      if (previousAiImage != null) 'previousAiImage': previousAiImage,
      if (lastRound != null) 'lastRound': lastRound,
    }));
  }

  @override
  Future<AiImage> tweak(String jobId, String instruction, {Uint8List? audio}) async {
    final m = await _call('aiTweak', {
      'jobId': jobId,
      if (instruction.isNotEmpty) 'instruction': instruction,
      if (audio != null) 'audio': base64Encode(audio),
      if (audio != null) 'audioMimeType': 'audio/aac',
    });
    // a spoken change: shown as the AI wrote it down
    return _image(m, instruction: (m['instruction'] as String?) ?? instruction);
  }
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

  @override
  Future<bool> active() async => (await Purchases.getCustomerInfo()).entitlements.active.containsKey('plus');
}
