import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;

import '../config/flavor.dart';
import 'online.dart';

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
    if (!const bool.fromEnvironment('AI_STANDIN')) {
      instance = await startOnlineAi();
      if (instance != null) return;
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
