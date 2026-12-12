import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../config/theme.dart';
import '../models/saved_session.dart';
import '../services/drawing_store.dart';
import '../widgets/paint_canvas.dart';
import 'paint_screen.dart';

/// The Draw tab: drawing straight away, without a meditation. A drawing is
/// saved to the Journal (where it can be edited again); one left unfinished
/// is kept as a draft to carry on.
class DrawScreen extends StatefulWidget {
  /// Where drawings are kept (tests pass their own).
  final DrawingStore? store;

  const DrawScreen({super.key, this.store});

  @override
  State<DrawScreen> createState() => _DrawScreenState();
}

class _DrawScreenState extends State<DrawScreen> {
  late final DrawingStore _store = widget.store ?? DrawingStore();
  bool _hasDraft = false;
  Uint8List? _draftPreview;

  @override
  void initState() {
    super.initState();
    _loadDraft();
  }

  Future<void> _loadDraft() async {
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
  Future<void> _draw({CanvasSnapshot? initial, Uint8List? audio}) async {
    final id = DateTime.now().millisecondsSinceEpoch;
    final result = await Navigator.of(context).push<PaintResult>(MaterialPageRoute(
      builder: (_) => PaintScreen(
        meditationId: SavedSession.freeDrawingId,
        meditationTitle: 'Drawing',
        sessionTime: id,
        drawingIndex: 1,
        drawingName: 'Drawing',
        initialCanvas: initial,
        initialAudio: audio,
        keepsDraft: true,
      ),
    ));
    if (result == null) return;
    if (!result.saved) {
      // closed unfinished: keep it as the draft (or, if blank, none)
      if (result.canvas != null) {
        await _store.save(DrawingStore.draft, result.canvas!, audio: result.audio, preview: result.display);
      } else {
        await _store.delete(DrawingStore.draft);
      }
    } else {
      // saved to the Journal: keep it editable there; the draft is done
      if (result.canvas != null) {
        await _store.save(DrawingStore.nameFor(id), result.canvas!, audio: result.audio, preview: result.display);
      }
      await _store.delete(DrawingStore.draft);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Saved to your Journal')),
        );
      }
    }
    await _loadDraft();
  }

  Future<void> _carryOn() async {
    final snap = await _store.load(DrawingStore.draft);
    final audio = await _store.audio(DrawingStore.draft);
    if (!mounted) return;
    await _draw(initial: snap, audio: audio);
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
              Text('Draw whatever you like. Saved drawings go to your Journal.',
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

  const _Card({required this.onTap, required this.child});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppTheme.surface,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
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
