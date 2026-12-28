// The meditation index (assets/meditations/index.json) drives the Meditate
// screen and the Journal's names: check it hangs together.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mindart_flutter/models/look.dart';
import 'package:mindart_flutter/models/meditation.dart';
import 'package:mindart_flutter/services/meditation_service.dart';

void main() {
  final index = MeditationService.loaded!;

  test('every meditation has a unique id and a config file that loads', () {
    expect(index.meditations.map((m) => m.id).toSet(), hasLength(index.meditations.length));
    for (final m in index.meditations) {
      final file = File(m.assetPath);
      expect(file.existsSync(), isTrue, reason: m.assetPath);
      final med = Meditation.fromJson(jsonDecode(file.readAsStringSync()) as Map<String, dynamic>);
      expect(med.segments, isNotEmpty, reason: m.title);
      expect(['route', 'regions', 'choose', 'mandala', 'horizon'], contains(med.look.figure), reason: '${m.title}: look.figure');
      for (final step in med.segments) {
        if (step.look.area != null) {
          expect(BodyAreas.of(step.look.area), isNotNull, reason: '${m.title}: area ${step.look.area}');
        }
      }
    }
  });

  // merged into another (review, 23 Dec 2026): no longer offered, but kept
  const merged = {9, 22, 23};

  test('every meditation is offered in a group (but the merged ones), and every option is a meditation', () {
    final offered = {for (final g in index.groups) for (final (_, info) in g.options) info.id};
    expect(offered, index.meditations.map((m) => m.id).toSet().difference(merged));
    final raw = jsonDecode(File(MeditationService.indexAsset).readAsStringSync()) as Map<String, dynamic>;
    final options = [for (final g in raw['groups'] as List) ...(g['options'] as List)];
    expect(options, hasLength(offered.length), reason: 'no option names a missing meditation');
  });

  test('Mind Art offers the four original groups; Inner Lands its own, without them', () {
    expect([for (final g in index.groups) if (g.shownIn('mindart')) g.title],
        ['Body Scan', 'Transformation', 'Quick Scan', 'Situational Processing']);
    expect([for (final g in index.groups) if (g.shownIn('mindart')) for (final (_, m) in g.options) m.id]..sort(),
        [0, 1, 2, 3, 4, 5, 6, 7, 8]);
    expect([for (final g in index.groups) if (g.shownIn('innerlands')) g.title],
        ['Inner Lands', 'Explore', 'Envision', 'With your glasses']);
  });

  test('Inner Lands lists none of the original meditations (0-8), but they still load for old Journal entries', () {
    final listed = [for (final g in index.groups) if (g.shownIn('innerlands')) for (final (_, m) in g.options) m.id];
    expect(listed.where((id) => id <= 8), isEmpty);
    for (var id = 0; id <= 8; id++) {
      final info = index.byId(id);
      expect(info, isNotNull, reason: '$id');
      final med = Meditation.fromJson(jsonDecode(File(info!.assetPath).readAsStringSync()) as Map<String, dynamic>);
      expect(med.segments, isNotEmpty, reason: '$id');
    }
  });

  test('Inner Lands titles have no group prefix, and the Journal calls each by its title', () {
    for (final m in index.meditations.where((m) => m.id >= 9)) {
      expect(m.title, isNot(startsWith('Explore')), reason: '${m.id}');
      expect(m.title, isNot(startsWith('Envision')), reason: '${m.id}');
      expect(m.name, m.title, reason: '${m.id}');
    }
  });

  test('Quick Scan is flagged in its configs, not recognised by title', () {
    for (final m in index.groups.firstWhere((g) => g.title == 'Quick Scan').options) {
      final med = Meditation.fromJson(jsonDecode(File(m.$2.assetPath).readAsStringSync()) as Map<String, dynamic>);
      expect(med.glassFigure, 'route');
      expect(med.traceFillsLastStep, isTrue);
      expect(med.audioEndsWithBell, isTrue);
      expect(med.segments.any((s) => s.innerLandsDescription != null), isTrue);
    }
  });

  test('merged meditations keep their ids: still listed, still load, so old Journal entries open', () {
    // every id ever used (0-32) is still in the index: none removed or renumbered
    expect(index.meditations.map((m) => m.id).toSet(), containsAll(List.generate(33, (i) => i)));
    for (final id in merged) {
      final info = index.byId(id);
      expect(info, isNotNull, reason: '$id');
      final med = Meditation.fromJson(jsonDecode(File(info!.assetPath).readAsStringSync()) as Map<String, dynamic>);
      expect(med.segments, isNotEmpty);
      expect(index.groups.any((g) => g.options.any((o) => o.$2.id == id)), isFalse, reason: '$id is not offered');
    }
  });
}
