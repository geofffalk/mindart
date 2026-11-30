import 'package:flutter_test/flutter_test.dart';

import 'package:mindart_flutter/main.dart';

void main() {
  testWidgets('App launches and shows Mind Art title', (WidgetTester tester) async {
    await tester.pumpWidget(const MindArtApp());

    expect(find.text('Mind Art'), findsOneWidget);
  });
}
