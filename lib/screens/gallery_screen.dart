import '../config/flavor.dart';
import 'package:flutter/services.dart';
import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';
import 'package:path_provider/path_provider.dart';
import 'dart:io';
import 'paint_screen.dart';
import 'story_editor_screen.dart';
import '../services/drawing_store.dart';
import '../services/replay_store.dart';
import '../services/story_store.dart';
import 'story_video_screen.dart';
import '../config/theme.dart';
import '../models/saved_session.dart';
import '../services/database_service.dart';
import '../widgets/gallery_grid.dart';
import '../widgets/voice_notes_sheet.dart';
import 'dart:typed_data';
import '../services/audio_recording_service.dart';
import '../widgets/drawing_sheet.dart';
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

  /// AI images shown inside the entry they were made from (user: one
  /// swipeable entry), not as entries of their own.
  Map<int, List<SavedSession>> get _versionsOf {
    final here = {for (final s in _sessions) s.sessionTime};
    final out = <int, List<SavedSession>>{};
    for (final s in _sessions) {
      final from = s.sourceSessionTime;
      if (s.isAiImage && from != null && here.contains(from) && from != s.sessionTime) {
        (out[from] ??= []).add(s);
      }
    }
    for (final v in out.values) {
      v.sort((a, b) => a.sessionTime.compareTo(b.sessionTime));
    }
    return out;
  }

  List<SavedSession> get _entries {
    final inside = {for (final v in _versionsOf.values) for (final s in v) s.sessionTime};
    return [for (final s in _sessions) if (!inside.contains(s.sessionTime)) s];
  }

  List<SavedSession> get _shown => _drawingsOnly == null
      ? _entries
      : _entries.where((s) => s.isDrawingEntry == _drawingsOnly).toList();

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

  Future<void> _onSessionTap(SavedSession session) async {
    if (_isEditMode) {
      // In edit mode, tapping deletes
      _deleteSession(session);
      return;
    }
    // a story video: plays (a picture post opens like any picture)
    final video = session.isStory ? await StoryStore().videoOf(session.sessionTime) : null;
    if (!mounted) return;
    if (video != null) {
      await Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => StoryVideoScreen(session: session, video: video)),
      );
    } else {
      Navigator.of(context)
          .push<bool>(
            MaterialPageRoute(
              builder: (context) => SessionDetailScreen(
                session: session,
                visualTheme: widget.visualTheme,
                versions: _versionsOf[session.sessionTime] ?? const [],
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
      // with the AI images made from it (they're part of the entry)
      for (final v in _versionsOf[session.sessionTime] ?? const <SavedSession>[]) {
        await _databaseService.deleteSession(v.sessionTime);
      }
      await _databaseService.deleteSession(session.sessionTime);
      if (session.isFreeDrawing) await DrawingStore().delete(DrawingStore.nameFor(session.sessionTime));
      await ReplayStore().deleteSession(session.sessionTime);
      if (session.isStory) await StoryStore().delete(session.sessionTime);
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
                    '${_entries.length} ${_entries.length == 1 ? 'entry' : 'entries'}',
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
  /// The AI images made from it (user: one entry, swiped through: the
  /// drawings first, then its versions).
  final List<SavedSession> versions;

  const SessionDetailScreen({
    super.key,
    required this.session,
    this.visualTheme = AppVisualTheme.blueNeon,
    this.versions = const [],
  });

  @override
  State<SessionDetailScreen> createState() => _SessionDetailScreenState();
}

class _SessionDetailScreenState extends State<SessionDetailScreen> {
  /// As shown: replaced with the saved version after an edit.
  late SavedSession session = widget.session;

  @override
  void dispose() {
    // back to the Journal: no voice note left playing (user)
    AudioRecordingService().stopPlayback();
    _pageCtrl.dispose();
    super.dispose();
  }
  AppVisualTheme get visualTheme => widget.visualTheme;
  /// The drawing being looked at (index into `drawings`, not validDrawings).
  int _page = 0;

  late List<SavedSession> _versions = List.of(widget.versions);
  bool _zoomed = false;
  final _pageCtrl = PageController();

  static List<int> _indexesOf(SavedSession s) => [
        for (var i = 0; i < s.drawings.length; i++)
          if (s.drawings[i] != null) i,
      ];

  /// Every page: (whose picture, which of its drawings): its own drawings,
  /// then the AI images made from it.
  List<(SavedSession, int)> get _pages => [
        for (final i in _indexesOf(session)) (session, i),
        for (final v in _versions)
          for (final i in _indexesOf(v)) (v, i),
      ];

  (SavedSession, int)? get _onShow {
    final pages = _pages;
    return pages.isEmpty ? null : pages[_page.clamp(0, pages.length - 1)];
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
    final pages = _pages;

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
          // (no AI enhance button here: it's on the drawing screen, after Edit)
          // Builder: the share sheet is anchored to this button (iOS needs it)
          Builder(
            builder: (buttonContext) => IconButton(
              icon: const Icon(Icons.share),
              onPressed: () => _shareDrawings(buttonContext),
            ),
          ),
          // Inner Lands: any drawing can be opened in the drawing screen; at
          // the top right, round, where Save is on the drawing screen (user)
          if (Flavor.isInnerLands && pages.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(left: 2, right: 10),
              child: Material(
                color: AppTheme.isNeon ? AppTheme.primary.withValues(alpha: 0.16) : AppTheme.primary,
                shape: AppTheme.isNeon
                    ? CircleBorder(side: BorderSide(color: AppTheme.primary.withValues(alpha: 0.55)))
                    : const CircleBorder(),
                child: IconButton(
                  tooltip: 'Edit',
                  icon: const Icon(Icons.edit_outlined, color: Colors.white),
                  onPressed: () => _edit(context),
                ),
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
          child: pages.isEmpty
              ? const Center(
                  child: Text('No artwork in this session'),
                )
              : PageView.builder(
                  controller: _pageCtrl,
                  // zoomed in: dragging moves the picture, not the page
                  physics: _zoomed ? const NeverScrollableScrollPhysics() : null,
                  itemCount: pages.length,
                  onPageChanged: (i) => _page = i,
                  itemBuilder: (context, index) {
                    final (owner, at) = pages[index];
                    final picture = owner.drawings[at]!;
                    // (an AI version is labelled "... (Enhanced)" as it's saved)
                    final stored = at < owner.drawingLabels.length ? owner.drawingLabels[at] : null;
                    final label = owner.isAiImage && owner != session && (stored == null || stored.isEmpty)
                        ? '${session.displayTitle} (Enhanced)'
                        : stored;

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
                                    // pinch to zoom, drag to move about, double-tap back
                                    child: _ZoomablePicture(
                                      sheet: sheetBehind(owner),
                                      key: ValueKey(('zoom', owner.sessionTime, at)),
                                      picture: picture,
                                      onZoomed: (z) {
                                        if (z != _zoomed) setState(() => _zoomed = z);
                                      },
                                    ),
                                  ),
                                ),
                                // voice notes: play one, or list several
                                if (owner.notesFor(at).isNotEmpty)
                                  Positioned(
                                    bottom: 16,
                                    right: 16,
                                    child: _NotesButton(key: ValueKey((owner.sessionTime, at)), notes: owner.notesFor(at)),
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
                          if (pages.length > 1) ...[
                            const SizedBox(height: 16),
                            Text(
                              '${index + 1} of ${pages.length}',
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

  /// Inner Lands: a story video, the picture on show for Instagram etc.,
  /// or the files themselves. Mind Art: the files, as before.
  Future<void> _shareDrawings(BuildContext context) async {
    if (!Flavor.isInnerLands) return shareSessionFiles(context, session);
    final choice = await showModalBottomSheet<String>(
      context: this.context,
      backgroundColor: AppTheme.surface,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 8),
            ListTile(
              key: const ValueKey('share-story'),
              leading: Icon(Icons.movie_creation_outlined, color: AppTheme.primary),
              title: const Text('Story video'),
              subtitle: const Text('Your drawings and the meditation\'s words, for Instagram, TikTok, Snapchat...'),
              onTap: () => Navigator.pop(ctx, 'story'),
            ),
            ListTile(
              key: const ValueKey('share-picture'),
              leading: Icon(Icons.crop_portrait, color: AppTheme.primary),
              title: const Text('Picture post'),
              subtitle: const Text('This picture, ready for a story or a post'),
              onTap: () => Navigator.pop(ctx, 'picture'),
            ),
            ListTile(
              key: const ValueKey('share-files'),
              leading: Icon(Icons.folder_outlined, color: AppTheme.primary),
              title: const Text('Drawings as files'),
              onTap: () => Navigator.pop(ctx, 'files'),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (!mounted || choice == null) return;
    if (choice == 'files') {
      if (context.mounted) return shareSessionFiles(context, session);
      return;
    }
    AudioRecordingService().stopPlayback();
    final page = _onShow;
    await Navigator.push(
      this.context,
      MaterialPageRoute(
        builder: (_) => StoryEditorScreen(
          session: session,
          versions: _versions,
          picture: choice == 'picture' ? page?.$2 : null,
          pictureOwner: choice == 'picture' ? page?.$1 : null,
        ),
      ),
    );
  }

  /// Reopens a free drawing for editing. Saved over it: shows the new
  /// version here. Saved under a new name: back to the Journal, where the
  /// new drawing is.
  Future<void> _edit(BuildContext context) async {
    final page = _onShow;
    if (page == null) return;
    final (owner, index) = page;
    // a free drawing with its editable copy: its strokes, layers, text...;
    // anything else (an AI version, a meditation's drawing): its picture,
    // to paint over, saved back in its place
    final editable = owner == session &&
        session.isFreeDrawing &&
        await DrawingStore().exists(DrawingStore.nameFor(session.sessionTime));
    if (!context.mounted) return;
    if (!editable) {
      if (await editAsPicture(context, owner, index) && context.mounted) {
        final fresh = await DatabaseService().getSession(owner.sessionTime);
        if (fresh != null && mounted) {
          setState(() {
            if (owner == session) {
              session = fresh;
            } else {
              final k = _versions.indexOf(owner);
              if (k >= 0) _versions[k] = fresh;
            }
          });
        }
      }
      return;
    }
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


/// Opens drawing [index] (0-based) of [session] in the drawing screen as a
/// picture to paint over (a meditation's drawing, an AI image, a drawing
/// with no editable copy); saving puts the new picture back in its place.
/// True if it was saved.
Future<bool> editAsPicture(BuildContext context, SavedSession session, int index) async {
  final picture = index < session.drawings.length ? session.drawings[index] : null;
  if (picture == null) return false;
  final label = index < session.drawingLabels.length ? session.drawingLabels[index] : null;
  final result = await Navigator.of(context).push<PaintResult>(MaterialPageRoute(
    builder: (_) => PaintScreen(
      meditationId: session.meditationId,
      meditationTitle: session.meditationTitle,
      sessionTime: session.sessionTime,
      drawingIndex: index + 1,
      drawingName: label ?? session.displayTitle,
      initialVoiceNotes: session.notesFor(index),
      startFromImage: picture,
      // (saved back in its place, under its name: not asked)
    ),
  ));
  // (the drawing screen saved it in place: same entry, same drawing)
  return result != null && result.saved;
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
  // (user: AI enhance only when its button is chosen, never offered by itself)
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

/// A drawing's voice notes in the Journal: one plays at once (the button
/// turns to stop, with a soft pulse while it plays; tap to stop); several
/// open a list to choose from.
class _NotesButton extends StatefulWidget {
  final List<Uint8List> notes;
  const _NotesButton({super.key, required this.notes});

  @override
  State<_NotesButton> createState() => _NotesButtonState();
}

class _NotesButtonState extends State<_NotesButton> with SingleTickerProviderStateMixin {
  bool _playing = false;
  late final AnimationController _pulse =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1100));

  Future<void> _toggle() async {
    final audio = AudioRecordingService();
    if (_playing) {
      await audio.stopPlayback();
      _stopped();
      return;
    }
    setState(() => _playing = true);
    _pulse.repeat(reverse: true);
    await audio.playAudio(widget.notes.first, whenFinished: _stopped);
  }

  void _stopped() {
    if (!mounted) return;
    _pulse.stop();
    _pulse.value = 0;
    setState(() => _playing = false);
  }

  @override
  void dispose() {
    if (_playing) AudioRecordingService().stopPlayback();
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final notes = widget.notes;
    final button = AnimatedBuilder(
      animation: _pulse,
      builder: (context, child) => DecoratedBox(
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          boxShadow: _playing
              ? [
                  BoxShadow(
                    color: AppTheme.accent.withValues(alpha: 0.25 + 0.35 * _pulse.value),
                    blurRadius: 6 + 12 * _pulse.value,
                    spreadRadius: 1 + 5 * _pulse.value,
                  ),
                ]
              : const [],
        ),
        child: child,
      ),
      child: FloatingActionButton.small(
        heroTag: null,
        tooltip: _playing ? 'Stop' : 'Play',
        backgroundColor: (_playing ? AppTheme.accent : AppTheme.calmBlue).withValues(alpha: 0.85),
        onPressed: () => notes.length == 1 ? _toggle() : showVoiceNotesSheet(context, notes, editable: false),
        child: Icon(
          notes.length == 1 ? (_playing ? Icons.stop_rounded : Icons.play_arrow) : Icons.queue_music,
          color: Colors.white,
        ),
      ),
    );
    if (notes.length == 1) return button;
    return Badge(
      label: Text('${notes.length}'),
      backgroundColor: AppTheme.accent,
      child: button,
    );
  }
}

/// A picture in the Journal: pinch to zoom (up to 5x) and drag to look
/// around; double-tap to go back to the whole picture. Tells [onZoomed]
/// whether it's zoomed in (so the pages don't turn under the finger).
class _ZoomablePicture extends StatefulWidget {
  final Uint8List picture;
  final ValueChanged<bool> onZoomed;
  const _ZoomablePicture({super.key, required this.picture, required this.onZoomed, this.sheet});
  /// The sheet it was made on, behind it (see [sheetBehind]).
  final Color? sheet;

  @override
  State<_ZoomablePicture> createState() => _ZoomablePictureState();
}

class _ZoomablePictureState extends State<_ZoomablePicture> with SingleTickerProviderStateMixin {
  final _ctrl = TransformationController();
  late final AnimationController _back = AnimationController(vsync: this, duration: const Duration(milliseconds: 260))
    ..addListener(() {
      final a = _from;
      if (a != null) _ctrl.value = Matrix4Tween(begin: a, end: Matrix4.identity()).transform(_back.value);
    });
  Matrix4? _from;

  double get _scale => _ctrl.value.getMaxScaleOnAxis();

  bool _zoomedIn = false;

  void _report() {
    final z = _scale > 1.01;
    if (z != _zoomedIn) setState(() => _zoomedIn = z);
    widget.onZoomed(z);
  }

  void _reset() {
    _from = _ctrl.value.clone();
    _back.forward(from: 0).whenComplete(_report);
  }

  @override
  void dispose() {
    _back.dispose();
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onDoubleTap: _scale > 1.01 ? _reset : null,
      child: InteractiveViewer(
        transformationController: _ctrl,
        minScale: 1,
        maxScale: 5,
        // whole picture: one-finger drags turn the page; zoomed: they move
        // the picture
        panEnabled: _zoomedIn,
        onInteractionUpdate: (_) => _report(),
        onInteractionEnd: (_) => _report(),
        child: onSheet(widget.sheet, Image.memory(widget.picture, fit: BoxFit.contain)),
      ),
    );
  }
}
