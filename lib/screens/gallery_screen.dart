import '../config/flavor.dart';
import 'package:flutter/services.dart';
import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';
import 'package:path_provider/path_provider.dart';
import 'dart:io';
import 'paint_screen.dart';
import 'enhance_screen.dart';
import '../services/ai_enhance_service.dart';
import '../services/drawing_store.dart';
import '../config/theme.dart';
import '../models/saved_session.dart';
import '../services/database_service.dart';
import '../widgets/gallery_grid.dart';
import '../widgets/voice_notes_sheet.dart';
import 'dart:typed_data';
import '../services/audio_recording_service.dart';
import '../models/visual_theme.dart';

/// Gallery screen showing saved meditation artwork
class GalleryScreen extends StatefulWidget {
  final AppVisualTheme visualTheme;

  const GalleryScreen({
    super.key,
    this.visualTheme = AppVisualTheme.blueNeon,
  });

  @override
  State<GalleryScreen> createState() => _GalleryScreenState();
}

class _GalleryScreenState extends State<GalleryScreen> {
  final DatabaseService _databaseService = DatabaseService();
  List<SavedSession> _sessions = [];
  bool _isLoading = true;
  bool _isEditMode = false;
  /// Which entries show: null = all, false = meditations, true = drawings.
  bool? _drawingsOnly;

  List<SavedSession> get _shown => _drawingsOnly == null
      ? _sessions
      : _sessions.where((s) => s.isDrawingEntry == _drawingsOnly).toList();

  @override
  void initState() {
    super.initState();
    _loadSessions();
  }

