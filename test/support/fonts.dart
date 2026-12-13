import 'package:flutter_test/flutter_test.dart';

/// Flutter 3.50: when the bundled fonts finish loading (in the background),
/// they schedule one more frame. A test that ends before that frame runs
/// fails with "An animation is still running...". Lets them settle.
Future<void> settleFonts(WidgetTester tester) async {
  await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
  await tester.pump();
}

bool _settledOnce = false;

/// [settleFonts], once per test file (the fonts load only once).
Future<void> settleFontsOnce(WidgetTester tester) async {
  if (_settledOnce) return;
  _settledOnce = true;
  await settleFonts(tester);
}
