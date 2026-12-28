// CHARACTERISATION of the meditation player (before refactoring it): every
// meditation, in Mind Art and in each of Inner Lands' looks, is walked step
// by step - a place chosen where a step asks for one, a drawing made where a
// step asks for one - then back to the start, and forward again to the end.
// What each step shows is compared with test/goldens/player_steps/.
//
// The goldens describe what the player DOES today, not what it should do.
// After a change that is MEANT to alter what is shown, rewrite them:
//   UPDATE_PLAYER_STEPS=1 flutter test test/player_steps_test.dart
// and read the diff.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mindart_flutter/config/flavor.dart';
import 'package:mindart_flutter/models/meditation_segment.dart';
import 'package:mindart_flutter/services/meditation_service.dart';

import 'support/player_describe.dart';
import 'support/player_harness.dart';

final _update = Platform.environment['UPDATE_PLAYER_STEPS'] == '1';

void main() {
  final index = MeditationService.loaded!;
  final mindArt = {
    for (final g in index.groups)
      if (g.shownIn('mindart'))
        for (final (_, m) in g.options) m.id,
  }.toList()
    ..sort();
  final all = [for (final m in index.meditations) m.id];

  final runs = <(String, AppFlavor, InnerLandsLook, List<int>)>[
    ('mindart', AppFlavor.mindart, InnerLandsLook.space, mindArt),
    ('space', AppFlavor.innerlands, InnerLandsLook.space, all),
    ('paper', AppFlavor.innerlands, InnerLandsLook.paper, all),
    ('water', AppFlavor.innerlands, InnerLandsLook.water, all),
  ];

  for (final (app, flavor, look, ids) in runs) {
    group(app, () {
      for (final id in ids) {
        testWidgets('meditation $id', (tester) async {
          final text = await _walk(tester, id, flavor, look);
          final file = File('test/goldens/player_steps/${app}_$id.txt');
          if (_update || !file.existsSync()) {
            file
              ..createSync(recursive: true)
              ..writeAsStringSync(text);
            return;
          }
          final want = file.readAsStringSync();
          if (text != want) {
            File('${file.path}.actual').writeAsStringSync(text);
            fail('${file.path} differs: see ${file.path}.actual');
          }
        }, timeout: const Timeout(Duration(minutes: 3)));
      }
    });
  }
}

Future<String> _walk(WidgetTester tester, int id, AppFlavor flavor, InnerLandsLook look) async {
  final info = MeditationService.loaded!.byId(id)!;
  final meditation = (await tester.runAsync(() => MeditationService().loadMeditation(info)))!;
  final steps = meditation.segments;
  final out = StringBuffer('${info.title}\n');
  final png = await testDrawing(tester);

  await openPlayer(tester, id, flavor: flavor, look: look);

  void note(String what) => out.writeln('$what\n${describeStep(tester)}');
  int at() => (stepNumber(tester) ?? 0) - 1;

  // forward, doing what each step asks
  var guard = 0;
  while (guard++ < steps.length * 3) {
    final i = at();
    if (i < 0) break;
    final s = steps[i];
    note('> ${i + 1} ${s.segmentType.name}');
    if (s.segmentType == SegmentType.locating) {
      // a different spot each time (two feelings never on the same point),
      // near the middle of the torso: the glass body turns on a real-time
      // clock, and a spot further out can miss it
      final size = tester.view.physicalSize / tester.view.devicePixelRatio;
      final spot = Offset(size.width * (0.47 + 0.015 * (i % 5)), size.height * (0.30 + 0.01 * (i % 3)));
      await holdOnFigure(tester, at: spot);
      // (side on as it turned, the press went past it: again, as one would)
      for (var again = 0; again < 3 && at() == i; again++) {
        await holdOnFigure(tester, at: Offset(size.width * (0.5 - 0.01 * again), spot.dy));
      }
      note('  (held on the figure) now ${at() + 1}');
      if (at() != i) continue;
    }
    if (s.segmentType == SegmentType.recording && find.byIcon(Icons.brush).evaluate().isNotEmpty) {
      await makeDrawing(tester, png);
      note('  (drew) now ${at() + 1}');
      if (at() != i) continue;
    }
    if (i == steps.length - 1) break;
    await tapIcon(tester, Icons.skip_next);
  }
  // back to the start
  while (at() > 0) {
    await tapIcon(tester, Icons.skip_previous);
    note('< ${at() + 1} ${steps[at()].segmentType.name}');
  }
  // forward again, just skipping, to the end
  while (at() >= 0 && at() < steps.length - 1) {
    await tapIcon(tester, Icons.skip_next);
    note('>> ${at() + 1} ${steps[at()].segmentType.name}');
  }
  await tapIcon(tester, Icons.skip_next);
  final dialog = [
    for (final t in tester.widgetList<Text>(find.descendant(of: find.byType(Dialog), matching: find.byType(Text))))
      t.data ?? '',
  ];
  out.writeln('end: ${dialog.join(' | ')}');
  return out.toString();
}
