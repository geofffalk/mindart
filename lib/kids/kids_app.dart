import 'menu_acting.dart';
import 'before_after_screen.dart';
import 'pizza_screen.dart';
import 'tree_feet_screen.dart';
import 'squeeze_screen.dart';
import 'glow_screen.dart';
import 'calm_screen.dart';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';

import 'beastie.dart';
import '../services/database_service.dart';
import '../widgets/puffy.dart';
import 'balloon_screen.dart';
import 'checkin_screen.dart';
import 'kids_widgets.dart';
import 'kids_paper.dart';
import 'beastie_figure.dart';
import 'choose_beastie.dart';
import 'head_screen.dart';
import 'my_book_screen.dart';
import 'where_screen.dart';
import 'worry_screen.dart';

/// Inner Beasties' colours: a warm page, near-black ink, bright accents.
/// On warm paper (kids_paper.dart): soft ink words, white cards and chips
/// that stand a little off the page, and a coral for going on.
class KidsColours {
  /// Behind dialogs and sheets.
  static const page = Color(0xFFF5F9FD);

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
  static const edge = Color(0xFFCBD6E2);
}

TextStyle kidsHeading(double size) => kidsPop(size);

/// Headings and buttons (the chunky letters are the title's alone: user).
TextStyle kidsPop(double size, {Color colour = KidsColours.ink}) =>
    GoogleFonts.outfit(fontSize: size, fontWeight: FontWeight.w700, color: colour, height: 1.1);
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
      // the paper runs up behind the clock (Android's grey band otherwise)
      builder: (context, child) => AnnotatedRegion<SystemUiOverlayStyle>(
        value: SystemUiOverlayStyle.dark.copyWith(statusBarColor: Colors.transparent),
        child: child!,
      ),
      home: const KidsHome(),
    );
  }
}

/// The menu: the exercises and My book, each a coloured card with a little
/// living picture of what happens in it (user: attractive, now the choice of
/// beastie has moved into the exercises that need one). The colours are the
/// cards' own, never a feeling's.
class KidsHome extends StatefulWidget {
  const KidsHome({super.key});

  @override
  State<KidsHome> createState() => _KidsHomeState();
}

class _KidsHomeState extends State<KidsHome> with TickerProviderStateMixin {
  List<Beastie> _cast = const [];
  /// Who's in the crowd: a different mix each time the app opens.
  List<Beastie> _crowd = const [];
  /// (Null till loaded: the crowd appears all together, never shuffling.)
  List<Beastie>? _made;
  /// The last drawing in My book, for its cover.
  Uint8List? _latest;

  /// The pictures' slow breathing; and the cards popping up one by one.
  late final AnimationController _idle = AnimationController(vsync: this, duration: const Duration(seconds: 5))..repeat();
  late final AnimationController _in = AnimationController(vsync: this, duration: const Duration(milliseconds: 1000))
    ..forward();

  @override
  void initState() {
    super.initState();
    Beastie.load().then((c) {
      if (!mounted) return;
      setState(() {
        _cast = c;
        _crowd = [...c]..shuffle();
      });
    });
    _cover();
    _own();
  }

  /// The child's own beasties join the crowd at the top.
  Future<void> _own() async {
    final made = await Beastie.loadMade();
    if (mounted) setState(() => _made = made);
  }

