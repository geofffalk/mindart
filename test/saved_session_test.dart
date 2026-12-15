import 'package:flutter_test/flutter_test.dart';
import 'package:mindart_flutter/models/saved_session.dart';
import 'package:mindart_flutter/services/meditation_service.dart';

/// A session of the meditation titled [title] (its id from the index; an
/// unknown title gets an id the index doesn't have).
SavedSession s(String title) {
  final info = MeditationService().availableMeditations.where((m) => m.title == title);
  return SavedSession(meditationId: info.isEmpty ? 999 : info.first.id, meditationTitle: title, sessionTime: 1);
}

void main() {
  test('saved sessions show the meditation\'s name from the index', () {
    expect(s('Body Scan - Short').displayTitle, 'Body Scan');
    expect(s('Body Scan - Long').displayTitle, 'Body Scan');
    expect(s('Relaxation - Long').displayTitle, 'Quick Scan');
    expect(s('Transformation - Short').displayTitle, 'Transformation');
    expect(s('Transformation - Long').displayTitle, 'Transformation');
    expect(s('Situational Processing - Emotions').displayTitle, 'Situational Processing');
    expect(s('Explore - Balloon').displayTitle, 'Explore');
  });

  test('not in the index: the title without its version', () {
    expect(s('Transformation').displayTitle, 'Transformation');
    expect(s('Situational Processing').displayTitle, 'Situational Processing');
  });
}
