// Inner Lands' Water look: the glass figure as in Space, in deep blue water.
import 'package:flutter_test/flutter_test.dart';
import 'package:mindart_flutter/config/flavor.dart';
import 'package:mindart_flutter/models/visual_theme.dart';
import 'package:mindart_flutter/services/settings_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  tearDown(() {
    Flavor.debugOverride = null;
    Look.current = InnerLandsLook.space;
  });

  test('Water takes the glass figure, as Space does; Paper does not', () {
    Flavor.debugOverride = AppFlavor.innerlands;
    Look.current = InnerLandsLook.water;
    expect((Look.water, Look.glass, Look.space, Look.paper), (true, true, false, false));
    Look.current = InnerLandsLook.paper;
    expect(Look.glass, isFalse);
    Look.current = InnerLandsLook.space;
    expect((Look.glass, Look.water), (true, false));
  });

  test('Mind Art never has it', () {
    Flavor.debugOverride = AppFlavor.mindart;
    Look.current = InnerLandsLook.water;
    expect((Look.water, Look.glass), (false, false));
  });

  test('Water is kept, and shows in the dark theme', () async {
    Flavor.debugOverride = AppFlavor.innerlands;
    SharedPreferences.setMockInitialValues({});
    await SettingsService().init();
    await SettingsService().setLook(InnerLandsLook.water);
    expect(SettingsService().getLook(), InnerLandsLook.water);
    expect(SettingsService().getTheme(), AppVisualTheme.blueNeon);
  });
}
