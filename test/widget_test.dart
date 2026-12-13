import 'package:flutter_test/flutter_test.dart';

import 'package:mindart_flutter/main.dart';

void main() {
  testWidgets('App launches and shows Mind Art title', (WidgetTester tester) async {
    await tester.pumpWidget(const MindArtApp());
    // the bundled fonts load in the background and then schedule one more
    // frame (Flutter 3.50): let them finish, then let that frame run
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 500)));
    await tester.pump();

    expect(find.text('Mind Art'), findsOneWidget);
  });
}
