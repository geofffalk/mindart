import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:audio_session/audio_session.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_sound/flutter_sound.dart';
import 'package:path_provider/path_provider.dart';
import 'package:permission_handler/permission_handler.dart';

/// Records and plays back voice notes.
class AudioRecordingService {
  static final AudioRecordingService _instance = AudioRecordingService._internal();
  factory AudioRecordingService() => _instance;
  AudioRecordingService._internal();

  FlutterSoundRecorder? _recorder;
  FlutterSoundPlayer? _player;
  bool _isPlayerInitialized = false;

  /// How often recording level and playback position are reported.
  static const _tick = Duration(milliseconds: 80);

  /// Recording temp path
  String? _tempPath;

  /// Normal playback: the meditation's audio on the main speaker at full
  /// volume. Restored after every recording.
  static Future<void> usePlaybackAudio() async {
    try {
      final session = await AudioSession.instance;
      await session.configure(const AudioSessionConfiguration.music());
      await session.setActive(true);
    } catch (e) {
      debugPrint('Audio session (playback) error: $e');
    }
  }

  /// Recording: microphone on, but sound still goes to the main speaker
  /// (iOS otherwise switches to the quiet earpiece).
  static Future<void> _useRecordingAudio() async {
    final session = await AudioSession.instance;
    await session.configure(AudioSessionConfiguration(
      avAudioSessionCategory: AVAudioSessionCategory.playAndRecord,
      avAudioSessionCategoryOptions: AVAudioSessionCategoryOptions.defaultToSpeaker |
          AVAudioSessionCategoryOptions.allowBluetooth |
          AVAudioSessionCategoryOptions.allowBluetoothA2dp,
      avAudioSessionMode: AVAudioSessionMode.defaultMode,
      androidAudioAttributes: const AndroidAudioAttributes(
        contentType: AndroidAudioContentType.speech,
        usage: AndroidAudioUsage.media,
      ),
      androidAudioFocusGainType: AndroidAudioFocusGainType.gainTransient,
    ));
    await session.setActive(true);
  }

  /// Initialize the player and the temporary recording path. The recorder is
  /// opened only while recording, so it can't hold the audio in record mode.
  Future<void> init() async {
    if (_isPlayerInitialized) return;
    _player = FlutterSoundPlayer();
    await _player!.openPlayer();
    await _player!.setSubscriptionDuration(_tick);
    _isPlayerInitialized = true;
    final tempDir = await getTemporaryDirectory();
    _tempPath = '${tempDir.path}/temp_recording.aac';
  }

  /// Check and request microphone permissions
  Future<bool> checkPermissions() async {
    var status = await Permission.microphone.status;
    if (status != PermissionStatus.granted) {
      status = await Permission.microphone.request();
    }
    return status == PermissionStatus.granted;
  }

  /// Start recording audio to a temporary file
  Future<void> startRecording() async {
    await init();
    await stopPlayback();
    if (!await checkPermissions()) {
      throw Exception('Microphone permission not granted');
    }
    await _useRecordingAudio();
    _recorder = FlutterSoundRecorder();
    await _recorder!.openRecorder();
    await _recorder!.setSubscriptionDuration(_tick);

    await _recorder!.startRecorder(
      toFile: _tempPath,
      codec: Codec.aacADTS,
    );
  }

  /// While recording: the input level, 0 (silence) to 1 (loud).
  Stream<double> get recordingLevels =>
      (_recorder?.onProgress ?? const Stream<RecordingDisposition>.empty())
          .map((d) => (((d.decibels ?? 0) - 35) / 50).clamp(0.0, 1.0));

  /// Stop recording and return the audio data as Uint8List
  Future<Uint8List?> stopRecording() async {
    if (_recorder == null || !_recorder!.isRecording) return null;

    await _recorder!.stopRecorder();
    await _closeRecorder();

    final file = File(_tempPath!);
    if (await file.exists()) {
      final bytes = await file.readAsBytes();
      // Clean up temp file
      try {
        await file.delete();
      } catch (e) {
        debugPrint('Error deleting temp recording file: $e');
      }
      return bytes;
    }
    return null;
  }

  /// Close the recorder and put the audio back to normal playback.
  Future<void> _closeRecorder() async {
    try {
      await _recorder?.closeRecorder();
    } catch (e) {
      debugPrint('Error closing recorder: $e');
    }
    _recorder = null;
    await usePlaybackAudio();
  }

  /// Stop any recording in progress (e.g. the sheet was dismissed).
  Future<void> cancelRecording() async {
    if (_recorder?.isRecording ?? false) {
      await _recorder!.stopRecorder();
    }
    if (_recorder != null) await _closeRecorder();
  }

  /// Play audio from binary data. [whenFinished] runs when it plays to the end.
  Future<void> playAudio(Uint8List data, {VoidCallback? whenFinished}) async {
    await init();
    if (_player!.isPlaying || _player!.isPaused) {
      await _player!.stopPlayer();
    }
    await _player!.startPlayer(
      fromDataBuffer: data,
      codec: Codec.aacADTS,
      whenFinished: whenFinished,
    );
  }

  /// While playing: position within the note.
  Stream<Duration> get playbackPositions =>
      (_player?.onProgress ?? const Stream<PlaybackDisposition>.empty()).map((d) => d.position);

  Future<void> pausePlayback() async {
    if (_player?.isPlaying ?? false) await _player!.pausePlayer();
  }

  Future<void> resumePlayback() async {
    if (_player?.isPaused ?? false) await _player!.resumePlayer();
  }

  /// Stop playback
  Future<void> stopPlayback() async {
    if (_player != null && (_player!.isPlaying || _player!.isPaused)) {
      await _player!.stopPlayer();
    }
  }

  /// Check if currently recording
  bool get isRecording => _recorder?.isRecording ?? false;

  /// Check if currently playing
  bool get isPlaying => _player?.isPlaying ?? false;

  /// Length of an AAC (ADTS) recording, read from its frame headers.
  static Duration aacDuration(Uint8List data) {
    const rates = [96000, 88200, 64000, 48000, 44100, 32000, 24000, 22050, 16000, 12000, 11025, 8000, 7350];
    var i = 0, frames = 0, rate = 0;
    while (i + 7 <= data.length) {
      if (data[i] != 0xFF || (data[i + 1] & 0xF0) != 0xF0) {
        i++; // not a frame header: resync
        continue;
      }
      final rateIndex = (data[i + 2] >> 2) & 0x0F;
      if (rateIndex < rates.length) rate = rates[rateIndex];
      final len = ((data[i + 3] & 0x03) << 11) | (data[i + 4] << 3) | (data[i + 5] >> 5);
      if (len < 7) break;
      frames += (data[i + 6] & 0x03) + 1; // raw data blocks in this frame
      i += len;
    }
    if (rate == 0) return Duration.zero;
    return Duration(microseconds: (frames * 1024 * 1000000 / rate).round());
  }

  /// Dispose services
  void dispose() {
    _recorder?.closeRecorder();
    _player?.closePlayer();
    _recorder = null;
    _player = null;
    _isPlayerInitialized = false;
  }
}
