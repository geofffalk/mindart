// Inner Lands' own three meditations (33 Quick Body Scan, 34 Full Body Scan,
// 35 Transform Feelings; user, 27 Dec 2026): written fresh for Inner Lands,
// free, first in its list. Checks their shape and that none of the wording
// the user ruled out ever appears in what they show or say.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mindart_flutter/models/look.dart';
import 'package:mindart_flutter/models/meditation.dart';
import 'package:mindart_flutter/models/meditation_segment.dart';
import 'package:mindart_flutter/services/meditation_service.dart';

Map<String, dynamic> _json(int id) =>
    jsonDecode(File(MeditationService.loaded!.byId(id)!.assetPath).readAsStringSync()) as Map<String, dynamic>;
Meditation _load(int id) => Meditation.fromJson(_json(id));

/// Everything a person can see or hear of meditation [id]: its title and
/// line on the menu, every step's words in each look, drawing names, and
/// its story lines.
List<String> _shown(int id) {
  final info = MeditationService.loaded!.byId(id)!;
  final j = _json(id);
  final story = j['story'] as Map<String, dynamic>;
  return [
    info.title,
    info.name,
    info.description,
    for (final s in j['segments'] as List)
      for (final k in ['description', 'paperDescription', 'waterDescription', 'innerLandsDescription', 'drawingName'])
        if ((s as Map)[k] case final String t when t.isNotEmpty) t,
    ...(story['intro'] as List).cast<String>(),
    ...(story['outro'] as List).cast<String>(),
    for (final lines in (story['drawings'] as Map).values) ...(lines as List).cast<String>(),
  ];
}

/// Ruled out by the user for these three (no ratings or numbering, no
/// writing on drawings, no organ lists, nothing spiritual or chakra-named,
/// no claims, none of the old meditations' tell-tale phrases).
final _banned = <RegExp>[
  RegExp(r'\d'), // no numbers, no ratings
  RegExp(r'\bone to ten\b'),
  RegExp(r'\bout of ten\b'),
  RegExp(r'\bwrit(e|es|ing|ten)\b'),
  RegExp(r'\bprint'),
  RegExp(r'\bnumber'),
  RegExp(r'\bone (or two )?words?\b'),
  RegExp(r'\b(organs?|heart|lungs?|liver|kidneys?|stomach|intestines?|bladder|spleen|pancreas|brain|oesophagus|esophagus|diaphragm|vertebrae?|genitals?|rectal)\b'),
  RegExp(r'intellectual'),
  RegExp(r'\b(sacral|solar plexus|crown|chakras?)\b'),
  RegExp(r'above your head'),
  RegExp(r'greater than yourself'),
  RegExp(r'\b(divine|higher power|spirit|spiritual)\b'),
  RegExp(r'\b(blocked|conflicted)\b'),
  RegExp(r'rewire'),
  RegExp(r'six hours'),
  RegExp(r'\b(heal|heals|healing|cure|therapy|therapeutic)\b'),
  RegExp(r'\b(ancient|old or)\b'),
  RegExp(r"as i (outline|draw)|i'm outlining|outlining"),
  RegExp(r'paintbrush button'),
  RegExp(r'blank (inner )?screen|neutral (place|space)'),
];

