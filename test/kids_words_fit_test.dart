// Every line Inner Beasties says fits its two lines on a small phone, at
// the size the words area sets it (long lines a little smaller; one too
// long even then was cut off mid-word).
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mindart_flutter/config/flavor.dart';
import 'package:mindart_flutter/kids/kids_voice.dart';
import 'package:mindart_flutter/kids/kids_widgets.dart';

import 'support/fonts.dart';

void main() {
  testWidgets('every spoken line fits two lines at 360 wide', (tester) async {
    Flavor.debugOverride = AppFlavor.kids;
    addTearDown(() => Flavor.debugOverride = null);
    final lines = (jsonDecode(File(KidsVoice.listAsset).readAsStringSync()) as Map).keys.cast<String>().toList();
    final tooLong = <String>[];
    for (final line in lines) {
      await tester.pumpWidget(MaterialApp(
        home: Center(
          child: SizedBox(
            // a 360-wide phone, less the words' padding (20 each side)
            width: 320,
            child: Text(line,
                key: const ValueKey('words'), textAlign: TextAlign.center, maxLines: 2, style: KidsStage.wordsStyle(line, 320)),
          ),
        ),
      ));
      await settleFontsOnce(tester);
      final p = tester.renderObject<RenderParagraph>(find.byKey(const ValueKey('words')));
      if (p.didExceedMaxLines) tooLong.add(line);
    }
    await tester.pumpWidget(const SizedBox());
    await settleFonts(tester);
    expect(tooLong, isEmpty);
  });
}
