import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../config/flavor.dart';

import '../config/theme.dart';
import '../models/saved_session.dart';
import '../services/purchases_service.dart';
import 'plus_screen.dart';
import '../services/ai_enhance_service.dart';
import '../services/audio_recording_service.dart';
import '../services/database_service.dart';
import '../services/settings_service.dart';
import '../widgets/audio_record_dialog.dart';
import '../widgets/sign_in_sheet.dart';

/// Opens AI enhance for one drawing of a Journal entry (0-based [index]),
/// asking first, once, whether drawings may be sent to the AI. Returns the
/// sessionTime of the new entry if an image was kept.
Future<int?> openEnhance(BuildContext context, SavedSession source, int index) async {
  final outcome = await openEnhanceFor(context, source, index);
  return outcome?.savedAs;
}

/// Whether drawings may be sent to the AI: asked the first time, then on.
Future<bool> _askConsent(BuildContext context) async {
  final settings = SettingsService();
  if (!settings.getAiConsent()) {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        scrollable: true,
        backgroundColor: AppTheme.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        icon: Icon(Icons.auto_awesome_outlined, color: AppTheme.primary),
        title: Text('AI enhance', style: TextStyle(color: AppTheme.inkText)),
        content: Text(
          'Your drawing, and the voice notes and words you choose to add, are sent to Google\'s Gemini AI '
          'to make the image. ${Flavor.appName} doesn\'t keep them.\n\nIt will also be offered after each drawing, '
          'which you can skip. Change this in Settings.',
          style: TextStyle(color: AppTheme.inkTextSoft),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text('Not now', style: TextStyle(color: AppTheme.inkTextSoft)),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
                backgroundColor: AppTheme.primary, foregroundColor: AppTheme.isNeon ? Colors.black : Colors.white),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Continue'),
          ),
        ],
      ),
    );
    if (ok != true) return false;
    await settings.setAiConsent(true);
  }
  return true;
}

/// Opens Enhance on [source]'s drawing [index] (consent asked first, once
/// ever), returning how it was left. For a picture painted over an earlier
/// round's image: [linkTo] (entry, 1-based drawing) is the original drawing
/// whose AI entry the kept image joins as a version, and [lastRound] that
/// earlier image, sent along so the new one builds on it.
Future<EnhanceOutcome?> openEnhanceFor(BuildContext context, SavedSession source, int index,
    {(int, int)? linkTo, Uint8List? lastRound, bool keepsToJournal = true}) async {
  if (!await _askConsent(context) || !context.mounted) return null;
  return Navigator.of(context).push<EnhanceOutcome>(MaterialPageRoute(
    builder: (_) => EnhanceScreen(
        source: source, index: index, linkTo: linkTo, lastRound: lastRound, keepsToJournal: keepsToJournal),
  ));
}

/// How the Enhance screen was left: an image kept (its entry), or, when it
/// was offered, the rest skipped too.
class EnhanceOutcome {
  final int? savedAs;
  final bool skipAll;
  /// The image kept, if one was.
  final Uint8List? image;
  /// Voice notes recorded on the Enhance screen.
  final List<Uint8List> notes;
  const EnhanceOutcome({this.savedAs, this.skipAll = false, this.image, this.notes = const []});
}

/// After drawings are saved, with AI enhance switched on: offers each in
/// turn ([drawings] = (entry, 0-based index)), each with Skip, and Skip all
/// when more follow. Uses [navigator] so it can run after the screen that
/// made the drawings has closed. Returns how many images were kept.
Future<int> offerEnhance(NavigatorState navigator, List<(SavedSession, int)> drawings) async {
  if (AiEnhanceService.instance == null || !SettingsService().getAiConsent()) return 0;
  var kept = 0;
  for (var i = 0; i < drawings.length; i++) {
    final (session, index) = drawings[i];
    if (!navigator.mounted) break;
    final outcome = await navigator.push<EnhanceOutcome>(MaterialPageRoute(
      builder: (_) => EnhanceScreen(source: session, index: index, offered: true, moreToCome: i < drawings.length - 1),
    ));
    if (outcome?.savedAs != null) kept++;
    if (outcome?.skipAll == true) break;
  }
  return kept;
}

enum _Stage { compose, working, result }

/// AI enhance: the drawing, with optionally its voice note and some words,
/// and how closely to follow it -> an image, which can be changed further
/// (each change is a new version), then kept as a new Journal entry or
/// discarded. The drawing itself is never changed.
class EnhanceScreen extends StatefulWidget {
  final SavedSession source;

  /// Which of the entry's drawings (0-based, in `drawings`).
  final int index;

