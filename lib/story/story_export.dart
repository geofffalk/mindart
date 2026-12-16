import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

import 'story_music.dart';
import 'story_painter.dart';
import 'story_plan.dart';

/// Makes the shareable files: the story as an MP4 (frames painted here,
/// encoded by the platform: MediaCodec on Android, AVAssetWriter on iOS)
/// or one clip as a PNG.
class StoryExport {
  static const _channel = MethodChannel('innerlands/story_video');
  static const fps = 30;

  /// Set to stop an export in progress.
  bool cancelled = false;

  /// The music for [plan], as stereo PCM (none if it has no music or bell).
  static Future<Int16List?> musicFor(StoryPlan plan) async {
    final bell = bellTime(plan);
    if (plan.music == StoryMusic.none && bell == null) return null;
    return compute(makeStoryMusic, StoryMusicRequest(plan.music, plan.duration, bell));
  }

  /// Writes the video; [progress] gets 0..1. Returns its path, or null if
  /// cancelled.
  Future<String?> video(StoryPlan plan, StoryAssets assets, {void Function(double)? progress}) async {
    final (w, h) = plan.format.videoSize;
    final dir = await getTemporaryDirectory();
    final name = plan.title.replaceAll(RegExp(r'[^A-Za-z0-9 _-]'), '').replaceAll(RegExp(r' +'), ' ').trim();
    final path = '${dir.path}/${name.isEmpty ? 'Story' : name} story.mp4';
    final music = await musicFor(plan);
    final frames = (plan.duration * fps).ceil();
    await _channel.invokeMethod('start', {
      'path': path,
      'width': w,
      'height': h,
      'fps': fps,
      'bitrate': (w * h * fps * 0.15).round(), // ~4 Mbit/s at 720x1280
      'pcm': music?.buffer.asUint8List(music.offsetInBytes, music.lengthInBytes),
      'sampleRate': storySampleRate,
      'channels': 2,
    });
    try {
      for (var f = 0; f < frames; f++) {
        if (cancelled) {
          await _channel.invokeMethod('cancel');
          return null;
        }
        final image = await renderStoryFrame(plan, assets, f / fps, w, h);
        final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
        image.dispose();
        await _channel.invokeMethod('frame', {'rgba': data!.buffer.asUint8List()});
        progress?.call((f + 1) / frames);
      }
      return await _channel.invokeMethod<String>('finish');
    } catch (e) {
      try {
        await _channel.invokeMethod('cancel');
      } catch (_) {}
      rethrow;
    }
  }

  /// One clip as a still picture, fully arrived (its words in), at full
  /// resolution for the format.
  static Future<String> picture(StoryPlan plan, StoryAssets assets, StoryClip clip) async {
    final (w, h) = plan.format.pictureSize;
    final image = await renderStoryFrame(plan, assets, settledTime(plan, clip), w, h);
    final png = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    final dir = await getTemporaryDirectory();
    final name = clip.name.replaceAll(RegExp(r'[^A-Za-z0-9 _-]'), '').trim();
    final file = File('${dir.path}/${name.isEmpty ? 'Picture' : name}.png');
    await file.writeAsBytes(png!.buffer.asUint8List());
    return file.path;
  }
}