  // phones stay upright (on its side there's hardly any room for a beastie);
  // tablets turn as they like
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final small = MediaQuery.sizeOf(context).shortestSide < 600;
    SystemChrome.setPreferredOrientations(small ? const [DeviceOrientation.portraitUp] : DeviceOrientation.values);
  }

  @override
  void dispose() {
    _idle.dispose();
    _in.dispose();
    super.dispose();
  }

  Future<void> _cover() async {
    try {
      final sessions = await DatabaseService().getAllSessions();
      final d = sessions.expand((s) => s.drawings).whereType<Uint8List>().firstOrNull;
      if (mounted) setState(() => _latest = d);
    } catch (_) {
      // (no book yet)
    }
  }

  Future<void> _open(Widget screen) async {
    await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => screen));
    // (perhaps a new page, or a new beastie)
    _cover();
    _own();
  }

  Beastie? _one(String id) => _cast.where((b) => b.id == id).firstOrNull;

  double get _breath => 0.5 - 0.5 * math.cos(_idle.value * 2 * math.pi);

  @override
  Widget build(BuildContext context) {
    final cards = <Widget>[
      _Card(
        title: 'Beastie check-in',
        minutes: 2,
        colour: const Color(0xFFFFBF94),
        onTap: () => _open(ChooseBeastie(title: 'Beastie check-in', exercise: (b) => CheckInScreen(beastie: b))),
        picture: _beastie('fuzz', Alignment.bottomCenter, act: MenuAct.wave),
      ),
      _Card(
        title: WhereScreen.title,
        minutes: 5,
        colour: const Color(0xFFA8E0C0),
        onTap: () => _open(ChooseBeastie(title: WhereScreen.title, exercise: (b) => WhereScreen(beastie: b))),
        // scribbled here, there and everywhere: no one place suggested
        picture: _beastie('yeti', Alignment.bottomCenter, scribbles: _scattered, act: MenuAct.pat),
      ),
      _Card(
        title: HeadScreen.title,
        minutes: 4,
        colour: const Color(0xFFFFDC7D),
        onTap: () => _open(const HeadScreen()),
        picture: HeadOutline(
          child: Stack(children: [
            for (final (i, (id, at, size, feeling)) in _inHead.indexed)
              if (_one(id) case final b?)
                Align(
                  alignment: at + Alignment(0.06 * math.sin((_idle.value + i / 3) * 2 * math.pi), 0),
                  child: FractionallySizedBox(
                    widthFactor: size,
                    heightFactor: size,
                    child: CornerBeastie(beastie: b, feeling: feeling, still: true, alignment: Alignment.center),
                  ),
                ),
          ]),
        ),
      ),
      _Card(
        title: WorryScreen.title,
        minutes: 4,
        colour: const Color(0xFFC4B7F3),
        onTap: () => _open(const WorryScreen()),
        picture: const Padding(padding: EdgeInsets.all(6), child: UnknownWorry()),
      ),
      _Card(
        title: BalloonScreen.title,
        minutes: 1,
        colour: const Color(0xFFA6D1F6),
        onTap: () => _open(ChooseBeastie(
          title: BalloonScreen.title,
          breaths: 0,
          heightFactor: 0.88,
          exercise: (b) => BalloonScreen(beastie: b),
        )),
        picture: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: _beastie('dragon', Alignment.bottomCenter, belly: _breath, act: MenuAct.belly),
        ),
      ),
      _Card(
        title: CalmPlaceScreen.title,
        minutes: 4,
        colour: const Color(0xFFB9E4DE),
        onTap: () => _open(ChooseBeastie(title: CalmPlaceScreen.title, exercise: (b) => CalmPlaceScreen(beastie: b))),
        picture: _beastie('bunny', Alignment.bottomCenter, act: MenuAct.sway),
      ),
      _Card(
        title: GlowScanScreen.title,
        minutes: 2,
        colour: const Color(0xFFFFE3A3),
        onTap: () => _open(ChooseBeastie(title: GlowScanScreen.title, exercise: (b) => GlowScanScreen(beastie: b))),
        picture: _beastie('squid', Alignment.bottomCenter, act: MenuAct.rise),
      ),
      _Card(
        title: SqueezeScreen.title,
        minutes: 2,
        colour: const Color(0xFFF7C1D9),
        onTap: () => _open(ChooseBeastie(title: SqueezeScreen.title, exercise: (b) => SqueezeScreen(beastie: b))),
        picture: _beastie('spiky', Alignment.bottomCenter, act: MenuAct.squeeze),
      ),
      _Card(
        title: TreeFeetScreen.title,
        minutes: 2,
        colour: const Color(0xFFD6E8B4),
        onTap: () => _open(ChooseBeastie(title: TreeFeetScreen.title, exercise: (b) => TreeFeetScreen(beastie: b))),
        picture: _beastie('yeti', Alignment.bottomCenter, act: MenuAct.branches),
      ),
      _Card(
        title: PizzaScreen.title,
        minutes: 4,
        colour: const Color(0xFFFFD0A8),
        onTap: () => _open(const PizzaScreen()),
        // (a plain pizza: a sample one would pair colours with feelings)
        picture: const FittedBox(child: Padding(padding: EdgeInsets.all(8), child: Text('🍕', style: TextStyle(fontSize: 80)))),
      ),
      _Card(
        title: BeforeAfterScreen.title,
        minutes: 6,
        colour: const Color(0xFFCFD8F7),
        onTap: () => _open(ChooseBeastie(title: BeforeAfterScreen.title, exercise: (b) => BeforeAfterScreen(beastie: b))),
        picture: _beastie('pigtails', Alignment.bottomCenter, act: MenuAct.present),
      ),
      _Card(
        key: const ValueKey('my-book'),
        title: 'My book',
        colour: const Color(0xFFFFB3BF),
        onTap: () => _open(const MyBookScreen()),
        picture: _BookPicture(latest: _latest),
      ),
    ];
    return Scaffold(
      body: SafeArea(
        child: LayoutBuilder(builder: (context, box) {
          const gap = 14.0;
          // (smaller than it was: more of the menu in view, user)
          final head = (box.maxHeight * 0.255).clamp(165.0, 240.0);
          final w = math.min(box.maxWidth, 620.0);
          final cardW = (w - 40 - gap) / 2;
          // three rows filling the screen when they can (a little squat, to give
          // the header air: user) ...
          final below = box.maxHeight - head - 16;
          var cardH = ((below - 2 * gap) / 3).clamp(cardW * 0.86, cardW * 1.35);
          // ... but always with the next row peeking in at the bottom (about
          // half of it), so it's plain the menu scrolls (user), unless every
          // row fits
          final rowCount = (cards.length / 2).ceil();
          final fit = (below + gap) / (cardH + gap);
          if (fit < rowCount) {
            var whole = fit.floor();
            double peeking(int n) => (below - n * gap) / (n + 0.45);
            if (fit - whole < 0.3 || fit - whole > 0.7) {
              cardH = peeking(whole);
              if (cardH < cardW * 0.8 && whole > 1) cardH = peeking(--whole);
            }
          }
          return Center(
            child: SizedBox(
              width: w,
              child: AnimatedBuilder(
                animation: Listenable.merge([_idle, _in]),
                // a soft fade at the bottom edge: more below (room at the end
                // so the last cards clear it)
                builder: (context, _) => ShaderMask(
                  blendMode: BlendMode.dstIn,
                  shaderCallback: (r) => const LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [Colors.white, Colors.white, Colors.transparent],
                    stops: [0, 0.93, 1],
                  ).createShader(r),
                  child: ListView(padding: const EdgeInsets.fromLTRB(20, 0, 20, 64), children: [
                  SizedBox(
                    height: head,
                    child: Stack(clipBehavior: Clip.none, children: [
                      Positioned(
                        left: -20,
                        right: -20,
                        top: 10,
                        bottom: 68,
                        child: AnimatedOpacity(
                          opacity: _cast.isEmpty || _made == null ? 0 : 1,
                          duration: const Duration(milliseconds: 450),
                          child: _made == null ? const SizedBox.shrink() : _Crowd(cast: _crowd, made: _made!, t: _idle.value),
                        ),
                      ),
                      Positioned(
                        left: 0,
                        right: 0,
                        bottom: 14,
                        child: SizedBox(height: 46, child: _Title(t: _idle.value)),
                      ),
                    ]),
                  ),
                  Wrap(spacing: gap, runSpacing: gap, children: [
                    for (final (i, card) in cards.indexed)
                      SizedBox(width: cardW, height: cardH, child: _pop(i, cards.length, card)),
                  ]),
                ])),
              ),
            ),
          );
        }),
      ),
    );
  }

  /// Card [i] of [count] popping in, one after another: their starts spread
  /// over the first half of the intro, so the last one finishes too (with a
  /// fixed step, the later cards of a longer menu stayed faded: user).
  Widget _pop(int i, int count, Widget child) {
    final start = count < 2 ? 0.0 : 0.5 * i / (count - 1);
    final t = ((_in.value - start) / 0.5).clamp(0.0, 1.0);
    return Opacity(
      opacity: Curves.easeOut.transform(t),
      child: Transform.scale(scale: 0.8 + 0.2 * Curves.easeOutBack.transform(t), child: child),
    );
  }

  Widget _beastie(String id, Alignment at, {List<Scribble> scribbles = const [], double belly = 0, MenuAct? act}) {
    final b = _one(id);
    if (b == null) return const SizedBox.shrink();
    return CornerBeastie(
        beastie: b,
        scribbles: scribbles,
        belly: belly,
        still: true,
        alignment: at,
        // acting out its exercise (each card a little behind the last, so
        // they never move in step)
        arms: act == null ? null : menuArms(act, _idle.value * 5 + act.index * 0.7));
  }

  static const _inHead = [
    ('bat', Alignment(-0.7, -0.75), 0.62, Feeling.happy),
    ('drip', Alignment(0.85, 0.0), 0.5, Feeling.worried),
    ('dragon', Alignment(-0.6, 0.85), 0.52, Feeling.cross),
  ];

  static final _scattered = [
    for (final (pen, x, y) in [(0, 250.0, 300.0), (2, 470.0, 560.0), (4, 300.0, 760.0), (6, 480.0, 860.0), (3, 330.0, 500.0)])
      Scribble(kidsPens[pen])
        ..points.addAll([for (var i = 0; i < 7; i++) Offset(x + (i.isEven ? 0 : 62), y + i * 13)]),
  ];
}