void main() {
  final index = MeditationService.loaded!;

  test('33-35 are listed first in Inner Lands, free, and nowhere in Mind Art', () {
    final il = [for (final g in index.groups) if (g.shownIn('innerlands')) for (final (_, m) in g.options) m.id];
    expect(il.take(3), [33, 34, 35]);
    final ma = [for (final g in index.groups) if (g.shownIn('mindart')) for (final (_, m) in g.options) m.id];
    for (final id in [33, 34, 35]) {
      expect(index.isPlus(id), isFalse, reason: '$id is free');
      expect(ma, isNot(contains(id)));
    }
    expect([for (final id in [33, 34, 35]) index.byId(id)!.title], ['Quick Body Scan', 'Full Body Scan', 'Transform Feelings']);
  });

  test("none of the ruled-out wording appears in 33-35's words, names or story lines", () {
    for (final id in [33, 34, 35]) {
      for (final text in _shown(id)) {
        for (final ban in _banned) {
          expect(ban.hasMatch(text.toLowerCase()), isFalse, reason: '$id: "$text" matches ${ban.pattern}');
        }
      }
    }
  });

  test('Quick Body Scan: the mist travels the whole way, step by step, each step on from the last', () {
    final m = _load(33);
    expect(m.look.figure, 'regions');
    expect(m.audioEndsWithBell, isFalse, reason: "the app's own bell ends it");
    final travel = m.segments.where((s) => s.look.riseSeconds != null).toList();
    expect(travel.length, greaterThanOrEqualTo(8));
    expect(travel.first.look.riseFrom, 0);
    expect(travel.last.look.riseTo, 1);
    for (var i = 1; i < travel.length; i++) {
      expect(travel[i].look.riseFrom, travel[i - 1].look.riseTo, reason: 'step ${i + 1} carries on where the last ended');
      expect(m.segments.indexOf(travel[i]), m.segments.indexOf(travel[i - 1]) + 1, reason: 'no gap in the journey');
    }
    for (final s in travel) {
      expect(s.look.riseSeconds!, lessThanOrEqualTo(s.duration.toDouble()), reason: s.description);
      expect(s.look.riseAt(0), s.look.riseFrom);
      expect(s.look.riseAt(s.duration.toDouble()), s.look.riseTo);
    }
    expect(m.segments.any((s) => s.segmentType == SegmentType.recording), isFalse, reason: 'no drawing');
    final minutes = m.segments.fold<int>(0, (a, s) => a + s.duration) / 60;
    expect(minutes, inInclusiveRange(5.5, 6.5));
  });

  test('Full Body Scan: six plain areas in order, each noticed, drawn at its own pace, let go; then the review', () {
    final m = _load(34);
    expect(m.look.figure, 'regions');
    expect(m.look.horizonAt, 'feetlegs', reason: 'the horizon opens at the feet');
    const order = ['feetlegs', 'hips', 'tummy', 'chestarms', 'neckjaw', 'facehead'];
    final areas = <String>[];
    for (final s in m.segments) {
      final a = s.look.area;
      if (a != null && (areas.isEmpty || areas.last != a)) areas.add(a);
    }
    expect(areas, order);
    for (final a in order) {
      expect(BodyAreas.of(a)?.centre, isNotNull, reason: a);
    }
    final drawings = m.segments.where((s) => s.segmentType == SegmentType.recording).toList();
    expect(drawings.map((s) => s.drawingName),
        ['Feet and legs', 'Hips and lower belly', 'Tummy', 'Chest, shoulders and arms', 'Neck, throat and jaw', 'Face and head']);
    for (final (k, d) in drawings.indexed) {
      final i = m.segments.indexOf(d);
      expect(d.drawingIndex, k + 1);
      expect(d.look.area, order[k]);
      // the drawing lets go into the stars with one breath, in its own area
      final next = m.segments[i + 1];
      expect(next.segmentType, SegmentType.fading);
      expect(next.drawingIndex, d.drawingIndex);
      expect(next.look.area, order[k]);
      expect(next.duration, inInclusiveRange(9, 14));
      // the spoken invitation to draw comes just before
      expect(m.segments[i - 1].description.toLowerCase(), contains('draw'));
    }
    final last = m.segments.sublist(m.segments.length - 2);
    expect(last.map((s) => s.segmentType), [SegmentType.reviewing, SegmentType.reviewing]);
    expect(last.first.description, contains('Swipe'));
    expect(last.last.description, contains('Transform Feelings'));
  });

  test('Transform Feelings: locate the feeling, its questions, Before, willingness, kindness, watching, After, compare', () {
    final m = _load(35);
    expect(m.look.figure, 'choose');
    final types = m.segments.map((s) => s.segmentType).toList();
    expect(types.where((t) => t == SegmentType.locating), hasLength(1));
    final drawings = m.segments.where((s) => s.segmentType == SegmentType.recording).toList();
    expect(drawings.map((s) => s.drawingName), ['Before', 'After']);
    expect(types.indexOf(SegmentType.locating), lessThan(m.segments.indexOf(drawings.first)));
    expect(types.last, SegmentType.reviewing);
    final words = m.segments.map((s) => s.description).join(' ');
    for (final w in ['open to it changing', 'kindness', 'good sense', 'watch', 'Both are fine']) {
      expect(words, contains(w));
    }
    // each question is its own unhurried step, waiting for Continue
    final questions = m.segments.where((s) => s.description.endsWith('?') && s.segmentType == SegmentType.focusing);
    expect(questions.length, greaterThanOrEqualTo(8));
    expect(questions.where((s) => s.duration >= 25).every((s) => s.waitsForTap), isTrue);
  });

  test("33-35 on Paper never speak of light, mist, stars or glass (a wash of colour on paper)", () {
    for (final id in [33, 34, 35]) {
      for (final s in (_json(id)['segments'] as List).cast<Map<String, dynamic>>()) {
        final paper = (s['paperDescription'] ?? s['description']) as String;
        expect(RegExp(r'\b(the light|a soft light|mist|stars?|glass)\b', caseSensitive: false).hasMatch(paper), isFalse,
            reason: '$id: "$paper"');
        if (s['paperDescription'] != null) expect(s['paperAudioLocation'], isNotNull, reason: '$id: its own Paper voice');
      }
    }
  });
}
