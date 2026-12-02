import 'package:flutter_test/flutter_test.dart';
import 'package:mindart_flutter/models/saved_session.dart';

SavedSession s(String title) =>
    SavedSession(meditationId: 1, meditationTitle: title, sessionTime: 1);

void main() {
  test('saved sessions show only the main meditation title', () {
    expect(s('Body Scan - Short').displayTitle, 'Body Scan');
    expect(s('Body Scan - Long').displayTitle, 'Body Scan');
    expect(s('Relaxation - Long').displayTitle, 'Quick Scan');
    expect(s('Transformation').displayTitle, 'Transformation');
    expect(s('Transformation - Short').displayTitle, 'Transformation');
    expect(s('Transformation - Long').displayTitle, 'Transformation');
    expect(s('Situational Processing - Emotions').displayTitle, 'Situational Processing');
    expect(s('Situational Processing').displayTitle, 'Situational Processing');
  });
}