  /// Defaults to [AiEnhanceService.instance].
  final AiEnhanceService? service;
  final DatabaseService? database;

  /// Opened by itself after saving: shows Skip (and Skip all if [moreToCome]).
  final bool offered;
  final bool moreToCome;

  const EnhanceScreen({
    super.key,
    required this.source,
    required this.index,
    this.service,
    this.database,
    this.offered = false,
    this.moreToCome = false,
    this.linkTo,
    this.lastRound,
    this.keepsToJournal = true,
  });

  /// Kept images join this drawing's AI entry (entry, 1-based drawing)
  /// instead of [source]'s: the original, when [source] is it painted over.
  final (int, int)? linkTo;

  /// Keep saves the image as a Journal entry of its own; false (from the
  /// drawing sheet): it only goes back, to be painted over and saved with
  /// the drawing.
  final bool keepsToJournal;

  /// The image kept last round, which [source] is painted over.
  final Uint8List? lastRound;

  @override
  State<EnhanceScreen> createState() => _EnhanceScreenState();
}

class _EnhanceScreenState extends State<EnhanceScreen> {
  late final AiEnhanceService _ai = widget.service ?? AiEnhanceService.instance!;
  late final Uint8List _drawing = widget.source.drawings[widget.index]!;
  late final String? _label =
      widget.index < widget.source.drawingLabels.length ? widget.source.drawingLabels[widget.index] : null;

  late final DatabaseService _db = widget.database ?? DatabaseService();

  /// The drawing's voice notes, with any recorded here (which are saved to
  /// the drawing at once, like notes made while drawing).
  late final List<Uint8List> _notes = List.of(widget.source.notesFor(widget.index));

  /// Which notes go to the AI: all, unless unticked.
  late final Set<int> _sendNotes = {for (var i = 0; i < _notes.length; i++) i};

  /// Notes recorded here: also kept with the AI image.
  final _recordedHere = <Uint8List>[];
  DateTime _startedAt = DateTime.now();

  /// The newest image and what was shown before it (it fades in from that).
  (String, Uint8List)? _arrivedFrom;
  int? _playingNote;
  final _text = TextEditingController();
  /// Always closely (user: no choice to follow it loosely).
  static const _follow = FollowDrawing.closely;
  RenderStyle _style = RenderStyle.handDrawn;

  _Stage _stage = _Stage.compose;
  int? _credits;
  String? _error;
  final _versions = <AiImage>[];
  int _selected = 0;
  bool _comparing = false;
  String _workingLabel = 'Creating your image';

  @override
  void initState() {
    super.initState();
    _refreshCredits();
  }

  @override
  void dispose() {
    _text.dispose();
    AudioRecordingService().stopPlayback();
    super.dispose();
  }

  /// An account with unlimited images (the owner, chosen people).
  bool _unlimited = false;
  bool get _outOfCredits => _credits == 0 && !_unlimited;

