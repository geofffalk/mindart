import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../breathe/boxes.dart';
import '../breathe/boxes_screen.dart';
import '../breathe/open_breathing.dart';
import '../breathe/rose.dart';
import '../breathe/rose_screen.dart';
import '../games/beastie_drift.dart';
import '../games/beastie_painter.dart';
import '../games/breath_way.dart';
import '../games/breeze.dart';
import '../games/breeze_screen.dart';
import '../games/cave_flight.dart';
import '../games/cave_screen.dart';
import '../games/diver.dart';
import '../games/diver_painter.dart';
import '../games/diver_screen.dart';
import '../games/drift_painter.dart';
import '../games/star_drift.dart';
import '../glasses/glasses.dart';
import 'beastie.dart';
import 'beastie_figure.dart';
import 'kids_app.dart';
import 'kids_widgets.dart';

/// The breathing games, led by the breathing glasses and nothing else (user:
/// not playable by finger): the same games as in Inner Lands. Without the
/// glasses, the way to connect them.
class KidsGamesScreen extends StatefulWidget {
  const KidsGamesScreen({super.key});

  static const title = 'Breathing games';

  @override
  State<KidsGamesScreen> createState() => _KidsGamesScreenState();
}

class _KidsGamesScreenState extends State<KidsGamesScreen> {
  Beastie? _beastie;

  @override
  void initState() {
    super.initState();
    Beastie.load().then((c) {
      if (mounted) setState(() => _beastie = c.where((b) => b.id == 'bat').firstOrNull);
    });
    // (the pictures on the cards)
    FeelingSheet.load().then((_) {
      if (mounted) setState(() {});
    });
  }

  /// A game, in this app's own letters.
  Widget _dressed(Widget game) => Builder(builder: (context) {
        final t = Theme.of(context);
        return Theme(data: t.copyWith(textTheme: GoogleFonts.outfitTextTheme(t.textTheme)), child: game);
      });

  void _open(Widget game, {bool holds = false}) => openBreathing(context, holds: holds, page: _dressed(game));

  List<Widget> _cards() => [
        for (final (id, name, colour, picture, open) in <(String, String, Color, CustomPainter, VoidCallback)>[
          ('treasure', 'Treasure Dive', const Color(0xFFA6D1F6), _Peeks.dive, () => _open(const DiverScreen())),
          ('rescue', 'Beastie Rescue', const Color(0xFFB9E4DE), _Peeks.rescue, () => _open(const DiverScreen(rescue: true))),
          // (the flights have a word on holds of their own)
          ('beasties', 'Beastie Drift', const Color(0xFFFFDC7D), _Peeks.beasties, () => _open(const CaveScreen(beasties: true))),
          ('star', 'Star Drift', const Color(0xFFC4B7F3), _Peeks.star, () => _open(const CaveScreen(drift: true))),
          ('cave', 'Cave Flight', const Color(0xFFFFBF94), _Peeks.cave, () => _open(const CaveScreen())),
          ('rose', 'Rose Window', const Color(0xFFF7C1D9), _Peeks.rose, () => _open(const RoseScreen(), holds: true)),
          ('boxes', 'Breath Boxes', const Color(0xFFD6E8B4), _Peeks.boxes, () => _open(const BoxesScreen(), holds: true)),
          ('breeze', 'Barely a Breeze', const Color(0xFFCFD8F7), _Peeks.breeze, () => _open(const BreezeScreen())),
        ])
          KidsCard(key: ValueKey('game-$id'), title: name, colour: colour, onTap: open, picture: _Peek(picture, tall: id == 'treasure' || id == 'rescue' ? 420 : 340)),
      ];

  @override
  Widget build(BuildContext context) {
    final g = Glasses.instance;
    return Scaffold(
      body: SafeArea(
        child: Column(children: [
          const KidsTopBar(KidsGamesScreen.title),
          Expanded(
            child: g == null ? _connect(null) : ListenableBuilder(listenable: g, builder: (context, _) => g.present ? _games(g) : _connect(g)),
          ),
        ]),
      ),
    );
  }

  Widget _games(Glasses g) => LayoutBuilder(builder: (context, box) {
        const gap = 14.0;
        final w = box.maxWidth.clamp(0.0, 620.0), across = w >= 560 ? 3 : 2;
        final cardW = (w - 40 - gap * (across - 1)) / across;
        final words = !g.connected
            ? 'Looking for your glasses again…'
            : g.nosePieceFaint
                ? Glasses.moveNosePiece
                : 'Your breath plays these. Slow and gentle is best.';
        return Center(
          child: SizedBox(
            width: w,
            child: ListView(padding: const EdgeInsets.fromLTRB(20, 4, 20, 24), children: [
              Text(words, textAlign: TextAlign.center, style: kidsBody(17, colour: KidsColours.soft)),
              const SizedBox(height: 14),
              Wrap(spacing: gap, runSpacing: gap, children: [
                for (final c in _cards()) SizedBox(width: cardW, height: cardW * 0.98, child: c),
              ]),
              const SizedBox(height: 18),
              Center(child: KidsLink(key: const ValueKey('glasses-off'), label: 'Stop using the glasses', onTap: () => g.setEnabled(false))),
            ]),
          ),
        );
      });

