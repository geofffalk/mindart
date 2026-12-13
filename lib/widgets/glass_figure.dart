import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

/// InnerLands' glass figure: pre-rendered turntable frames (Blender, see
/// tool/blender/render_glass_figure.py) that turn slowly, with swirling
/// mist (shaders/mist.frag) inside a body region, screen-blended over the
/// glass so it glows within it; each frame's region map keeps it in place
/// as the figure turns.
class GlassFigure extends StatefulWidget {
  /// Asset folder holding glass_000.webp... and <region>_000.png...
  final String folder;
  final int frames;

  /// The region the mist fills (its maps are <region>_###.png), or null.
  final String? region;

  /// 0 = no mist, 1 = filled; changes animate.
  final double fill;
  final Duration turn;
  final Color mistA;
  final Color mistB;

  /// Frame image size (all frames the same).
  final Size frameSize;

  const GlassFigure({
    super.key,
    required this.folder,
    this.frames = 240,
    this.region,
    this.fill = 0,
    this.turn = const Duration(seconds: 36),
    this.mistA = const Color(0xFFFF4FA3), // rose / neon pink
    this.mistB = const Color(0xFFA66BFF), // violet
    this.frameSize = const Size(600, 1100),
  });

  @override
  State<GlassFigure> createState() => _GlassFigureState();
}

class _GlassFigureState extends State<GlassFigure> with TickerProviderStateMixin {
  late final Ticker _ticker;
  Duration _elapsed = Duration.zero;
  double _dragFrames = 0;
  late final AnimationController _fill =
      AnimationController(vsync: this, duration: const Duration(seconds: 4), value: widget.fill);

  ui.FragmentShader? _shader;
  final _images = <String, ui.Image>{};
  final _loading = <String>{};

  @override
  void initState() {
    super.initState();
    _ticker = createTicker((e) => setState(() => _elapsed = e))..start();
    ui.FragmentProgram.fromAsset('shaders/mist.frag').then((p) {
      if (mounted) setState(() => _shader = p.fragmentShader());
    });
  }

  @override
  void didUpdateWidget(GlassFigure old) {
    super.didUpdateWidget(old);
    if (old.fill != widget.fill) {
      _fill.animateTo(widget.fill, curve: Curves.easeInOut);
    }
  }

  @override
  void dispose() {
    _ticker.dispose();
    _fill.dispose();
    _shader?.dispose();
    for (final i in _images.values) {
      i.dispose();
    }
    super.dispose();
  }

  /// Where in the turn we are, in frames (fractional).
  double get _position {
    final turns = _elapsed.inMicroseconds / widget.turn.inMicroseconds;
    final p = (turns * widget.frames + _dragFrames) % widget.frames;
    return p < 0 ? p + widget.frames : p;
  }

  String _glass(int i) => '${widget.folder}/glass_${i.toString().padLeft(3, '0')}.webp';
  String _map(int i) => '${widget.folder}/${widget.region}_${i.toString().padLeft(3, '0')}.png';

  /// Loads the frames around [i] and lets go of the rest (memory stays small).
  void _keepNear(int i) {
    final want = <String>{};
    for (var d = -4; d <= 14; d++) {
      final k = (i + d) % widget.frames;
      want.add(_glass(k < 0 ? k + widget.frames : k));
      if (widget.region != null) want.add(_map(k < 0 ? k + widget.frames : k));
    }
    for (final path in want) {
      if (_images.containsKey(path) || _loading.contains(path)) continue;
      _loading.add(path);
      rootBundle.load(path).then((data) async {
        final codec = await ui.instantiateImageCodec(data.buffer.asUint8List());
        final frame = await codec.getNextFrame();
        codec.dispose();
        _loading.remove(path);
        if (!mounted) {
          frame.image.dispose();
          return;
        }
        _images[path] = frame.image;
      }).catchError((Object e) {
        _loading.remove(path);
        debugPrint('Glass figure: could not load $path: $e');
      });
    }
    for (final path in _images.keys.toList()) {
      if (!want.contains(path)) _images.remove(path)!.dispose();
    }
  }

