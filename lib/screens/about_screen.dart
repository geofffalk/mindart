import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:youtube_player_iframe/youtube_player_iframe.dart';

import '../config/theme.dart';

/// About Mind Art: Transformative Mindfulness Methods and Dekyi-Lee
/// Oldershaw, with her interview video.
class AboutScreen extends StatelessWidget {
  const AboutScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final body = text.bodyLarge?.copyWith(color: AppTheme.inkText, height: 1.5);
    final heading = text.headlineMedium?.copyWith(
      fontWeight: FontWeight.w600,
      color: AppTheme.inkText,
    );

    Widget para(String s) => Padding(
          padding: const EdgeInsets.only(bottom: 14),
          child: Text(s, style: body),
        );

    return Container(
      decoration: BoxDecoration(
        gradient: AppTheme.getBackgroundGradient(AppTheme.current),
        image: AppTheme.paperTextureFor(context),
      ),
      child: SafeArea(
        child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(24, 20, 24, 32),
            // comfortable line length when the screen is wide (landscape)
            child: Center(
                child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 640),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'About Mind Art',
                    style: text.displayMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                      color: AppTheme.inkText,
                    ),
                  ),
                  const SizedBox(height: 16),
                  para('Mind Art brings together meditation with artistic expression. It is '
                      'based on Transformative Mindfulness Methods, developed by '
                      'Dekyi-Lee Oldershaw, and every meditation in the app is written '
                      'and narrated by her.'),
                  const SizedBox(height: 4),
                  const _InterviewVideo(),
                  const SizedBox(height: 28),
                  Text('Transformative Mindfulness', style: heading),
                  const SizedBox(height: 10),
                  para('Transformative Mindfulness Methods are simple, compassionate '
                      'self-healing practices. They begin with gentle awareness and '
                      'acceptance of what you are experiencing, including what you '
                      'feel in your body. They then look beneath it to the thoughts '
                      'and feelings that contribute to it, and transform these simply '
                      'and kindly.'),
                  para('The methods are adapted from contemplative practices more than '
                      '2,500 years old, and are designed to be universal: open to '
                      'anyone, of any belief or background, and simple enough for most '
                      'ages. They have been used by parents, educators, caregivers and '
                      'health professionals in more than 13 countries.'),
                  para('In Mind Art you bring your attention to an area of your body, '
                      'explore the sensation there (its size, shape, colour and '
                      'texture) and give it form by drawing it. Drawing again later '
                      'lets you see how it has changed.'),
                  const SizedBox(height: 14),
                  Text('Dekyi-Lee Oldershaw', style: heading),
                  const SizedBox(height: 10),
                  para('Dekyi-Lee has spent more than 30 years developing mindfulness '
                      'and Universal Education programmes, and training the people who '
                      'teach them.'),
                  para('After a first career as an international-level kayaker and '
                      'coach, she trained and taught at the Findhorn Foundation in '
                      'Scotland, then became a student of His Holiness the Dalai Lama '
                      'and spent seven years as a Buddhist nun. She went on to develop '
                      'Transformative Mindfulness Methods, and has trained practitioners '
                      'internationally, including healthcare professionals at the '
                      'University of Florence and through the University of Toronto\'s '
                      'Applied Mindfulness Meditation programme, of which she was '
                      'co-director.'),
                  para('With Alison Murdoch she co-founded the 16 Guidelines for Life '
                      'programme and co-wrote the book of the same name.'),
                  const SizedBox(height: 18),
                  Text(
                    'Meditations written and narrated by Dekyi-Lee Oldershaw.\n'
                    'Copyright © Dekyi-Lee Oldershaw 2026',
                    style: text.bodySmall?.copyWith(color: AppTheme.inkTextMuted, height: 1.5),
                  ),
                ],
              ),
            ))),
      ),
    );
  }
}

/// The interview video. A bundled thumbnail is shown until you tap play, so
/// nothing is loaded from YouTube unless you choose to watch.
class _InterviewVideo extends StatefulWidget {
  const _InterviewVideo();

  @override
  State<_InterviewVideo> createState() => _InterviewVideoState();
}