  Future<void> _refreshCredits() async {
    // signed out: nothing to show until they sign in (on Create)
    if (_ai.account.value?.ready != true) return;
    try {
      final c = await _ai.credits();
      if (mounted) {
        setState(() {
          _credits = c;
          _unlimited = _ai.unlimited;
        });
      }
      await _findPrevious();
    } on AiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'Couldn\'t reach the AI. Check your connection.');
    }
  }

  /// An earlier drawing sent along for continuity (e.g. Transformation's
  /// Before with its After), and the image kept from it, if the config asks.
  Uint8List? _previousDrawing;
  Uint8List? _previousAiImage;
  String? _previousLabel;

  Future<void> _findPrevious() async {
    final s = widget.source;
    final rule = _ai.previousRules.where((r) => r.appliesTo(s.meditationId, _label)).firstOrNull;
    if (rule == null) return;
    // the nearest earlier drawing with that name
    int? prev;
    for (var i = widget.index - 1; i >= 0; i--) {
      final l = i < s.drawingLabels.length ? s.drawingLabels[i] : null;
      if (s.drawings[i] != null && (l ?? '').trim().toLowerCase() == rule.fromLabel.toLowerCase()) {
        prev = i;
        break;
      }
    }
    if (prev == null) return;
    final ai = rule.sendAiImage ? await _db.latestAiImageFor(s.sessionTime, prev + 1) : null;
    if (!mounted) return;
    setState(() {
      _previousLabel = rule.fromLabel;
      _previousDrawing = rule.sendDrawing ? s.drawings[prev!] : null;
      _previousAiImage = ai;
    });
  }

  String get _title {
    final label = _label;
    return label != null && label.isNotEmpty ? label : widget.source.displayTitle;
  }

  Future<void> _run(Future<AiImage> Function() work, String label) async {
    final before = _stage;
    setState(() {
      _stage = _Stage.working;
      _workingLabel = label;
      _error = null;
    });
    try {
      final from = _versions.isEmpty ? _drawing : _versions[_selected].image;
      _startedAt = DateTime.now();
      final image = await work();
      // (learning how long images take, for the estimate)
      unawaited(SettingsService().noteAiSeconds(DateTime.now().difference(_startedAt).inMilliseconds / 1000));
      if (!mounted) return;
      setState(() {
        _arrivedFrom = (image.jobId, from);
        _versions.add(image);
        _selected = _versions.length - 1;
        _credits = image.credits ?? _credits;
        _unlimited = image.credits == null;
        _stage = _Stage.result;
      });
    } on AiException catch (e) {
      if (!mounted) return;
      setState(() {
        _stage = before;
        _error = e.problem == AiProblem.noCredits ? 'You have no credits left.' : e.message;
        if (e.problem == AiProblem.noCredits) _credits = 0;
        if (e.problem == AiProblem.signIn && e.message.isEmpty) _error = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _stage = before;
        _error = 'Something went wrong. Please try again.';
      });
    }
  }

  /// Signs in first if needed, then reads the credits and what goes along.
  Future<bool> _ready() async {
    if (_ai.account.value?.ready != true) {
      if (!await ensureSignedIn(context, _ai)) return false;
      await _refreshCredits();
    }
    return mounted && !_outOfCredits;
  }

  Future<void> _create() async {
    FocusScope.of(context).unfocus();
    AudioRecordingService().stopPlayback();
    if (!await _ready()) return;
    final request = AiRequest(
      drawing: _drawing,
      voiceNotes: [for (var i = 0; i < _notes.length; i++) if (_sendNotes.contains(i)) _notes[i]],
      text: _text.text,
      follow: _follow,
      style: _style,
      meditationId: widget.source.meditationId,
      label: _label,
      previousDrawing: _previousDrawing,
      previousAiImage: _previousAiImage,
      lastRound: widget.lastRound,
      // the drawing on its own sheet (not white): its background is kept
      background: AppTheme.sheet.toARGB32(),
      // the figure they use: a central person is probably them
      figure: SettingsService().getGender(),
    );
    _run(() => _ai.create(request), 'Creating your image');
  }

  Future<void> _tweak() async {
    if (!await _ready()) return;
    final change = await _askTweak();
    if (change == null) return;
    final (instruction, audio) = change;
    if (instruction.isEmpty && audio == null) return;
    final from = _versions[_selected];
    _run(() => _ai.tweak(from.jobId, instruction, audio: audio), 'Changing your image');
  }

  Future<void> _keep() async {
    final chosen = _versions[_selected];
    // from the drawing sheet: the image goes back onto it, to paint over;
    // it's saved with the drawing (no entry of its own)
    if (!widget.keepsToJournal) {
      Navigator.of(context).pop(EnhanceOutcome(image: chosen.image, notes: _recordedHere));
      return;
    }
    final saved = await _db.saveAiImage(
      title: _title,
      image: chosen.image,
      // its drawing's own label, marked as the enhanced version
      label: '${_label ?? widget.source.displayTitle} (Enhanced)',
      sourceSessionTime: widget.linkTo?.$1 ?? widget.source.sessionTime,
      sourceDrawingIndex: widget.linkTo?.$2 ?? widget.index + 1,
      voiceNotes: _recordedHere,
    );
    if (mounted) Navigator.of(context).pop(EnhanceOutcome(savedAs: saved, image: chosen.image, notes: _recordedHere));
  }

  /// Leaving with images not kept, or while one is being made, asks first.
  Future<bool> _confirmLeave() async {
    if (_versions.isEmpty && _stage != _Stage.working) return true;
    final leave = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppTheme.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text(_stage == _Stage.working ? 'Stop waiting?' : 'Discard?', style: TextStyle(color: AppTheme.inkText)),
        content: Text(
          _stage == _Stage.working
              ? 'The image being made will be lost, and its credit is still used.'
              : 'The ${_versions.length == 1 ? 'image' : '${_versions.length} images'} made here won\'t be kept.',
          style: TextStyle(color: AppTheme.inkTextSoft),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text('Cancel', style: TextStyle(color: AppTheme.inkTextSoft))),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(_stage == _Stage.working ? 'Leave' : 'Discard', style: TextStyle(color: AppTheme.accent)),
          ),
        ],
      ),
    );
    return leave == true;
  }

  Future<void> _leave() async {
    if (await _confirmLeave() && mounted) Navigator.of(context).pop();
  }

  /// What should change: typed, spoken (a voice note), or both.
  Future<(String, Uint8List?)?> _askTweak() {
    final controller = TextEditingController();
    Uint8List? spoken;
    return showModalBottomSheet<(String, Uint8List?)>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppTheme.surface,
      constraints: const BoxConstraints(maxWidth: 560),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) => Padding(
          padding: EdgeInsets.fromLTRB(24, 20, 24, 16 + MediaQuery.viewInsetsOf(ctx).bottom),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('What should change?',
                  style: Theme.of(ctx).textTheme.titleMedium?.copyWith(color: AppTheme.inkText)),
              const SizedBox(height: 4),
              Text('Type it, say it, or both.', style: TextStyle(color: AppTheme.inkTextSoft, fontSize: 13)),
              const SizedBox(height: 12),
              TextField(
                controller: controller,
                minLines: 2,
                maxLines: 4,
                maxLength: 500,
                textCapitalization: TextCapitalization.sentences,
                style: TextStyle(color: AppTheme.inkText),
                decoration: _fieldDecoration('e.g. softer light, add a sunrise'),
                onChanged: (_) => setSheet(() {}),
              ),
              const SizedBox(height: 8),
              // the change, spoken
              if (spoken == null)
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppTheme.inkText,
                    side: BorderSide(color: AppTheme.divider),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  ),
                  icon: Icon(Icons.mic_none, color: AppTheme.accent),
                  label: const Text('Say it'),
                  onPressed: () async {
                    final note = await showVoiceNoteSheet(ctx);
                    if (note != null && note.isNotEmpty) setSheet(() => spoken = note);
                  },
                )
              else
                Row(children: [
                  Icon(Icons.graphic_eq, color: AppTheme.accent),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text('Your voice note · ${_clock(AudioRecordingService.aacDuration(spoken!))}',
                        style: TextStyle(color: AppTheme.inkText)),
                  ),
                  IconButton(
                    tooltip: 'Remove the voice note',
                    icon: Icon(Icons.close, color: AppTheme.inkTextSoft),
                    onPressed: () => setSheet(() => spoken = null),
                  ),
                ]),
              const SizedBox(height: 8),
              FilledButton.icon(
                style: _primaryButton(),
                icon: const Icon(Icons.auto_awesome),
                label: Text(_unlimited ? 'Change it' : 'Change it · 1 credit'),
                onPressed: controller.text.trim().isEmpty && spoken == null
                    ? null
                    : () => Navigator.pop(ctx, (controller.text.trim(), spoken)),
              ),
            ],
          ),
        ),
      ),
    );
  }

  static String _clock(Duration d) => '${d.inMinutes}:${(d.inSeconds % 60).toString().padLeft(2, '0')}';

  InputDecoration _fieldDecoration(String hint) => InputDecoration(
        hintText: hint,
        hintStyle: TextStyle(color: AppTheme.inkTextMuted),
        filled: true,
        fillColor: AppTheme.isNeon ? Colors.white.withValues(alpha: 0.05) : Colors.white.withValues(alpha: 0.6),
        counterText: '',
        border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: AppTheme.divider)),
        enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: AppTheme.divider)),
        focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14), borderSide: BorderSide(color: AppTheme.primary)),
      );

  ButtonStyle _primaryButton() => FilledButton.styleFrom(
        backgroundColor: AppTheme.accent,
        foregroundColor: Colors.white,
        disabledBackgroundColor: AppTheme.divider,
        padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 20),
        textStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 16),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      );

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: _versions.isEmpty && _stage != _Stage.working,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _leave();
      },
      // the paper runs behind the app bar too
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: AppTheme.getBackgroundGradient(AppTheme.current),
          image: AppTheme.paperTextureFor(context),
        ),
        child: Scaffold(
          backgroundColor: Colors.transparent,
          appBar: AppBar(
            backgroundColor: Colors.transparent,
            surfaceTintColor: Colors.transparent,
            scrolledUnderElevation: 0,
            systemOverlayStyle: AppTheme.statusBarStyle,
            iconTheme: IconThemeData(color: AppTheme.inkText),
            title: Text('Enhance', style: TextStyle(color: AppTheme.inkText)),
            actions: [
              Padding(
                padding: const EdgeInsets.only(right: 16),
                child: _CreditsChip(credits: _credits, unlimited: _unlimited),
              ),
            ],
          ),
          body: SafeArea(
            top: false,
            child: AnimatedSwitcher(
              duration: AppTheme.normalAnimation,
              child: switch (_stage) {
                _Stage.compose => _compose(context),
                _Stage.working => _working(context),
                _Stage.result => _result(context),
              },
            ),
          ),
        ),
      ),
    );
  }

  // ---- compose ----------------------------------------------------------

  Widget _compose(BuildContext context) {
    final landscape = MediaQuery.sizeOf(context).width > MediaQuery.sizeOf(context).height;
    final picture = _Picture(image: _drawing);
    final options = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // (user: always closely, no choice of that; a choice of how it's
        // rendered instead)
        _sectionLabel('Make it'),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final style in RenderStyle.values)
              ChoiceChip(
                label: Text(style.label),
                selected: _style == style,
                showCheckmark: false,
                onSelected: (_) => setState(() => _style = style),
                labelStyle: TextStyle(
                  color: _style == style ? (AppTheme.isNeon ? Colors.black : Colors.white) : AppTheme.inkText,
                  fontWeight: FontWeight.w600,
                ),
                selectedColor: AppTheme.primary,
                backgroundColor: Colors.transparent,
                side: BorderSide(color: _style == style ? Colors.transparent : AppTheme.divider),
              ),
          ],
        ),
        const SizedBox(height: 6),
        Text('Your shapes, layout, colours and background are kept.',
            style: TextStyle(color: AppTheme.inkTextSoft, fontSize: 13)),
        if (_previousDrawing != null || _previousAiImage != null) ...[
          const SizedBox(height: 20),
          _sectionLabel('Also sent, for continuity'),
          Row(
            children: [
              for (final (img, badge) in [
                if (_previousDrawing != null) (_previousDrawing!, Icons.brush_outlined),
                if (_previousAiImage != null) (_previousAiImage!, Icons.auto_awesome),
              ])
                Padding(
                  padding: const EdgeInsets.only(right: 10),
                  child: Stack(
                    children: [
                      Container(
                        width: 72,
                        height: 72,
                        decoration: BoxDecoration(
                          color: AppTheme.sheet,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: AppTheme.divider),
                        ),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(10),
                          child: Image.memory(img, fit: BoxFit.contain),
                        ),
                      ),
                      Positioned(right: 4, bottom: 4, child: Icon(badge, size: 16, color: AppTheme.primary)),
                    ],
                  ),
                ),
              Flexible(
                child: Text('Your $_previousLabel', style: TextStyle(color: AppTheme.inkTextSoft)),
              ),
            ],
          ),
        ],
        const SizedBox(height: 20),
        _sectionLabel(_notes.length > 1 ? 'Voice notes' : 'Voice note'),
        _voiceRow(),
        const SizedBox(height: 20),
        _sectionLabel('Your words'),
        TextField(
          controller: _text,
          minLines: 2,
          maxLines: 5,
          maxLength: 1000,
          textCapitalization: TextCapitalization.sentences,
          style: TextStyle(color: AppTheme.inkText),
          decoration: _fieldDecoration('Optional: what you\'d like to see'),
        ),
        if (_error != null) ...[
          const SizedBox(height: 12),
          Text(_error!, style: TextStyle(color: AppTheme.accent)),
        ],
        const SizedBox(height: 16),
        FilledButton.icon(
          style: _primaryButton(),
          icon: const Icon(Icons.auto_awesome),
          label: Text(_outOfCredits ? 'No credits left' : _unlimited ? 'Create' : 'Create · 1 credit'),
          onPressed: _outOfCredits ? null : _create,
        ),
        // out of images: Plus or a top-up (when purchases are set up)
        if (_outOfCredits && PurchasesService.instance != null) ...[
          const SizedBox(height: 8),
          TextButton.icon(
            icon: const Icon(Icons.workspace_premium_outlined),
            label: const Text('Get more images'),
            onPressed: () async {
              if (await openPlus(context)) _refreshCredits();
            },
          ),
        ],
        if (widget.offered) ...[
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: TextButton(
                  style: TextButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 14)),
                  onPressed: () => Navigator.of(context).pop(const EnhanceOutcome()),
                  child: Text('Skip', style: TextStyle(color: AppTheme.inkText, fontSize: 16)),
                ),
              ),
              if (widget.moreToCome)
                Expanded(
                  child: TextButton(
                    style: TextButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 14)),
                    onPressed: () => Navigator.of(context).pop(const EnhanceOutcome(skipAll: true)),
                    child: Text('Skip all', style: TextStyle(color: AppTheme.inkTextSoft, fontSize: 16)),
                  ),
                ),
            ],
          ),
        ],
        const SizedBox(height: 8),
      ],
    );
    if (landscape) {
      return Row(
        key: const ValueKey('compose'),
        children: [
          Expanded(flex: 2, child: Padding(padding: const EdgeInsets.all(16), child: picture)),
          Expanded(
            flex: 3,
            child: SingleChildScrollView(padding: const EdgeInsets.fromLTRB(8, 8, 24, 16), child: options),
          ),
        ],
      );
    }
    return SingleChildScrollView(
      key: const ValueKey('compose'),
      padding: const EdgeInsets.fromLTRB(24, 8, 24, 16),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(height: MediaQuery.sizeOf(context).height * 0.32, child: picture),
              const SizedBox(height: 20),
              options,
            ],
          ),
        ),
      ),
    );
  }

  Widget _sectionLabel(String text) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Text(text, style: TextStyle(color: AppTheme.primary, fontWeight: FontWeight.bold)),
      );

  /// The drawing's notes (play, tick to send) and a button to record another.
  Widget _voiceRow() {
    String fmt(Duration d) => '${d.inSeconds ~/ 60}:${(d.inSeconds % 60).toString().padLeft(2, '0')}';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var i = 0; i < _notes.length; i++)
          Row(
            children: [
              IconButton.filled(
                style: IconButton.styleFrom(
                  backgroundColor: AppTheme.primary,
                  foregroundColor: AppTheme.isNeon ? Colors.black : Colors.white,
                ),
                tooltip: _playingNote == i ? 'Stop' : 'Play',
                icon: Icon(_playingNote == i ? Icons.stop_rounded : Icons.play_arrow_rounded),
                onPressed: () => _play(i),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Note ${i + 1}  ${fmt(AudioRecordingService.aacDuration(_notes[i]))}',
                  style: TextStyle(color: AppTheme.inkText, fontFeatures: const [FontFeature.tabularFigures()]),
                ),
              ),
              Checkbox(
                value: _sendNotes.contains(i),
                activeColor: AppTheme.primary,
                onChanged: (v) => setState(() => v == true ? _sendNotes.add(i) : _sendNotes.remove(i)),
              ),
            ],
          ),
        OutlinedButton.icon(
          style: OutlinedButton.styleFrom(
            foregroundColor: AppTheme.inkText,
            side: BorderSide(color: AppTheme.divider),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          ),
          icon: Icon(Icons.mic_none_rounded, color: AppTheme.accent),
          label: Text(_notes.isEmpty ? 'Record one' : 'Record another'),
          onPressed: _record,
        ),
      ],
    );
  }

  Future<void> _play(int i) async {
    final audio = AudioRecordingService();
    if (_playingNote == i) {
      await audio.stopPlayback();
      if (mounted) setState(() => _playingNote = null);
      return;
    }
    if (_playingNote != null) await audio.stopPlayback();
    setState(() => _playingNote = i);
    await audio.playAudio(_notes[i], whenFinished: () {
      if (mounted && _playingNote == i) setState(() => _playingNote = null);
    });
  }

  /// A new note: saved to the drawing straight away (as if recorded while
  /// drawing), sent to the AI, and kept with the AI image too.
  Future<void> _record() async {
    if (_playingNote != null) {
      await AudioRecordingService().stopPlayback();
      if (mounted) setState(() => _playingNote = null);
    }
    if (!mounted) return;
    final note = await showVoiceNoteSheet(context);
    if (note == null || !mounted) return;
    try {
      // (from the drawing sheet: kept with the drawing when it's saved)
      if (widget.keepsToJournal) await _db.addVoiceNote(widget.source.sessionTime, widget.index + 1, note);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Couldn\'t save the voice note: $e')));
      }
      return;
    }
    if (!mounted) return;
    setState(() {
      _notes.add(note);
      _sendNotes.add(_notes.length - 1);
      _recordedHere.add(note);
    });
  }

  // ---- working ----------------------------------------------------------

  Widget _working(BuildContext context) {
    final showing = _versions.isEmpty ? _drawing : _versions[_selected].image;
    return Padding(
      key: const ValueKey('working'),
      padding: const EdgeInsets.all(24),
      child: Column(
        children: [
          Expanded(child: _Picture(image: showing, shimmer: true)),
          const SizedBox(height: 24),
          Text(_workingLabel, style: Theme.of(context).textTheme.titleMedium?.copyWith(color: AppTheme.inkText)),
          const SizedBox(height: 12),
          // an estimate (the AI doesn't report its progress): it fills over
          // the time images have been taking, slowing as it nears the end
          _EstimatedProgress(started: _startedAt, expected: SettingsService().getAiSeconds()),
          const SizedBox(height: 6),
          Text('About ${SettingsService().getAiSeconds().round()} seconds',
              style: TextStyle(color: AppTheme.inkTextSoft, fontSize: 13)),
          const SizedBox(height: 16),
        ],
      ),
    );
  }

  // ---- result -----------------------------------------------------------

  Widget _result(BuildContext context) {
    final current = _versions[_selected];
    final landscape = MediaQuery.sizeOf(context).width > MediaQuery.sizeOf(context).height;
    final brief = current.brief;

    final picture = GestureDetector(
      // hold to see the drawing it came from
      onLongPressStart: (_) => setState(() => _comparing = true),
      onLongPressEnd: (_) => setState(() => _comparing = false),
      child: Stack(
        children: [
          Positioned.fill(
            child: _comparing
                ? _Picture(image: _drawing)
                : _Picture(
                    key: ValueKey(current.jobId),
                    image: current.image,
                    // just made: the drawing (or the image it changed) fades into it
                    fadeFrom: _arrivedFrom?.$1 == current.jobId ? _arrivedFrom?.$2 : null,
                  ),
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 12,
            child: Center(
                child: _Badge(
                    icon: _comparing ? Icons.brush_outlined : Icons.compare_outlined,
                    text: _comparing ? 'Your drawing' : 'Hold to compare')),
          ),
        ],
      ),
    );

    final versions = _versions.length < 2
        ? null
        : SizedBox(
            height: 64,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: _versions.length,
              separatorBuilder: (_, __) => const SizedBox(width: 8),
              itemBuilder: (_, i) => GestureDetector(
                onTap: () => setState(() => _selected = i),
                child: AnimatedContainer(
                  duration: AppTheme.quickAnimation,
                  width: 64,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                        color: i == _selected ? AppTheme.accent : AppTheme.divider, width: i == _selected ? 3 : 1),
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: Image.memory(_versions[i].image, fit: BoxFit.cover, gaplessPlayback: true),
                  ),
                ),
              ),
            ),
          );

    final details = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (current.instruction != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text('“${current.instruction}”',
                style: TextStyle(color: AppTheme.inkTextSoft, fontStyle: FontStyle.italic)),
          ),
        if (brief != null)
          Theme(
            data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
            child: ExpansionTile(
              tilePadding: EdgeInsets.zero,
              iconColor: AppTheme.inkTextSoft,
              collapsedIconColor: AppTheme.inkTextSoft,
              title: Text('What the AI heard', style: TextStyle(color: AppTheme.inkText, fontSize: 14)),
              children: [Text(brief, style: TextStyle(color: AppTheme.inkTextSoft))],
            ),
          ),
        if (versions != null) ...[versions, const SizedBox(height: 12)],
        if (_error != null) ...[
          Text(_error!, style: TextStyle(color: AppTheme.accent)),
          const SizedBox(height: 8),
        ],
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppTheme.inkText,
                  side: BorderSide(color: AppTheme.divider),
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                ),
                icon: const Icon(Icons.tune),
                label: const Text('Change'),
                onPressed: _outOfCredits ? null : _tweak,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppTheme.inkText,
                  side: BorderSide(color: AppTheme.divider),
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                ),
                icon: const Icon(Icons.refresh),
                label: const Text('Start over'),
                onPressed: () => setState(() {
                  _stage = _Stage.compose;
                  _error = null;
                }),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: TextButton(
                style: TextButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 16)),
                onPressed: _leave,
                child: Text('Discard', style: TextStyle(color: AppTheme.inkTextSoft, fontSize: 16)),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              flex: 2,
              child: FilledButton.icon(
                style: _primaryButton(),
                icon: const Icon(Icons.check),
                label: const Text('Keep'),
                onPressed: _keep,
              ),
            ),
          ],
        ),
      ],
    );

    if (landscape) {
      return Row(
        key: const ValueKey('result'),
        children: [
          Expanded(flex: 2, child: Padding(padding: const EdgeInsets.all(16), child: picture)),
          Expanded(
            flex: 3,
            child: SingleChildScrollView(padding: const EdgeInsets.fromLTRB(8, 8, 24, 16), child: details),
          ),
        ],
      );
    }
    return Padding(
      key: const ValueKey('result'),
      padding: const EdgeInsets.fromLTRB(24, 8, 24, 16),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: Column(
            children: [
              Expanded(child: picture),
              const SizedBox(height: 16),
              details,
            ],
          ),
        ),
      ),
    );
  }
}

