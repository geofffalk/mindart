import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../services/database_service.dart';
import 'kids_app.dart';
import 'kids_widgets.dart';

/// One page of My book: a drawing, what it's of, and when.
class BookPage {
  final Uint8List image;
  final String label;
  final DateTime when;
  const BookPage(this.image, this.label, this.when);
}

/// My book: the child's drawings from the exercises, newest first, as big
/// pages; tap one to see it large. Only on this device (no grown-up view:
/// user).
class MyBookScreen extends StatefulWidget {
  final DatabaseService? database;
  const MyBookScreen({super.key, this.database});

  @override
  State<MyBookScreen> createState() => _MyBookScreenState();
}

class _MyBookScreenState extends State<MyBookScreen> {
  List<BookPage>? _pages;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final sessions = await (widget.database ?? DatabaseService()).getAllSessions();
    final pages = <BookPage>[
      for (final s in sessions)
        for (final (i, d) in s.drawings.indexed)
          if (d != null)
            BookPage(
              d,
              (i < s.drawingLabels.length ? s.drawingLabels[i] : null) ?? s.meditationTitle,
              DateTime.fromMillisecondsSinceEpoch(s.sessionTime),
            ),
    ];
    if (mounted) setState(() => _pages = pages);
  }

  static const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  static String date(DateTime d) => '${d.day} ${_months[d.month - 1]}';

  @override
  Widget build(BuildContext context) {
    final pages = _pages;
    return Scaffold(
      body: SafeArea(
        child: Column(children: [
          const KidsTopBar('My book'),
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
                          onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => _PageView(page: pages[i]))),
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
  final VoidCallback onTap;
  const _PageCard({required this.page, required this.onTap});

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: page.label,
        child: GestureDetector(
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: KidsColours.card,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: const Color(0xFFF0DEC2), width: 2),
            ),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(child: Center(child: Image.memory(page.image, fit: BoxFit.contain, gaplessPlayback: true))),
              const SizedBox(height: 6),
              Text(page.label, maxLines: 1, overflow: TextOverflow.ellipsis, style: kidsBody(15)),
              Text(_MyBookScreenState.date(page.when), style: kidsBody(13, colour: KidsColours.soft)),
            ]),
          ),
        ),
      );
}

class _PageView extends StatelessWidget {
  final BookPage page;
  const _PageView({required this.page});

  @override
  Widget build(BuildContext context) => Scaffold(
        body: SafeArea(
          child: Column(children: [
            KidsTopBar(page.label),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(color: KidsColours.card, borderRadius: BorderRadius.circular(24)),
                  child: Center(child: Image.memory(page.image, fit: BoxFit.contain)),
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