/// The title: furry letters with claws, a paw print for the dot (user),
/// hopping one after another in a wave, as the beasties above them do
/// (tool/beasties/gen_kids_title.py).
class _Title extends StatefulWidget {
  /// 0..1, round and round (the crowd's own time).
  final double t;
  const _Title({required this.t});

  @override
  State<_Title> createState() => _TitleState();
}

class _TitleState extends State<_Title> {
  static Size _size = Size.zero;
  static List<Rect> _letters = const [];

  @override
  void initState() {
    super.initState();
    if (_letters.isEmpty) _load();
  }

  Future<void> _load() async {
    try {
      final j = jsonDecode(await rootBundle.loadString('assets/kids/title/title.json')) as Map<String, dynamic>;
      double n(Object? v) => (v as num).toDouble();
      _size = Size(n(j['width']), n(j['height']));
      _letters = [
        for (final l in j['letters'] as List) Rect.fromLTWH(n(l[0]), n(l[1]), n(l[2]), n(l[3])),
      ];
      if (mounted) setState(() {});
    } catch (_) {
      // (kids only: missing in tests)
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_letters.isEmpty) return Text('Inner Beasties', textAlign: TextAlign.center, style: kidsHeading(36));
    return Semantics(
      label: 'Inner Beasties',
      header: true,
      excludeSemantics: true,
      child: FittedBox(
        child: SizedBox.fromSize(
          size: _size,
          child: Stack(clipBehavior: Clip.none, children: [
            for (final (i, at) in _letters.indexed)
              Positioned.fromRect(
                rect: at.shift(Offset(0, -_hop(i))),
                child: Image.asset('assets/kids/title/$i.png', fit: BoxFit.fill, gaplessPlayback: true),
              ),
          ]),
        ),
      ),
    );
  }

