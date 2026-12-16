import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import '../services/meditation_service.dart';
import '../services/settings_service.dart';
import '../widgets/path_animation.dart';

/// Temporary (Inner Lands): the Paper look to judge before it goes into the
/// meditations: Mind Art's dotted outline on the paper, with a watercolour
/// wash (shaders/watercolour.frag) in place of the glass figure's mist,
/// travelling feet to crown, soaking the body, or pooling where you tap.
class PaperPreviewScreen extends StatefulWidget {
  const PaperPreviewScreen({super.key});

  @override
  State<PaperPreviewScreen> createState() => _PaperPreviewScreenState();
}

enum _Wash { travel, fill, pool }

class _PaperPreviewScreenState extends State<PaperPreviewScreen> with SingleTickerProviderStateMixin {
  static const _ink = Color(0xFF243B58);

  /// Pigment pairs (two colours mingling).
  static const _pigments = <String, (Color, Color)>{
    'Blue': (Color(0xFF4F86C6), Color(0xFF2F5DA8)),
    'Rose': (Color(0xFFD9798B), Color(0xFFB8456A)),
    'Ochre': (Color(0xFFE0A84E), Color(0xFFC77B30)),
    'Green': (Color(0xFF7FB68A), Color(0xFF3F8C6E)),
    'Violet': (Color(0xFF9A86C9), Color(0xFF6A58A8)),
  };

  late String _who = SettingsService().getGender();
  _Wash _wash = _Wash.travel;
  String _pigment = 'Blue';
  List<Offset> _outline = const [];
  ui.Image? _map;
  /// Soft part masks (head, trunk, legs, arms) and their pixels, to find
  /// the part a tap is in.
  ui.Image? _partsA, _partsB;
  ByteData? _partsPxA, _partsPxB;
  int _part = -1;
  ui.FragmentProgram? _program;
  final _time = ValueNotifier<double>(0);
  late final Ticker _ticker = createTicker((d) => _time.value = d.inMicroseconds / 1e6);
  Offset? _poolAt; // in the 580 x 756 body frame
  double _poolSince = 0;

  @override
  void initState() {
    super.initState();
    ui.FragmentProgram.fromAsset('shaders/watercolour.frag').then((p) {
      if (mounted) setState(() => _program = p);
    });
    _load();
    _ticker.start();
  }

  Future<void> _load() async {
    final outline = await MeditationService().loadBodyPath('body_outer', _who, const Size(580, 756));
    final data = await rootBundle.load('assets/innerlands/paper/route_$_who.png');
    final codec = await ui.instantiateImageCodec(data.buffer.asUint8List());
    final map = (await codec.getNextFrame()).image;
    Future<ui.Image> image(String name) async {
      final d = await rootBundle.load('assets/innerlands/paper/$name.png');
      return (await (await ui.instantiateImageCodec(d.buffer.asUint8List())).getNextFrame()).image;
    }

    final a = await image('parts_${_who}_a');
    final b = await image('parts_${_who}_b');
    final pa = await a.toByteData(format: ui.ImageByteFormat.rawRgba);
    final pb = await b.toByteData(format: ui.ImageByteFormat.rawRgba);
    if (!mounted) return;
    setState(() {
      _outline = outline;
      _map = map;
      _partsA = a;
      _partsB = b;
      _partsPxA = pa;
      _partsPxB = pb;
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
    return Scaffold(
      backgroundColor: const Color(0xFFF7F1E6),
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        foregroundColor: _ink,
        systemOverlayStyle: SystemUiOverlayStyle.dark,
        title: const Text('Paper figure', style: TextStyle(color: _ink)),
      ),
      body: DecoratedBox(
        decoration: const BoxDecoration(
          image: DecorationImage(image: AssetImage('assets/images/paper_texture.png'), fit: BoxFit.cover),
        ),
        child: SafeArea(
          child: Column(
            children: [
              Expanded(
                child: Center(
                  child: AspectRatio(
                    aspectRatio: 580 / 756,
                    child: LayoutBuilder(builder: (context, box) {
                      final size = box.biggest;
                      final scale = size.width / 580;
                      return GestureDetector(
                        onTapDown: (d) {
                          if (_wash != _Wash.pool) return;
                          final at = d.localPosition / scale;
                          final part = _partAt(at);
                          if (part < 0) return; // not on the body
                          setState(() {
                            _poolAt = at;
                            _part = part;
                            _poolSince = _time.value;
                          });
                        },
                        // one layer: the wash multiplies onto the paper and the figure under it
                        child: RepaintBoundary(
                          child: Stack(
                            fit: StackFit.expand,
                            children: [
                              const DecoratedBox(
                                decoration: BoxDecoration(
                                  image: DecorationImage(
                                      image: AssetImage('assets/images/paper_texture.png'), fit: BoxFit.cover),
                                ),
                              ),
                              if (_outline.isNotEmpty)
                                PathAnimation(
                                  pathPoints: _outline,
                                  progress: 1,
                                  useAbsoluteCoords: true,
                                  stroke: PencilStroke.figure,
                                  strokeColor: _ink,
                                  strokeWidth: 2.6,
                                  dotted: true,
                                  pencil: true,
                                ),
                              if (_program != null && _map != null && _partsA != null)
                                CustomPaint(
                                  painter: _WashPainter(
                                    program: _program!,
                                    map: _map!,
                                    time: _time,
                                    wash: _wash,
                                    colours: _pigments[_pigment]!,
                                    poolAt: _poolAt == null ? null : _poolAt! * scale,
                                    poolSince: _poolSince,
                                    part: _part,
                                    partsA: _partsA!,
                                    partsB: _partsB!,
                                  ),
                                ),
                            ],
                          ),
                        ),
                      );
                    }),
                  ),
                ),
              ),
              _controls(),
            ],
          ),
        ),
      ),
    );
  }

  /// The part (0-5: head, trunk, left leg, right leg, left arm, right arm)
  /// at [p] in the 580 x 756 frame, or -1 off the body.
  int _partAt(Offset p) {
    final a = _partsA, pa = _partsPxA, pb = _partsPxB;
    if (a == null || pa == null || pb == null) return -1;
    final x = (p.dx / 580 * a.width).floor(), y = (p.dy / 756 * a.height).floor();
    if (x < 0 || y < 0 || x >= a.width || y >= a.height) return -1;
    final i = (y * a.width + x) * 4;
    final v = [pa.getUint8(i), pa.getUint8(i + 1), pa.getUint8(i + 2), pb.getUint8(i), pb.getUint8(i + 1), pb.getUint8(i + 2)];
    var best = -1, most = 60;
    for (var k = 0; k < 6; k++) {
      if (v[k] > most) {
        most = v[k];
        best = k;
      }
    }
    return best;
  }

  Widget _chip(String label, bool on, VoidCallback tap) => Padding(
        padding: const EdgeInsets.only(right: 6, bottom: 6),
        child: ChoiceChip(
          label: Text(label, style: TextStyle(color: on ? Colors.white : _ink)),
          selected: on,
          selectedColor: _ink,
          backgroundColor: const Color(0xFFFFFDF8),
          checkmarkColor: Colors.white,
          side: const BorderSide(color: _ink, width: 0.8),
          onSelected: (_) => tap(),
        ),
      );

  Widget _controls() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(children: [
            _chip('Travel', _wash == _Wash.travel, () => setState(() => _wash = _Wash.travel)),
            _chip('Soak', _wash == _Wash.fill, () => setState(() => _wash = _Wash.fill)),
            _chip('Tap to pool', _wash == _Wash.pool, () => setState(() => _wash = _Wash.pool)),
            _chip(_who == 'woman' ? 'Woman' : 'Man', true, () {
              setState(() => _who = _who == 'woman' ? 'man' : 'woman');
              _load();
            }),
          ]),
          Wrap(children: [
            for (final p in _pigments.keys) _chip(p, _pigment == p, () => setState(() => _pigment = p)),
          ]),
        ],
      ),
    );
  }
}

