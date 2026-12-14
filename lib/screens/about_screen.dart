import 'package:flutter/material.dart';

import '../config/flavor.dart';

import '../config/theme.dart';

/// About Mind Art: Transformative Mindfulness Methods and Dekyi-Lee
/// Oldershaw.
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
                    'About ${Flavor.appName}',
                    style: text.displayMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                      color: AppTheme.inkText,
                    ),
                  ),
                  const SizedBox(height: 16),
                  para('${Flavor.appName} brings together meditation with artistic expression. It is '
                      'based on Transformative Mindfulness Methods, developed by '
                      'Dekyi-Lee Oldershaw, and every meditation in the app is written '
                      'and narrated by her.'),
                  const SizedBox(height: 14),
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
                  para('In ${Flavor.appName} you bring your attention to an area of your body, '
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

/// Opens About Mind Art as a page of its own (with a back arrow).
void openAbout(BuildContext context) {
  Navigator.of(context).push(MaterialPageRoute(
    builder: (_) => Scaffold(
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        foregroundColor: AppTheme.inkText,
        systemOverlayStyle: AppTheme.statusBarStyle,
      ),
      body: const AboutScreen(),
    ),
  ));
}