  Future<void> _loadSessions() async {
    setState(() => _isLoading = true);
    
    try {
      final sessions = await _databaseService.getAllSessions();
      setState(() {
        _sessions = sessions;
        _isLoading = false;
      });
    } catch (e) {
      setState(() => _isLoading = false);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to load gallery: $e')),
        );
      }
    }
  }

  void _onSessionTap(SavedSession session) {
    if (_isEditMode) {
      // In edit mode, tapping deletes
      _deleteSession(session);
    } else {
      Navigator.of(context)
          .push<bool>(
            MaterialPageRoute(
              builder: (context) => SessionDetailScreen(
                session: session,
                visualTheme: widget.visualTheme,
              ),
            ),
          )
          .then((_) => _loadSessions()); // an entry may have been edited
    }
  }

  void _onSessionLongPress(SavedSession session) {
    final isDark = widget.visualTheme == AppVisualTheme.blueNeon;
    showModalBottomSheet(
      context: context,
      backgroundColor: AppTheme.getSurfaceColor(widget.visualTheme),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            leading: Icon(Icons.share, color: isDark ? Colors.white : AppTheme.inkText),
            title: Text('Share', style: TextStyle(color: isDark ? Colors.white : AppTheme.inkText)),
            onTap: () {
              Navigator.pop(context);
              _shareSession(session);
            },
          ),
          ListTile(
            leading: Icon(Icons.delete, color: AppTheme.highlight),
            title: Text('Delete', style: TextStyle(color: AppTheme.highlight)),
            onTap: () {
              Navigator.pop(context);
              _deleteSession(session);
            },
          ),
        ],
      ),
    );
  }

  Future<void> _shareSession(SavedSession session) async {
    await shareSessionFiles(context, session);
  }

  Future<void> _deleteSession(SavedSession session) async {
    final isDark = widget.visualTheme == AppVisualTheme.blueNeon;
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: AppTheme.getSurfaceColor(widget.visualTheme),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        // a free drawing is a drawing, not a meditation session
        title: Text(session.isDrawingEntry ? 'Delete "${session.displayTitle}"?' : 'Delete session?',
            style: TextStyle(color: isDark ? Colors.white : AppTheme.inkText)),
        content: Text(
          session.isDrawingEntry
              ? 'This will permanently delete this drawing.'
              : 'This will permanently delete this session and all its artwork.', 
          style: TextStyle(color: isDark ? Colors.white70 : AppTheme.inkTextSoft)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text('Delete', style: TextStyle(color: AppTheme.highlight)),
          ),
        ],
      ),
    );

    if (confirm == true) {
      await _databaseService.deleteSession(session.sessionTime);
      if (session.isFreeDrawing) await DrawingStore().delete(DrawingStore.nameFor(session.sessionTime));
      _loadSessions();
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = widget.visualTheme == AppVisualTheme.blueNeon;
    // the title, count and Edit scroll with the drawings, so the drawings
    // get the whole screen (landscape especially)
    final header =
        Padding(
          padding: const EdgeInsets.fromLTRB(24, 20, 24, 16),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                   Text(
                    'Journal',
                    style: Theme.of(context).textTheme.displayMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                      color: isDark ? Colors.white : AppTheme.inkText,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${_sessions.length} ${_sessions.length == 1 ? 'entry' : 'entries'}',
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: isDark ? Colors.white60 : AppTheme.inkTextSoft,
                    ),
                  ),
                ],
              ),
              if (_sessions.isNotEmpty)
                TextButton(
                  onPressed: () => setState(() => _isEditMode = !_isEditMode),
                  child: Text(
                    _isEditMode ? 'Done' : 'Edit',
                    style: TextStyle(
                      color: _isEditMode ? AppTheme.highlight : (isDark ? AppTheme.calmBlue : AppTheme.getPrimaryColor(widget.visualTheme)),
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
            ],
          ),
        );
    // All / Meditations / Drawings
    Widget chip(String label, bool? value) => Padding(
          padding: const EdgeInsets.only(right: 8),
          child: ChoiceChip(
            label: Text(label),
            selected: _drawingsOnly == value,
            onSelected: (_) => setState(() => _drawingsOnly = value),
            showCheckmark: false,
            selectedColor: AppTheme.primary,
            labelStyle: TextStyle(
              color: _drawingsOnly == value ? (isDark ? Colors.black : Colors.white) : AppTheme.inkText,
              fontWeight: FontWeight.w600,
            ),
            backgroundColor: AppTheme.surface,
            side: BorderSide(color: AppTheme.divider),
          ),
        );
    // (Inner Lands only: Mind Art has no free drawing; any made on earlier
    // test builds are simply listed with the rest)
    final filters = Flavor.isInnerLands && _sessions.any((s) => s.isDrawingEntry) && _sessions.any((s) => !s.isDrawingEntry)
        ? Padding(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 12),
            child: Wrap(children: [chip('All', null), chip('Meditations', false), chip('Drawings', true)]),
          )
        : const SizedBox.shrink();
    final top = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [header, filters]);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: _isLoading
              ? Column(children: [top, const Expanded(child: Center(child: CircularProgressIndicator()))])
              : RefreshIndicator(
                  onRefresh: _loadSessions,
                  child: GalleryGrid(
                    header: top,
                    sessions: _shown,
                    onSessionTap: _onSessionTap,
                    onSessionLongPress: _onSessionLongPress,
                    isEditMode: _isEditMode,
                  ),
                ),
        ),
      ],
    );
  }
}

/// Detail screen showing all artwork from a session
class SessionDetailScreen extends StatefulWidget {
  final SavedSession session;
  final AppVisualTheme visualTheme;

  const SessionDetailScreen({
    super.key,
    required this.session,
    this.visualTheme = AppVisualTheme.blueNeon,
  });

  @override
  State<SessionDetailScreen> createState() => _SessionDetailScreenState();
}

class _SessionDetailScreenState extends State<SessionDetailScreen> {
  /// As shown: replaced with the saved version after an edit.
  late SavedSession session = widget.session;
  AppVisualTheme get visualTheme => widget.visualTheme;
  /// The drawing being looked at (index into `drawings`, not validDrawings).
  int _page = 0;

  /// Indexes in `drawings` of the drawings shown, in order.
  List<int> get _drawingIndexes => [
        for (var i = 0; i < session.drawings.length; i++)
          if (session.drawings[i] != null) i,
      ];

