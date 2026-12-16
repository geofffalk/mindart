import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../config/theme.dart';
import '../models/saved_session.dart';
import '../services/drawing_store.dart';
import '../services/replay_store.dart';
import '../widgets/paint_canvas.dart';
import '../services/database_service.dart';
import 'gallery_screen.dart';
import '../widgets/drawing_sheet.dart';
import 'paint_screen.dart';

/// The Draw tab: drawing straight away, without a meditation. A drawing is
/// saved to the Journal (where it can be edited again); one left unfinished
/// is kept as a draft to carry on.
class DrawScreen extends StatefulWidget {
  /// Where drawings are kept (tests pass their own).
  final DrawingStore? store;
  /// The Journal's entries, and deleting one (tests pass their own).
  final Future<List<SavedSession>> Function()? loadSessions;
  final Future<void> Function(int sessionTime)? deleteSession;

  const DrawScreen({super.key, this.store, this.loadSessions, this.deleteSession});

  @override
  State<DrawScreen> createState() => _DrawScreenState();
}

class _DrawScreenState extends State<DrawScreen> {
  late final DrawingStore _store = widget.store ?? DrawingStore();
  bool _hasDraft = false;
  Uint8List? _draftPreview;
  /// The five most recent free drawings, newest first.
  List<SavedSession> _recent = const [];

  @override
  void initState() {
    super.initState();
    _loadDraft();
  }

  Future<void> _loadRecent() async {
    List<SavedSession> all;
    try {
      all = await (widget.loadSessions ?? DatabaseService().getAllSessions)();
    } catch (e) {
      all = const [];
    }
    final free = all.where((s) => s.isFreeDrawing && s.validDrawings.isNotEmpty).toList()
      ..sort((a, b) => b.sessionTime.compareTo(a.sessionTime));
    if (mounted) setState(() => _recent = free.take(5).toList());
  }

