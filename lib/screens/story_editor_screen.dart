import 'plus_screen.dart';
import '../config/plus_access.dart';
import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:just_audio/just_audio.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../config/theme.dart';
import '../models/canvas_items.dart';
import '../models/meditation.dart';
import '../models/saved_session.dart';
import '../services/database_service.dart';
import '../services/drawing_store.dart';
import '../services/story_store.dart';
import '../services/meditation_service.dart';
import '../services/replay_store.dart';
import '../widgets/paint_canvas.dart' show CanvasSnapshot;
import '../story/story_export.dart';
import '../story/story_music.dart';
import '../story/story_painter.dart';
import '../story/story_plan.dart';
import 'gallery_screen.dart' show shareOrigin;

/// Makes a story video from a Journal entry (or, with [picture], one
/// shareable picture): made automatically from its drawings and the
/// meditation's own words, then every step can be changed: its words,
/// how it arrives, how it moves, its look and length.
class StoryEditorScreen extends StatefulWidget {
  final SavedSession session;
  final List<SavedSession> versions;
  /// Share one picture instead: this drawing (index into the session's
  /// drawings, or into [pictureOwner]'s).
  final int? picture;
  final SavedSession? pictureOwner;

  const StoryEditorScreen({
    super.key,
    required this.session,
    this.versions = const [],
    this.picture,
    this.pictureOwner,
  });

  /// The meditation's story lines for [session] (none for a free drawing),
  /// and its title for the opening card: "Explore · Inner Weather", where
  /// the Journal just says "Explore".
  static Future<(StoryLines, String?)> linesFor(SavedSession session) async {
    final info = MeditationService.loaded?.byId(session.meditationId);
    if (info == null) return (const StoryLines(), null);
    try {
      final m = await MeditationService().loadMeditation(info);
      final own = info.title.startsWith('Explore - ') || info.title.startsWith('Envision - ');
      return (m.story, own ? '${info.name} · ${m.title}' : null);
    } catch (_) {
      return (const StoryLines(), null);
    }
  }

  @override
  State<StoryEditorScreen> createState() => _StoryEditorScreenState();
}

enum _Panel { words, arrive, move, look }

class _StoryEditorScreenState extends State<StoryEditorScreen> with SingleTickerProviderStateMixin {
  StoryPlan? _plan;
  StoryAssets? _assets;
  final _time = ValueNotifier<double>(0);
  late final Ticker _ticker;
  Duration? _playFrom;
  double _playStart = 0;
  bool get _playing => _ticker.isActive;
  int _selected = 1;
  _Panel _panel = _Panel.words;
  final _text = TextEditingController();
  AudioPlayer? _player;
  String? _musicFile;
  String? _musicKey;

