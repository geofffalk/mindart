import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:mindart_flutter/models/saved_session.dart';
import 'package:mindart_flutter/screens/enhance_screen.dart';
import 'package:mindart_flutter/services/ai_enhance_service.dart';
import 'package:mindart_flutter/services/database_service.dart';
import 'package:mindart_flutter/widgets/sign_in_sheet.dart';

Uint8List _png(int w, int h) {
  final im = img.Image(width: w, height: h, numChannels: 4);
  img.fillCircle(im, x: w ~/ 2, y: h ~/ 2, radius: w ~/ 4, color: img.ColorRgba8(200, 30, 60, 255));
  return Uint8List.fromList(img.encodePng(im));
}

/// Records what would be saved, without sqflite.
class _Db extends DatabaseService {
  final saved = <Map<String, Object?>>[];
  @override
  Future<int> saveAiImage({
    required String title,
    required Uint8List image,
    required int sourceSessionTime,
    required int sourceDrawingIndex,
    String? label,
    int? sessionTime,
    List<Uint8List> voiceNotes = const [],
    bool replaceLast = false,
  }) async {
    saved.add({
      'title': title,
      'image': image,
      'from': sourceSessionTime,
      'index': sourceDrawingIndex,
      'notes': voiceNotes,
      'label': label,
    });
    return 99;
  }

  Uint8List? aiImage;
  final askedAiFor = <(int, int)>[];
  @override
  Future<Uint8List?> latestAiImageFor(int sessionTime, int drawingIndex) async {
    askedAiFor.add((sessionTime, drawingIndex));
    return aiImage;
  }
}

/// Remembers what it was asked for; answers at once.
class _Ai extends FakeAiEnhanceService {
  _Ai({super.credits, super.signedIn}) : super(delay: Duration.zero);
  final requests = <AiRequest>[];
  final tweaks = <(String, String)>[];
  @override
  Future<AiImage> create(AiRequest request) {
    requests.add(request);
    return super.create(request);
  }

  final spokenTweaks = <Uint8List>[];

  @override
  Future<AiImage> tweak(String jobId, String instruction, {Uint8List? audio}) {
    tweaks.add((jobId, instruction));
    if (audio != null) spokenTweaks.add(audio);
    return super.tweak(jobId, instruction, audio: audio);
  }
}

SavedSession _session({List<Uint8List> notes = const []}) => SavedSession(
      meditationId: 2,
      meditationTitle: 'Body Scan - Beginner',
      sessionTime: 1234,
      drawings: [null, _png(60, 80)],
      drawingLabels: [null, 'Feet'],
      voiceNotes: [const [], notes],
    );

Future<void> _open(WidgetTester tester, Widget screen) async {
  tester.view.physicalSize = const Size(1080, 2280);
  tester.view.devicePixelRatio = 2.75;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(home: screen));
  await tester.pump();
}

/// Lets the stand-in's real work (PNG filtering) finish.
Future<void> _settle(WidgetTester tester) async {
  await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
}