  /// How high letter [i] is now (the title's own pixels): up and down once
  /// for each of the beasties' hops, resting between.
  double _hop(int i) => math.max(0.0, math.sin((widget.t * 2 - i * 0.055) * 2 * math.pi)) * 15;
}

/// The whole gang crowding the top of the menu (user), each with a face of
/// its own, bobbing a little: the back row standing
/// clear above the front, every face showing, nobody cut off at the edges.
class _Crowd extends StatelessWidget {
  final List<Beastie> cast, made;
  final double t;
  const _Crowd({required this.cast, required this.made, required this.t});

  @override
  Widget build(BuildContext context) {
    if (cast.isEmpty) return const SizedBox.shrink();
    // the child's own (their latest two) in among the cast; nine in all, so
    // the back row stands between the front and nobody's squashed
    final own = made.reversed.take(2).toList();
    final all = [...cast.take(9 - own.length)];
    for (final (i, b) in own.indexed) {
      all.insert(math.min(all.length, 1 + i * 4), b);
    }
    return LayoutBuilder(builder: (context, c) {
      final n = all.length;
      Widget one(int i) {
        final back = i.isOdd;
        final h = c.maxHeight * (back ? 0.56 : 0.6);
        final w = c.maxWidth / n * 1.9;
        final x = w / 2 + 8 + (c.maxWidth - w - 16) * (n == 1 ? 0.5 : i / (n - 1));
        // each bobs in its own time
        final bob = math.max(0.0, math.sin((t * 2 + i * 0.37) * 2 * math.pi)) * 5;
        return Positioned(
          left: x - w / 2,
          bottom: (back ? c.maxHeight * 0.44 : 0) + bob,
          width: w,
          height: h,
          child: CornerBeastie(
            beastie: all[i],
            feeling: Feeling.values[i * 5 % Feeling.values.length],
            still: true,
            alignment: Alignment.bottomCenter,
          ),
        );
      }

      return Stack(clipBehavior: Clip.none, children: [
        for (var i = 1; i < n; i += 2) one(i),
        for (var i = 0; i < n; i += 2) one(i),
      ]);
    });
  }
}