  bool get _pictureMode => widget.picture != null;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_tick);
    _load();
  }

  Future<void> _load() async {
    final (lines, title) = await StoryEditorScreen.linesFor(widget.session);
    final replays = _pictureMode ? const <int, List<CanvasSnapshot>>{} : await _replaysOf(widget.session);
    final plan = StoryPlan.auto(
        session: widget.session, versions: widget.versions, lines: lines, title: title, replays: replays);
    if (_pictureMode) {
      // one picture: just that clip, as it settles
      final owner = widget.pictureOwner ?? widget.session;
      final png = owner.drawings[widget.picture!];
      final match = plan.clips.where((c) => c.picture == png).firstOrNull ??
          plan.clips.firstWhere((c) => !c.isCard, orElse: () => plan.clips.first);
      for (final c in plan.clips) {
        c.included = c == match;
      }
      plan.background = StoryBackground.space;
    }
    final assets = await StoryAssets.load(plan);
    if (!mounted) return;
    setState(() {
      _plan = plan;
      _assets = assets;
      _selected = _pictureMode ? plan.clips.indexWhere((c) => c.included) : plan.clips.indexWhere((c) => !c.isCard);
      if (_selected < 0) _selected = 0;
      _text.text = plan.clips[_selected].text;
      _time.value = _pictureMode ? settledTime(plan, plan.clips[_selected]) : 0;
    });
    if (!_pictureMode) _play();
  }

  /// How each drawing was made, where that was kept; a free drawing made
  /// before replays were kept replays its saved strokes.
  static Future<Map<int, List<CanvasSnapshot>>> _replaysOf(SavedSession s) async {
    final out = <int, List<CanvasSnapshot>>{};
    for (var i = 0; i < s.drawings.length; i++) {
      if (s.drawings[i] == null) continue;
      try {
        var rounds = await ReplayStore().load(s.sessionTime, i + 1);
        if (rounds.isEmpty && s.isFreeDrawing && i == 0) {
          // (not one painted over an AI image: its strokes before that are gone)
          final doc = await DrawingStore().load(DrawingStore.nameFor(s.sessionTime));
          if (doc != null && doc.base == null) rounds = [doc];
        }
        if (rounds.isNotEmpty) out[i] = rounds;
      } catch (_) {}
    }
    return out;
  }

  @override
  void dispose() {
    _ticker.dispose();
    _time.dispose();
    _text.dispose();
    _player?.dispose();
    super.dispose();
  }

  void _tick(Duration elapsed) {
    final plan = _plan;
    if (plan == null) return;
    _playFrom ??= elapsed;
    final t = _playStart + (elapsed - _playFrom!).inMicroseconds / 1e6;
    if (t >= plan.duration) {
      _pause();
      _time.value = plan.duration;
      return;
    }
    _time.value = t;
  }

  Future<void> _play() async {
    final plan = _plan;
    if (plan == null || _pictureMode || _ticker.isActive) return;
    if (_time.value >= plan.duration - 0.05) _time.value = 0;
    _playStart = _time.value;
    _playFrom = null;
    _ticker.start();
    setState(() {});
    await _startMusic(_playStart);
  }

  void _pause() {
    if (_ticker.isActive) _ticker.stop();
    _player?.pause();
    if (mounted) setState(() {});
  }

  void _seek(double t) {
    final playing = _playing;
    if (playing) _pause();
    _time.value = t;
    if (playing) _play();
  }

  /// Plays the plan's music from [at] (made again when it has changed).
  Future<void> _startMusic(double at) async {
    final plan = _plan!;
    final bell = bellTime(plan);
    final key = '${plan.music}|${plan.duration.toStringAsFixed(2)}|$bell';
    if (plan.music == StoryMusic.none && bell == null) {
      await _player?.pause();
      return;
    }
    try {
      if (key != _musicKey) {
        final music = await StoryExport.musicFor(plan);
        if (music == null) return;
        final dir = await getTemporaryDirectory();
        final file = File('${dir.path}/story_preview_${DateTime.now().millisecondsSinceEpoch}.wav');
        await file.writeAsBytes(storyWav(music));
        _player ??= AudioPlayer();
        await _player!.setFilePath(file.path);
        if (_musicFile != null) File(_musicFile!).delete().ignore();
        _musicFile = file.path;
        _musicKey = key;
      }
      if (!_playing) return;
      await _player!.seek(Duration(microseconds: (_time.value * 1e6).round()));
      unawaited(_player!.play());
    } catch (_) {
      // the preview carries on silently
    }
  }

  /// Something changed: repaint, and the music follows the new length.
  void _changed() {
    // shorter now: not past the end
    final end = _plan?.duration ?? 0;
    if (_time.value > end) _time.value = end;
    setState(() {});
    if (_playing) {
      _player?.pause();
      _musicKey = null;
      _startMusic(_time.value);
    }
  }

  void _select(int i) {
    final plan = _plan!;
    setState(() {
      _selected = i;
      _text.text = plan.clips[i].text;
      if (plan.clips[i].isCard && (_panel == _Panel.move || _panel == _Panel.look)) _panel = _Panel.words;
    });
    if (plan.clips[i].included) _seek(settledTime(plan, plan.clips[i]));
  }

  Future<void> _share(BuildContext buttonContext) async {
    final plan = _plan, assets = _assets;
    if (plan == null || assets == null) return;
    _pause();
    final origin = shareOrigin(buttonContext);
    if (_pictureMode) {
      final path = await StoryExport.picture(plan, assets, plan.clips[_selected]);
      if (mounted) await _ready(path, video: false, origin: origin);
      return;
    }
    final export = StoryExport();
    final progress = ValueNotifier<double>(0);
    String? path;
    Object? error;
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        title: const Text('Making your video'),
        content: ValueListenableBuilder<double>(
          valueListenable: progress,
          builder: (_, p, _a) => Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              LinearProgressIndicator(value: p),
              const SizedBox(height: 12),
              Text('${(p * 100).round()}%'),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => export.cancelled = true,
            child: const Text('Cancel'),
          ),
        ],
      ),
    );
    try {
      path = await export.video(plan, assets, progress: (p) => progress.value = p);
    } catch (e) {
      error = e;
    }
    if (!mounted) return;
    Navigator.of(context, rootNavigator: true).pop();
    if (error != null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Couldn\'t make the video: $error')));
      return;
    }
    if (path == null) return; // cancelled
    await _ready(path, video: true, origin: origin);
  }

  /// Made: share it, or save it to the Journal (an entry of its own).
  Future<void> _ready(String path, {required bool video, required Rect origin}) async {
    final choice = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: AppTheme.surface,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 6),
              child: Text(video ? 'Your video is ready' : 'Your picture is ready',
                  style: Theme.of(ctx).textTheme.titleMedium),
            ),
            ListTile(
              key: const ValueKey('story-ready-share'),
              leading: Icon(Icons.ios_share, color: AppTheme.primary),
              title: const Text('Share'),
              subtitle: const Text('Instagram, TikTok, Snapchat, messages...'),
              onTap: () => Navigator.pop(ctx, 'share'),
            ),
            ListTile(
              key: const ValueKey('story-ready-save'),
              leading: Icon(Icons.auto_stories_outlined, color: AppTheme.primary),
              title: const Text('Save to Journal'),
              subtitle: const Text('As an entry of its own'),
              onTap: () => Navigator.pop(ctx, 'save'),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (!mounted || choice == null) return;
    if (choice == 'share') {
      await SharePlus.instance.share(ShareParams(
        files: [XFile(path, mimeType: video ? 'video/mp4' : 'image/png')],
        sharePositionOrigin: origin,
      ));
      return;
    }
    try {
      await _saveToJournal(path, video: video);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Saved to your Journal')));
      }
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Couldn\'t save: $e')));
    }
  }

  /// A new Journal entry: the video (kept by [StoryStore]) with its cover
  /// as the entry's picture, or the picture itself.
  Future<void> _saveToJournal(String path, {required bool video}) async {
    final plan = _plan!, assets = _assets!;
    final sessionTime = DateTime.now().millisecondsSinceEpoch;
    Uint8List picture;
    if (video) {
      final (w, h) = plan.format.videoSize;
      final image = await renderStoryFrame(plan, assets, plan.coverTime, w, h);
      picture = (await image.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List();
      image.dispose();
      await StoryStore().keep(sessionTime, path);
    } else {
      picture = await File(path).readAsBytes();
    }
    await DatabaseService().saveDrawing(
      meditationId: SavedSession.storyId,
      meditationTitle: plan.title,
      sessionTime: sessionTime,
      drawingIndex: 1,
      drawingName: null,
      drawing: picture,
    );
  }

  /// The cover (the thumbnail people see first): saved as a picture to
  /// choose as the cover in Instagram or TikTok.
  Future<void> _shareCover(BuildContext buttonContext) async {
    final plan = _plan, assets = _assets;
    if (plan == null || assets == null) return;
    final origin = shareOrigin(buttonContext);
    final (w, h) = plan.format.pictureSize;
    final image = await renderStoryFrame(plan, assets, plan.coverTime, w, h);
    final png = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    final dir = await getTemporaryDirectory();
    final file = File('${dir.path}/${plan.title.replaceAll(RegExp(r'[^A-Za-z0-9 _-]'), '').trim()} cover.png');
    await file.writeAsBytes(png!.buffer.asUint8List());
    await SharePlus.instance.share(ShareParams(
      files: [XFile(file.path, mimeType: 'image/png')],
      sharePositionOrigin: origin,
    ));
  }

  @override
  Widget build(BuildContext context) {
    final plan = _plan;
    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        title: Text(_pictureMode ? 'Share picture' : 'Story'),
        actions: [
          IconButton(
            tooltip: 'Style',
            icon: const Icon(Icons.tune),
            onPressed: plan == null ? null : _openStyle,
          ),
          Builder(
            builder: (buttonContext) => Padding(
              padding: const EdgeInsets.only(right: 10, left: 4),
              child: FilledButton.icon(
                key: const ValueKey('story-share'),
                style: FilledButton.styleFrom(backgroundColor: AppTheme.accent, foregroundColor: Colors.white),
                icon: const Icon(Icons.ios_share, size: 18),
                label: const Text('Share'),
                onPressed: plan == null ? null : () => _share(buttonContext),
              ),
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: plan == null
            ? const Center(child: CircularProgressIndicator())
            : LayoutBuilder(builder: (context, box) {
                final wide = box.maxWidth > box.maxHeight;
                final preview = _previewColumn(plan);
                final controls = _controls(plan);
                if (wide) {
                  return Row(children: [
                    Expanded(flex: 5, child: preview),
                    Expanded(flex: 6, child: controls),
                  ]);
                }
                return Column(children: [
                  Expanded(child: preview),
                  SizedBox(height: _pictureMode ? 230 : 300, child: controls),
                ]);
              }),
      ),
    );
  }

  Widget _previewColumn(StoryPlan plan) {
    return Column(
      children: [
        Expanded(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
            child: Center(
              child: AspectRatio(
                aspectRatio: plan.format.aspect,
                child: GestureDetector(
                  onTap: _pictureMode ? null : () => _playing ? _pause() : _play(),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        RepaintBoundary(
                          child: CustomPaint(painter: _PreviewPainter(plan, _assets!, _time)),
                        ),
                        if (!_pictureMode && !_playing)
                          const Center(child: Icon(Icons.play_circle_fill, size: 64, color: Colors.white70)),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
        if (!_pictureMode)
          ValueListenableBuilder<double>(
            valueListenable: _time,
            builder: (context, t, _) => Row(
              children: [
                IconButton(
                  icon: Icon(_playing ? Icons.pause : Icons.play_arrow),
                  onPressed: () => _playing ? _pause() : _play(),
                ),
                Expanded(
                  child: Slider(
                    value: t.clamp(0.0, plan.duration),
                    max: plan.duration <= 0 ? 1 : plan.duration,
                    onChanged: (v) => _seek(v),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.only(right: 12),
                  child: Text('${t.toStringAsFixed(1)} / ${plan.duration.toStringAsFixed(1)} s',
                      style: Theme.of(context).textTheme.bodySmall),
                ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _controls(StoryPlan plan) {
    final clip = plan.clips[_selected];
    return Column(
      children: [
        if (!_pictureMode) SizedBox(height: 76, child: _strip(plan)),
        SizedBox(
          height: 44,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            children: [
              for (final p in _Panel.values)
                if (!(clip.isCard && (p == _Panel.move || p == _Panel.look)) &&
                    !(_pictureMode && (p == _Panel.arrive || p == _Panel.move)))
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: ChoiceChip(
                      label: Text(switch (p) {
                        _Panel.words => 'Words',
                        _Panel.arrive => 'Arrive',
                        _Panel.move => 'Move',
                        _Panel.look => 'Look',
                      }),
                      selected: _panel == p,
                      onSelected: (_) => setState(() => _panel = p),
                    ),
                  ),
            ],
          ),
        ),
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
            child: _panelFor(plan, clip),
          ),
        ),
      ],
    );
  }

  /// The steps in order: tap to edit one, drag to reorder.
  Widget _strip(StoryPlan plan) {
    return ReorderableListView.builder(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      buildDefaultDragHandles: false,
      itemCount: plan.clips.length,
      onReorder: (from, to) {
        final clips = plan.clips;
        // the cards stay first and last
        if (clips[from].isCard) return;
        if (to > from) to--;
        to = to.clamp(1, clips.length - 2);
        final selected = clips[_selected];
        final c = clips.removeAt(from);
        clips.insert(to, c);
        _selected = clips.indexOf(selected);
        _changed();
      },
      itemBuilder: (context, i) {
        final c = plan.clips[i];
        final thumb = GestureDetector(
          key: ValueKey(c),
          onTap: () => _select(i),
          child: Opacity(
            opacity: c.included ? 1 : 0.35,
            child: Container(
              width: 52,
              margin: const EdgeInsets.only(right: 8),
              decoration: BoxDecoration(
                color: AppTheme.surface,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: i == _selected ? AppTheme.primary : AppTheme.inkTextMuted.withValues(alpha: 0.4),
                  width: i == _selected ? 2.5 : 1,
                ),
              ),
              clipBehavior: Clip.antiAlias,
              child: c.picture != null
                  ? Stack(fit: StackFit.expand, children: [
                      Image.memory(c.picture!, fit: BoxFit.cover, gaplessPlayback: true),
                      // the drawing being made
                      if (c.kind == ClipKind.replay)
                        const Align(
                          alignment: Alignment.bottomRight,
                          child: Padding(
                            padding: EdgeInsets.all(2),
                            child: Icon(Icons.gesture, size: 18, color: Colors.white,
                                shadows: [Shadow(color: Colors.black, blurRadius: 4)]),
                          ),
                        ),
                    ])
                  : Center(
                      child: Icon(c.kind == ClipKind.intro ? Icons.title : Icons.flag_outlined,
                          color: AppTheme.inkTextSoft, size: 22),
                    ),
            ),
          ),
        );
        return c.isCard
            ? KeyedSubtree(key: ValueKey(c), child: thumb)
            : ReorderableDelayedDragStartListener(key: ValueKey(c), index: i, child: thumb);
      },
    );
  }

  /// A background that needs Plus (Paper's own ground) while Plus isn't open.
  bool _plusBackground(StoryBackground b) => b == StoryBackground.sheet && !PlusAccess.open;

  Widget _chips<T>(String title, List<T> values, T selected, String Function(T) label, void Function(T) pick) {
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: Theme.of(context).textTheme.labelLarge?.copyWith(color: AppTheme.inkTextSoft)),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final v in values)
                ChoiceChip(
                  label: Text(label(v)),
                  selected: v == selected,
                  onSelected: (_) => pick(v),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _panelFor(StoryPlan plan, StoryClip clip) {
    final first = plan.clips.indexOf(clip) == 0;
    switch (_panel) {
      case _Panel.words:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              key: const ValueKey('story-text'),
              controller: _text,
              minLines: 1,
              maxLines: 3,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(
                hintText: 'Words for this step (or none)',
                isDense: true,
                suffixIcon: _text.text.isEmpty
                    ? null
                    : IconButton(
                        icon: const Icon(Icons.clear, size: 18),
                        onPressed: () {
                          _text.clear();
                          clip.text = '';
                          _changed();
                        },
                      ),
              ),
              onChanged: (v) {
                clip.text = v;
                _changed();
              },
            ),
            if (clip.suggestions.isNotEmpty) ...[
              const SizedBox(height: 10),
              Text('From the meditation', style: Theme.of(context).textTheme.labelLarge?.copyWith(color: AppTheme.inkTextSoft)),
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final s in clip.suggestions)
                    ActionChip(
                      label: Text(s, overflow: TextOverflow.ellipsis),
                      onPressed: () {
                        clip.text = s;
                        _text.text = s;
                        _changed();
                      },
                    ),
                ],
              ),
            ],
            if (!clip.isCard)
              _chips('Place', TextPlace.values, clip.textPlace, (v) => v.label, (v) {
                clip.textPlace = v;
                _changed();
              }),
            _chips('Comes in', TextAnimation.values, clip.textAnimation, (v) => v.label, (v) {
              clip.textAnimation = v;
              _changed();
              _seek(_clipStart(plan, clip));
              _play();
            }),
          ],
        );
      case _Panel.arrive:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (first)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text('The first step starts the video.', style: Theme.of(context).textTheme.bodyMedium),
              )
            else
              _chips('Transition', ClipTransition.values, clip.transition, (v) => v.label, (v) {
                clip.transition = v;
                _changed();
                // show it
                _seek((_clipStart(plan, clip) - 0.4).clamp(0.0, plan.duration));
                _play();
              }),
            _durationSlider(clip),
            if (!clip.isCard)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('In the video'),
                  value: clip.included,
                  onChanged: (v) {
                    clip.included = v;
                    _changed();
                  },
                ),
              ),
          ],
        );
      case _Panel.move:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _chips('Movement', ClipMotion.values, clip.motion, (v) => v.label, (v) {
              clip.motion = v;
              _changed();
              _seek(_clipStart(plan, clip));
              _play();
            }),
            _durationSlider(clip),
          ],
        );
      case _Panel.look:
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _chips('Filter', ClipFilter.values, clip.filter, (v) => v.label, (v) {
              clip.filter = v;
              _changed();
            }),
            if (_pictureMode) ..._styleRows(plan, () => setState(() {})),
          ],
        );
    }
  }

  double _clipStart(StoryPlan plan, StoryClip clip) {
    final i = plan.shown.indexOf(clip);
    return i < 0 ? 0 : plan.timeline.$1[i];
  }

  Widget _durationSlider(StoryClip clip) {
    if (clip.kind == ClipKind.replay) return _speedSlider(clip);
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Row(
        children: [
          Text('Length', style: Theme.of(context).textTheme.labelLarge?.copyWith(color: AppTheme.inkTextSoft)),
          Expanded(
            child: Slider(
              value: clip.seconds,
              min: 1,
              max: 8,
              divisions: 14,
              label: '${clip.seconds.toStringAsFixed(1)} s',
              onChanged: (v) {
                clip.seconds = v;
                _changed();
              },
            ),
          ),
          Text('${clip.seconds.toStringAsFixed(1)} s'),
        ],
      ),
    );
  }

  /// How fast the drawing is replayed (log scale, 1/4x to 4x).
  Widget _speedSlider(StoryClip clip) {
    final speed = clip.replaySpeed;
    final label = speed >= 1 ? '${speed.toStringAsFixed(speed % 1 == 0 ? 0 : 1)}×' : '${(1 / speed).toStringAsFixed(0)}× slower';
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Row(
        children: [
          Text('Speed', style: Theme.of(context).textTheme.labelLarge?.copyWith(color: AppTheme.inkTextSoft)),
          Expanded(
            child: Slider(
              key: const ValueKey('replay-speed'),
              value: (math.log(speed) / math.ln2).clamp(-2.0, 2.0),
              min: -2,
              max: 2,
              divisions: 8,
              label: label,
              onChanged: (v) {
                clip.replaySpeed = math.pow(2, v).toDouble();
                _changed();
              },
            ),
          ),
          Text('$label · ${clip.seconds.toStringAsFixed(1)} s'),
        ],
      ),
    );
  }

  /// The whole story's settings (also shown inline for a single picture).
  List<Widget> _styleRows(StoryPlan plan, VoidCallback refresh) {
    void set(VoidCallback f) {
      f();
      refresh();
      _changed();
    }

    return [
      _chips('Shape', StoryFormat.values, plan.format, (v) => v.label, (v) => set(() => plan.format = v)),
      // story videos are free (they're how people hear of the app), with the
      // free look's backgrounds: Paper's own is part of Plus
      _chips('Background', StoryBackground.values, plan.background,
          (v) => _plusBackground(v) ? '${v.label} · Plus' : v.label,
          (v) => _plusBackground(v)
              ? openPlus(context).then((_) => mounted ? setState(() {}) : null)
              : set(() => plan.background = v)),
      _chips('Font', TextFont.values, plan.font, (v) => v.displayName, (v) => set(() => plan.font = v)),
      _chips('Words', TextLook.values, plan.textLook, (v) => v.label, (v) => set(() => plan.textLook = v)),
      if (!_pictureMode) ...[
        _chips('Pace', StoryPace.values, plan.pace, (v) => v.label, (v) => set(() => plan.applyPace(v))),
        _chips('Music', StoryMusic.values, plan.music, (v) => v.label, (v) => set(() => plan.music = v)),
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Text('Choose None to add a song in Instagram or TikTok.',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(color: AppTheme.inkTextSoft)),
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Bell at the end'),
          value: plan.bell,
          onChanged: (v) => set(() => plan.bell = v),
        ),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('"Made with Inner Lands"'),
          value: plan.mark,
          onChanged: (v) => set(() => plan.mark = v),
        ),
        const SizedBox(height: 6),
        Text('Cover', style: Theme.of(context).textTheme.labelLarge?.copyWith(color: AppTheme.inkTextSoft)),
        Text('The moment shown as the thumbnail. Share it, then choose it as the cover in Instagram or TikTok.',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(color: AppTheme.inkTextSoft)),
        Row(
          children: [
            TextButton.icon(
              key: const ValueKey('story-cover-here'),
              icon: const Icon(Icons.photo_outlined, size: 18),
              label: const Text('Use this moment'),
              onPressed: () => set(() => plan.cover = _time.value),
            ),
            Builder(
              builder: (b) => TextButton.icon(
                icon: const Icon(Icons.ios_share, size: 18),
                label: const Text('Share cover'),
                onPressed: () => _shareCover(b),
              ),
            ),
          ],
        ),
      ] else
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('"Made with Inner Lands"'),
          value: plan.mark,
          onChanged: (v) => set(() => plan.mark = v),
        ),
    ];
  }

  void _openStyle() {
    final plan = _plan!;
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppTheme.surface,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) => ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(ctx).height * 0.8, maxWidth: 560),
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(child: Text('Style', style: Theme.of(ctx).textTheme.titleMedium)),
                ..._styleRows(plan, () => setSheet(() {})),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _PreviewPainter extends CustomPainter {
  final StoryPlan plan;
  final StoryAssets assets;
  final ValueNotifier<double> time;
  _PreviewPainter(this.plan, this.assets, this.time) : super(repaint: time);

  @override
  void paint(Canvas canvas, Size size) => paintStory(canvas, size, plan, assets, time.value);

  @override
  bool shouldRepaint(_PreviewPainter old) => true;
}