class _WashPainter extends CustomPainter {
  final ui.FragmentProgram program;
  final ui.Image map;
  final ValueNotifier<double> time;
  final _Wash wash;
  final (Color, Color) colours;
  final Offset? poolAt;
  final double poolSince;
  final int part;
  final ui.Image partsA, partsB;

  _WashPainter({
    required this.program,
    required this.map,
    required this.time,
    required this.wash,
    required this.colours,
    required this.poolAt,
    required this.poolSince,
    required this.part,
    required this.partsA,
    required this.partsB,
  }) : super(repaint: time);

  @override
  void paint(Canvas canvas, Size size) {
    final t = time.value;
    final shader = program.fragmentShader();
    var i = 0;
    void f(double v) => shader.setFloat(i++, v);
    void colour(Color c) {
      f(c.r);
      f(c.g);
      f(c.b);
    }

    f(size.width);
    f(size.height);
    f(t);
    colour(colours.$1);
    colour(colours.$2);
    // the map covers the whole 580 x 756 frame
    f(0);
    f(0);
    f(size.width);
    f(size.height);
    // travel: feet to crown in 9 s, a pause, again
    final cycle = t % 11;
    f(wash == _Wash.travel ? (cycle / 9) * 1.25 - 0.02 : -1);
    // soak: fills over 4 s, stays
    f(wash == _Wash.fill ? (t % 14 / 4).clamp(0.0, 1.0) : 0);
    // pool: spreads from the tap over 5 s
    final at = poolAt;
    final grow = Curves.easeOutCubic.transform(((t - poolSince) / 5).clamp(0.0, 1.0));
    f(at?.dx ?? 0);
    f(at?.dy ?? 0);
    f(wash == _Wash.pool && at != null ? size.width * (0.05 + 0.2 * grow) : 0);
    f(1); // strength
    // which part the pool stays in
    for (var k = 0; k < 6; k++) {
      f(k == part ? 1 : 0);
    }
    shader.setImageSampler(0, map, filterQuality: FilterQuality.medium);
    shader.setImageSampler(1, partsA, filterQuality: FilterQuality.medium);
    shader.setImageSampler(2, partsB, filterQuality: FilterQuality.medium);
    canvas.drawRect(
      Offset.zero & size,
      Paint()
        ..shader = shader
        ..blendMode = BlendMode.multiply,
    );
  }

  @override
  bool shouldRepaint(_WashPainter old) => true;
}
