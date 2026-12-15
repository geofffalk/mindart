// The Explore meditations: each config loads, has the app's steps (a
// locating step, at least one drawing, a review), words on every step and
// no audio yet; the Explore tile lists all six.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mindart_flutter/screens/home_screen.dart';
import 'package:mindart_flutter/models/meditation.dart';
import 'package:mindart_flutter/models/meditation_segment.dart';
import 'package:mindart_flutter/services/meditation_service.dart';

void main() {
  final explore = MeditationService().availableMeditations.where((m) => m.title.startsWith('Explore - ')).toList();

  test('twelve Explore meditations, each with its own config', () {
    expect(explore.map((m) => m.title.substring(10)), [
      'Felt Sense', 'Clearing a Space', 'Safe Place', 'Body Map', 'Breath', 'Inner Helper',
      'Inner Listening', 'Turning Toward', 'Colour Breathing', 'Tension and Release', 'Balloon', 'Inner Weather',
    ]);
    expect(explore.map((m) => m.id).toSet(), hasLength(12));
  });

  test('Tension and Release: each area tensed (tight red), then released (melting to blue)', () {
    final info = explore.firstWhere((m) => m.title == 'Explore - Tension and Release');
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
    final info = explore.firstWhere((m) => m.title == 'Explore - Balloon');
    final m = Meditation.fromJson(jsonDecode(File(info.assetPath).readAsStringSync()) as Map<String, dynamic>);
    final s = m.segments;
    final firstBubble = s.indexWhere((x) => x.look.bubble != null);
    expect(s[firstBubble - 1].segmentType, SegmentType.recording);
    expect(s.where((x) => x.look.bubble != null).map((x) => x.look.bubble), ['hold', 'hold', 'away']);
  });

  test('Colour Breathing: guide in the middle, then the corner; choose, then breathe in', () {
    final info = explore.firstWhere((m) => m.title == 'Explore - Colour Breathing');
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
      // (Tension and Release moves through the body's areas instead)
      final areas = info.title == 'Explore - Tension and Release';
      if (!areas) expect(types, contains(SegmentType.locating));
      expect(types.last, SegmentType.reviewing);
      final drawings = m.segments.where((s) => s.segmentType == SegmentType.recording).toList();
      expect(drawings, isNotEmpty);
      expect(drawings.map((s) => s.drawingIndex), [for (var i = 1; i <= drawings.length; i++) i]);
      expect(drawings.every((s) => s.drawingName.isNotEmpty), isTrue);
      expect(m.segments.every((s) => s.description.trim().isNotEmpty && s.duration > 0), isTrue);
      expect(m.segments.every((s) => s.audioLocation.isEmpty), isTrue, reason: 'no recordings yet');
      // the locating step comes before the first drawing that sits on the body
      if (!areas) expect(types.indexOf(SegmentType.locating), lessThan(m.segments.lastIndexWhere((s) => s.segmentType == SegmentType.recording)));
    });
  }

  test('Body Map places five feelings, each in its own colour', () {
    final info = explore.firstWhere((m) => m.title == 'Explore - Body Map');
    final m = Meditation.fromJson(jsonDecode(File(info.assetPath).readAsStringSync()) as Map<String, dynamic>);
    final feelings = m.segments.where((s) => s.placesFeeling).toList();
    expect(feelings.map((s) => s.feelingName), ['Calm', 'Discomfort', 'Excitement', 'Sadness', 'Tension']);
    expect(feelings.map((s) => s.feelingColour).toSet(), hasLength(5));
    expect(feelings.first.feelingColour, 0xFF6FB7FF);
    // the other Explore meditations keep one ordinary locating step
    for (final other in explore.where((i) => i != info)) {
      final o = Meditation.fromJson(jsonDecode(File(other.assetPath).readAsStringSync()) as Map<String, dynamic>);
      expect(o.segments.where((s) => s.placesFeeling), isEmpty);
    }
  });

  testWidgets("Inner Lands' Meditate lists every meditation under its group", (tester) async {
    tester.view.physicalSize = const Size(1080, 2220);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const MaterialApp(home: HomeScreen(showExplore: true, inlineList: true)));
    await tester.pump(const Duration(milliseconds: 500));
    for (final heading in ['Body Scan', 'Transformation', 'Quick Scan', 'Situational Processing', 'Explore']) {
      await tester.scrollUntilVisible(find.text(heading), 300, scrollable: find.byType(Scrollable).first);
      expect(find.text(heading), findsOneWidget);
    }
    for (final label in ['Situations', 'Emotions', 'Discomfort', 'Felt Sense', 'Turning Toward']) {
      await tester.scrollUntilVisible(find.text(label), 300, scrollable: find.byType(Scrollable).first);
      expect(find.text(label), findsOneWidget);
    }
  });
}
