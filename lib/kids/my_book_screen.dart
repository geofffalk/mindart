import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../models/saved_session.dart';
import '../services/database_service.dart';
import '../widgets/puffy.dart';
import '../widgets/swipe_away_corner.dart';
import 'beastie.dart';
import 'beastie_figure.dart';
import 'head_screen.dart';
import 'kids_app.dart';
import 'kids_draw.dart';
import 'kids_widgets.dart';

/// One page of My book: a drawing, what it's of, and when.
class BookPage {
  final Uint8List image;
  final String label;
  final DateTime when;
  /// Where it's kept: its session and drawing number (1-based).
  final int sessionTime, drawingIndex;
  /// Who's in my head?: the head it was drawn from, for the page's corner.
  final Uint8List? head;
  const BookPage(this.image, this.label, this.when, {this.sessionTime = 0, this.drawingIndex = 1, this.head});
}

/// From the end of an exercise: My book opens in its place, and the drawing
/// just made flies into its page there.
void openMyBookWith(BuildContext context, int session) =>
    Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => MyBookScreen(arriving: session)));

/// My book: the child's drawings from the exercises, newest first, as big
/// pages; tap one to see it large. Edit (user): rename a page, or take it
/// out (asked first). Each page wears its beastie, with the first feeling
/// given it, in the top right corner (user). Only on this device (no grown-up view: user).
class MyBookScreen extends StatefulWidget {
  final DatabaseService? database;
  /// The session of a drawing just made: it flies into its place.
  final int? arriving;
  const MyBookScreen({super.key, this.database, this.arriving});

  @override
  State<MyBookScreen> createState() => _MyBookScreenState();
}

class _MyBookScreenState extends State<MyBookScreen> with SingleTickerProviderStateMixin {
  /// Whose each page is (by session): its beastie, first feeling and the
  /// scribbles where it was felt.
  Map<int, (Beastie, KidsPageNote)> _owners = const {};

  /// A new drawing arriving, 0..1: large in the middle, flying to its place,
  /// then its beastie pops onto the corner.
  late final AnimationController _arrive = AnimationController(vsync: this, duration: const Duration(milliseconds: 2400));
  final _slot = GlobalKey(), _area = GlobalKey();
  Rect? _to;

  @override
  void dispose() {
    _arrive.dispose();
    super.dispose();
  }

  // once the grid is laid out, the new page's place is known
  void _startArriving() {
    final slot = _slot.currentContext?.findRenderObject() as RenderBox?;
    final area = _area.currentContext?.findRenderObject() as RenderBox?;
    if (slot == null || area == null) return;
    setState(() => _to = slot.localToGlobal(Offset.zero, ancestor: area) & slot.size);
    _arrive.forward(from: 0);
  }

  bool _isArriving(BookPage p) => widget.arriving != null && p.sessionTime == widget.arriving;

  List<BookPage>? _pages;
  bool _editing = false;
  DatabaseService get _db => widget.database ?? DatabaseService();

  @override
  void initState() {
    super.initState();
    _load();
  }

  /// The head kept beside a drawing in Who's in my head?
  static Uint8List? _headOf(SavedSession s) =>
      s.meditationId == HeadScreen.exerciseId && s.drawings.length >= HeadScreen.headIndex && s.drawings.first != null
          ? s.drawings[HeadScreen.headIndex - 1]
          : null;

