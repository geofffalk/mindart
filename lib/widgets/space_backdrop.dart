import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import '../config/flavor.dart';

/// Inner Lands' living backdrop. In Space: a starfield everywhere; in the meditations
/// also the nebula sky above a horizon of misty ridges
/// (tool/gen_space_backdrop.py). Each layer drifts very slowly left at its
/// own speed (nearer = faster) for depth, repeating seamlessly. In Deep Blue:
/// deep, clear blue water (shaders/deep_water.frag): shafts of light from
/// the surface, specks drifting, and in the meditations the seabed's dunes
/// far below.
///
/// Every page has its own copy (see [SpaceBackdropTransitionsBuilder]), all
/// driven by one shared clock, so moving between pages never jumps.
class SpaceBackdrop extends StatefulWidget {
  final Widget child;

  /// The meditations' full scene: nebula sky and misty horizon. Otherwise
  /// (menus, Settings, Journal...) just the starfield.
  final bool landscape;
  const SpaceBackdrop({super.key, required this.child, this.landscape = false});

  /// The starfield, everywhere.
  static const _starLayers = {'space_stars_far', 'space_stars_near'};

  /// Back to front, with seconds per full tile width (larger = slower).
  /// Very slow, with only a little difference between layers: a gentle
  /// sense of depth, not a scrolling effect.
  static const layers = <(String, double)>[
    ('space_nebula', 1500),
    ('space_stars_far', 1300),
    ('space_stars_near', 1100),
    ('space_ridge_far', 1200),
    ('space_ridge_mid', 1000),
    ('space_ridge_near', 850),
  ];

  /// The deep night-blue behind everything.
  static const top = Color(0xFF111A28);
  static const bottom = Color(0xFF070A11);

  /// One clock for every copy, so all pages show the same moment.
  static final Stopwatch _clock = Stopwatch()..start();
  static final _images = <String, ui.Image>{};
  static Future<void>? _loading;

  static Future<void> _load() => _loading ??= Future.wait([
        for (final (name, _) in layers) _loadLayer(name),
        _loadWater(),
      ]);

  static ui.FragmentProgram? _water;
  static Future<void> _loadWater() async {
    try {
      _water = await ui.FragmentProgram.fromAsset('shaders/deep_water.frag');
    } catch (_) {}
  }

  static Future<void> _loadLayer(String name) async {
    try {
      final data = await rootBundle.load('assets/images/innerlands/$name.png');
      final codec = await ui.instantiateImageCodec(data.buffer.asUint8List());
      _images[name] = (await codec.getNextFrame()).image;
    } catch (_) {
      // flavour-only assets: missing in Mind Art and in tests
    }
  }

  /// Loads the layers (once).
  static Future<void> load() => _load();

  /// The backdrop at [seconds] on its clock, filling [size]: also drawn
  /// into shared story videos (with their own clock).
  static void paintScene(Canvas canvas, Size size, double seconds, {bool landscape = false}) {
    final rect = Offset.zero & size;
    final water = _water;
    if (Look.water && water != null) {
      final s = water.fragmentShader()
        ..setFloat(0, size.width)
        ..setFloat(1, size.height)
        ..setFloat(2, seconds)
        ..setFloat(3, landscape ? 1 : 0);
      canvas.drawRect(rect, Paint()..shader = s);
      return;
    }
    canvas.drawRect(
      rect,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [top, bottom],
        ).createShader(rect),
    );
    final paint = Paint()..filterQuality = FilterQuality.medium;
    // square tiles at the screen's height, repeated sideways, drifting left
    final tile = size.height;
    for (final (name, period) in layers) {
      if (!landscape && !_starLayers.contains(name)) continue;
      final img = _images[name];
      if (img == null) continue;
      final src = Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble());
      final shift = (seconds / period) % 1.0 * tile;
      for (var x = -shift; x < size.width; x += tile) {
        canvas.drawImageRect(img, src, Rect.fromLTWH(x, 0, tile, tile), paint);
      }
    }
  }

  @override
  State<SpaceBackdrop> createState() => _SpaceBackdropState();
}

class _SpaceBackdropState extends State<SpaceBackdrop> with SingleTickerProviderStateMixin {
  final _time = ValueNotifier<double>(0);
  late final Ticker _ticker;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker((_) => _time.value = SpaceBackdrop._clock.elapsedMicroseconds / 1e6)..start();
    SpaceBackdrop._load().then((_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _ticker.dispose();
    _time.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        RepaintBoundary(child: CustomPaint(painter: _BackdropPainter(_time, widget.landscape))),
        widget.child,
      ],
    );
  }
}

class _BackdropPainter extends CustomPainter {
  final ValueListenable<double> time;
  final bool landscape;
  _BackdropPainter(this.time, this.landscape) : super(repaint: time);

  @override
  void paint(Canvas canvas, Size size) => SpaceBackdrop.paintScene(canvas, size, time.value, landscape: landscape);

  @override
  bool shouldRepaint(_BackdropPainter old) => old.landscape != landscape;
}

/// Gives every Inner Lands page its own [SpaceBackdrop] (pages themselves
/// are transparent), inside the platform's usual page transition.
class SpaceBackdropTransitionsBuilder extends PageTransitionsBuilder {
  final PageTransitionsBuilder inner;
  const SpaceBackdropTransitionsBuilder(this.inner);

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) =>
      inner.buildTransitions(route, context, animation, secondaryAnimation, SpaceBackdrop(child: child));
}