/// A picture on the sheet, as large as fits; [shimmer] while one is being made.
class _Picture extends StatefulWidget {
  final Uint8List image;
  final bool shimmer;
  /// Shown first, fading into [image] (a new image arriving: from the
  /// drawing, or the image it changed).
  final Uint8List? fadeFrom;
  const _Picture({super.key, required this.image, this.shimmer = false, this.fadeFrom});

  @override
  State<_Picture> createState() => _PictureState();
}

class _PictureState extends State<_Picture> with TickerProviderStateMixin {
  AnimationController? _pulse;
  late final AnimationController _arrive =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1600), value: widget.fadeFrom == null ? 1 : 0);

  @override
  void initState() {
    super.initState();
    if (widget.shimmer) {
      _pulse = AnimationController(vsync: this, duration: const Duration(milliseconds: 1600))..repeat(reverse: true);
    }
    if (widget.fadeFrom != null) _arrive.animateTo(1, curve: Curves.easeInOut);
  }

  @override
  void dispose() {
    _pulse?.dispose();
    _arrive.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Container(
        decoration: BoxDecoration(
          color: AppTheme.sheet,
          borderRadius: BorderRadius.circular(16),
          boxShadow: AppTheme.cardShadow,
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(16),
          child: Stack(
            children: [
              if (widget.fadeFrom != null)
                AnimatedBuilder(
                  animation: _arrive,
                  builder: (_, child) =>
                      _arrive.value >= 1 ? const SizedBox.shrink() : Opacity(opacity: 1 - _arrive.value, child: child),
                  child: Image.memory(widget.fadeFrom!, fit: BoxFit.contain, gaplessPlayback: true),
                ),
              FadeTransition(
                opacity: _arrive,
                child: Image.memory(widget.image, fit: BoxFit.contain, gaplessPlayback: true),
              ),
              if (_pulse != null)
                Positioned.fill(
                  child: AnimatedBuilder(
                    animation: _pulse!,
                    builder: (_, __) => ColoredBox(color: AppTheme.sheet.withValues(alpha: 0.25 + 0.4 * _pulse!.value)),
                  ),
                ),
              if (_pulse != null)
                Positioned.fill(
                  child: Center(child: Icon(Icons.auto_awesome, size: 48, color: AppTheme.primary)),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  final IconData icon;
  final String text;
  const _Badge({required this.icon, required this.text});

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: AppTheme.surface.withValues(alpha: 0.85),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: 16, color: AppTheme.inkText),
          const SizedBox(width: 6),
          Text(text, style: TextStyle(color: AppTheme.inkText, fontSize: 12)),
        ]),
      );
}

class _CreditsChip extends StatelessWidget {
  final int? credits;
  final bool unlimited;
  const _CreditsChip({required this.credits, this.unlimited = false});

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: AppTheme.surface,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: AppTheme.divider),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(Icons.auto_awesome, size: 16, color: AppTheme.primary),
          const SizedBox(width: 6),
          Text(unlimited ? '∞' : credits == null ? '–' : '$credits',
              key: const Key('credits'), style: TextStyle(color: AppTheme.inkText, fontWeight: FontWeight.bold)),
        ]),
      );
}

