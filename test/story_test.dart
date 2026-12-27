// Story videos (Inner Lands' sharing): every meditation's own link lines in
// its config, the automatic plan (cards, drawings with their AI versions
// after them, the meditation's words), pacing, music and the frame painter.
import 'dart:convert';
import 'dart:math' as math;
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mindart_flutter/config/flavor.dart';
import 'package:mindart_flutter/models/meditation.dart';
import 'package:mindart_flutter/models/saved_session.dart';
import 'package:mindart_flutter/models/visual_theme.dart';
import 'package:mindart_flutter/screens/gallery_screen.dart';
import 'package:mindart_flutter/screens/story_editor_screen.dart';
import 'package:mindart_flutter/services/meditation_service.dart';
import 'package:mindart_flutter/story/story_music.dart';
import 'package:mindart_flutter/story/story_painter.dart';
import 'package:mindart_flutter/story/story_plan.dart';
import 'package:mindart_flutter/story/story_replay.dart';
import 'package:mindart_flutter/models/brush_settings.dart';
import 'package:mindart_flutter/services/replay_store.dart';
import 'package:mindart_flutter/widgets/paint_canvas.dart';

Meditation _load(int id) => Meditation.fromJson(
    jsonDecode(File('assets/meditations/meditation_$id.json').readAsStringSync()) as Map<String, dynamic>);

/// A small opaque PNG of one colour.
Future<Uint8List> _png(Color colour, {int w = 40, int h = 30}) async {
  final recorder = ui.PictureRecorder();
  Canvas(recorder).drawRect(Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble()), Paint()..color = colour);
  final image = await recorder.endRecording().toImage(w, h);
  return (await image.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List();
}

