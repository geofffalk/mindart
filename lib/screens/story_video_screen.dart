import 'dart:io';

import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';
import 'package:video_player/video_player.dart';

import '../config/theme.dart';
import '../models/saved_session.dart';
import 'gallery_screen.dart' show shareOrigin;

/// A story video saved to the Journal: plays (tap to pause), loops, and can
/// be shared.
class StoryVideoScreen extends StatefulWidget {
  final SavedSession session;
  final File video;
  const StoryVideoScreen({super.key, required this.session, required this.video});

  @override
  State<StoryVideoScreen> createState() => _StoryVideoScreenState();
}

class _StoryVideoScreenState extends State<StoryVideoScreen> {
  late final VideoPlayerController _video = VideoPlayerController.file(widget.video);
  bool _ready = false;

  @override
  void initState() {
    super.initState();
    _video.setLooping(true);
    _video.initialize().then((_) {
      if (!mounted) return;
      setState(() => _ready = true);
      _video.play();
    });
    _video.addListener(_changed);
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _video.removeListener(_changed);
    _video.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        title: Text(widget.session.displayTitle),
        actions: [
          Builder(
            builder: (b) => IconButton(
              tooltip: 'Share',
              icon: const Icon(Icons.share),
              onPressed: () {
                _video.pause();
                SharePlus.instance.share(ShareParams(
                  files: [XFile(widget.video.path, mimeType: 'video/mp4')],
                  sharePositionOrigin: shareOrigin(b),
                ));
              },
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: !_ready
            ? Center(
                // the cover while it loads
                child: widget.session.drawings.first == null
                    ? const CircularProgressIndicator()
                    : Image.memory(widget.session.drawings.first!),
              )
            : Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                child: Column(
                  children: [
                    Expanded(
                      child: Center(
                        child: AspectRatio(
                          aspectRatio: _video.value.aspectRatio,
                          child: GestureDetector(
                            key: const ValueKey('story-video'),
                            onTap: () => _video.value.isPlaying ? _video.pause() : _video.play(),
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(12),
                              child: Stack(
                                fit: StackFit.expand,
                                children: [
                                  VideoPlayer(_video),
                                  if (!_video.value.isPlaying)
                                    const Center(
                                      child: Icon(Icons.play_circle_fill, size: 72, color: Colors.white70),
                                    ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    VideoProgressIndicator(
                      _video,
                      allowScrubbing: true,
                      colors: VideoProgressColors(
                        playedColor: AppTheme.primary,
                        bufferedColor: AppTheme.primary.withValues(alpha: 0.3),
                        backgroundColor: AppTheme.inkTextMuted.withValues(alpha: 0.3),
                      ),
                    ),
                  ],
                ),
              ),
      ),
    );
  }
}