class _InterviewVideoState extends State<_InterviewVideo> {
  static const _videoId = '9DJ1_djKd-Q';
  YoutubePlayerController? _controller;

  void _play() {
    final controller = YoutubePlayerController.fromVideoId(
      videoId: _videoId,
      autoPlay: true,
      params: const YoutubePlayerParams(
        showFullscreenButton: false,
        strictRelatedVideos: true,
      ),
    );
    // The player only resizes itself for fullscreen; turning the screen is
    // up to the app. From the button: go landscape and hide the system bars.
    // From rotating the phone: it's already landscape, so leave rotation free
    // (rotating back exits).
    controller.setFullScreenListener((fullscreen) {
      if (fullscreen) {
        if (controller.value.fullScreenOption.locked) {
          SystemChrome.setPreferredOrientations(
              const [DeviceOrientation.landscapeLeft, DeviceOrientation.landscapeRight]);
        }
        SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
      } else {
        _restoreScreen();
      }
    });
    setState(() => _controller = controller);
  }

  /// Back to normal: any orientation, system bars visible.
  static void _restoreScreen() {
    SystemChrome.setPreferredOrientations(const []);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.manual, overlays: SystemUiOverlay.values);
    SystemChrome.setSystemUIOverlayStyle(AppTheme.statusBarStyle);
  }

  @override
  void dispose() {
    if (_controller?.value.fullScreenOption.enabled ?? false) _restoreScreen();
    _controller?.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(16);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ClipRRect(
          borderRadius: radius,
          child: AspectRatio(
            aspectRatio: 16 / 9,
            child: _controller != null
                // Fullscreen: the button under the video, rotating to
                // landscape, or swiping up; exit with the button, rotating
                // back, swiping down or Back.
                ? YoutubePlayer(
                    controller: _controller!,
                    aspectRatio: 16 / 9,
                    controlsBuilder: (context, isFullscreen) => !isFullscreen
                        ? const SizedBox.shrink()
                        : Align(
                            alignment: Alignment.topRight,
                            child: SafeArea(
                              child: Padding(
                                padding: const EdgeInsets.all(12),
                                child: Material(
                                  color: Colors.black54,
                                  shape: const CircleBorder(),
                                  child: IconButton(
                                    tooltip: 'Exit full screen',
                                    icon: const Icon(Icons.fullscreen_exit_rounded, color: Colors.white),
                                    onPressed: () => _controller!.exitFullScreen(),
                                  ),
                                ),
                              ),
                            ),
                          ),
                  )
                : Material(
                    color: Colors.black,
                    child: InkWell(
                      onTap: _play,
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          Image.asset('assets/images/about_video_thumb.jpg', fit: BoxFit.cover),
                          Container(color: Colors.black.withValues(alpha: 0.25)),
                          Center(
                            child: Container(
                              width: 68,
                              height: 68,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: AppTheme.isNeon ? AppTheme.primary : Colors.white,
                                boxShadow: const [
                                  BoxShadow(color: Colors.black38, blurRadius: 12),
                                ],
                              ),
                              child: Icon(Icons.play_arrow_rounded,
                                  size: 42, color: AppTheme.isNeon ? Colors.black : AppTheme.inkText),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
          ),
        ),
        const SizedBox(height: 8),
        if (_controller != null)
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              style: TextButton.styleFrom(
                foregroundColor: AppTheme.inkText,
                visualDensity: VisualDensity.compact,
              ),
              onPressed: () => _controller!.enterFullScreen(),
              icon: const Icon(Icons.fullscreen_rounded),
              label: const Text('Full screen'),
            ),
          ),
        Text(
          'Transformative Mindfulness: an interview with Dekyi-Lee Oldershaw',
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: AppTheme.inkText,
                fontWeight: FontWeight.w600,
              ),
        ),
        Text(
          'Foundation for Developing Compassion and Wisdom · YouTube',
          style: Theme.of(context).textTheme.bodySmall?.copyWith(color: AppTheme.inkTextSoft),
        ),
      ],
    );
  }
}
