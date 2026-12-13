import 'package:flutter/material.dart' show Color;
import 'package:flutter_test/flutter_test.dart';
import 'package:mindart_flutter/config/flavor.dart';
import 'package:mindart_flutter/services/ai_enhance_service.dart';
import 'package:mindart_flutter/config/theme.dart';
import 'package:mindart_flutter/models/visual_theme.dart';
import 'package:mindart_flutter/services/settings_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  tearDown(() => Flavor.debugOverride = null);

  test('with no --flavor it is Mind Art', () {
    expect(Flavor.current, AppFlavor.mindart);
    expect(Flavor.appName, 'Mind Art');
    expect(Flavor.aiEnhance, isFalse);
  });

  test('Mind Art never has AI enhance, even in a debug build', () async {
    Flavor.debugOverride = AppFlavor.mindart;
    AiEnhanceService.instance = FakeAiEnhanceService();
    await AiEnhanceService.init();
    expect(AiEnhanceService.instance, isNull);
  });

  test('InnerLands has it', () {
    Flavor.debugOverride = AppFlavor.innerlands;
    expect((Flavor.appName, Flavor.aiEnhance), ('Inner Lands', true));
  });

  test('InnerLands is always Neon Glow, in deep space; Mind Art keeps its choice', () async {
    SharedPreferences.setMockInitialValues({'visual_theme': AppVisualTheme.pencil.name});
    await SettingsService().init();
    expect(SettingsService().getTheme(), AppVisualTheme.pencil); // Mind Art: as chosen
    Flavor.debugOverride = AppFlavor.innerlands;
    expect(SettingsService().getTheme(), AppVisualTheme.blueNeon);
    expect(AppTheme.getBackgroundGradient(AppVisualTheme.blueNeon).colors.first, const Color(0x00000000));
  });
}
