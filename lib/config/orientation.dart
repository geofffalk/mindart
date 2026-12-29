import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'flavor.dart';

/// The ways up the app is used, outside a screen with a way of its own
/// (none listed: as the phone is held). Inner Beasties stays upright on
/// phones: on its side there's hardly any room for a beastie.
List<DeviceOrientation> usualOrientations() {
  if (!Flavor.isKids) return const [];
  final view = WidgetsBinding.instance.platformDispatcher.views.first;
  final small = view.physicalSize.shortestSide / view.devicePixelRatio < 600;
  return small ? const [DeviceOrientation.portraitUp] : DeviceOrientation.values;
}
