import 'dart:async';
import 'dart:convert';

import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_app_check/firebase_app_check.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;

import '../config/flavor.dart';
import '../firebase_options.dart';

/// How closely the image keeps to the drawing.
/// How the image is rendered (user: a choice of style; it always follows
/// the drawing closely, its colours and background kept).
enum RenderStyle {
  handDrawn('Hand-drawn'),
  painting('Painting'),
  photographic('Photographic'),
  cartoon('Cartoon');

  final String label;
  const RenderStyle(this.label);
}

enum FollowDrawing {
  /// Keeps its composition, shapes and colours; refines and renders it.
  closely,

  /// Takes its subject, mood and rough layout as an indication only.
  loosely,
}

/// What goes to the AI: the drawing, and optionally a voice note and words.
class AiRequest {
  final Uint8List drawing; // PNG
  final List<Uint8List> voiceNotes; // AAC
  final String? text;
  final FollowDrawing follow;

  /// Where the drawing comes from, for context: its meditation (-1 a free
  /// drawing, -2 an AI image) and its name there (Feet, Before, After...).
  final int? meditationId;
  final String? label;

  /// An earlier drawing this one may follow on from, and the image made
  /// from it (e.g. Transformation's Before, sent with After).
  final Uint8List? previousDrawing;
  final Uint8List? previousAiImage;

  /// The image kept from this drawing's last round, which the person has
  /// since painted over (the drawing is that image with their new marks).
  final Uint8List? lastRound;

  /// What shows behind the drawing where nothing is drawn (ARGB): its
  /// sheet's colour. The AI keeps it as the background.
  final int background;

  /// How it's rendered.
  final RenderStyle style;

  /// The body figure the person uses in the app ('woman' or 'man'): if the
  /// picture shows one central person, it's probably them, so the AI shows
  /// them so (user: it was getting their gender wrong). Null: not said.
  final String? figure;

  const AiRequest({
    this.figure,
    this.style = RenderStyle.handDrawn,
    this.background = 0xFFFFFFFF,
    required this.drawing,
    this.voiceNotes = const [],
    this.text,
    this.follow = FollowDrawing.closely,
    this.meditationId,
    this.label,
    this.previousDrawing,
    this.previousAiImage,
    this.lastRound,
  });
}

/// One image the AI made.
class AiImage {
  /// Names the job, so later tweaks change this image.
  final String jobId;
  final Uint8List image;

  /// What the AI understood from the voice note (shown to the person).
  final String? brief;

  /// The tweak that made it (null for the first image).
  final String? instruction;

  /// Credits left afterwards (null: an account with unlimited images).
  final int? credits;

  const AiImage({required this.jobId, required this.image, required this.credits, this.brief, this.instruction});
}

enum AiProblem { noCredits, offline, rejected, signIn, other }

/// The signed-in account (Google, Apple or email).
class AiAccount {
  final String? email;
  final String provider; // google.com, apple.com, password
  final bool emailVerified;
  /// The account's id (Firebase uid): purchases are made under it, so Plus
  /// and top-ups follow the person to any device.
  final String? uid;
  const AiAccount({this.email, required this.provider, this.emailVerified = true, this.uid});

  /// Email sign-ups must confirm their address before using AI.
  bool get ready => provider != 'password' || emailVerified;
}

/// When a drawing brings an earlier one with it (from the server's config):
/// in meditations [ids], a drawing named one of [forLabels] brings the one
/// named [fromLabel], and/or the image made from it.
class PreviousRule {
  final List<int> ids;
  final List<String> forLabels;
  final String fromLabel;
  final bool sendDrawing;
  final bool sendAiImage;
  const PreviousRule({
    required this.ids,
    required this.forLabels,
    required this.fromLabel,
    this.sendDrawing = true,
    this.sendAiImage = true,
  });

  factory PreviousRule.fromJson(Map<String, dynamic> j) => PreviousRule(
        ids: [for (final i in j['ids'] as List) (i as num).toInt()],
        forLabels: [for (final l in j['forLabels'] as List) l as String],
        fromLabel: j['fromLabel'] as String,
        sendDrawing: j['sendDrawing'] != false,
        sendAiImage: j['sendAiImage'] != false,
      );

  /// Applies to drawing [label] of meditation [meditationId]?
  bool appliesTo(int meditationId, String? label) =>
      ids.contains(meditationId) &&
      forLabels.any((l) => l.toLowerCase() == (label ?? '').trim().toLowerCase());
}

class AiException implements Exception {
  final AiProblem problem;
  final String message;
  const AiException(this.problem, this.message);
  @override
  String toString() => message;
}

