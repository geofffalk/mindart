import '../../services/audio_service.dart';

/// The bell at the start and end of each calming session. The glasses have no speaker, so it plays on the phone:
/// Inner Lands' own bell.
class Bell {
  static Future<void> ring() => AudioService.playBell();
}