  /// AI enhance for the drawing on show: the result is a new entry.
  Future<void> _enhance(BuildContext context) async {
    final indexes = _drawingIndexes;
    if (indexes.isEmpty) return;
    final saved = await openEnhance(context, session, indexes[_page.clamp(0, indexes.length - 1)]);
    if (saved == null || !context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Added to your Journal')),
    );
  }

  /// 13/12/2026, as the Journal shows dates.
  static String _dmy(DateTime d) =>
      '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';

  /// An AI image's "Made from" line: the drawing it came from.
  String? _source;

  @override
  void initState() {
    super.initState();
    final from = session.sourceSessionTime;
    if (session.isAiImage && from != null) {
      DatabaseService().getSession(from).then((s) {
        if (!mounted) return;
        setState(() => _source = s == null
            ? 'Made from a drawing since deleted'
            : 'Made from ${s.displayTitle}, ${_dmy(s.sessionDate)}');
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final drawings = session.validDrawings;

    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        systemOverlayStyle: AppTheme.statusBarStyle,
        iconTheme: IconThemeData(color: visualTheme == AppVisualTheme.blueNeon ? Colors.white : AppTheme.inkText),
        title: Text(session.displayTitle, style: TextStyle(color: visualTheme == AppVisualTheme.blueNeon ? Colors.white : AppTheme.inkText)),
        actions: [
          // a free drawing (from the Draw tab) can be edited again;
          // meditation drawings never can, once their meditation is over
          if (AiEnhanceService.instance != null && session.validDrawings.isNotEmpty)
            IconButton(
              tooltip: 'Enhance with AI',
              icon: const Icon(Icons.auto_awesome_outlined),
              onPressed: () => _enhance(context),
            ),
          if (session.isFreeDrawing && Flavor.isInnerLands)
            IconButton(
              tooltip: 'Edit',
              icon: const Icon(Icons.edit_outlined),
              onPressed: () => _edit(context),
            ),
          // Builder: the share sheet is anchored to this button (iOS needs it)
          Builder(
            builder: (buttonContext) => IconButton(
              icon: const Icon(Icons.share),
              onPressed: () => _shareDrawings(buttonContext),
            ),
          ),
        ],
      ),
      body: Container(
        decoration: BoxDecoration(
          gradient: AppTheme.getBackgroundGradient(visualTheme),
          image: AppTheme.paperTextureFor(context),
        ),
        child: SafeArea(
          child: drawings.isEmpty
              ? const Center(
                  child: Text('No artwork in this session'),
                )
              : PageView.builder(
                  itemCount: drawings.length,
                  onPageChanged: (i) => _page = i,
                  itemBuilder: (context, index) {
                    final label = index < session.drawingLabels.length
                        ? session.drawingLabels[index]
                        : null;

                    return Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        children: [
                          // a drawing's own label (e.g. "Feet"), unless it just
                          // repeats the title (a free drawing's is its title)
                          if (label != null && label.isNotEmpty && label != session.displayTitle) ...[
                            Text(
                              label,
                              style: Theme.of(context).textTheme.titleLarge,
                            ),
                            const SizedBox(height: 16),
                          ],
                          Expanded(
                            child: Stack(
                              alignment: Alignment.center,
                              children: [
                                Container(
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(16),
                                    boxShadow: AppTheme.cardShadow,
                                  ),
                                  child: ClipRRect(
                                    borderRadius: BorderRadius.circular(16),
                                    child: Image.memory(
                                      drawings[index],
                                      fit: BoxFit.contain,
                                    ),
                                  ),
                                ),
                                // voice notes: play one, or list several
                                if (session.notesFor(_drawingIndexes[index]).isNotEmpty)
                                  Positioned(
                                    bottom: 16,
                                    right: 16,
                                    child: _NotesButton(notes: session.notesFor(_drawingIndexes[index])),
                                  ),
                              ],
                            ),
                          ),
                          if (_source != null) ...[
                            const SizedBox(height: 12),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(Icons.auto_awesome_outlined, size: 16, color: AppTheme.inkTextSoft),
                                const SizedBox(width: 6),
                                Flexible(child: Text(_source!, style: Theme.of(context).textTheme.bodyMedium)),
                              ],
                            ),
                          ],
                          // "2 of 3" only when there's more than one to swipe through
                          if (drawings.length > 1) ...[
                            const SizedBox(height: 16),
                            Text(
                              '${index + 1} of ${drawings.length}',
                              style: Theme.of(context).textTheme.bodyMedium,
                            ),
                          ],
                        ],
                      ),
                    );
                  },
                ),
        ),
      ),
    );
  }

  Future<void> _shareDrawings(BuildContext context) => shareSessionFiles(context, session);

  /// Reopens a free drawing for editing. Saved over it: shows the new
  /// version here. Saved under a new name: back to the Journal, where the
  /// new drawing is.
  Future<void> _edit(BuildContext context) async {
    final savedAs = await editFreeDrawing(context, session);
    if (savedAs == null || !context.mounted) return;
    if (savedAs != session.sessionTime) {
      Navigator.of(context).pop(true);
      return;
    }
    final fresh = await DatabaseService().getSession(savedAs);
    if (fresh != null && mounted) setState(() => session = fresh);
  }
}


