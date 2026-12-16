// Inner Lands on Paper: a step's own Paper recording plays where it has one.
import 'package:flutter_test/flutter_test.dart';
import 'package:mindart_flutter/models/meditation_segment.dart';

void main() {
  MeditationSegment step(Map<String, dynamic> extra) => MeditationSegment.fromJson({
        'title': '',
        'description': 'Let your breathing follow the light.',
        'id': 1,
        'segmentName': 'breathing',
        'drawingIndex': 0,
        'drawingName': '',
        'graphic': {'startStrokeBitmapIds': [], 'startFillBitmapIds': [], 'animationPathIds': []},
        'audioLocation': 'light',
        'duration': 10,
        ...extra,
      });

  test('Paper plays its own recording where there is one, else the usual one', () {
    final both = step({'paperAudioLocation': 'colour', 'paperDescription': 'Let your breathing follow the colour.'});
    expect(both.audioFor(paper: true), 'colour');
    expect(both.audioFor(paper: false), 'light');
    expect(both.paperDescription, 'Let your breathing follow the colour.');
    final one = step({});
    expect(one.audioFor(paper: true), 'light');
  });
}
