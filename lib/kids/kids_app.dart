import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'beastie.dart';
import 'beastie_carousel.dart';
import 'balloon_screen.dart';
import 'beastie_parts.dart';
import 'checkin_screen.dart';
import 'kids_widgets.dart';
import 'kids_paper.dart';
import 'maker_screen.dart';
import 'my_book_screen.dart';
import 'where_screen.dart';
import 'worry_screen.dart';

/// Inner Beasties' colours: a warm page, near-black ink, bright accents.
/// On warm paper (kids_paper.dart): soft ink words, white cards and chips
/// that stand a little off the page, and a coral for going on.
class KidsColours {
  /// Behind dialogs and sheets.
  static const page = Color(0xFFFFF6E8);

  /// Cards, chips and quiet buttons: white, standing off the paper.
  static const card = Color(0xFFFFFFFF);

  /// Words and lines.
  static const ink = Color(0xFF2A2433);
  static const soft = Color(0xFF6B6580);
  static const go = Color(0xFFFF6B4A);

  /// Paper (drawings sit on it) and the ink on paper.
  static const paper = Color(0xFFFFFFFF);
  static const paperInk = Color(0xFF2A2433);

  /// The faces of chips and quiet buttons (over a base).
  static const glass = Color(0xFFFFFFFF);

  /// The solid "sticker" edge under cards, chips and quiet buttons.
  static const edge = Color(0xFFE8D6BC);
}

TextStyle kidsHeading(double size) => GoogleFonts.outfit(
    fontSize: size,
    fontWeight: FontWeight.w700,
    color: KidsColours.ink,
    height: 1.1);
TextStyle kidsBody(double size,
        {Color colour = KidsColours.ink,
        FontWeight weight = FontWeight.w600}) =>
    GoogleFonts.outfit(
        fontSize: size, fontWeight: weight, color: colour, height: 1.3);

/// Inner Beasties, the children's app: its own home and exercises on the
/// shared engine (drawing tools, journal). Offline, no accounts, no AI.
class KidsApp extends StatelessWidget {
  const KidsApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Inner Beasties',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        // every page is see-through onto its own copy of the warm paper
        // (the same everywhere, so changing page never jumps)
        scaffoldBackgroundColor: Colors.transparent,
        colorScheme: ColorScheme.fromSeed(
            seedColor: KidsColours.go, surface: KidsColours.page),
        pageTransitionsTheme: const PageTransitionsTheme(builders: {
          TargetPlatform.android: KidsPaperTransitionsBuilder(),
          TargetPlatform.iOS: KidsPaperTransitionsBuilder(),
        }),
        useMaterial3: true,
      ),
      home: const KidsHome(),
    );
  }
}

class KidsHome extends StatefulWidget {
  const KidsHome({super.key});

  @override
  State<KidsHome> createState() => _KidsHomeState();
}

