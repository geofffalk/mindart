// The Explore meditations: each config loads, has the app's steps (a
// locating step, at least one drawing, a review), words on every step and
// no audio yet; the Explore tile lists all six.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mindart_flutter/screens/home_screen.dart';
import 'package:mindart_flutter/widgets/meditation_icons.dart';
import 'package:mindart_flutter/models/meditation.dart';
import 'package:mindart_flutter/models/meditation_segment.dart';
import 'package:mindart_flutter/services/meditation_service.dart';

void main() {
  final explore = MeditationService().availableMeditations.where((m) => m.id >= 9 && m.id <= 27).toList();

  test('nineteen Explore meditations, each with its own config', () {
    expect(explore.map((m) => m.title), [
      'Felt Sense', 'Clearing a Space', 'Calm Place', 'Body Map', 'Breath', 'Inner Helper',
      'Inner Listening', 'Turning Toward', 'Colour Breathing', 'Tension and Release', 'Balloon', 'Inner Weather',
      'Roots', 'Moons', 'The Bridge', 'Tree of Life', 'Feelings Mandala', 'Scribble', 'Mask',
    ]);
    expect(explore.map((m) => m.id).toSet(), hasLength(19));
  });

  test('Tension and Release: each area tensed (tight red), then released (melting to blue)', () {
    final info = explore.firstWhere((m) => m.title == 'Tension and Release');
    final m = Meditation.fromJson(jsonDecode(File(info.assetPath).readAsStringSync()) as Map<String, dynamic>);
    expect(m.look.figure, 'regions');
    final steps = m.segments.where((s) => s.look.mist != null).toList();
    expect(steps, hasLength(12));
    for (var i = 0; i < steps.length; i += 2) {
      expect(steps[i].look.area, isNotNull);
      expect(steps[i + 1].look.area, steps[i].look.area);
      expect(steps[i].look.mist!.to, isNull, reason: 'tensed: stays red');
      expect(steps[i + 1].look.mist!.to, isNotNull, reason: 'released: changes colour');
    }
    // the arms and the shoulders each on their own, not the whole chest area
    expect(steps.map((s) => s.look.area).toSet(), {'feet', 'base', 'solarplexus', 'arms', 'shoulders', 'head'});
    // released: red at first, blue 4 s in, and thinner after
    final release = steps[1].look.mist!;
    expect(release.at(0).$1, release.from.first);
    expect(release.at(5).$1, release.to!.first);
    expect(release.at(20).$3, lessThan(release.at(0).$3));
  });

  test('Balloon: the worry is drawn, held in the bubble, then let go', () {
    final info = explore.firstWhere((m) => m.title == 'Balloon');
    final m = Meditation.fromJson(jsonDecode(File(info.assetPath).readAsStringSync()) as Map<String, dynamic>);
    final s = m.segments;
    final firstBubble = s.indexWhere((x) => x.look.bubble != null);
    expect(s[firstBubble - 1].segmentType, SegmentType.recording);
    expect(s.where((x) => x.look.bubble != null).map((x) => x.look.bubble), ['hold', 'hold', 'away']);
  });

  test('Colour Breathing: guide in the middle, then the corner; choose, then breathe in', () {
    final info = explore.firstWhere((m) => m.title == 'Colour Breathing');
    final m = Meditation.fromJson(jsonDecode(File(info.assetPath).readAsStringSync()) as Map<String, dynamic>);
    final s = m.segments;
    expect(s.first.look.guide, 'centre');
    final firstCorner = s.indexWhere((x) => x.look.guide == 'corner');
    expect(s.take(firstCorner).every((x) => x.look.guide == 'centre'), isTrue);
    final locate = s.indexWhere((x) => x.segmentType == SegmentType.locating);
    final choose = s.indexWhere((x) => x.look.choose == 'colour');
    final flows = [for (var i = 0; i < s.length; i++) if (s[i].look.breath != null) i];
    expect(locate, lessThan(choose));
    expect(s[choose].look.guide, 'centre');
    expect(flows, isNotEmpty);
    expect(flows.first, greaterThan(choose));
    expect(flows.every((i) => s[i].look.guide == 'corner'), isTrue);
    // in at the nostrils, the lungs fill, then through the whole body
    final b = s[flows.first].look.breath!;
    expect((b.enter, b.lungs, b.then, b.inColour, b.outColour), ('nostrils', true, 'body', 'chosen', 'place'));
    final drawings = [for (var i = 0; i < s.length; i++) if (s[i].segmentType == SegmentType.recording) i];
    expect(drawings.first, lessThan(choose), reason: 'Before is drawn before the breathing');
    expect(drawings.last, greaterThan(flows.last), reason: 'After, once it has changed');
  });

  for (final info in explore) {
    test('${info.title}: loads, with the usual steps and words throughout', () {
      final m = Meditation.fromJson(jsonDecode(File(info.assetPath).readAsStringSync()) as Map<String, dynamic>);
      final types = m.segments.map((s) => s.segmentType).toList();
      expect(types, isNot(contains(SegmentType.reading)), reason: "every step name is one the player knows");
      expect(types.first, SegmentType.breathing);
      // (those whose body isn't for choosing a place in have no locating
      // step: Tension and Release, Roots, Backpack, Tree of Life, Scribble)
      // (Scribble and Mask never use the body: the horizon only, review #25)
      final areas = m.look.figure == 'regions' || m.look.figure == 'horizon';
      if (!areas) expect(types, contains(SegmentType.locating));
      expect(types.last, SegmentType.reviewing);
      final drawings = m.segments.where((s) => s.segmentType == SegmentType.recording).toList();
      expect(drawings, isNotEmpty);
      expect(drawings.map((s) => s.drawingIndex), [for (var i = 1; i <= drawings.length; i++) i]);
      expect(drawings.every((s) => s.drawingName.isNotEmpty), isTrue);
      expect(m.segments.every((s) => s.description.trim().isNotEmpty && s.duration > 0), isTrue);
      // every step spoken (generated: tool/gen_tts_audio.py)
      expect(m.segments.every((s) => s.audioLocation.startsWith('innerlands/')), isTrue);
      // the locating step comes before the first drawing that sits on the body
      if (!areas) expect(types.indexOf(SegmentType.locating), lessThan(m.segments.lastIndexWhere((s) => s.segmentType == SegmentType.recording)));
    });
  }

  test('Body Map places five feelings, none with a colour of its own; the whole map names them', () {
    final info = explore.firstWhere((m) => m.title == 'Body Map');
    final m = Meditation.fromJson(jsonDecode(File(info.assetPath).readAsStringSync()) as Map<String, dynamic>);
    final feelings = m.segments.where((s) => s.placesFeeling).toList();
    expect(feelings.map((s) => s.feelingName), ['Calm', 'Discomfort', 'Excitement', 'Sadness', 'Tension']);
    // (user: no colour stands for a feeling; the app gives all one neutral colour)
    expect(feelings.map((s) => s.feelingColour), everyElement(isNull));
    final raw = File(info.assetPath).readAsStringSync();
    expect(RegExp(r'"colour"').hasMatch(raw), isFalse, reason: 'no per-feeling colours in the JSON');
    final map = m.segments.where((s) => s.look.namesMarks).toList();
    expect(map, hasLength(1));
    expect(map.single.description, startsWith('Look at the map of your feelings'));
    expect(m.segments.indexOf(map.single), greaterThan(m.segments.indexOf(feelings.last)));
    // the others (but the Feelings Mandala) keep one ordinary locating step
    for (final other in explore.where((i) => i != info && i.title != 'Feelings Mandala')) {
      final o = Meditation.fromJson(jsonDecode(File(other.assetPath).readAsStringSync()) as Map<String, dynamic>);
      expect(o.segments.where((s) => s.placesFeeling), isEmpty);
    }
  });

  test('Feelings Mandala places six feelings on a circle (no body)', () {
    final info = explore.firstWhere((m) => m.title == 'Feelings Mandala');
    final m = Meditation.fromJson(jsonDecode(File(info.assetPath).readAsStringSync()) as Map<String, dynamic>);
    expect(m.look.figure, 'mandala');
    expect(m.segments.where((s) => s.placesFeeling).map((s) => s.feelingName),
        ['Calm', 'Joy', 'Worry', 'Sadness', 'Anger', 'Tiredness']);
  });

  test('Scribble: drawn with eyes closed, then carried on', () {
    final info = explore.firstWhere((m) => m.title == 'Scribble');
    final m = Meditation.fromJson(jsonDecode(File(info.assetPath).readAsStringSync()) as Map<String, dynamic>);
    final drawings = m.segments.where((s) => s.segmentType == SegmentType.recording).toList();
    expect(drawings.first.paintEyesClosed, isTrue);
    expect(drawings.last.paintStartFrom, 1);
  });

  test('Roots and Tree of Life grow roots; Moons drift out to a wider orbit', () {
    Meditation load(String t) => Meditation.fromJson(
        jsonDecode(File(explore.firstWhere((m) => m.title == '$t').assetPath).readAsStringSync())
            as Map<String, dynamic>);
    for (final t in ['Roots', 'Tree of Life']) {
      final steps = load(t).segments.where((s) => s.look.roots != null).toList();
      expect(steps.first.look.roots!.growSeconds, isNotNull, reason: '$t: they grow first');
      expect(steps.skip(1).every((s) => s.look.roots!.growSeconds == null), isTrue, reason: '$t: then stay');
    }
    // Moons: three circle close round the body, then each drifts out to a
    // wider, higher orbit, smaller and starlike
    final steps = [for (final s in load('Moons').segments) if (s.look.orbs.isNotEmpty) s.look.orbs];
    expect(steps.first, hasLength(3));
    expect(steps.first.every((o) => o.orbit != null), isTrue);
    final close = steps.first.first, far = steps.last.first;
    expect(far.orbit!.radius.$1, greaterThan(close.orbit!.radius.$1));
    expect(far.orbit!.height.$1, greaterThan(close.orbit!.height.$1));
    expect(far.size.$1, lessThan(close.size.$2));
    final drifting = steps.firstWhere((s) => s.any((o) => o.toColours != null)).firstWhere((o) => o.toColours != null);
    final (x0, y0, _) = drifting.positionAt(0, 0);
    final (x1, y1, _) = drifting.positionAt(30, 0);
    expect(x1 * x1 + y1 * y1, greaterThan(x0 * x0 + y0 * y0), reason: 'it drifts outward');
  });

  test('Envision: five practices on a horizon of light (no body), each with a way towards it', () {
    final envision = MeditationService().availableMeditations.where((m) => m.id >= 28 && m.id <= 32).toList();
    expect(envision.map((m) => m.title),
        ['Wish and the Way', 'Best Possible Self', 'Rehearsal', 'Letter from Further On', 'Intention Seed']);
    for (final info in envision) {
      final m = Meditation.fromJson(jsonDecode(File(info.assetPath).readAsStringSync()) as Map<String, dynamic>);
      final types = m.segments.map((s) => s.segmentType).toList();
      expect(m.look.figure, 'horizon', reason: info.title);
      expect(types, isNot(contains(SegmentType.locating)), reason: '${info.title}: no body to locate in');
      expect(m.segments.any((s) => s.look.lights.isNotEmpty), isTrue, reason: '${info.title}: its scene');
      expect(types, contains(SegmentType.recording), reason: info.title);
      expect(types.last, SegmentType.reviewing, reason: info.title);
      // never promises that thinking makes it happen
      for (final s in m.segments) {
        expect(s.description.toLowerCase(), isNot(matches(RegExp(r'manifest|attract|universe|abundance'))),
            reason: s.description);
      }
    }
    // Wish and the Way pairs the wish with its obstacle and an if-then plan
    final woop = Meditation.fromJson(
        jsonDecode(File(envision.first.assetPath).readAsStringSync()) as Map<String, dynamic>);
    final words = woop.segments.map((s) => s.description).join(' ');
    expect(words, contains('holds me back'));
    expect(words, contains('When this happens, I will do that.'));
  });

  testWidgets("Inner Lands' Meditate lists every meditation with a line about it, with no headings", (tester) async {
    tester.view.physicalSize = const Size(1080, 2220);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const MaterialApp(home: HomeScreen(showExplore: true, inlineList: true)));
    await tester.pump(const Duration(milliseconds: 500));
    final index = MeditationService.loaded!;
    // (the glasses' section has its own test: glasses_test.dart)
    final rows = [for (final g in index.groups) if (g.shownIn('innerlands') && !g.needsGlasses) ...g.options];
    expect(rows.take(3).map((o) => o.$2.id), [33, 34, 35], reason: 'its own three first');
    expect(find.byType(GridView), findsNothing);
    for (final (_, info) in rows) {
      await tester.scrollUntilVisible(find.text(info.title), 120, scrollable: find.byType(Scrollable).first);
      expect(find.text(info.title), findsOneWidget);
      expect(info.description, isNotEmpty);
      expect(find.text(info.description), findsOneWidget);
      // its own icon (the Breathe tab's cards show them), chosen for it
      expect(meditationIcons.containsKey(info.icon), isTrue, reason: '${info.title}: icon ${info.icon}');
    }
    expect({for (final (_, i) in rows) i.icon}, hasLength(rows.length), reason: 'one icon each');
    for (final heading in ['Body Scan', 'Transformation', 'Quick Scan', 'Situational Processing', 'Explore', 'Envision']) {
      expect(find.text(heading), findsNothing);
    }
  });
}
