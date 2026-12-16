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

  test('every meditation is offered in a group, and every option is a meditation', () {
    final offered = {for (final g in index.groups) for (final (_, info) in g.options) info.id};
    expect(offered, index.meditations.map((m) => m.id).toSet());
    final raw = jsonDecode(File(MeditationService.indexAsset).readAsStringSync()) as Map<String, dynamic>;
    final options = [for (final g in raw['groups'] as List) ...(g['options'] as List)];
    expect(options, hasLength(offered.length), reason: 'no option names a missing meditation');
  });

  test('Mind Art offers the four groups; Inner Lands adds Explore and Envision', () {
    expect([for (final g in index.groups) if (g.shownIn('mindart')) g.title],
        ['Body Scan', 'Transformation', 'Quick Scan', 'Situational Processing']);
    expect([for (final g in index.groups) if (g.shownIn('innerlands')) g.title],
        ['Body Scan', 'Transformation', 'Quick Scan', 'Situational Processing', 'Explore', 'Envision']);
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
}
