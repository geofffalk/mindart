import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mindart_flutter/glasses/glasses.dart';
import 'package:mindart_flutter/widgets/nose_piece_hint.dart';

import 'glasses_test.dart' show TestGlasses;

class _Glasses extends TestGlasses {
  bool off = false;
  @override
  bool get nosePieceOff => off;
  void say(bool v) {
    off = v;
    notifyListeners();
  }
}

void main() {
  tearDown(() => Glasses.instance = null);

  testWidgets('hardly in the breath: said now and then while it lasts, and touches go through', (tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final g = _Glasses();
    Glasses.instance = g;
    var taps = 0;
    await tester.pumpWidget(MaterialApp(
      builder: (_, child) => NosePieceHint(child: child!),
      home: Scaffold(body: GestureDetector(behavior: HitTestBehavior.opaque, onTap: () => taps++, child: const SizedBox.expand())),
    ));
    final words = find.text(Glasses.moveNosePiece);
    Future<void> settle() async {
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
    }

    expect(words, findsNothing);
    g.say(true);
    await settle();
    expect(words, findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.tapAt(tester.getCenter(words));
    expect(taps, 1);
    await tester.pump(NosePieceHint.shows);
    await settle();
    expect(words, findsNothing, reason: 'a rest');
    await tester.pump(NosePieceHint.rests);
    await settle();
    expect(words, findsOneWidget, reason: 'still so: again');
    g.say(false);
    await settle();
    expect(words, findsNothing, reason: 'put right');
    await tester.pumpWidget(const SizedBox());
  });
}
