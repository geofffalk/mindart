import 'dart:async';
import 'dart:convert';

import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_app_check/firebase_app_check.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;

import '../config/flavor.dart';
import '../firebase_options.dart';

/// How closely the image keeps to the drawing.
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

  const AiRequest({
    required this.drawing,
    this.voiceNotes = const [],
    this.text,
    this.follow = FollowDrawing.closely,
    this.meditationId,
    this.label,
    this.previousDrawing,
    this.previousAiImage,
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

  /// Credits left afterwards.
  final int credits;

  const AiImage({required this.jobId, required this.image, required this.credits, this.brief, this.instruction});
}

enum AiProblem { noCredits, offline, rejected, other }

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
    if (kDebugMode || const bool.fromEnvironment('AI_STANDIN')) instance = FakeAiEnhanceService();
  }

  Future<int> credits();

  /// Known after [credits]: which drawings bring an earlier one.
  List<PreviousRule> get previousRules;

  Future<AiImage> create(AiRequest request);
  Future<AiImage> tweak(String jobId, String instruction);
}

/// Width and height from a PNG's header (0 x 0 if it isn't one).
(int, int) pngSize(Uint8List png) {
  if (png.length < 24 || png[1] != 0x50 || png[2] != 0x4E || png[3] != 0x47) return (0, 0);
  final b = ByteData.sublistView(png);
  return (b.getUint32(16), b.getUint32(20));
}

/// The drawing as sent: on white (transparent areas would otherwise read as
/// black), at most [maxSide] px on its longer side.
Uint8List flattenForAi(Uint8List png, {int maxSide = 1536}) {
  final src = img.decodeImage(png);
  if (src == null) return png;
  var im = img.Image(width: src.width, height: src.height, numChannels: 3)..clear(img.ColorRgb8(255, 255, 255));
  im = img.compositeImage(im, src);
  final longest = im.width > im.height ? im.width : im.height;
  if (longest > maxSide) {
    im = im.width >= im.height ? img.copyResize(im, width: maxSide) : img.copyResize(im, height: maxSide);
  }
  return Uint8List.fromList(img.encodePng(im));
}

/// The real thing: Cloud Functions holding the Gemini key and the credits.
class FirebaseAiEnhanceService implements AiEnhanceService {
  final _functions = FirebaseFunctions.instanceFor(region: 'europe-west2');

  Future<Map<String, dynamic>> _call(String name, Map<String, dynamic> data) async {
    try {
      if (FirebaseAuth.instance.currentUser == null) await FirebaseAuth.instance.signInAnonymously();
      final result = await _functions
          .httpsCallable(name, options: HttpsCallableOptions(timeout: const Duration(seconds: 180)))
          .call<Map<String, dynamic>>(data);
      return Map<String, dynamic>.from(result.data);
    } on FirebaseFunctionsException catch (e) {
      throw AiException(
        switch (e.code) {
          'resource-exhausted' => AiProblem.noCredits,
          'failed-precondition' || 'invalid-argument' => AiProblem.rejected,
          'unavailable' || 'deadline-exceeded' => AiProblem.offline,
          _ => AiProblem.other,
        },
        e.message ?? 'Something went wrong',
      );
    } on FirebaseAuthException catch (e) {
      throw AiException(
          e.code == 'network-request-failed' ? AiProblem.offline : AiProblem.other, e.message ?? 'Couldn\'t sign in');
    }
  }

  AiImage _image(Map<String, dynamic> m, {String? instruction}) => AiImage(
        jobId: m['jobId'] as String,
        image: base64Decode(m['image'] as String),
        brief: m['brief'] as String?,
        credits: (m['credits'] as num).toInt(),
        instruction: instruction,
      );

  @override
  List<PreviousRule> previousRules = const [];

  @override
  Future<int> credits() async {
    final m = await _call('aiCredits', {});
    previousRules = [
      for (final r in (m['previous'] as List? ?? const [])) PreviousRule.fromJson(Map<String, dynamic>.from(r as Map)),
    ];
    return (m['credits'] as num).toInt();
  }

  @override
  Future<AiImage> create(AiRequest r) async {
    final drawing = await compute(flattenForAi, r.drawing);
    final (w, h) = pngSize(drawing);
    // earlier images go smaller: they're for continuity, not detail
    Future<String?> small(Uint8List? png) async =>
        png == null ? null : base64Encode(await compute((Uint8List p) => flattenForAi(p, maxSide: 1024), png));
    final previousDrawing = await small(r.previousDrawing);
    final previousAiImage = await small(r.previousAiImage);
    return _image(await _call('aiCreate', {
      'image': base64Encode(drawing),
      'width': w,
      'height': h,
      if (r.voiceNotes.isNotEmpty) 'audios': [for (final a in r.voiceNotes) base64Encode(a)],
      if (r.voiceNotes.isNotEmpty) 'audioMimeType': 'audio/aac',
      if (r.text != null && r.text!.trim().isNotEmpty) 'text': r.text!.trim(),
      'follow': r.follow.name,
      if (r.meditationId != null) 'meditationId': r.meditationId,
      if (r.label != null) 'label': r.label,
      if (previousDrawing != null) 'previousDrawing': previousDrawing,
      if (previousAiImage != null) 'previousAiImage': previousAiImage,
    }));
  }

  @override
  Future<AiImage> tweak(String jobId, String instruction) async =>
      _image(await _call('aiTweak', {'jobId': jobId, 'instruction': instruction}), instruction: instruction);
}

/// Debug stand-in (no Firebase yet): "enhances" by filtering the drawing
/// locally after a pause, with credits kept in memory. Never in release.
class FakeAiEnhanceService implements AiEnhanceService {
  FakeAiEnhanceService({this.delay = const Duration(seconds: 2), int credits = 10}) : _credits = credits;
  final Duration delay;
  int _credits;
  final _jobs = <String, Uint8List>{};
  var _next = 0;

  void _spend() {
    if (_credits < 1) throw const AiException(AiProblem.noCredits, 'No credits left');
    _credits--;
  }

  @override
  Future<int> credits() async => _credits;

  /// As the server's config: Transformation's After brings its Before.
  @override
  List<PreviousRule> previousRules = const [
    PreviousRule(ids: [4, 7], forLabels: ['After'], fromLabel: 'Before'),
  ];

  @override
  Future<AiImage> create(AiRequest r) async {
    await Future<void>.delayed(delay);
    _spend();
    final out = _filter(r.drawing, r.follow == FollowDrawing.closely ? 0 : 1);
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
  Future<AiImage> tweak(String jobId, String instruction) async {
    await Future<void>.delayed(delay);
    final last = _jobs[jobId];
    if (last == null) throw const AiException(AiProblem.rejected, 'Unknown image');
    _spend();
    final out = _filter(last, 2);
    _jobs[jobId] = out;
    return AiImage(jobId: jobId, image: out, credits: _credits, instruction: instruction);
  }

  /// Visibly different, so the flow can be tried: warm on paper (0),
  /// painterly blur (1), shifted hue (2).
  static Uint8List _filter(Uint8List png, int kind) {
    final src = img.decodeImage(png);
    if (src == null) return png;
    var out = img.Image.from(src);
    // a white background, like a finished picture
    out = img.compositeImage(img.Image(width: out.width, height: out.height, numChannels: 4)..clear(img.ColorRgba8(250, 246, 236, 255)), out);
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