  /// Turned on only here (which is when the phone asks about Bluetooth).
  Widget _connect(Glasses? g) {
    final on = g?.enabled ?? false;
    final (big, small) = !on
        ? (
            'These games are played with breathing glasses',
            'They feel your breath, and your breath does the playing. Got a pair? Ask a grown-up to help you connect them.'
          )
        : g!.bluetoothOff
            ? ('Bluetooth is off', 'Ask a grown-up to turn it on in the settings.')
            : ('Looking for your glasses…', 'Switch them on, and keep them close by.');
    return LayoutBuilder(
      builder: (context, box) => SingleChildScrollView(
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: box.maxHeight),
          child: Center(
            child: SizedBox(
              width: box.maxWidth.clamp(0.0, 460.0),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(28, 8, 28, 24),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  SizedBox(
                    height: (box.maxHeight * 0.4).clamp(120.0, 320.0),
                    child: switch (_beastie) { final b? => CornerBeastie(beastie: b, alignment: Alignment.bottomCenter), _ => null },
                  ),
                  const SizedBox(height: 20),
                  Text(big, textAlign: TextAlign.center, style: kidsHeading(25)),
                  const SizedBox(height: 10),
                  Text(small, textAlign: TextAlign.center, style: kidsBody(17, colour: KidsColours.soft)),
                  const SizedBox(height: 24),
                  if (g != null)
                    KidsButton(
                      key: const ValueKey('glasses-connect'),
                      label: on ? 'Stop looking' : 'Connect my glasses',
                      quiet: on,
                      onTap: () => g.setEnabled(!on),
                    ),
                ]),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A look into a game, on its card.
class _Peek extends StatelessWidget {
  final CustomPainter painter;

  /// How tall a screen it is drawn as (the shorter, the larger it all looks).
  final double tall;
  const _Peek(this.painter, {this.tall = 340});

  @override
  Widget build(BuildContext context) => ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: ColoredBox(
          color: const Color(0xFFF3F8FD),
          child: LayoutBuilder(
            // (drawn as on a small screen, and shrunk)
            builder: (context, box) => FittedBox(
              child: SizedBox(
                width: tall * box.maxWidth / box.maxHeight,
                height: tall,
                child: RepaintBoundary(child: CustomPaint(painter: painter)),
              ),
            ),
          ),
        ),
      );
}

/// The games part-way through, each played a little by an even breath.
class _Peeks {
  static T _flown<T extends BreathFlight>(T f, double seconds) {
    const dt = 0.05;
    for (var t = 0.0; t < seconds; t += dt) {
      // (box breathing)
      final u = t % 16;
      f.tick(dt, u < 8, stroke: u < 4 ? 1 : u < 8 || u >= 12 ? 0 : -1);
    }
    f.safeUntil = 0;
    return f;
  }

  static T _dived<T extends BreathDive>(T d, double metres) {
    const dt = 0.05;
    for (var t = 0.0; t < 90 && d.depth < metres; t += dt) {
      final inward = t % 6 < 2.5 && d.part != DiverPart.diving;
      d.tick(dt, inward, breathingOut: !inward);
    }
    return d;
  }

  static final _open = JourneyLevel.of(3);
  static final CustomPainter dive = DiverPainter(_dived(Diver(seed: 3), 9), const [], fullness: 0.4, shine: 0, paper: false);
  static final CustomPainter rescue = DiverPainter(_dived(BeastieRescue(seed: 3), 6), const [], fullness: 0.4, shine: 0, paper: false);
  static final CustomPainter star = DriftPainter(_flown(StarDrift(seed: 5, level: _open), 21), 0, paper: true, water: false);
  static final CustomPainter cave = CavePainter(_flown(CaveFlight(_open, seed: 5), 21), const [], 0, paper: true, water: false);
  static CustomPainter get beasties => BeastiePainter(_beasties, 0, paper: true);
  static final _beasties = _flown(BeastieDrift(seed: 5, level: _open), 21);
  static final CustomPainter rose = RosePainter(
      RoseWindow(JourneyLevel.of(1))..lights.setAll(0, [for (var i = 0; i < RoseWindow.total; i++) i % 5 == 4 ? 0.7 : 1.0]),
      time: 1,
      paper: true,
      art: true);
  static final CustomPainter boxes = BoxesPainter(
      BoxDrawing()..done.addAll([for (var i = 0; i < 9; i++) BreathBox.drawn(4 + (i % 3) * 0.5, 1, 1, 1, 1)]), 9,
      paper: true, art: true);
  static final CustomPainter breeze = BreezePainter(Breeze(BreezeThing.dandelion), paper: true);
}
