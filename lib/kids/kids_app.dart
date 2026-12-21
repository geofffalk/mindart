import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';

import 'beastie.dart';
import '../services/database_service.dart';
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
      if (mounted) setState(() => _cast = c);
    });
    _cover();
    _own();
  }

  /// The child's own beasties join the crowd at the top.
  Future<void> _own() async {
    final made = await Beastie.loadMade();
    if (mounted) setState(() => _made = made);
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
        colours: const (Color(0xFFFFD9B8), Color(0xFFFFB98C), Color(0xFFE08F5E)),
        onTap: () => _open(ChooseBeastie(title: 'Beastie check-in', exercise: (b) => CheckInScreen(beastie: b))),
        picture: _beastie('fuzz', Alignment.bottomCenter),
      ),
      _Card(
        title: WhereScreen.title,
        minutes: 5,
        colours: const (Color(0xFFCDEFD9), Color(0xFF9FDDB9), Color(0xFF6DB38C)),
        onTap: () => _open(ChooseBeastie(title: WhereScreen.title, exercise: (b) => WhereScreen(beastie: b))),
        // scribbled here, there and everywhere: no one place suggested
        picture: _beastie('yeti', Alignment.bottomCenter, scribbles: _scattered),
      ),
      _Card(
        title: HeadScreen.title,
        minutes: 4,
        colours: const (Color(0xFFFFE9A8), Color(0xFFFFD766), Color(0xFFD9A92F)),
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
        colours: const (Color(0xFFDDD4FA), Color(0xFFBEB0F2), Color(0xFF8F7FCB)),
        onTap: () => _open(const WorryScreen()),
        picture: const Padding(padding: EdgeInsets.all(6), child: UnknownWorry()),
      ),
      _Card(
        title: BalloonScreen.title,
        minutes: 1,
        colours: const (Color(0xFFCDE6FB), Color(0xFF9CCBF4), Color(0xFF6A9FCE)),
        onTap: () => _open(ChooseBeastie(
          title: BalloonScreen.title,
          breaths: 0,
          heightFactor: 0.88,
          exercise: (b) => BalloonScreen(beastie: b),
        )),
        picture: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: _beastie('dragon', Alignment.bottomCenter, belly: _breath),
        ),
      ),
      _Card(
        key: const ValueKey('my-book'),
        title: 'My book',
        colours: const (Color(0xFFFFCFD6), Color(0xFFFFA9B7), Color(0xFFD67A8B)),
        onTap: () => _open(const MyBookScreen()),
        picture: _BookPicture(latest: _latest),
      ),
    ];
    return Scaffold(
      body: SafeArea(
        child: LayoutBuilder(builder: (context, box) {
          const gap = 14.0;
          final head = (box.maxHeight * 0.331).clamp(200.0, 310.0);
          final w = math.min(box.maxWidth, 620.0);
          final cardW = (w - 40 - gap) / 2;
          // three rows filling the screen when they can (a little squat, to give
          // the header air: user)
          final cardH = ((box.maxHeight - head - 16 - 2 * gap) / 3).clamp(cardW * 0.86, cardW * 1.35);
          return Center(
            child: SizedBox(
              width: w,
              child: AnimatedBuilder(
                animation: Listenable.merge([_idle, _in]),
                builder: (context, _) => ListView(padding: const EdgeInsets.fromLTRB(20, 0, 20, 16), children: [
                  SizedBox(
                    height: head,
                    child: Stack(clipBehavior: Clip.none, children: [
                      Positioned(
                        left: -20,
                        right: -20,
                        top: 16,
                        bottom: 90,
                        child: AnimatedOpacity(
                          opacity: _cast.isEmpty || _made == null ? 0 : 1,
                          duration: const Duration(milliseconds: 450),
                          child: _made == null ? const SizedBox.shrink() : _Crowd(cast: _cast, made: _made!, t: _idle.value),
                        ),
                      ),
                      Positioned(
                        left: 0,
                        right: 0,
                        bottom: 22,
                        child: // furry letters with claws, a paw print for the dot (user)
                        Image.asset('assets/kids/title.png',
                            height: 56,
                            fit: BoxFit.contain,
                            semanticLabel: 'Inner Beasties',
                            // (kids only: missing in tests)
                            errorBuilder: (context, error, stack) =>
                                Text('Inner Beasties', textAlign: TextAlign.center, style: kidsHeading(36))),
                      ),
                    ]),
                  ),
                  Wrap(spacing: gap, runSpacing: gap, children: [
                    for (final (i, card) in cards.indexed)
                      SizedBox(width: cardW, height: cardH, child: _pop(i, card)),
                  ]),
                ]),
              ),
            ),
          );
        }),
      ),
    );
  }

  Widget _pop(int i, Widget child) {
    final t = ((_in.value - i * 0.09) / 0.5).clamp(0.0, 1.0);
    return Opacity(
      opacity: Curves.easeOut.transform(t),
      child: Transform.scale(scale: 0.8 + 0.2 * Curves.easeOutBack.transform(t), child: child),
    );
  }

  Widget _beastie(String id, Alignment at, {List<Scribble> scribbles = const [], double belly = 0}) {
    final b = _one(id);
    if (b == null) return const SizedBox.shrink();
    return CornerBeastie(beastie: b, scribbles: scribbles, belly: belly, still: true, alignment: at);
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
    // the child's own (their latest two) in among the cast
    final own = made.reversed.take(2).toList();
    final all = [...cast];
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
  /// Light, main and edge.
  final (Color, Color, Color) colours;
  final Widget picture;
  final VoidCallback onTap;
  const _Card(
      {super.key, required this.title, this.minutes, required this.colours, required this.picture, required this.onTap});

  @override
  State<_Card> createState() => _CardState();
}

class _CardState extends State<_Card> {
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    final (light, main, edge) = widget.colours;
    const depth = 7.0;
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
        child: Stack(children: [
          Positioned.fill(
            top: depth,
            child: DecoratedBox(decoration: BoxDecoration(color: edge, borderRadius: BorderRadius.circular(28))),
          ),
          AnimatedPositioned(
            duration: Duration(milliseconds: _down ? 70 : 180),
            curve: _down ? Curves.easeOut : Curves.easeOutBack,
            left: 0,
            right: 0,
            top: _down ? depth - 1 : 0,
            bottom: _down ? 1 : depth,
            child: Container(
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(
                gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [light, main]),
                borderRadius: BorderRadius.circular(28),
              ),
              child: Column(children: [
                Expanded(
                  child: Padding(padding: const EdgeInsets.fromLTRB(12, 12, 12, 4), child: widget.picture),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(10, 0, 10, 11),
                  child: Column(children: [
                    FittedBox(child: Text(widget.title, maxLines: 1, style: kidsBody(18, weight: FontWeight.w700))),
                    if (widget.minutes != null)
                      Text('${widget.minutes} min',
                          style: kidsBody(13, colour: KidsColours.ink.withValues(alpha: 0.65))),
                  ]),
                ),
              ]),
            ),
          ),
        ]),
      ),
    );
  }
}
