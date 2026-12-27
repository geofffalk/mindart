// Inner Lands ships none of Mind Art's recordings (Dekyi-Lee Oldershaw's,
// assets/audio/ outside innerlands/, incl. relax_bell): pubspec makes them a
// Mind Art-only flavour asset, Inner Lands rings its own bell, and the
// original meditations (old Journal entries' 0-8) never ask for them there.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mindart_flutter/config/flavor.dart';
import 'package:mindart_flutter/services/audio_service.dart';
import 'package:mindart_flutter/session/session_controller.dart';

import 'support/player_harness.dart';

void main() {
  tearDown(() => Flavor.debugOverride = null);

  test("pubspec: Mind Art's recordings are Mind Art's only; Inner Lands' own folder is Inner Lands'", () {
    final pub = File('pubspec.yaml').readAsStringSync();
    expect(RegExp(r'- path: assets/audio/\n\s+flavors:\n\s+- mindart\n').hasMatch(pub), isTrue);
    expect(RegExp(r'^\s+- assets/audio/\s*$', multiLine: true).hasMatch(pub), isFalse, reason: 'not for every flavour');
    expect(RegExp(r'- path: assets/audio/innerlands/\n\s+flavors:\n\s+- innerlands\n').hasMatch(pub), isTrue);
  });

  test("each app's bell: Mind Art's recorded one, Inner Lands' made one", () {
    Flavor.debugOverride = AppFlavor.mindart;
    expect(AudioService.bellAsset, 'assets/audio/relax_bell.mp3');
    Flavor.debugOverride = AppFlavor.innerlands;
    expect(AudioService.bellAsset, 'assets/audio/innerlands/bell.mp3');
    expect(File(AudioService.bellAsset).existsSync(), isTrue);
    expect(File('assets/audio/relax_bell.mp3').existsSync(), isTrue, reason: 'Mind Art keeps it');
  });

  test("Inner Lands never asks for Mind Art's recordings; Mind Art plays them", () {
    Flavor.debugOverride = AppFlavor.innerlands;
    expect(playableAudio('bodyscan1'), '');
    expect(playableAudio('relax3_long'), '');
    expect(playableAudio('innerlands/m33_01'), 'innerlands/m33_01');
    expect(playableAudio(''), '');
    Flavor.debugOverride = AppFlavor.mindart;
    expect(playableAudio('bodyscan1'), 'bodyscan1');
  });

  testWidgets("an old Inner Lands Body Scan (id 3) plays no recording: its words show and its steps run their time",
      (tester) async {
    await openPlayer(tester, 3, flavor: AppFlavor.innerlands);
    expect(stepNumber(tester), 1);
    expect(find.textContaining('comfortable'), findsOneWidget, reason: 'the words on screen');
    expect(FakeAudio.last!.played, isEmpty);
    await tester.tap(find.byIcon(Icons.skip_next));
    await settle(tester);
    expect(stepNumber(tester), 2);
    expect(FakeAudio.last!.played, isEmpty);
  });

  testWidgets('Mind Art still plays its recordings', (tester) async {
    await openPlayer(tester, 3);
    expect(FakeAudio.last!.played, ['bodyscan1']);
  });
}