  Future<void> _load() async {
    final sessions = await _db.getAllSessions();
    final pages = <BookPage>[
      for (final s in sessions)
        for (final (i, d) in s.drawings.indexed)
          // (a head with a drawing is in that page's corner: user)
          if (d != null && !(i == HeadScreen.headIndex - 1 && _headOf(s) != null))
            BookPage(
              d,
              (i < s.drawingLabels.length ? s.drawingLabels[i] : null) ?? s.meditationTitle,
              DateTime.fromMillisecondsSinceEpoch(s.sessionTime),
              sessionTime: s.sessionTime,
              drawingIndex: i + 1,
              head: i == 0 ? _headOf(s) : null,
            ),
    ];
    if (!mounted) return;
    final first = _pages == null;
    setState(() => _pages = pages);
    if (first && pages.any(_isArriving)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _startArriving();
      });
    }
    // whose they are: added as they load (the drawings never wait for it)
    final notes = await KidsPageNote.load();
    final beasties = {for (final b in [...await Beastie.load(), ...await Beastie.loadMade()]) b.id: b};
    if (!mounted) return;
    setState(() => _owners = {
          for (final MapEntry(:key, value: note) in notes.entries)
            if (beasties[note.beastieId] case final b?) key: (b, note), // (one let go: none)
        });
  }

  Future<void> _rename(BookPage page) async {
    final text = TextEditingController(text: page.label);
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: KidsColours.page,
        title: Text('What is this page called?', style: kidsHeading(22)),
        content: TextField(
          key: const ValueKey('page-name'),
          controller: text,
          autofocus: true,
          maxLength: 30,
          textCapitalization: TextCapitalization.sentences,
          style: kidsBody(20),
          decoration: const InputDecoration(counterText: ''),
          onSubmitted: (v) => Navigator.pop(ctx, v),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text('Cancel', style: kidsBody(18))),
          TextButton(onPressed: () => Navigator.pop(ctx, text.text), child: Text('Save', style: kidsBody(18))),
        ],
      ),
    );
    final v = name?.trim();
    if (v == null || v.isEmpty || v == page.label) return;
    await _db.setDrawingLabel(page.sessionTime, page.drawingIndex, v);
    await _load();
  }

  Future<void> _remove(BookPage page) async {
    final sure = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: KidsColours.page,
        title: Text('Take this page out of your book?', style: kidsHeading(22)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text('Keep it', style: kidsBody(18))),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: Text('Take it out', style: kidsBody(18))),
        ],
      ),
    );
    if (sure != true) return;
    if (page.head != null) await _db.deleteDrawing(page.sessionTime, HeadScreen.headIndex);
    await _db.deleteDrawing(page.sessionTime, page.drawingIndex);
    await _load();
    if (mounted && (_pages?.isEmpty ?? true)) setState(() => _editing = false);
  }

  static const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  static String date(DateTime d) => '${d.day} ${_months[d.month - 1]}';

  @override
  Widget build(BuildContext context) {
    final pages = _pages;
    return Scaffold(
      body: SafeArea(
        child: Column(children: [
          KidsTopBar(
            'My book',
            trailing: (pages?.isEmpty ?? true)
                ? null
                : PuffyButton(
                    key: const ValueKey('book-edit'),
                    colour: _editing ? KidsColours.go : KidsColours.card,
                    radius: 22,
                    depth: 5,
                    label: _editing ? 'Done' : 'Edit',
                    onTap: () => setState(() => _editing = !_editing),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                      child: Text(_editing ? 'Done' : 'Edit',
                          style: kidsPop(17, colour: _editing ? Colors.white : KidsColours.ink)),
                    ),
                  ),
          ),
          Expanded(
            key: _area,
            child: Stack(fit: StackFit.expand, children: [pages == null
                ? const SizedBox()
                : pages.isEmpty
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(32),
                          child: Text('Your drawings go here.\nDo an exercise and draw something!',
                              textAlign: TextAlign.center, style: kidsHeading(24)),
                        ),
                      )
                    : GridView.builder(
                        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                        gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                          maxCrossAxisExtent: 240,
                          mainAxisSpacing: 14,
                          crossAxisSpacing: 14,
                          childAspectRatio: 0.78,
                        ),
                        itemCount: pages.length,
                        itemBuilder: (context, i) => _PageCard(
                          key: _isArriving(pages[i]) ? _slot : null,
                          page: pages[i],
                          owner: _owners[pages[i].sessionTime],
                          arrive: _isArriving(pages[i]) ? _arrive : null,
                          editing: _editing,
                          // editing: a tap renames it
                          onTap: _editing
                              ? () => _rename(pages[i])
                              : () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => _PageView(page: pages[i], owner: _owners[pages[i].sessionTime]))),
                          onRemove: () => _remove(pages[i]),
                        ),
                      ),
              if (_to != null)
                for (final p in (pages ?? const <BookPage>[]).where(_isArriving).take(1))
                  _Flying(page: p, to: _to!, t: _arrive),
            ]),
          ),
        ]),
      ),
    );
  }
}