/// AI enhance: turns a drawing (with its voice note and words) into a
/// finished image, then lets the person change it further. Each image
/// made costs one credit; credits are kept and spent on the server.
abstract class AiEnhanceService {
  /// The service in use, or null when AI enhance isn't available (a release
  /// build without Firebase configured).
  static AiEnhanceService? instance;

  /// Sets up [instance]. Mind Art: none, ever (the feature doesn't exist
  /// there). InnerLands: the real service (Firebase + Gemini), or the local
  /// stand-in with --dart-define=AI_STANDIN=true or if Firebase can't start
  /// in a debug build. Never throws, never holds up startup for long.
  static Future<void> init() async {
    instance = null;
    if (!Flavor.aiEnhance) return;
    FirebaseOptions? options;
    try {
      options = const bool.fromEnvironment('AI_STANDIN') ? null : DefaultFirebaseOptions.currentPlatform;
    } catch (_) {
      options = null; // a platform flutterfire didn't configure
    }
    if (options != null) {
      try {
        await Firebase.initializeApp(options: options).timeout(const Duration(seconds: 5));
        unawaited(FirebaseAppCheck.instance
            .activate(
              providerAndroid: kDebugMode ? const AndroidDebugProvider() : const AndroidPlayIntegrityProvider(),
              providerApple:
                  kDebugMode ? const AppleDebugProvider() : const AppleAppAttestWithDeviceCheckFallbackProvider(),
            )
            .catchError((Object e) => debugPrint('App Check: $e')));
        instance = FirebaseAiEnhanceService();
        return;
      } catch (e) {
        debugPrint('Firebase unavailable: $e');
      }
    }
    // the stand-in: debug builds, or a build made with --dart-define=AI_STANDIN=true
    if (kDebugMode || const bool.fromEnvironment('AI_STANDIN')) instance = FakeAiEnhanceService(signedIn: false);
  }

  /// Credits left (0 when signed out); see [unlimited].
  Future<int> credits();

  /// Known after [credits]: this account makes images free (owner, chosen people).
  bool get unlimited;

  /// Known after [credits]: Plus is active (top-ups are for subscribers).
  bool get plus;

  /// Known after [credits]: which drawings bring an earlier one.
  List<PreviousRule> get previousRules;

  /// The account in use, or null when signed out. AI needs one.
  ValueListenable<AiAccount?> get account;

  /// Sign in with Apple is offered on Apple devices only.
  bool get appleAvailable;

  Future<void> signInWithGoogle();
  Future<void> signInWithApple();
  Future<void> signInWithEmail(String email, String password);

  /// Creates an email account and sends the verification link.
  Future<void> registerWithEmail(String email, String password);
  Future<void> sendPasswordReset(String email);
  Future<void> resendVerification();

  /// Checks again whether the email has been verified.
  Future<bool> refreshVerified();
  Future<void> signOut();

  /// Deletes the account and everything kept with it, then signs out.
  Future<void> deleteAccount();

  Future<AiImage> create(AiRequest request);
  /// Changes an image: as typed ([instruction]), spoken ([audio], AAC), or
  /// both; the AI writes a spoken change down as its instruction.
  Future<AiImage> tweak(String jobId, String instruction, {Uint8List? audio});
}

/// Width and height from a PNG's header (0 x 0 if it isn't one).
(int, int) pngSize(Uint8List png) {
  if (png.length < 24 || png[1] != 0x50 || png[2] != 0x4E || png[3] != 0x47) return (0, 0);
  final b = ByteData.sublistView(png);
  return (b.getUint32(16), b.getUint32(20));
}