class _KidsHomeState extends State<KidsHome> {
  List<Beastie> _cast = const [];
  String? _buddy;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final cast = [...await Beastie.load(), ...await Beastie.loadMade()];
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() {
      _cast = cast;
      final saved = prefs.getString('kids_buddy');
      // (one that's no longer here, e.g. from the old cast: the first)
      _buddy = cast.any((b) => b.id == saved)
          ? saved
          : (cast.isEmpty ? null : cast.first.id);
    });
  }

  Future<void> _pick(String id) async {
    setState(() => _buddy = id);
    (await SharedPreferences.getInstance()).setString('kids_buddy', id);
  }

  Future<void> _make(BeastieRecipe? editing) async {
    final made = await Navigator.of(context).push<Beastie>(
        MaterialPageRoute(builder: (_) => MakerScreen(editing: editing)));
    await _load();
    if (made != null) await _pick(made.id);
    if (mounted && _chosen == null && _cast.isNotEmpty)
      await _pick(_cast.first.id);
  }

  Beastie? get _chosen => _cast.where((b) => b.id == _buddy).firstOrNull;

  @override
  Widget build(BuildContext context) {
    final chosen = _chosen;
    VoidCallback? open(Widget Function(Beastie) screen) => chosen == null
        ? null
        : () => Navigator.of(context)
            .push(MaterialPageRoute(builder: (_) => screen(chosen)));
    final selected = math.max(0, _cast.indexWhere((b) => b.id == _buddy));
    return Scaffold(
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, box) => ListView(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 28),
            children: [
              Text('Inner Beasties',
                  textAlign: TextAlign.center, style: kidsHeading(34)),
              const SizedBox(height: 2),
              Text('Swipe to pick your beastie for today.',
                  textAlign: TextAlign.center,
                  style: kidsBody(16, colour: KidsColours.soft)),
              SizedBox(
                height: math.max(260.0, box.maxHeight * 0.42),
                child: _cast.isEmpty
                    ? const SizedBox()
                    : BeastieCarousel(
                        beasties: _cast,
                        selected: selected,
                        onSelect: (i) => _pick(_cast[i].id),
                        onMake: () => _make(null),
                        onHold: (b) => _make(b.recipe),
                      ),
              ),
              const SizedBox(height: 30),
              // the exercises, two by two
              GridView.count(
                crossAxisCount: 2,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                mainAxisSpacing: 12,
                crossAxisSpacing: 12,
                childAspectRatio: 1.1,
                children: [
                  _Exercise(
                    title: 'Beastie check-in',
                    icon: Icons.waving_hand_rounded,
                    minutes: 2,
                    onTap: open((b) => CheckInScreen(beastie: b)),
                  ),
                  _Exercise(
                    title: WhereScreen.title,
                    icon: Icons.map_rounded,
                    minutes: 5,
                    onTap: open((b) => WhereScreen(beastie: b)),
                  ),
                  _Exercise(
                    title: WorryScreen.title,
                    icon: Icons.cloud_rounded,
                    minutes: 7,
                    onTap: open((b) => WorryScreen(beastie: b)),
                  ),
                  _Exercise(
                    title: BalloonScreen.title,
                    icon: Icons.air_rounded,
                    minutes: 1,
                    onTap: open((b) => BalloonScreen(beastie: b)),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              KidsButton(
                key: const ValueKey('my-book'),
                label: 'My book',
                quiet: true,
                onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const MyBookScreen())),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// An exercise: a white tile standing off the paper, with its picture and
/// name; it dips
/// when pressed.
class _Exercise extends StatefulWidget {
  final String title;
  final IconData icon;
  final int minutes;
  final VoidCallback? onTap;
  const _Exercise(
      {required this.title,
      required this.icon,
      required this.minutes,
      this.onTap});

  @override
  State<_Exercise> createState() => _ExerciseState();
}

class _ExerciseState extends State<_Exercise> {
  bool _down = false;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: widget.title,
        excludeSemantics: true,
        child: GestureDetector(
          onTapDown: (_) => setState(() => _down = true),
          onTapCancel: () => setState(() => _down = false),
          onTapUp: (_) => setState(() => _down = false),
          onTap: widget.onTap == null
              ? null
              : () {
                  HapticFeedback.lightImpact();
                  widget.onTap!();
                },
          child: AnimatedScale(
            scale: _down ? 0.95 : 1,
            duration: Duration(milliseconds: _down ? 90 : 220),
            curve: _down ? Curves.easeOut : Curves.easeOutBack,
            child: Container(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
              decoration: BoxDecoration(
                color: KidsColours.card,
                borderRadius: BorderRadius.circular(24),
                boxShadow: const [BoxShadow(color: KidsColours.edge, offset: Offset(0, 5))],
              ),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: const BoxDecoration(color: KidsColours.go, shape: BoxShape.circle),
                  child: Icon(widget.icon, color: Colors.white, size: 24),
                ),
                const Spacer(),
                Text(widget.title, maxLines: 2, style: kidsBody(17, weight: FontWeight.w700)),
                Text('${widget.minutes} min', style: kidsBody(13, colour: KidsColours.soft)),
              ]),
            ),
          ),
        ),
      );
}
