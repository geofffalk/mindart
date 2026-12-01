import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:mindart_flutter/services/audio_recording_service.dart';

/// A minimal ADTS frame header (7 bytes) plus payload, 44.1 kHz, one block.
List<int> adtsFrame(int payload) {
  final len = 7 + payload;
  const rateIndex = 4; // 44100
  return [
    0xFF, 0xF1,
    (1 << 6) | (rateIndex << 2), // profile LC, sampling index
    (2 << 6) | ((len >> 11) & 0x03), // channels 2, length high bits
    (len >> 3) & 0xFF,
    ((len & 0x07) << 5) | 0x1F,
    0xFC, // buffer fullness + 0 extra blocks (1 block)
    ...List.filled(payload, 0x11),
  ];
}

void main() {
  test('voice note length is read from its AAC frames', () {
    // 431 frames x 1024 samples at 44.1 kHz = ~10.0 s
    final bytes = <int>[];
    for (var i = 0; i < 431; i++) {
      bytes.addAll(adtsFrame(100 + i % 7));
    }
    final d = AudioRecordingService.aacDuration(Uint8List.fromList(bytes));
    expect(d.inMilliseconds, closeTo(10008, 5));
  });

  test('garbage gives zero length', () {
    expect(AudioRecordingService.aacDuration(Uint8List.fromList([1, 2, 3, 4, 5, 6, 7, 8])),
        Duration.zero);
  });
}