/// Opens a free drawing (Draw tab) to carry on editing it; saving (which
/// asks for its title) replaces it, or adds it as a new drawing under a
/// new name. Returns the entry it was saved as, or null if not saved.
/// Meditation drawings are never edited this way.
Future<int?> editFreeDrawing(BuildContext context, SavedSession session, {DrawingStore? store}) async {
  assert(session.isFreeDrawing);
  store ??= DrawingStore();
  final name = DrawingStore.nameFor(session.sessionTime);
  final snap = await store.load(name);
  if (!context.mounted) return null;
  if (snap == null) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('This drawing can\'t be edited')),
    );
    return null;
  }
  final notes = session.notesFor(0);
  final result = await Navigator.of(context).push<PaintResult>(MaterialPageRoute(
    builder: (_) => PaintScreen(
      meditationId: session.meditationId,
      meditationTitle: session.meditationTitle,
      sessionTime: session.sessionTime,
      drawingIndex: 1,
      drawingName: session.meditationTitle,
      initialCanvas: snap,
      initialVoiceNotes: notes,
      asksTitle: true,
      // same name: replaces it (asked first); new name: a new drawing
      savedBefore: true,
    ),
  ));
  if (result == null || !result.saved) return null;
  final savedAs = result.savedAs ?? session.sessionTime;
  // the picture is saved; its editable copy too (a failure here mustn't
  // stop the Journal showing the new picture)
  if (result.canvas != null) {
    try {
      await store.save(DrawingStore.nameFor(savedAs), result.canvas!, voiceNotes: result.voiceNotes, preview: result.display);
    } catch (e) {
      debugPrint('Could not keep the drawing editable: $e');
    }
  }
  // AI enhance switched on: offered now (with Skip)
  if (context.mounted) {
    final saved = await DatabaseService().getSession(savedAs);
    if (saved != null && context.mounted) {
      // AI enhance used while drawing: not offered again
      if (!result.enhanced) await offerEnhance(Navigator.of(context), [(saved, 0)]);
    }
  }
  return savedAs;
}

