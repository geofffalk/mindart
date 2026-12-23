// The redesigned Explore practices' pieces (review #27): stones set down and
// slid out (Clearing a Space), the tree of light's leaves and fruit (Tree of
// Life), the traced way (Wish and the Way).
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mindart_flutter/screens/meditation_player_screen.dart';

void main() {
  testWidgets('stones: set one down beside the feet, slide it out; take one back', (tester) async {
    final stones = <double>[];
    var mode = 'add';
    await tester.pumpWidget(MaterialApp(
      home: StatefulBuilder(
        builder: (context, set) => Scaffold(
          body: SizedBox(
            width: 400,
            height: 600,
            child: StonesLayer(stones: stones, mode: mode, ground: 500, onChanged: () => set(() {})),
          ),
        ),
      ),
    ));
    await tester.tap(find.byKey(const ValueKey('set-one-down')));
    await tester.tap(find.byKey(const ValueKey('set-one-down')));
    await tester.pump();
    expect(stones, hasLength(2));
    expect(stones[0], greaterThan(0));
    expect(stones[1], lessThan(0), reason: 'the other side');
    final was = stones[0];
    await tester.drag(find.byKey(const ValueKey('stone-0')), const Offset(80, 0));
    await tester.pump(const Duration(seconds: 1));
    expect(stones[0], greaterThan(was + 0.1), reason: 'slid out further');
    expect(stones[0], lessThanOrEqualTo(0.46));
    // or tapped, further each time
    final now = stones[1];
    await tester.tap(find.byKey(const ValueKey('stone-1')));
    await tester.pump(const Duration(seconds: 1));
    expect(stones[1], lessThan(now - 0.05));
  });

  testWidgets('the traced way: drawn with a finger, kept', (tester) async {
    final points = <Offset>[];
    await tester.pumpWidget(MaterialApp(
      home: StatefulBuilder(
        builder: (context, set) => Scaffold(
          body: SizedBox(width: 400, height: 600, child: TraceLayer(points: points, drawing: true, onChanged: () => set(() {}))),
        ),
      ),
    ));
    expect(find.byKey(const ValueKey('trace-hint')), findsOneWidget);
    await tester.dragFrom(const Offset(200, 560), const Offset(60, -300));
    await tester.pump();
    expect(points.length, greaterThan(3));
    expect(points.first.dy, greaterThan(points.last.dy), reason: 'from near up to the wish');
  });
}