/// The drawing as sent: on its sheet's colour [background] (ARGB; user: the
/// AI keeps the background, it isn't put on white), at most [maxSide] px on
/// its longer side.
Uint8List flattenForAi(Uint8List png, {int maxSide = 1536, int background = 0xFFFFFFFF}) {
  final src = img.decodeImage(png);
  if (src == null) return png;
  var im = img.Image(width: src.width, height: src.height, numChannels: 3)
    ..clear(img.ColorRgb8((background >> 16) & 0xFF, (background >> 8) & 0xFF, background & 0xFF));
  im = img.compositeImage(im, src);
  final longest = im.width > im.height ? im.width : im.height;
  if (longest > maxSide) {
    im = im.width >= im.height ? img.copyResize(im, width: maxSide) : img.copyResize(im, height: maxSide);
  }
  return Uint8List.fromList(img.encodePng(im));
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

/// Debug stand-in (no Firebase yet): "enhances" by filtering the drawing
/// locally after a pause, with credits kept in memory. Never in release.
class FakeAiEnhanceService implements AiEnhanceService {
  FakeAiEnhanceService({this.delay = const Duration(seconds: 2), int credits = 10, bool signedIn = true})
      : _credits = credits {
    if (signedIn) _account.value = const AiAccount(email: 'you@example.com', provider: 'google.com');
  }

  final _account = ValueNotifier<AiAccount?>(null);

  @override
  ValueListenable<AiAccount?> get account => _account;

  @override
  bool get appleAvailable => defaultTargetPlatform == TargetPlatform.iOS;

  @override
  bool unlimited = false;

  @override
  bool plus = false;

  Future<void> _as(String provider, {String? email, bool verified = true}) async {
    await Future<void>.delayed(delay ~/ 4);
    _account.value = AiAccount(email: email ?? 'you@example.com', provider: provider, emailVerified: verified);
  }

  @override
  Future<void> signInWithGoogle() => _as('google.com');

  @override
  Future<void> signInWithApple() => _as('apple.com');

  @override
  Future<void> signInWithEmail(String email, String password) => _as('password', email: email);

  /// Stand-in: the new account is unverified until "I've verified" is tapped.
  @override
  Future<void> registerWithEmail(String email, String password) => _as('password', email: email, verified: false);

  @override
  Future<void> sendPasswordReset(String email) async {}

  @override
  Future<void> resendVerification() async {}

  @override
  Future<bool> refreshVerified() async {
    final a = _account.value;
    if (a == null) return false;
    _account.value = AiAccount(email: a.email, provider: a.provider);
    return true;
  }

  @override
  Future<void> signOut() async => _account.value = null;

  @override
  Future<void> deleteAccount() async {
    _account.value = null;
    _credits = 10;
  }
  final Duration delay;
  int _credits;
  final _jobs = <String, Uint8List>{};
  var _next = 0;

  void _spend() {
    if (_account.value?.ready != true) throw const AiException(AiProblem.signIn, 'Please sign in first.');
    if (_credits < 1) throw const AiException(AiProblem.noCredits, 'No credits left');
    _credits--;
  }

  @override
  Future<int> credits() async => _account.value?.ready == true ? _credits : 0;

  /// As the server's config: Transformation's After brings its Before.
  @override
  List<PreviousRule> previousRules = const [
    PreviousRule(ids: [4, 7], forLabels: ['After'], fromLabel: 'Before'),
  ];

  @override
  Future<AiImage> create(AiRequest r) async {
    await Future<void>.delayed(delay);
    _spend();
    final out = _filter(r.drawing, r.follow == FollowDrawing.closely ? 0 : 1, background: r.background);
    final id = 'fake-${_next++}';
    _jobs[id] = out;
    return AiImage(
      jobId: id,
      image: out,
      credits: _credits,
      brief: r.voiceNotes.isNotEmpty ? 'What the voice note described (stand-in: no AI connected yet).' : null,
    );
  }

  @override
  Future<AiImage> tweak(String jobId, String instruction, {Uint8List? audio}) async {
    await Future<void>.delayed(delay);
    if (audio != null) instruction = instruction.isEmpty ? 'What the voice note asked for (stand-in)' : instruction;
    final last = _jobs[jobId];
    if (last == null) throw const AiException(AiProblem.rejected, 'Unknown image');
    _spend();
    final out = _filter(last, 2);
    _jobs[jobId] = out;
    return AiImage(jobId: jobId, image: out, credits: _credits, instruction: instruction);
  }

  /// Visibly different, so the flow can be tried: warm on paper (0),
  /// painterly blur (1), shifted hue (2).
  static Uint8List _filter(Uint8List png, int kind, {int background = 0xFFFAF6EC}) {
    final src = img.decodeImage(png);
    if (src == null) return png;
    var out = img.Image.from(src);
    // on its own background, as the real AI is asked to keep it
    out = img.compositeImage(
        img.Image(width: out.width, height: out.height, numChannels: 4)
          ..clear(img.ColorRgba8((background >> 16) & 0xFF, (background >> 8) & 0xFF, background & 0xFF, 255)),
        out);
    switch (kind) {
      case 0:
        out = img.sepia(out, amount: 0.5);
        out = img.vignette(out);
      case 1:
        out = img.gaussianBlur(out, radius: 6);
        out = img.adjustColor(out, saturation: 1.6);
      default:
        out = img.adjustColor(out, hue: 40);
    }
    return Uint8List.fromList(img.encodePng(out));
  }
}