/// Shares a session's drawings; if it has voice notes, asks whether to
/// include them (each next to its drawing).
/// Files are named after the body area, e.g. "Feet.png" and
/// "Feet - voice note.aac".
Future<void> shareSessionFiles(BuildContext context, SavedSession session) async {
  // with voice notes present, ask whether to include them
  var withAudio = false;
  final hasAudio = session.hasVoiceNotes;
  if (hasAudio) {
    final choice = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        scrollable: true, // short landscape screens
        backgroundColor: AppTheme.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text('Share', style: TextStyle(color: AppTheme.inkText)),
        content: Text('This session has voice notes. What would you like to share?',
            style: TextStyle(color: AppTheme.inkTextSoft)),
        actionsAlignment: MainAxisAlignment.center,
        actionsOverflowDirection: VerticalDirection.down,
        actionsOverflowButtonSpacing: 8,
        actions: [
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: AppTheme.primary,
                foregroundColor: AppTheme.isNeon ? Colors.black : Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 14),
              ),
              icon: const Icon(Icons.image_outlined),
              label: const Text('Drawings only'),
              onPressed: () => Navigator.pop(ctx, false),
            ),
          ),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: AppTheme.accent,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 14),
              ),
              icon: const Icon(Icons.mic_none_rounded),
              label: const Text('Drawings and audio'),
              onPressed: () => Navigator.pop(ctx, true),
            ),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text('Cancel', style: TextStyle(color: AppTheme.inkTextSoft)),
          ),
        ],
      ),
    );
    if (choice == null) return; // cancelled
    withAudio = choice;
  }
  try {
    final dir = await getTemporaryDirectory();
    final files = <XFile>[];
    final used = <String>{};
    for (var i = 0; i < session.drawings.length; i++) {
      final png = session.drawings[i];
      if (png == null) continue;
      final label = i < session.drawingLabels.length ? session.drawingLabels[i] : null;
      var name = (label == null || label.trim().isEmpty ? 'Drawing ${files.length + 1}' : label.trim())
          .replaceAll(RegExp(r'[^A-Za-z0-9 _-]'), '');
      if (name.isEmpty) name = 'Drawing ${i + 1}';
      while (used.contains(name)) {
        name = '$name ${i + 1}';
      }
      used.add(name);
      final image = File('${dir.path}/$name.png');
      await image.writeAsBytes(png);
      files.add(XFile(image.path, mimeType: 'image/png'));
      final notes = session.notesFor(i);
      if (withAudio) {
        for (var n = 0; n < notes.length; n++) {
          // "Feet - voice note.aac", or numbered when there are several
          final note = File('${dir.path}/$name - voice note${notes.length > 1 ? ' ${n + 1}' : ''}.aac');
          await note.writeAsBytes(notes[n]);
          files.add(XFile(note.path, mimeType: 'audio/aac'));
        }
      }
    }
    if (files.isEmpty || !context.mounted) return;
    await SharePlus.instance.share(ShareParams(
      files: files,
      text: 'My artwork from ${session.displayTitle}',
      sharePositionOrigin: shareOrigin(context),
    ));
  } catch (e) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to share: $e')),
      );
    }
  }
}

/// Where the share sheet comes from: the widget's on-screen rectangle.
/// iOS rejects a share without one ("sharePositionOrigin: argument must be set").
Rect shareOrigin(BuildContext context) {
  final box = context.findRenderObject();
  if (box is RenderBox && box.hasSize && !box.size.isEmpty) {
    return box.localToGlobal(Offset.zero) & box.size;
  }
  final size = MediaQuery.sizeOf(context);
  return Rect.fromCenter(center: size.center(Offset.zero), width: 1, height: 1);
}

/// A drawing's voice notes in the Journal: one plays at once; several open
/// a list to choose from.
class _NotesButton extends StatelessWidget {
  final List<Uint8List> notes;
  const _NotesButton({required this.notes});

  @override
  Widget build(BuildContext context) {
    final button = FloatingActionButton.small(
      heroTag: null,
      backgroundColor: AppTheme.calmBlue.withValues(alpha: 0.8),
      onPressed: () => notes.length == 1
          ? AudioRecordingService().playAudio(notes.first)
          : showVoiceNotesSheet(context, notes, editable: false),
      child: Icon(notes.length == 1 ? Icons.play_arrow : Icons.queue_music, color: Colors.white),
    );
    if (notes.length == 1) return button;
    return Badge(
      label: Text('${notes.length}'),
      backgroundColor: AppTheme.accent,
      child: button,
    );
  }
}