  /// Swiped away: asks first (it's permanent), then deletes it from the
  /// Journal too.
  Future<bool> _confirmDelete(SavedSession s) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppTheme.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text('Delete "${s.displayTitle}"?', style: TextStyle(color: AppTheme.inkText)),
        content: Text('It will be removed from your Journal. This can\'t be undone.',
            style: TextStyle(color: AppTheme.inkTextSoft)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text('Cancel', style: TextStyle(color: AppTheme.inkTextSoft)),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text('Delete', style: TextStyle(color: AppTheme.highlight, fontWeight: FontWeight.w600)),
          ),
        ],
      ),
    );
    return ok == true;
  }

  Future<void> _delete(SavedSession s) async {
    setState(() => _recent = [for (final r in _recent) if (r.sessionTime != s.sessionTime) r]);
    await (widget.deleteSession ?? DatabaseService().deleteSession)(s.sessionTime);
    await _store.delete(DrawingStore.nameFor(s.sessionTime));
    await ReplayStore().deleteSession(s.sessionTime);
    await _loadRecent(); // the next most recent moves up
  }

  Future<void> _openRecent(SavedSession s) async {
    // with its editable copy: strokes, layers, text...; without one (an
    // older drawing): its picture, to paint over, saved back in its place
    if (!await _store.exists(DrawingStore.nameFor(s.sessionTime))) {
      if (!mounted) return;
      if (await editAsPicture(context, s, 0) && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Saved to your Journal')));
      }
      await _loadRecent();
      return;
    }
    if (!mounted) return;
    final saved = await editFreeDrawing(context, s, store: _store);
    if (saved != null && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Saved to your Journal')));
    }
    // always: it may have been saved along the way (its newest picture shows)
    await _loadRecent();
  }

  Future<void> _loadDraft() async {
    _loadRecent();
    final has = await _store.exists(DrawingStore.draft);
    final preview = has ? await _store.preview(DrawingStore.draft) : null;
    if (mounted) {
      setState(() {
        _hasDraft = has;
        _draftPreview = preview;
      });
    }
  }

  /// Opens the drawing screen: a new sheet, or the draft to carry on.
  Future<void> _draw({CanvasSnapshot? initial, List<Uint8List> voiceNotes = const []}) async {
    final id = DateTime.now().millisecondsSinceEpoch;
    final result = await Navigator.of(context).push<PaintResult>(MaterialPageRoute(
      builder: (_) => PaintScreen(
        meditationId: SavedSession.freeDrawingId,
        meditationTitle: 'My Drawing',
        sessionTime: id,
        drawingIndex: 1,
        drawingName: 'My Drawing',
        initialCanvas: initial,
        initialVoiceNotes: voiceNotes,
        keepsDraft: true,
        asksTitle: true,
      ),
    ));
    if (result == null) return;
    if (!result.saved) {
      // closed unfinished: keep it as the draft (or, if blank, none)
      if (result.canvas != null) {
        await _store.save(DrawingStore.draft, result.canvas!, voiceNotes: result.voiceNotes, preview: result.display);
      } else {
        await _store.delete(DrawingStore.draft);
      }
    } else {
      // saved to the Journal: keep it editable there; the draft is done
      if (result.canvas != null) {
        // (under the entry it was saved as, so it can be opened again from it)
        await _store.save(DrawingStore.nameFor(result.savedAs ?? id), result.canvas!,
            voiceNotes: result.voiceNotes, preview: result.display);
      }
      await _store.delete(DrawingStore.draft);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Saved to your Journal')),
        );
        // (user: AI enhance only when its button is chosen, never offered by itself)
      }
    }
    await _loadDraft();
  }

  Future<void> _carryOn() async {
    final snap = await _store.load(DrawingStore.draft);
    final notes = await _store.voiceNotes(DrawingStore.draft);
    if (!mounted) return;
    await _draw(initial: snap, voiceNotes: notes);
  }

  Future<bool> _confirmDiscard() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppTheme.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text('Discard your unfinished drawing?', style: TextStyle(color: AppTheme.inkText)),
        content: Text('It hasn\'t been saved to your Journal.', style: TextStyle(color: AppTheme.inkTextSoft)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text('Keep it', style: TextStyle(color: AppTheme.inkTextSoft)),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text('Discard', style: TextStyle(color: AppTheme.inkText, fontWeight: FontWeight.w600)),
          ),
        ],
      ),
    );
    return ok == true;
  }

  Future<void> _newDrawing() async {
    if (_hasDraft) {
      if (!await _confirmDiscard()) return;
      await _store.delete(DrawingStore.draft);
    }
    await _draw();
  }

  Future<void> _discard() async {
    if (!await _confirmDiscard()) return;
    await _store.delete(DrawingStore.draft);
    await _loadDraft();
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(24, 20, 24, 24),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Draw',
                  style: text.displayMedium?.copyWith(fontWeight: FontWeight.bold, color: AppTheme.inkText)),
              const SizedBox(height: 4),
              Text('Draw whatever you like.',
                  style: text.bodyMedium?.copyWith(color: AppTheme.inkTextSoft)),
              const SizedBox(height: 24),
              if (_hasDraft) ...[
                _Card(
                  onTap: _carryOn,
                  child: Row(
                    children: [
                      ClipRRect(
                        borderRadius: BorderRadius.circular(12),
                        child: Container(
                          width: 84,
                          height: 84,
                          color: AppTheme.sheet,
                          child: _draftPreview == null
                              ? Icon(Icons.brush_outlined, color: AppTheme.inkTextMuted)
                              : Image.memory(_draftPreview!, fit: BoxFit.contain),
                        ),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Carry on drawing',
                                style: text.titleMedium
                                    ?.copyWith(fontWeight: FontWeight.w600, color: AppTheme.inkText)),
                            const SizedBox(height: 2),
                            Text('Your unfinished drawing',
                                style: text.bodySmall?.copyWith(color: AppTheme.inkTextSoft)),
                            Align(
                              alignment: Alignment.centerLeft,
                              child: TextButton(
                                style: TextButton.styleFrom(padding: EdgeInsets.zero, minimumSize: const Size(0, 32)),
                                onPressed: _discard,
                                child: Text('Discard', style: TextStyle(color: AppTheme.inkTextMuted)),
                              ),
                            ),
                          ],
                        ),
                      ),
                      Icon(Icons.play_circle_outline, size: 34, color: AppTheme.inkText),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
              ],
              _Card(
                onTap: _newDrawing,
                child: Row(
                  children: [
                    Icon(Icons.brush_outlined, size: 36, color: AppTheme.isNeon ? AppTheme.primary : AppTheme.inkText),
                    const SizedBox(width: 16),
                    Expanded(
                      // shrinks rather than breaking a word (small phones, larger text)
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text('New drawing',
                            maxLines: 1,
                            style: text.titleLarge?.copyWith(fontWeight: FontWeight.w600, color: AppTheme.inkText)),
                      ),
                    ),
                    Icon(Icons.add_circle_outline, size: 34, color: AppTheme.inkText),
                  ],
                ),
              ),
              if (_recent.isNotEmpty) ...[
                const SizedBox(height: 28),
                Text('Recent drawings',
                    style: text.titleMedium?.copyWith(fontWeight: FontWeight.w600, color: AppTheme.inkText)),
                const SizedBox(height: 10),
                for (final r in _recent) ...[
                  // swipe either way to delete (asks first)
                  Dismissible(
                    key: ValueKey(r.sessionTime),
                    confirmDismiss: (_) => _confirmDelete(r),
                    onDismissed: (_) => _delete(r),
                    background: _deleteBackground(Alignment.centerLeft),
                    secondaryBackground: _deleteBackground(Alignment.centerRight),
                    child: _RecentDrawing(session: r, onTap: () => _openRecent(r)),
                  ),
                  const SizedBox(height: 10),
                ],
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// A calm tappable card (as the meditation choices).
class _Card extends StatelessWidget {
  final VoidCallback onTap;
  final Widget child;
  final EdgeInsets padding;

  const _Card({required this.onTap, required this.child, this.padding = const EdgeInsets.all(20)});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppTheme.surface,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onTap,
        child: Container(
          padding: padding,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            border: AppTheme.isNeon
                ? Border.all(color: AppTheme.primary.withValues(alpha: 0.7), width: 1.5)
                : Border.all(color: AppTheme.inkText.withValues(alpha: 0.18)),
          ),
          child: child,
        ),
      ),
    );
  }
}

