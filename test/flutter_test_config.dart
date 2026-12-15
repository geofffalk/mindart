import 'dart:async';
import 'dart:io';

import 'package:mindart_flutter/models/look.dart';
import 'package:mindart_flutter/services/meditation_service.dart';

/// Every test file: the meditation index loaded, as main() loads it before
/// the app starts.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  MeditationService.useIndex(
    File(MeditationService.indexAsset).readAsStringSync(),
    areas: File(BodyAreas.asset).readAsStringSync(),
  );
  await testMain();
}