/// My book's cover: a few pages, the latest drawing on top.
class _BookPicture extends StatelessWidget {
  final Uint8List? latest;
  const _BookPicture({required this.latest});

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, c) {
        final h = c.maxHeight * 0.86, w = h * 0.8;
        Widget page(double turn, Color colour, [Widget? child]) => Transform.rotate(
              angle: turn,
              child: Container(
                width: w,
                height: h,
                padding: const EdgeInsets.all(7),
                decoration: BoxDecoration(
                  color: colour,
                  borderRadius: BorderRadius.circular(10),
                  boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.14), blurRadius: 5, offset: const Offset(0, 2))],
                ),
                child: child,
              ),
            );
        final d = latest;
        return Stack(alignment: Alignment.center, children: [
          page(-0.16, const Color(0xFFFFF1DC)),
          page(0.1, const Color(0xFFFFFAF1)),
          page(
              -0.03,
              Colors.white,
              d == null
                  ? const Icon(Icons.brush_rounded, color: KidsColours.go, size: 34)
                  : Image.memory(d, fit: BoxFit.contain, gaplessPlayback: true)),
        ]);
      });
}

/// A card on the menu: its colour, a picture, its name; chunky, and it
/// sinks onto its edge when pressed.
class _Card extends StatefulWidget {
  final String title;
  final int? minutes;
  final Color colour;
  final Widget picture;
  final VoidCallback onTap;
  const _Card(
      {super.key, required this.title, this.minutes, required this.colour, required this.picture, required this.onTap});

  @override
  State<_Card> createState() => _CardState();
}

class _CardState extends State<_Card> {
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: widget.title,
      excludeSemantics: true,
      child: GestureDetector(
        onTapDown: (_) => setState(() => _down = true),
        onTapCancel: () => setState(() => _down = false),
        onTapUp: (_) => setState(() => _down = false),
        onTap: () {
          HapticFeedback.lightImpact();
          widget.onTap();
        },
        child: Puffy(
          colour: widget.colour,
          radius: 28,
          depth: 6,
          press: _down ? 1 : 0,
          child: Column(children: [
            Expanded(
              child: Padding(padding: const EdgeInsets.fromLTRB(14, 14, 14, 4), child: widget.picture),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
              child: Column(children: [
                FittedBox(child: Text(widget.title, maxLines: 1, style: kidsPop(18))),
                if (widget.minutes != null)
                  Text('${widget.minutes} min', style: kidsBody(13, colour: KidsColours.ink.withValues(alpha: 0.7))),
              ]),
            ),
          ]),
        ),
      ),
    );
  }
}