/// The new drawing on its paper: appearing large, then flying to its page.
class _Flying extends StatelessWidget {
  final BookPage page;
  final Rect to;
  final Animation<double> t;
  const _Flying({required this.page, required this.to, required this.t});

  /// The share of the arriving when it has landed.
  static const landed = 0.75;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, c) => AnimatedBuilder(
          animation: t,
          builder: (context, _) {
            if (t.value >= landed) return const SizedBox.shrink();
            final appear = Curves.easeOutBack.transform((t.value / 0.2).clamp(0.0, 1.0));
            final fly = Curves.easeInOutCubic.transform(((t.value - 0.35) / (landed - 0.35)).clamp(0.0, 1.0));
            final middle = c.biggest.center(Offset.zero);
            final big = Rect.fromCenter(
                center: middle, width: c.maxWidth * 0.74, height: math.min(c.maxHeight * 0.8, c.maxWidth * 0.74 / 0.78));
            final r = Rect.lerp(big, to, fly)!;
            return Stack(children: [
              Positioned.fromRect(
                rect: r,
                child: IgnorePointer(
                  child: Transform.scale(
                    scale: 0.8 + 0.2 * appear,
                    child: Opacity(
                      opacity: appear.clamp(0.0, 1.0),
                      child: Transform.rotate(
                        angle: 0.05 * math.sin(math.pi * fly),
                        child: Container(
                          key: const ValueKey('flying-page'),
                          padding: const EdgeInsets.fromLTRB(12, 12, 12, 46),
                          decoration: BoxDecoration(
                            color: KidsColours.paper,
                            borderRadius: BorderRadius.circular(20),
                            boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.18), blurRadius: 18, offset: const Offset(0, 8))],
                          ),
                          child: Image.memory(page.image, fit: BoxFit.contain, gaplessPlayback: true),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ]);
          },
        ),
      );
}

class _PageCard extends StatelessWidget {
  /// Its beastie and what was kept of it (null: none known).
  final (Beastie, KidsPageNote)? owner;
  /// A new page arriving (null: always been here): empty till it lands.
  final Animation<double>? arrive;
  final BookPage page;
  final VoidCallback onTap, onRemove;
  final bool editing;
  const _PageCard({super.key, this.owner, this.arrive, required this.page, required this.onTap, required this.onRemove, this.editing = false});

  @override
  Widget build(BuildContext context) {
    final a = arrive;
    if (a == null) return _card(1);
    return AnimatedBuilder(
      animation: a,
      builder: (context, _) => Opacity(
        opacity: a.value >= _Flying.landed ? 1 : 0,
        child: _card(((a.value - _Flying.landed) / (1 - _Flying.landed)).clamp(0.0, 1.0)),
      ),
    );
  }

  /// [pop] 0..1: its beastie popping onto the corner.
  Widget _card(double pop) => Semantics(
        button: true,
        label: page.label,
        child: GestureDetector(
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: KidsColours.paper,
              borderRadius: BorderRadius.circular(24),
              // a thick page standing off the paper
              boxShadow: const [
                BoxShadow(color: Color(0xFFC6D2DF), offset: Offset(0, 5)),
                BoxShadow(color: Color(0x2E2C4666), offset: Offset(0, 9), blurRadius: 10),
              ],
            ),
            child: Stack(clipBehavior: Clip.none, children: [
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(child: Center(child: Image.memory(page.image, fit: BoxFit.contain, gaplessPlayback: true))),
                const SizedBox(height: 6),
                Row(children: [
                  Expanded(child: Text(page.label, maxLines: 1, overflow: TextOverflow.ellipsis, style: kidsBody(15, colour: KidsColours.paperInk))),
                  // editing: a pencil says the name can be changed
                  if (editing) const Icon(Icons.edit_rounded, size: 18, color: Color(0xFF55536A)),
                ]),
                Text(_MyBookScreenState.date(page.when), style: kidsBody(13, colour: const Color(0xFF55536A))),
              ]),
              if (page.head case final head?)
                Positioned(
                  top: -4,
                  right: -4,
                  child: IgnorePointer(
                    child: Transform.scale(
                      key: ValueKey('page-head-${page.sessionTime}'),
                      scale: Curves.easeOutBack.transform(pop),
                      alignment: Alignment.topRight,
                      child: Image.memory(head, width: 72, height: 84, fit: BoxFit.contain, alignment: Alignment.topRight, gaplessPlayback: true),
                    ),
                  ),
                )
              else if (owner case (final beastie, final note))
                // right in the card's corner
                Positioned(
                  top: -5,
                  right: -5,
                  child: IgnorePointer(
                    child: Transform.scale(
                      key: ValueKey('page-owner-${page.sessionTime}'),
                      scale: Curves.easeOutBack.transform(pop),
                      alignment: Alignment.topRight,
                      child: SizedBox(
                        width: 58,
                        height: 58,
                        child: CornerBeastie(
                            beastie: beastie, feeling: note.feeling, scribbles: note.scribbles, still: true),
                      ),
                    ),
                  ),
                ),
              // (on the left: the beastie has the right)
              Positioned(
                // (all inside the page: what stuck out couldn't be pressed)
                top: 0,
                left: 0,
                child: AnimatedScale(
                  scale: editing ? 1 : 0,
                  duration: const Duration(milliseconds: 220),
                  curve: Curves.easeOutBack,
                  child: Semantics(
                    button: true,
                    label: 'Take out',
                    child: GestureDetector(
                      key: ValueKey('remove-${page.sessionTime}-${page.drawingIndex}'),
                      onTap: editing ? onRemove : null,
                      child: const Puffy(
                        colour: KidsColours.go,
                        radius: 20,
                        depth: 4,
                        child: SizedBox(width: 40, height: 40, child: Icon(Icons.delete_outline_rounded, color: Colors.white, size: 22)),
                      ),
                    ),
                  ),
                ),
              ),
            ]),
          ),
        ),
      );
}

