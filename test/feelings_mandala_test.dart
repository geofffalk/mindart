// Feelings Mandala: two feelings placed on the very same spot both show
// (their orbs were keyed by place alone: a duplicate key).
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mindart_flutter/config/flavor.dart';
import 'package:mindart_flutter/widgets/feelings_mandala.dart';
import 'package:mindart_flutter/widgets/mist_orb.dart';

void main() {
  testWidgets('two feelings on the same spot', (tester) async {
    Flavor.debugOverride = AppFlavor.innerlands;
    addTearDown(() => Flavor.debugOverride = null);
    const at = Offset(0, 0.1);
    await tester.pumpWidget(MaterialApp(
      home: FeelingsMandala(
        feelings: const [(at, 0.2, Color(0xFF6FB7FF)), (at, 0.3, Color(0xFFFFD23F))],
        placing: const Color(0xFFB07CFF),
        onPlaced: (a, b) {},
      ),
    ));
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(find.byType(MistOrb), findsNWidgets(2));
    // a third held on the same spot while the two are there
    final centre = tester.getCenter(find.byType(FeelingsMandala));
    final g = await tester.startGesture(centre);
    await tester.pump(const Duration(milliseconds: 300));
    expect(tester.takeException(), isNull);
    await g.up();
    await tester.pumpWidget(const SizedBox());
  });
}