/// A progress bar for something that reports none: it fills over about
/// [expected] seconds since [started], ever more slowly (never quite full),
/// so it doesn't claim to be done before it is.
class _EstimatedProgress extends StatefulWidget {
  final DateTime started;
  final double expected;
  const _EstimatedProgress({required this.started, required this.expected});

  @override
  State<_EstimatedProgress> createState() => _EstimatedProgressState();
}

class _EstimatedProgressState extends State<_EstimatedProgress> with SingleTickerProviderStateMixin {
  // (started here: a lazy `late final ... ..start()` only ran when first
  // touched, in dispose, so the bar never moved until something rebuilt it)
  late final Ticker _ticker;
  // time since it started: what had passed when the bar appeared, then the
  // ticker's own clock (frames), so it moves however it's rebuilt
  late final double _before = DateTime.now().difference(widget.started).inMilliseconds / 1000;
  double _since = 0;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker((e) => setState(() => _since = e.inMicroseconds / 1e6))..start();
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = _before + _since;
    // ~80% at the expected time, then creeping on towards (not reaching) 97%
    final p = 0.97 * (1 - math.exp(-1.7 * t / widget.expected));
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 320),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(4),
        child: LinearProgressIndicator(
          value: p,
          minHeight: 6,
          backgroundColor: AppTheme.divider,
          valueColor: AlwaysStoppedAnimation(AppTheme.primary),
        ),
      ),
    );
  }
}