/// Shown behind a drawing being swiped away.
Widget _deleteBackground(Alignment side) => Container(
      alignment: side,
      padding: const EdgeInsets.symmetric(horizontal: 24),
      decoration: BoxDecoration(color: AppTheme.highlight, borderRadius: BorderRadius.circular(20)),
      child: const Icon(Icons.delete_outline, color: Colors.white),
    );

/// A recent free drawing in the list: its picture, title and date; tap to
/// carry on drawing.
class _RecentDrawing extends StatelessWidget {
  final SavedSession session;
  final VoidCallback onTap;

  const _RecentDrawing({required this.session, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return _Card(
      onTap: onTap,
      padding: const EdgeInsets.all(10),
      child: Row(
        children: [
          Container(
            width: 64,
            height: 64,
            decoration: BoxDecoration(
              // the sheet it was made on
              color: sheetBehind(session) ?? AppTheme.sheet,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: AppTheme.inkText.withValues(alpha: 0.12)),
            ),
            clipBehavior: Clip.antiAlias,
            padding: const EdgeInsets.all(4),
            child: Image.memory(session.validDrawings.first, fit: BoxFit.contain),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(session.displayTitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: AppTheme.inkText, fontWeight: FontWeight.w600, fontSize: 15)),
                const SizedBox(height: 2),
                Text(_date(session.sessionDate), style: TextStyle(color: AppTheme.inkTextSoft, fontSize: 12)),
              ],
            ),
          ),
          Icon(Icons.chevron_right, color: AppTheme.inkTextSoft),
        ],
      ),
    );
  }

  static String _date(DateTime d) => '${d.day}/${d.month}/${d.year}';
}
