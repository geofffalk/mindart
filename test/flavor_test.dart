import 'package:flutter_test/flutter_test.dart';
import 'package:mindart_flutter/config/flavor.dart';
import 'package:mindart_flutter/services/ai_enhance_service.dart';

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

  test('Mind Art Studio has it', () {
    Flavor.debugOverride = AppFlavor.studio;
    expect((Flavor.appName, Flavor.aiEnhance), ('Mind Art Studio', true));
  });
}
