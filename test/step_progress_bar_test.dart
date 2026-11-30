import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mindart_flutter/widgets/step_progress_bar.dart';

void main() {
  // Paints at every step, including the last, with short and long steps.
  for (final durations in [
    [20, 32, 10, 10, 126],
    [5, 1, 1, 1, 60, 2, 2],
    [30],
  ]) {
    for (var step = 0; step < durations.length; step++) {
      testWidgets('paints $durations at step $step', (tester) async {
        await tester.pumpWidget(MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 340,
              child: StepProgressBar(
                stepDurations: durations,
                currentStep: step,
                stepFraction: 0.5,
                color: Colors.blue,
                trackColor: Colors.black12,
              ),
            ),
          ),
        ));
        expect(tester.takeException(), isNull);
      });
    }
  }
}