/// A page, large, with the beastie it was drawn with in the top corner
/// wearing the first feeling the child gave it (as on the drawing screen);
/// swiped away, the whole drawing shows.
class _PageView extends StatelessWidget {
  final BookPage page;
  final (Beastie, KidsPageNote)? owner;
  const _PageView({required this.page, this.owner});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Column(children: [
          KidsTopBar(page.label),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: KidsColours.paper,
                  borderRadius: BorderRadius.circular(24),
                  boxShadow: const [BoxShadow(color: KidsColours.edge, offset: Offset(0, 5))],
                ),
                clipBehavior: Clip.antiAlias,
                child: Stack(children: [
                  Positioned.fill(child: Center(child: Image.memory(page.image, fit: BoxFit.contain))),
                  if (page.head case final head?)
                    Positioned.fill(
                      child: SwipeAwayCorner(
                        key: const ValueKey('page-head'),
                        child: Image.memory(head, fit: BoxFit.contain, alignment: Alignment.topRight),
                      ),
                    )
                  else if (owner case (final b, final note))
                    Positioned.fill(
                      child: SwipeAwayCorner(
                        key: const ValueKey('page-beastie'),
                        child: CornerBeastie(beastie: b, feeling: note.feeling, scribbles: note.scribbles),
                      ),
                    ),
                ]),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(bottom: 24),
            child: Text(_MyBookScreenState.date(page.when), style: kidsBody(18, colour: KidsColours.soft)),
          ),
        ]),
      ),
    );
  }
}
