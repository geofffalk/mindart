import 'ai_enhance_service.dart';
import 'purchases_service.dart';

/// Inner Beasties' version of lib/services/online.dart: nothing online. No
/// Firebase, no Google sign-in, no payments (see build.sh beside this).
Future<AiEnhanceService?> startOnlineAi() async => null;
Future<PurchasesService?> startOnlinePurchases(String key) async => null;