void main() {
  test('drawings go to the AI on white, at most 1536 px', () {
    final big = flattenForAi(_png(2000, 1000));
    expect(pngSize(big), (1536, 768));
    final px = img.decodePng(big)!.getPixel(0, 0); // was transparent
    expect([px.r, px.g, px.b], [255, 255, 255]);
    expect(pngSize(flattenForAi(_png(60, 80))), (60, 80));
  });

  test('pngSize reads the header', () {
    expect(pngSize(_png(60, 80)), (60, 80));
    expect(pngSize(Uint8List(4)), (0, 0));
  });

  testWidgets('create, change, pick a version, keep as a new entry', (tester) async {
    final ai = _Ai(credits: 5);
    final db = _Db();
    final voice = Uint8List.fromList([1, 2, 3]);
    final voice2 = Uint8List.fromList([4, 5]);
    await _open(tester, EnhanceScreen(source: _session(notes: [voice, voice2]), index: 1, service: ai, database: db));
    await tester.pump();
    expect(find.text('5'), findsOneWidget); // credits

    // no "loosely" any more: a rendering style instead (hand-drawn first)
    expect(find.text('Loosely'), findsNothing);
    for (final s in ['Hand-drawn', 'Painting', 'Photographic', 'Cartoon']) {
      expect(find.text(s), findsOneWidget, reason: s);
    }
    await tester.tap(find.text('Cartoon'));
    await tester.pump();
    await tester.enterText(find.byType(TextField), 'a heron at dawn');
    await tester.ensureVisible(find.text('Create · 1 credit'));
    await tester.pump();
    await tester.tap(find.text('Create · 1 credit'));
    await tester.pump();
    expect(find.text('Creating your image'), findsOneWidget);
    await _settle(tester);

    expect(ai.requests.single.follow, FollowDrawing.closely);
    expect(ai.requests.single.style, RenderStyle.cartoon);
    expect(ai.requests.single.background, isNot(0xFFFFFFFF), reason: 'on its own sheet, not white');
    expect(['woman', 'man'], contains(ai.requests.single.figure), reason: 'the figure they use goes with it');
    expect(ai.requests.single.text, 'a heron at dawn');
    expect(ai.requests.single.voiceNotes, [voice, voice2]); // all notes, by default
    expect(find.text('Keep'), findsOneWidget);
    expect(find.text('4'), findsOneWidget);
    expect(find.text('What the AI heard'), findsOneWidget);

    // change it
    await tester.tap(find.text('Change'));
    await tester.pumpAndSettle();
    // it can be said as well as typed
    expect(find.text('Say it'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'softer colours');
    await tester.pump();
    await tester.tap(find.text('Change it · 1 credit'));
    await tester.pump();
    await _settle(tester);
    expect(ai.tweaks.single.$2, 'softer colours');
    expect(find.text('“softer colours”'), findsOneWidget);
    expect(find.text('3'), findsOneWidget);

    // two versions: pick the first, and keep it
    final thumbs = find.descendant(of: find.byType(ListView), matching: find.byType(Image));
    expect(thumbs, findsNWidgets(2));
    await tester.tap(thumbs.first);
    await tester.pump();
    await tester.tap(find.text('Keep'));
    await tester.pump();
    await tester.pumpAndSettle();
    expect(db.saved.single['title'], 'Feet');
    expect(db.saved.single['from'], 1234);
    expect(db.saved.single['index'], 2); // 1-based drawing number
    expect(find.byType(EnhanceScreen), findsNothing);
  });

  testWidgets('a picture painted over last round\'s image: that image goes along, the kept one joins the original\'s versions', (tester) async {
    final ai = _Ai(credits: 5);
    final db = _Db();
    final last = _png(30, 30);
    await _open(tester, EnhanceScreen(source: _session(), index: 1, service: ai, database: db, linkTo: (777, 1), lastRound: last));
    await tester.pump();
    await tester.ensureVisible(find.text('Create · 1 credit'));
    await tester.pump();
    await tester.tap(find.text('Create · 1 credit'));
    await tester.pump();
    await _settle(tester);
    expect(ai.requests.single.lastRound, last);
    await tester.tap(find.text('Keep'));
    await tester.pump();
    await tester.pumpAndSettle();
    expect(db.saved.single['from'], 777);
    expect(db.saved.single['index'], 1);
  });

  testWidgets('voice notes can be left out; no credits disables Create', (tester) async {
    final ai = _Ai(credits: 1);
    final a = Uint8List.fromList([1]), b = Uint8List.fromList([2]);
    await _open(tester, EnhanceScreen(source: _session(notes: [a, b]), index: 1, service: ai, database: _Db()));
    await tester.pump();
    expect(find.textContaining('Note 2'), findsOneWidget);
    await tester.ensureVisible(find.byType(Checkbox).first);
    await tester.tap(find.byType(Checkbox).first); // not note 1
    await tester.pump();
    await tester.ensureVisible(find.text('Create · 1 credit'));
    await tester.pump();
    await tester.tap(find.text('Create · 1 credit'));
    await tester.pump();
    await _settle(tester);
    expect(ai.requests.single.voiceNotes, [b]);
    expect(ai.requests.single.follow, FollowDrawing.closely);
    expect(ai.requests.single.style, RenderStyle.handDrawn);

    // out of credits: no more changes
    final change = tester.widget<OutlinedButton>(find.ancestor(of: find.text('Change'), matching: find.byType(OutlinedButton)));
    expect(change.onPressed, isNull);
    await tester.tap(find.text('Start over'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('No credits left'));
    expect(find.text('No credits left'), findsOneWidget);
  });

  testWidgets('discarding asks first and keeps nothing', (tester) async {
    final db = _Db();
    await _open(tester, EnhanceScreen(source: _session(), index: 1, service: _Ai(), database: db));
    await tester.pump();
    expect(find.text('Record one'), findsOneWidget); // no voice note yet
    await tester.ensureVisible(find.text('Create · 1 credit'));
    await tester.pump();
    await tester.tap(find.text('Create · 1 credit'));
    await tester.pump();
    await _settle(tester);
    await tester.tap(find.text('Discard'));
    await tester.pumpAndSettle();
    expect(find.text('Discard?'), findsOneWidget);
    await tester.tap(find.text('Discard').last);
    await tester.pumpAndSettle();
    expect(find.byType(EnhanceScreen), findsNothing);
    expect(db.saved, isEmpty);
  });

  testWidgets('offered after saving: Skip and Skip all', (tester) async {
    tester.view.physicalSize = const Size(1080, 2280);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);
    final outcomes = <EnhanceOutcome?>[];
    await tester.pumpWidget(MaterialApp(
      home: Builder(
        builder: (context) => TextButton(
          onPressed: () async {
            for (final more in [true, false]) {
              outcomes.add(await Navigator.of(context).push<EnhanceOutcome>(MaterialPageRoute(
                builder: (_) => EnhanceScreen(
                    source: _session(), index: 1, service: _Ai(), database: _Db(), offered: true, moreToCome: more),
              )));
            }
          },
          child: const Text('go'),
        ),
      ),
    ));
    await tester.tap(find.text('go'));
    await tester.pumpAndSettle();
    expect(find.text('Skip all'), findsOneWidget);
    await tester.ensureVisible(find.text('Skip all'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Skip all'));
    await tester.pumpAndSettle();
    expect(find.text('Skip'), findsOneWidget);
    expect(find.text('Skip all'), findsNothing); // the last one
    await tester.ensureVisible(find.text('Skip'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Skip'));
    await tester.pumpAndSettle();
    expect(outcomes.map((o) => (o?.savedAs, o?.skipAll)), [(null, true), (null, false)]);
  });

  testWidgets('Transformation After brings its Before and the image made from it, with context', (tester) async {
    final ai = _Ai();
    final db = _Db()..aiImage = _png(40, 40);
    final before = _png(50, 70), after = _png(60, 80);
    final session = SavedSession(
      meditationId: 4,
      meditationTitle: 'Transformation - Long',
      sessionTime: 77,
      drawings: [before, after],
      drawingLabels: ['Before', 'After'],
    );
    await _open(tester, EnhanceScreen(source: session, index: 1, service: ai, database: db));
    await tester.pump();
    await tester.pump();
    expect(find.text('Also sent, for continuity'), findsOneWidget);
    expect(db.askedAiFor, [(77, 1)]); // Before is drawing 1
    await tester.ensureVisible(find.text('Create · 1 credit'));
    await tester.pump();
    await tester.tap(find.text('Create · 1 credit'));
    await tester.pump();
    await _settle(tester);
    final r = ai.requests.single;
    expect((r.meditationId, r.label), (4, 'After'));
    expect(r.previousDrawing, before);
    expect(r.previousAiImage, db.aiImage);
  });

  testWidgets('Before, and Body Scan drawings, bring nothing earlier', (tester) async {
    final ai = _Ai();
    final session = SavedSession(
      meditationId: 2,
      meditationTitle: 'Body Scan - Short',
      sessionTime: 78,
      drawings: [_png(50, 70), _png(60, 80)],
      drawingLabels: ['Feet', 'Base'],
    );
    await _open(tester, EnhanceScreen(source: session, index: 1, service: ai, database: _Db()));
    await tester.pump();
    await tester.pump();
    expect(find.text('Also sent, for continuity'), findsNothing);
    await tester.ensureVisible(find.text('Create · 1 credit'));
    await tester.pump();
    await tester.tap(find.text('Create · 1 credit'));
    await tester.pump();
    await _settle(tester);
    expect((ai.requests.single.meditationId, ai.requests.single.label), (2, 'Base'));
    expect(ai.requests.single.previousDrawing, isNull);
  });

  testWidgets('signed out: Create asks to sign in; an email account verifies first', (tester) async {
    final ai = _Ai(signedIn: false);
    await _open(tester, EnhanceScreen(source: _session(), index: 1, service: ai, database: _Db()));
    await tester.pump();
    expect(find.byKey(const Key('credits')), findsOneWidget);
    await tester.ensureVisible(find.text('Create · 1 credit'));
    await tester.pump();
    await tester.tap(find.text('Create · 1 credit'));
    await tester.pumpAndSettle();
    expect(find.text('Sign in to use AI'), findsOneWidget);
    expect(find.text('Continue with Google'), findsOneWidget);
    await tester.tap(find.text('Continue with email'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Create an account'));
    await tester.pumpAndSettle();
    final fields = find.descendant(of: find.byType(SignInSheet), matching: find.byType(TextField));
    await tester.enterText(fields.at(0), 'new@example.com');
    await tester.enterText(fields.at(1), 'longenough1');
    await tester.pump();
    await tester.tap(find.widgetWithText(FilledButton, 'Create account'));
    await tester.pumpAndSettle();
    expect(find.text('Check your email'), findsOneWidget);
    expect(ai.requests, isEmpty); // nothing made before verifying
    await tester.tap(find.text('I\'ve verified'));
    await tester.pumpAndSettle();
    await _settle(tester);
    expect(ai.requests, hasLength(1)); // then the image is made
    expect(find.text('Keep'), findsOneWidget);
  });

  testWidgets('an unlimited account shows no credit cost', (tester) async {
    final ai = _Ai()..unlimited = true;
    await _open(tester, EnhanceScreen(source: _session(), index: 1, service: ai, database: _Db()));
    await tester.pump();
    expect(find.text('∞'), findsOneWidget);
    expect(find.text('Create'), findsOneWidget);
  });

  testWidgets('not offered: no Skip', (tester) async {
    await _open(tester, EnhanceScreen(source: _session(), index: 1, service: _Ai(), database: _Db()));
    await tester.pump();
    expect(find.text('Skip'), findsNothing);
  });

  test('AI images count as drawings, not meditations', () {
    const s = SavedSession(meditationId: SavedSession.aiImageId, meditationTitle: 'Feet', sessionTime: 1, sourceSessionTime: 5);
    expect(s.isAiImage, isTrue);
    expect(s.isDrawingEntry, isTrue);
    expect(s.isFreeDrawing, isFalse);
    expect(s.displayTitle, 'Feet');
    final back = SavedSession.fromMap({...s.toMap(), 'id': 1});
    expect(back.sourceSessionTime, 5);
  });

  testWidgets('while an image is made, the progress bar fills by itself', (tester) async {
    final ai = FakeAiEnhanceService(delay: const Duration(seconds: 30));
    await _open(tester, EnhanceScreen(source: _session(), index: 1, service: ai, database: _Db()));
    await tester.pump();
    await tester.ensureVisible(find.text('Create · 1 credit'));
    await tester.pump();
    await tester.tap(find.text('Create · 1 credit'));
    await tester.pump();
    double value() => tester.widget<LinearProgressIndicator>(find.byType(LinearProgressIndicator)).value!;
    final first = value();
    // no rebuild from outside: just frames going by
    await tester.pump(const Duration(seconds: 3));
    await tester.pump(const Duration(seconds: 3));
    expect(value(), greaterThan(first + 0.05));
    await tester.pump(const Duration(seconds: 30));
  });
}
