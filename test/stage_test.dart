// The stage a meditation's figure is shown on, by app, look and figure.
import 'package:flutter_test/flutter_test.dart';
import 'package:mindart_flutter/services/meditation_service.dart';
import 'package:mindart_flutter/session/stage.dart';

void main() {
  test('Mind Art always traces its outline', () {
    for (final f in ['route', 'regions', 'choose', 'horizon', 'mandala', null]) {
      expect(stageFor(innerLands: false, paperLook: false, figure: f), StageKind.outline);
      expect(stageFor(innerLands: false, paperLook: true, figure: f), StageKind.outline);
    }
  });

  test('Inner Lands: body figures on glass or paper; horizon and mandala their own', () {
    for (final f in ['route', 'regions', 'choose']) {
      expect(stageFor(innerLands: true, paperLook: false, figure: f), StageKind.glass);
      expect(stageFor(innerLands: true, paperLook: true, figure: f), StageKind.paper);
    }
    for (final paper in [false, true]) {
      expect(stageFor(innerLands: true, paperLook: paper, figure: 'horizon'), StageKind.horizon);
      expect(stageFor(innerLands: true, paperLook: paper, figure: 'mandala'), StageKind.mandala);
      expect(stageFor(innerLands: true, paperLook: paper, figure: 'unknown'), StageKind.outline);
    }
  });

  test('every meditation names a figure the stages know', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    for (final info in MeditationService.loaded!.meditations) {
      final m = await MeditationService().loadMeditation(info);
      expect(['route', 'regions', 'choose', 'horizon', 'mandala'], contains(m.look.figure), reason: info.title);
    }
  });
}