void main() {
  test('every meditation has story lines from its own words, for each of its drawings', () {
    for (final info in MeditationService().availableMeditations) {
      final m = _load(info.id);
      expect(m.story.intro, isNotEmpty, reason: '${m.title}: opening line');
      expect(m.story.outro, isNotEmpty, reason: '${m.title}: closing line');
      final drawings = {for (final s in m.segments) if (s.drawingIndex > 0) s.drawingIndex};
      for (final d in drawings) {
        expect(m.story.forDrawing(d), isNotEmpty, reason: '${m.title}: drawing $d');
      }
    }
  });

  test('Transformation: lines taken from the meditation itself', () {
    final m = _load(4);
    final words = m.segments.map((s) => s.description).join(' ');
    for (final line in [...m.story.intro, ...m.story.forDrawing(1), ...m.story.forDrawing(2)]) {
      expect(words.contains(line.replaceAll('...', '').trim()), isTrue, reason: line);
    }
  });

  group('the automatic plan', () {
    final png = Uint8List.fromList([1, 2, 3]);
    final ai = Uint8List.fromList([4, 5, 6]);
    final session = SavedSession(
      meditationId: 4,
      meditationTitle: 'Body Area Transformation',
      sessionTime: 1,
      drawings: [png, png],
      drawingLabels: ['Before', 'After'],
    );
    final version = SavedSession(
      meditationId: SavedSession.aiImageId,
      meditationTitle: 'x',
      sessionTime: 2,
      drawings: [ai],
      sourceSessionTime: 1,
      sourceDrawingIndex: 1,
    );

    test('opening card, each drawing with its AI version straight after, closing card', () {
      final plan = StoryPlan.auto(session: session, versions: [version], lines: _load(4).story);
      expect(plan.clips.map((c) => c.kind), [ClipKind.intro, ClipKind.picture, ClipKind.picture, ClipKind.picture, ClipKind.outro]);
      expect(plan.clips.map((c) => c.name), ['Opening', 'Before', 'Before (Enhanced)', 'After', 'Closing']);
      expect(plan.clips[2].picture, ai);
      expect(plan.clips[1].text, _load(4).story.forDrawing(1).first);
      expect(plan.clips[3].text, _load(4).story.forDrawing(2).first);
      expect(plan.clips[0].text, _load(4).story.intro.first);
      // the opening is short: the first seconds decide whether people watch on
      expect(plan.clips[0].seconds, lessThanOrEqualTo(2.5));
      // music is added in the app it's shared to, by default
      expect(plan.music, StoryMusic.none);
      expect(plan.bell, isFalse);
    });

    test('transitions overlap; a cut doesn\'t', () {
      final plan = StoryPlan.auto(session: session, lines: _load(4).story);
      final sum = plan.clips.fold<double>(0, (a, c) => a + c.seconds);
      final overlaps = plan.clips.skip(1).fold<double>(0, (a, c) => a + c.transitionSeconds);
      expect(plan.duration, closeTo(sum - overlaps, 1e-9));
      plan.clips[2].transition = ClipTransition.cut;
      expect(plan.clips[2].transitionSeconds, 0);
    });

    test('a left-out step leaves the video', () {
      final plan = StoryPlan.auto(session: session, lines: _load(4).story);
      final before = plan.duration;
      plan.clips[1].included = false;
      expect(plan.shown, hasLength(3));
      expect(plan.duration, lessThan(before));
    });

    test('Lively is quicker than Calm', () {
      final plan = StoryPlan.auto(session: session, lines: _load(4).story);
      plan.applyPace(StoryPace.calm);
      final calm = plan.duration;
      plan.applyPace(StoryPace.lively);
      expect(plan.duration, lessThan(calm * 0.6));
      for (final c in plan.clips.where((c) => !c.isCard)) {
        expect(c.seconds, lessThanOrEqualTo(2));
      }
    });

    test('a free drawing: its title opens it, no meditation lines', () {
      final free = SavedSession(
          meditationId: SavedSession.freeDrawingId, meditationTitle: 'Snails', sessionTime: 3, drawings: [png]);
      final plan = StoryPlan.auto(session: free);
      expect(plan.clips.first.text, 'Snails');
      expect(plan.clips[1].text, '');
    });
  });

  group('music', () {
    test('exactly as long as the video, stereo', () {
      final pcm = makeStoryMusic(const StoryMusicRequest(StoryMusic.drift, 2, null));
      expect(pcm.length, 2 * storySampleRate * 2);
      expect(pcm.any((s) => s.abs() > 500), isTrue);
    });

    test('every track makes sound, and fades out to silence', () {
      for (final m in [StoryMusic.drift, StoryMusic.starlight, StoryMusic.tide]) {
        final pcm = makeStoryMusic(StoryMusicRequest(m, 6, null));
        expect(pcm.any((s) => s.abs() > 500), isTrue, reason: '$m');
        expect(pcm.sublist(pcm.length - 20).every((s) => s.abs() < 50), isTrue, reason: '$m ends quietly');
      }
    });

    test('None is silent; the bell alone rings', () {
      expect(makeStoryMusic(const StoryMusicRequest(StoryMusic.none, 3, null)).every((s) => s == 0), isTrue);
      final bell = makeStoryMusic(const StoryMusicRequest(StoryMusic.none, 4, 1));
      expect(bell.sublist(0, storySampleRate * 2).every((s) => s == 0), isTrue, reason: 'nothing before it');
      expect(bell.sublist(storySampleRate * 2, storySampleRate * 4).any((s) => s.abs() > 500), isTrue);
    });

    test('a WAV header for the preview', () {
      final wav = storyWav(Int16List(8));
      expect(String.fromCharCodes(wav.sublist(0, 4)), 'RIFF');
      expect(wav.length, 44 + 16);
    });
  });

  testWidgets('frames: every transition paints the picture in, at every shape', (tester) async {
    await tester.runAsync(() async {
      final red = await _png(const Color(0xFFFF0000));
      final session = SavedSession(
        meditationId: 4,
        meditationTitle: 'Body Area Transformation',
        sessionTime: 1,
        drawings: [red, red],
        drawingLabels: ['Before', 'After'],
      );
      final plan = StoryPlan.auto(session: session, lines: _load(4).story);
      final assets = await StoryAssets.load(plan);
      for (final format in StoryFormat.values) {
        plan.format = format;
        for (final tr in ClipTransition.values) {
          plan.clips[2].transition = tr;
          final (starts, _) = plan.timeline;
          final (w, h) = (90, (90 / format.aspect).round());
          // mid-transition and settled: no exceptions
          await renderStoryFrame(plan, assets, starts[2] + plan.clips[2].transitionSeconds / 2, w, h);
          final settled = await renderStoryFrame(plan, assets, settledTime(plan, plan.clips[2]), w, h);
          final px = (await settled.toByteData(format: ui.ImageByteFormat.rawRgba))!;
          // the middle of the picture box is the drawing's red
          final x = w ~/ 2, y = (h * 0.4).round();
          final i = (y * w + x) * 4;
          expect(px.getUint8(i), greaterThan(200), reason: '$format $tr red');
          expect(px.getUint8(i + 1), lessThan(60), reason: '$format $tr');
        }
      }
    });
  });

  testWidgets('Inner Lands Journal: Share offers a story video, a picture post or the files', (tester) async {
    Flavor.debugOverride = AppFlavor.innerlands;
    addTearDown(() => Flavor.debugOverride = null);
    late Uint8List png;
    await tester.runAsync(() async => png = await _png(const Color(0xFF3060FF)));
    final session = SavedSession(
        meditationId: SavedSession.freeDrawingId, meditationTitle: 'Snails', sessionTime: 1, drawings: [png]);
    await tester.pumpWidget(MaterialApp(
      home: SessionDetailScreen(session: session, visualTheme: AppVisualTheme.blueNeon),
    ));
    await tester.pump();
    await tester.tap(find.byIcon(Icons.share));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('share-story')), findsOneWidget);
    expect(find.byKey(const ValueKey('share-picture')), findsOneWidget);
    expect(find.byKey(const ValueKey('share-files')), findsOneWidget);
  });

  testWidgets('the story editor opens with the steps and their words', (tester) async {
    late Uint8List png;
    await tester.runAsync(() async => png = await _png(const Color(0xFF3060FF)));
    final session = SavedSession(
      meditationId: 4,
      meditationTitle: 'Body Area Transformation',
      sessionTime: 1,
      drawings: [png, png],
      drawingLabels: ['Before', 'After'],
    );
    await tester.pumpWidget(MaterialApp(home: StoryEditorScreen(session: session)));
    for (var i = 0; i < 20 && find.byType(CircularProgressIndicator).evaluate().isNotEmpty; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pump();
    }
    expect(find.byKey(const ValueKey('story-share')), findsOneWidget);
    // the first drawing is selected, with its line from the meditation
    final field = tester.widget<TextField>(find.byKey(const ValueKey('story-text')));
    expect(field.controller!.text, _load(4).story.forDrawing(1).first);
    expect(find.text(_load(4).story.forDrawing(1)[1]), findsOneWidget, reason: 'other lines offered');
    // stop the preview playing
    await tester.pumpWidget(const SizedBox());
  });

  group('replay', () {
    DrawnPath line(Offset a, Offset b, Color c) => DrawnPath(
          points: [for (var i = 0; i <= 40; i++) Offset.lerp(a, b, i / 40)!],
          settings: BrushSettings(style: BrushStyle.pen, color: c, size: 12, opacity: 1),
          complete: true,
        );
    CanvasSnapshot snap(List<DrawnPath> paths, {BaseImage? base}) => CanvasSnapshot(
          paths: paths,
          fills: const [],
          history: [for (final _ in paths) 'path'],
          worldSize: const Size(200, 200),
          base: base,
        );

    testWidgets('strokes appear in order, then the AI image, then strokes over it', (tester) async {
      await tester.runAsync(() async {
        final redPng = await _png(const Color(0xFFFF0000), w: 200, h: 200);
        final base = await BaseImage.decode(redPng, const Rect.fromLTWH(0, 0, 200, 200));
        final first = snap([line(const Offset(20, 50), const Offset(180, 50), const Color(0xFF00FF00))]);
        final second = snap([line(const Offset(20, 150), const Offset(180, 150), const Color(0xFF0000FF))], base: base);
        final replay = Replay([first, second]);

        Future<(int, int, int)> at(double progress, Offset p) async {
          final recorder = ui.PictureRecorder();
          replay.paint(Canvas(recorder), const Rect.fromLTWH(0, 0, 200, 200), progress);
          final img = await recorder.endRecording().toImage(200, 200);
          final px = (await img.toByteData(format: ui.ImageByteFormat.rawRgba))!;
          final i = (p.dy.round() * 200 + p.dx.round()) * 4;
          return (px.getUint8(i), px.getUint8(i + 1), px.getUint8(i + 2));
        }

        // the area is the drawing's own extent, so map drawing points into
        // the box the same way the replay does
        final area = replay.area;
        final fit = math.min(200 / area.width, 200 / area.height);
        final origin = Offset(100 - area.width * fit / 2, 100 - area.height * fit / 2);
        Offset map(Offset p) => origin + (p - area.topLeft) * fit;

        // early: the green line partly drawn (its start, not its end), no red
        final early = await at(0.05, map(const Offset(25, 50)));
        expect(early.$2, greaterThan(150), reason: 'green begun');
        expect((await at(0.05, map(const Offset(175, 50)))).$2, lessThan(50), reason: 'not finished yet');
        expect((await at(0.05, map(const Offset(100, 100)))).$1, lessThan(50), reason: 'no AI image yet');
        // the end: the AI image, with the blue line over it
        expect((await at(1, map(const Offset(100, 100)))).$1, greaterThan(200), reason: 'AI image');
        expect((await at(1, map(const Offset(100, 150)))).$3, greaterThan(200), reason: 'blue over it');
      });
    });

    test('saved per drawing, carried on after an enhancement, deleted with the entry', () async {
      final tmp = await Directory.systemTemp.createTemp('replays');
      addTearDown(() => tmp.deleteSync(recursive: true));
      final store = ReplayStore(base: () async => tmp);
      final a = snap([line(Offset.zero, const Offset(10, 10), const Color(0xFF00FF00))]);
      final b = snap([line(Offset.zero, const Offset(10, 10), const Color(0xFF00FF00)), line(Offset.zero, const Offset(20, 0), const Color(0xFF00FF00))]);
      await store.save(7, 1, [a, b]);
      expect((await store.load(7, 1)).map((s) => s.paths.length), [1, 2]);
      // reopened (painted over the AI image): the first round stays, the drawing after it is replaced
      final c = snap([line(Offset.zero, const Offset(5, 5), const Color(0xFF00FF00))]);
      await store.save(7, 1, [c], carriesOn: true);
      expect((await store.load(7, 1)).map((s) => s.paths.length), [1, 1]);
      // not carried on: replaced whole
      await store.save(7, 1, [b]);
      expect((await store.load(7, 1)).map((s) => s.paths.length), [2]);
      await store.save(7, 2, [a]);
      await store.deleteSession(7);
      expect(await store.load(7, 1), isEmpty);
      expect(await store.load(7, 2), isEmpty);
    });

    test('a replayed drawing shows as it\'s made, instead of the still and its versions', () {
      final png = Uint8List.fromList([1]);
      final session = SavedSession(
          meditationId: 4, meditationTitle: 'x', sessionTime: 1, drawings: [png], drawingLabels: ['Before']);
      final version = SavedSession(
          meditationId: SavedSession.aiImageId, meditationTitle: 'x', sessionTime: 2, drawings: [png],
          sourceSessionTime: 1, sourceDrawingIndex: 1);
      final rounds = [snap(const []), snap(const [])];
      final plan = StoryPlan.auto(session: session, versions: [version], replays: {0: rounds});
      // its speed sets its length
      final replay = plan.clips[1];
      replay.replaySpeed = 2;
      expect(replay.seconds, StoryClip.replaySeconds / 2);
      replay.replaySpeed = 0.25;
      expect(replay.seconds, StoryClip.replaySeconds * 4);
      replay.replaySpeed = 1;
      expect(plan.clips.map((c) => (c.kind, c.included)), [
        (ClipKind.intro, true),
        (ClipKind.replay, true),
        (ClipKind.picture, false),
        (ClipKind.picture, false), // its AI version: in the replay
        (ClipKind.outro, true),
      ]);
    });
  });

  test('a story saved to the Journal is an entry of its own, among the Drawings', () {
    final story = SavedSession(
        meditationId: SavedSession.storyId, meditationTitle: 'Explore · Inner Weather', sessionTime: 9, drawings: [Uint8List(1)]);
    expect(story.isStory, isTrue);
    expect(story.isDrawingEntry, isTrue);
    expect(story.isAiImage, isFalse, reason: 'not folded into another entry');
    expect(story.displayTitle, 'Explore · Inner Weather');
  });

  testWidgets("the opening card's title is the meditation's own title (no group name)", (tester) async {
    final (_, title) = (await tester.runAsync(() => StoryEditorScreen.linesFor(
        const SavedSession(meditationId: 20, meditationTitle: 'Explore - Inner Weather', sessionTime: 1))))!;
    expect(title, 'Inner Weather');
    final (_, original) = (await tester.runAsync(() => StoryEditorScreen.linesFor(
        const SavedSession(meditationId: 3, meditationTitle: 'Body Scan - Long', sessionTime: 1))))!;
    expect(original, isNull, reason: 'the originals keep the default');
  });
}
