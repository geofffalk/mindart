import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../services/database_service.dart';
import '../widgets/swipe_away_corner.dart';
import 'beastie.dart';
import 'beastie_figure.dart';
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
  const BookPage(this.image, this.label, this.when, {this.sessionTime = 0, this.drawingIndex = 1});
}

/// My book: the child's drawings from the exercises, newest first, as big
/// pages; tap one to see it large. Edit (user): rename a page, or take it
/// out (asked first). Only on this device (no grown-up view: user).
class MyBookScreen extends StatefulWidget {
  final DatabaseService? database;
  const MyBookScreen({super.key, this.database});

  @override
  State<MyBookScreen> createState() => _MyBookScreenState();
}

class _MyBookScreenState extends State<MyBookScreen> {
  List<BookPage>? _pages;
  bool _editing = false;
  DatabaseService get _db => widget.database ?? DatabaseService();

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final sessions = await _db.getAllSessions();
    final pages = <BookPage>[
      for (final s in sessions)
        for (final (i, d) in s.drawings.indexed)
          if (d != null)
            BookPage(
              d,
              (i < s.drawingLabels.length ? s.drawingLabels[i] : null) ?? s.meditationTitle,
              DateTime.fromMillisecondsSinceEpoch(s.sessionTime),
              sessionTime: s.sessionTime,
              drawingIndex: i + 1,
            ),
    ];
    if (mounted) setState(() => _pages = pages);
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
                : TextButton(
                    key: const ValueKey('book-edit'),
                    onPressed: () => setState(() => _editing = !_editing),
                    child: Text(_editing ? 'Done' : 'Edit', style: kidsBody(18, weight: FontWeight.w700)),
                  ),
          ),
          Expanded(
            child: pages == null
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
                          page: pages[i],
                          editing: _editing,
                          // editing: a tap renames it
                          onTap: _editing
                              ? () => _rename(pages[i])
                              : () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => _PageView(page: pages[i]))),
                          onRemove: () => _remove(pages[i]),
                        ),
                      ),
          ),
        ]),
      ),
    );
  }
}

class _PageCard extends StatelessWidget {
  final BookPage page;
  final VoidCallback onTap, onRemove;
  final bool editing;
  const _PageCard({required this.page, required this.onTap, required this.onRemove, this.editing = false});

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: page.label,
        child: GestureDetector(
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: KidsColours.paper,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: const Color(0xFFF0DEC2), width: 2),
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
              Positioned(
                top: -18,
                right: -18,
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
                      child: Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: KidsColours.go,
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.white, width: 3),
                        ),
                        child: const Icon(Icons.delete_outline_rounded, color: Colors.white, size: 22),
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
class _PageView extends StatefulWidget {
  final BookPage page;
  const _PageView({required this.page});

  @override
  State<_PageView> createState() => _PageViewState();
}

class _PageViewState extends State<_PageView> {
  Beastie? _beastie;
  Feeling? _feeling;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final note = (await KidsPageNote.load())[widget.page.sessionTime];
    if (note == null) return;
    final cast = [...await Beastie.load(), ...await Beastie.loadMade()];
    final b = cast.where((b) => b.id == note.beastieId).firstOrNull;
    if (b == null || !mounted) return; // (one since let go: no corner)
    setState(() {
      _beastie = b;
      _feeling = note.feeling;
    });
  }

  @override
  Widget build(BuildContext context) {
    final page = widget.page, b = _beastie;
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
                  if (b != null)
                    Positioned.fill(
                      child: SwipeAwayCorner(
                        key: const ValueKey('page-beastie'),
                        child: BeastieFigure(beastie: b, feeling: _feeling),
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
