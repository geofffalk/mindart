import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'beastie.dart';
import 'beastie_figure.dart';
import 'balloon_screen.dart';
import 'beastie_parts.dart';
import 'checkin_screen.dart';
import 'maker_screen.dart';
import 'my_book_screen.dart';
import 'where_screen.dart';
import 'worry_screen.dart';

/// Inner Beasties' colours: a warm page, near-black ink, bright accents.
class KidsColours {
  static const page = Color(0xFFFFF1DC);
  static const card = Color(0xFFFFFFFF);
  static const ink = Color(0xFF1C1B22);
  static const soft = Color(0xFF55536A);
  static const go = Color(0xFFFF6B4A);
}

TextStyle kidsHeading(double size) =>
    GoogleFonts.outfit(fontSize: size, fontWeight: FontWeight.w700, color: KidsColours.ink, height: 1.1);
TextStyle kidsBody(double size, {Color colour = KidsColours.ink, FontWeight weight = FontWeight.w600}) =>
    GoogleFonts.outfit(fontSize: size, fontWeight: weight, color: colour, height: 1.3);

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
        scaffoldBackgroundColor: KidsColours.page,
        colorScheme: ColorScheme.fromSeed(seedColor: KidsColours.go, surface: KidsColours.page),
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
      _buddy = cast.any((b) => b.id == saved) ? saved : (cast.isEmpty ? null : cast.first.id);
    });
  }

  Future<void> _pick(String id) async {
    setState(() => _buddy = id);
    (await SharedPreferences.getInstance()).setString('kids_buddy', id);
  }

  Future<void> _make(BeastieRecipe? editing) async {
    final made = await Navigator.of(context).push<Beastie>(MaterialPageRoute(builder: (_) => MakerScreen(editing: editing)));
    await _load();
    if (made != null) await _pick(made.id);
    if (mounted && _chosen == null && _cast.isNotEmpty) await _pick(_cast.first.id);
  }

  Beastie? get _chosen => _cast.where((b) => b.id == _buddy).firstOrNull;

  @override
  Widget build(BuildContext context) {
    final chosen = _chosen;
    VoidCallback? open(Widget Function(Beastie) screen) => chosen == null
        ? null
        : () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => screen(chosen)));
    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(22, 24, 22, 32),
          children: [
            Text('Inner Beasties', style: kidsHeading(36)),
            const SizedBox(height: 4),
            Text('Pick your beastie for today.', style: kidsBody(18, colour: KidsColours.soft)),
            const SizedBox(height: 16),
            // the cast, the child's own, and Make one; scrolls sideways
            SizedBox(
              height: 178,
              child: ListView(
                scrollDirection: Axis.horizontal,
                clipBehavior: Clip.none,
                children: [
                  for (final (i, b) in _cast.indexed)
                    Padding(
                      padding: const EdgeInsets.only(right: 10),
                      child: SizedBox(
                        width: 112,
                        child: _BuddyCard(
                          beastie: b,
                          label: 'Beastie ${i + 1}',
                          chosen: b.id == _buddy,
                          onTap: () => _pick(b.id),
                          // their own: held, it opens to change
                          onLongPress: b.recipe == null ? null : () => _make(b.recipe),
                        ),
                      ),
                    ),
                  SizedBox(width: 112, child: _MakeCard(onTap: () => _make(null))),
                ],
              ),
            ),
            const SizedBox(height: 28),
            Text('What shall we do?', style: kidsHeading(26)),
            const SizedBox(height: 12),
            _Exercise(
              title: 'Beastie check-in',
              blurb: 'How is your beastie feeling? Show where it is.',
              minutes: 2,
              onTap: open((b) => CheckInScreen(beastie: b)),
            ),
            _Exercise(
              title: WhereScreen.title,
              blurb: 'Lots of feelings, lots of pens.',
              minutes: 5,
              onTap: open((b) => WhereScreen(beastie: b)),
            ),
            _Exercise(
              title: WorryScreen.title,
              blurb: 'Draw the worry, shrink it, let it go.',
              minutes: 7,
              onTap: open((b) => WorryScreen(beastie: b)),
            ),
            _Exercise(
              title: BalloonScreen.title,
              blurb: 'Breathe with your beastie.',
              minutes: 1,
              onTap: open((b) => BalloonScreen(beastie: b)),
            ),
            const SizedBox(height: 8),
            SizedBox(
              height: 58,
              child: OutlinedButton.icon(
                key: const ValueKey('my-book'),
                onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const MyBookScreen())),
                icon: const Icon(Icons.menu_book_rounded, color: KidsColours.ink, size: 28),
                label: Text('My book', style: kidsBody(20, weight: FontWeight.w700)),
                style: OutlinedButton.styleFrom(
                  backgroundColor: KidsColours.card,
                  side: const BorderSide(color: KidsColours.ink, width: 2),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(29)),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _BuddyCard extends StatelessWidget {
  final Beastie beastie;
  /// For screen readers only: the beasties have no names (a name says who
  /// they are, which is the child's to decide).
  final String label;
  final bool chosen;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;
  const _BuddyCard({required this.beastie, required this.label, required this.chosen, required this.onTap, this.onLongPress});

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: chosen,
      label: label,
      child: GestureDetector(
        onTap: onTap,
        onLongPress: onLongPress,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.fromLTRB(6, 10, 6, 10),
          decoration: BoxDecoration(
            color: KidsColours.card,
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: chosen ? KidsColours.go : const Color(0xFFF0DEC2), width: chosen ? 4 : 2),
          ),
          child: Column(children: [
            SizedBox(
              height: 150,
              child: IgnorePointer(child: BeastieFigure(beastie: beastie)),
            ),
          ]),
        ),
      ),
    );
  }
}

/// Make your own beastie.
class _MakeCard extends StatelessWidget {
  final VoidCallback onTap;
  const _MakeCard({required this.onTap});

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: 'Make a beastie',
        excludeSemantics: true,
        child: GestureDetector(
          key: const ValueKey('make-beastie'),
          onTap: onTap,
          child: Container(
            decoration: BoxDecoration(
              color: KidsColours.card,
              borderRadius: BorderRadius.circular(22),
              border: Border.all(color: KidsColours.ink, width: 2),
            ),
            child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
              const Icon(Icons.add_rounded, size: 48, color: KidsColours.ink),
              const SizedBox(height: 4),
              Text('Make one', style: kidsBody(17, weight: FontWeight.w700)),
            ]),
          ),
        ),
      );
}

class _Exercise extends StatelessWidget {
  final String title, blurb;
  final int minutes;
  final VoidCallback? onTap;
  const _Exercise({required this.title, required this.blurb, required this.minutes, this.onTap});

  @override
  Widget build(BuildContext context) {
    final ready = onTap != null;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Opacity(
        opacity: ready ? 1 : 0.45,
        child: Material(
          color: KidsColours.card,
          borderRadius: BorderRadius.circular(22),
          child: InkWell(
            borderRadius: BorderRadius.circular(22),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
              child: Row(children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(title, style: kidsHeading(22)),
                    const SizedBox(height: 2),
                    Text(ready ? blurb : '$blurb  (coming soon)', style: kidsBody(15, colour: KidsColours.soft)),
                  ]),
                ),
                Text('$minutes min', style: kidsBody(15, colour: KidsColours.soft)),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}