  /// The nearest frame at or before [i] that's ready (decoding can fall
  /// behind on slow devices): never show nothing.
  int? _readyAtOrBefore(int i) {
    for (var d = 0; d <= 4; d++) {
      final k = (i - d) % widget.frames;
      if (_images.containsKey(_glass(k))) return k;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final pos = _position;
    final want = pos.floor() % widget.frames;
    _keepNear(want);
    final a = _readyAtOrBefore(want) ?? want;
    var b = (a + 1) % widget.frames;
    // blend toward the next frame only when it's the one we want next and ready
    var t = a == want ? pos - pos.floor() : 0.0;
    if (!_images.containsKey(_glass(b))) {
      b = a;
      t = 0;
    }
    return AspectRatio(
      aspectRatio: widget.frameSize.width / widget.frameSize.height,
      child: GestureDetector(
        // drag sideways to turn the figure
        onHorizontalDragUpdate: (d) {
          final w = context.size?.width ?? 1;
          setState(() => _dragFrames -= d.delta.dx / w * widget.frames * 0.6);
        },
        child: AnimatedBuilder(
          animation: _fill,
          builder: (_, __) => CustomPaint(
            painter: _GlassFigurePainter(
              glassA: _images[_glass(a)],
              glassB: _images[_glass(b)],
              mapA: widget.region == null ? null : _images[_map(a)],
              mapB: widget.region == null ? null : _images[_map(b)],
              t: t,
              shader: _shader,
              time: _elapsed.inMicroseconds / 1e6,
              fill: _fill.value,
              mistA: widget.mistA,
              mistB: widget.mistB,
            ),
          ),
        ),
      ),
    );
  }
}

class _GlassFigurePainter extends CustomPainter {
  final ui.Image? glassA, glassB, mapA, mapB;
  final double t, time, fill;
  final ui.FragmentShader? shader;
  final Color mistA, mistB;

  _GlassFigurePainter({
    required this.glassA,
    required this.glassB,
    required this.mapA,
    required this.mapB,
    required this.t,
    required this.shader,
    required this.time,
    required this.fill,
    required this.mistA,
    required this.mistB,
  });

  void _image(Canvas canvas, Size size, ui.Image img, double opacity, {BlendMode blend = BlendMode.srcOver}) {
    final src = Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble());
    canvas.drawImageRect(
      img,
      src,
      Offset.zero & size,
      Paint()
        ..filterQuality = FilterQuality.medium
        ..blendMode = blend
        ..color = Color.fromRGBO(255, 255, 255, opacity),
    );
  }

  @override
  void paint(Canvas canvas, Size size) {
    // the glass: a true blend of this frame and the next, A*(1-t) + B*t, in a
    // layer of its own. (Laying B over a fully drawn A made the see-through
    // glass denser through each step and snap back at the next: flicker.)
    final a = glassA;
    final b = glassB;
    if (a != null && b != null && t > 0.005) {
      canvas.saveLayer(Offset.zero & size, Paint());
      _image(canvas, size, a, 1 - t);
      _image(canvas, size, b, t, blend: BlendMode.plus);
      canvas.restore();
    } else if (a != null) {
      _image(canvas, size, a, 1);
    }

    // the mist, glowing within it: screen-blended over the glass, so the
    // glass's own shading and edges still show through the mist
    final s = shader;
    final ma = mapA, mb = mapB ?? mapA;
    if (s != null && ma != null && mb != null && fill > 0.001) {
      var i = 0;
      void f(double v) => s.setFloat(i++, v);
      f(size.width);
      f(size.height);
      f(time);
      f(fill);
      f(t);
      for (final c in [mistA, mistB]) {
        f(c.r);
        f(c.g);
        f(c.b);
      }
      f(1 / ma.width);
      f(1 / ma.height);
      s.setImageSampler(0, ma);
      s.setImageSampler(1, mb);
      canvas.drawRect(
        Offset.zero & size,
        Paint()
          ..shader = s
          ..blendMode = BlendMode.screen,
      );
    }
  }

  @override
  bool shouldRepaint(_GlassFigurePainter old) => true;
}
