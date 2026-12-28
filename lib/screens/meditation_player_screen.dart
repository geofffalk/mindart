import 'package:flutter/foundation.dart' show listEquals;
import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart' show Ticker;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter/services.dart';
import 'package:wakelock_plus/wakelock_plus.dart';
import 'dart:async';
import 'dart:typed_data';
import '../config/flavor.dart';
import '../widgets/horizon_scene.dart';
import '../widgets/feelings_mandala.dart';
import '../widgets/glass_bubble.dart';
import '../widgets/breath_flow.dart';
import '../widgets/breath_descent.dart';
import '../widgets/signal_scene.dart';
import '../glasses/breath_follower.dart';
import '../glasses/fine_follower.dart';
import '../glasses/glasses.dart';
import '../widgets/space_backdrop.dart';
import '../widgets/constellation_figure.dart';
import '../widgets/figure_scene.dart';
import '../widgets/glass_figure.dart';
import '../widgets/turn_hint.dart';
import '../widgets/paper_figure.dart';
import '../widgets/watercolour_bloom.dart';
import '../widgets/side_drawings.dart';
import '../widgets/mist_orb.dart';
import '../models/look.dart';
import '../models/hold_colour.dart';
import '../models/body_model.dart' show Vec3;
import '../config/theme.dart';
import '../models/meditation.dart';
import '../models/meditation_segment.dart';
import '../services/meditation_service.dart';
import '../services/settings_service.dart';
import '../widgets/hand_scan_animation.dart';
import '../widgets/locating_animation.dart';
import '../widgets/opening_animation.dart';
import '../widgets/path_animation.dart';
import '../widgets/step_progress_bar.dart';
import '../models/visual_theme.dart';
import '../utils/body_path_geometry.dart';
import '../widgets/paint_canvas.dart' show CanvasSnapshot;
import 'paint_screen.dart';
import '../session/session_controller.dart';
import '../session/stage.dart';

/// Main meditation player screen
class MeditationPlayerScreen extends StatefulWidget {
  final MeditationInfo meditationInfo;

  const MeditationPlayerScreen({
    super.key,
    required this.meditationInfo,
  });

  @override
  State<MeditationPlayerScreen> createState() => _MeditationPlayerScreenState();
}

class _MeditationPlayerScreenState extends State<MeditationPlayerScreen>
    with TickerProviderStateMixin
    implements SessionView {
  final MeditationService _meditationService = MeditationService();
  /// The run through the meditation (time, voice, steps): once it's loaded.
  SessionController? _session;
  /// How the figure is shown (once the meditation is loaded).
  StageKind _stage = StageKind.outline;
  Meditation? get _meditation => _session?.meditation;
  PlayerState get _playerState => _session?.state ?? PlayerState.loading;
  bool get _hasStarted => _session?.hasStarted ?? false;
  int get _sessionTime => _session?.sessionTime ?? 0;
  int _currentDrawingIndex = 0;
  double get _segmentElapsed => _session?.elapsed ?? 0;
  /// Drives smooth redraws of the progress bar and countdown.
  late final AnimationController _clockTicker;

  Timer? _sequenceTimer;        // Timer for sequenceTiming delay

  // Animation controllers for different segment types
  late AnimationController _pathAnimationController;
  List<Offset>? _currentPathData;
  final List<List<Offset>> _completedPaths = []; // Persists after animation completes
  bool _isHandScanMeditation = false;
  
  // Dynamic path data loaded from segment.graphic configuration
  // Maps path ID (e.g., 'body_outer', 'feet') to path points
  final Map<String, List<Offset>> _loadedPaths = {};
  
  // Multi-path data from JSON files (e.g., 'cushion' -> {'outline': [...], 'detail': [...]})
  // Used when a JSON file contains multiple named path arrays
  final Map<String, Map<String, List<Offset>>> _loadedMultiPaths = {};
  
  // Current segment's configured paths
  List<String> _currentStrokePaths = [];  // Stroke outlines to show
  List<String> _currentFillPaths = [];    // Filled regions to show
  List<String> _currentAnimationPaths = []; // Paths being animated
  int _currentAnimationIndex = 0;       // Index of current animation path
  
  // Fill bitmap IDs to display (from endFillBitmapIds after animation)
  List<String> _currentFillBitmapIds = [];
  bool _allAnimationsComplete = false; // Track if all path animations finished
  
  // Gender prefix for loading gender-specific assets (loaded from settings)
  late String _genderPrefix;
  
  // User-selected location from LOCATING segment (persists for OPENING)
  Offset? _userLocation;
  /// The chosen spot in body-frame coordinates (independent of zoom).
  Offset? _userLocationSrc;
  /// Radius of the chosen circle in body-frame units.
  double? _userRadiusSrc;
  /// Inner Lands: the sphere chosen inside the glass body (body space, m).
  /// Feelings placed in the body (Explore's Body Map), by the step that
  /// placed each: each its own coloured orb (Mind Art: a soft circle).
  final Map<int, _Feeling> _feelings = {};
  /// This step places a feeling (not the single chosen place).
  bool get _placingFeeling => _meditation?.currentSegment.placesFeeling ?? false;
  /// Mind Art: a feeling's circle at most this big (the figure's frame is
  /// 580 x 756): about the size of the glass body's orbs.
  static const _feelingMaxRadius = 60.0;
  /// A feeling's colour: its own where the meditation gives one (Feelings
  /// Mandala); otherwise one neutral colour for every feeling, standing for
  /// none of them (Body Map; user): a luminous warm gold in space and under
  /// water (apart from the body's own blue mist), a deep ink-teal on paper.
  Color get _feelingColour {
    final own = _meditation?.currentSegment.feelingColour;
    if (own != null) return Color(own);
    return Look.paper ? const Color(0xFF2F5D7A) : const Color(0xFFFFC24A);
  }
  String? get _feelingName => _meditation?.currentSegment.feelingName;

  Vec3? _glassSphere;
  double? _glassSphereRadius;
  double? _glassSphereFrame; // the turn it was chosen at (the figure stays there)
  Color? _glassSphereColour; // its colour at release (held on, it changes)

  // Colour Breathing (Inner Lands): a mist orb paces the breath (10 s: 5 in,
  // 5 out), in the middle at first, then as a guide in the corner; holding
  // it picks the soothing colour, which the breath then carries in to the
  // chosen place.
  late final AnimationController _breathCtrl;

  // With the glasses (lib/glasses/): the wearer's own breath in place of the
  // timed one, in the meditations whose look says so
  bool get _withGlasses => _look.glasses;
  // (Ridge Line is drawn by the breath itself: fine control)
  late final BreathFollower _breath = widget.meditationInfo.id == 39 ? FineFollower() : BreathFollower();
  final SignalMemory _signals = SignalMemory();
  VoidCallback? _unfollow;
  Ticker? _breathTicker;
  Duration _breathTickedAt = Duration.zero;
  /// The out-breath's seconds when this step began.
  double _outAtStep = 0;
  bool _toFeet = false;
  bool _ownMoment = false;

  void _startGlasses(Meditation m) {
    if (!m.look.glasses) return;
    final g = Glasses.instance;
    _unfollow = g?.follow(_breath);
    _breathTicker = createTicker((e) {
      final dt = (e - _breathTickedAt).inMicroseconds / 1e6;
      _breathTickedAt = e;
      if (_playerState == PlayerState.paused && _meditation?.currentSegment.segmentType != SegmentType.recording) return;
      _breath.tick(math.min(dt, 0.25));
    })
      ..start();
    // (twice its length: people draw for as long as they like; the glasses'
    // own timer brings their signals back if the phone goes)
    final minutes = m.segments.fold<int>(0, (a, s) => a + s.duration) / 60;
    g?.beginActivity((minutes * 2 + 5).ceil());
    g?.stirredToday().then((t) {
      if (mounted) setState(() => _signals.stirred = t);
    });
  }

  void _glassesStep(MeditationSegment segment) {
    if (!_withGlasses) return;
    _outAtStep = _breath.outSeconds;
    if (segment.look.toFeet == null) _toFeet = false;
    _setGlassesLights(segment);
  }

  void _setGlassesLights(MeditationSegment segment) {
    final to = _toFeet
        ? GlassesLights.dark
        : switch (segment.look.glassesLights) {
            'heart' => GlassesLights.heart,
            'guide' => GlassesLights.guide,
            'dark' => GlassesLights.dark,
            _ => GlassesLights.breath,
          };
    Glasses.instance?.lights(to, seconds: segment.duration + 5);
  }

  /// Where in the breath the picture is (0..0.5 in, 0.5..1 out).
  double get _breathPhase => _withGlasses ? _breath.phase : _breathCtrl.value;
  double get _breathSize => _withGlasses ? 0.6 + 0.8 * _breath.fullness : _look.breathScale(_breathCtrl.value);

  /// How far this step has been breathed: it moves on the out-breaths only,
  /// about as fast as the step's time would take it, and is all there by
  /// the step's end whatever the breath does (nobody can fail it).
  double _breathedThrough() {
    final d = math.max(1, _meditation?.currentSegment.duration ?? 1);
    final breathed = (_breath.outSeconds - _outAtStep) / (d * 0.55 * 0.85);
    return math.max(breathed, (_segmentElapsed / d - 0.85) / 0.15).clamp(0.0, 1.0);
  }

  /// Breath Calming: how high the cloud of mist is now.
  double _descent() {
    final (from, to) = _stepLook.descend!;
    final p = _breath.phase;
    final lift = p < 0.5 ? math.sin(p * 2 * math.pi) * 0.02 : 0.0;
    return from + (to - from) * _breathedThrough() + lift;
  }

  /// The heart's beat as a swell (0..1): quick up, slower down, in time with
  /// the glasses' beats (carried on from the last one, so what is still on
  /// its way over the air isn't seen as a pause).
  double _heartSwell() {
    final beats = Glasses.instance?.beats ?? const [];
    if (beats.isEmpty) return 0;
    final (at, ibi) = beats.last;
    if (ibi <= 0) return 0;
    final since = DateTime.now().difference(at).inMicroseconds / 1000;
    if (since < 0 || since > ibi * 4) return 0; // lost it: still
    final t = (since % ibi) / 1000;
    return t < 0.09 ? math.sin(t / 0.09 * math.pi / 2) : math.exp(-(t - 0.09) / 0.16);
  }

  /// What the glasses pick up now, said quietly over the picture; the scene
  /// goes on either way.
  Widget _glassesOverlay(MeditationSegment segment) {
    final l = segment.look;
    final ink = Look.paper ? AppTheme.inkText : Colors.white;
    final breathing = l.breath != null ||
        l.descend != null ||
        l.signal == 'shore' ||
        l.signal == 'tides' ||
        (l.signal == 'ridge' && l.signalLayer != null);
    return Stack(children: [
      if (l.moments)
        Positioned.fill(
          child: MomentChoice(
            times: _signals.stirred,
            chosen: _signals.chosen,
            own: _ownMoment,
            onChosen: (t) => setState(() {
              _signals.chosen = t;
              _ownMoment = t == null;
            }),
          ),
        ),
      if (breathing && !l.onSand)
        Positioned(
          // (under the feet; clear of a button there)
          bottom: l.toFeet != null ? 62 : 2,
          left: 24,
          right: 24,
          child: IgnorePointer(
            child: AnimatedBuilder(
              animation: _clockTicker,
              builder: (context, _) => AnimatedSwitcher(
                duration: const Duration(milliseconds: 700),
                child: FittedBox(
                  key: ValueKey(_breath.live),
                  fit: BoxFit.scaleDown,
                  child: Text(
                    _breath.live ? 'Following your breath' : 'A gentle rhythm, until your breath is sensed',
                    style: TextStyle(color: ink.withValues(alpha: 0.65), fontSize: 13),
                  ),
                ),
              ),
            ),
          ),
        ),
      if (l.toFeet != null)
        Positioned(
          left: 12,
          right: 12,
          bottom: 6,
          child: Center(
            child: TextButton.icon(
              key: const ValueKey('to-feet'),
              style: TextButton.styleFrom(
                foregroundColor: ink,
                backgroundColor: ink.withValues(alpha: 0.1),
                minimumSize: const Size(48, 48),
                padding: const EdgeInsets.symmetric(horizontal: 18),
              ),
              icon: Icon(_toFeet ? Icons.favorite_border : Icons.south, size: 18),
              label: Text(_toFeet ? 'Back to my heart' : l.toFeet!),
              onPressed: () => setState(() {
                _toFeet = !_toFeet;
                _setGlassesLights(segment);
              }),
            ),
          ),
        ),
      if (l.onSand && _drawingImages.isNotEmpty)
        Positioned(
          left: 12,
          right: 12,
          bottom: 0,
          child: Center(
            child: TextButton(
              key: const ValueKey('keep-on-sand'),
              style: TextButton.styleFrom(
                foregroundColor: ink,
                backgroundColor: ink.withValues(alpha: 0.1),
                minimumSize: const Size(48, 48),
                padding: const EdgeInsets.symmetric(horizontal: 18),
              ),
              onPressed: () => setState(() {
                _signals.kept = !_signals.kept;
                if (_signals.kept) _signals.left = 1;
              }),
              child: Text(_signals.kept ? 'Let the waves have it' : 'Keep it here'),
            ),
          ),
        ),
    ]);
  }
  late final AnimationController _sootheHold;
  bool _sootheHolding = false;
  Color? _sootheColour;
  /// The meditation's look, and this step's (Inner Lands; from the configs).
  MeditationLook get _look => _meditation?.look ?? const MeditationLook();
  StepLook get _stepLook => _meditation?.currentSegment.look ?? StepLook.none;
  Color get _guideBlue => _look.guideColour;
  bool get _hasBreathGuide =>
      Flavor.isInnerLands && (_meditation?.segments.any((s) => s.look.guide != null) ?? false);

  /// The guide's colour: its own, cycling while held to choose, then the
  /// colour chosen.
  Color get _guideColour {
    if (_sootheHolding) {
      // (cycling almost at once: there is no growing first here)
      final o = _look.orb;
      return HoldColour.at(_guideBlue, _sootheHold.value * 600 + o.growSeconds - 0.4,
          growSeconds: o.growSeconds, cycle: o.cycleSeconds);
    }
    return _sootheColour ?? _guideBlue;
  }

  /// The colour a breathing step brings in: the one chosen (the guide's own
  /// if none was), or the config's.
  Color _breathIn(BreathLook b) => b.inColour == 'chosen' ? (_sootheColour ?? _guideBlue) : colourOf(b.inColour);

  /// The place's old colour (its orb's colour if it had none of its own).
  Color get _placeOld => _glassSphereColour ?? _look.orb.colours.first;

  /// What a breathing step lets go of on the breath out: the place's old
  /// colour, the config's, or nothing.
  Color? _breathOut(BreathLook b) => switch (b.outColour) {
        'place' => _placeOld,
        'none' => null,
        final hex => colourOf(hex),
      };

  /// How far the chosen place has changed to the soothing colour: through
  /// the breathing steps (all of it by 85% of the way through them).
  double _placeChange() {
    final m = _meditation;
    if (m == null) return 0;
    // the wearer's own breath: it changes on each out-breath, not by the clock
    if (_withGlasses) {
      final steps = [for (var i = 0; i < m.segments.length; i++) if (m.segments[i].look.breath != null) i];
      if (steps.isEmpty) return 0;
      final before = steps.where((i) => i < m.cursorPosition).length;
      return ((before + (_stepLook.breath != null ? _breathedThrough() : 0)) / steps.length).clamp(0.0, 1.0);
    }
    var total = 0.0, done = 0.0;
    for (var i = 0; i < m.segments.length; i++) {
      final seg = m.segments[i];
      if (seg.look.breath == null) continue;
      total += seg.duration;
      if (i < m.cursorPosition) done += seg.duration;
      if (i == m.cursorPosition) done += math.min(_segmentElapsed, seg.duration.toDouble());
    }
    return total <= 0 ? 0 : (done / (total * 0.85)).clamp(0.0, 1.0);
  }

  /// The chosen place's colour after the breathing (the old colour before).
  Color? get _placeColourNow {
    final old = _glassSphereColour;
    if (old == null) return old;
    final breaths = _meditation?.segments.where((s) => s.look.breath != null) ?? const <MeditationSegment>[];
    if (breaths.isEmpty) return old;
    return Color.lerp(old, _breathIn(breaths.first.look.breath!), _placeChange())!;
  }

  void _startSoothe() {
    setState(() => _sootheHolding = true);
    _sootheHold.forward(from: 0);
  }

  void _endSoothe() {
    if (!_sootheHolding) return;
    final colour = _guideColour;
    _sootheHold.stop();
    HapticFeedback.lightImpact();
    setState(() {
      _sootheHolding = false;
      _sootheColour = colour;
    });
    final step = _meditation!.cursorPosition;
    Future.delayed(const Duration(milliseconds: 1800), () {
      if (mounted && _meditation?.cursorPosition == step) _skipNext();
    });
  }

  /// The breathing guide over the figure area: in the middle or the top
  /// left corner, moving between them; hidden on other steps.
  Widget _breathGuide(MeditationSegment segment) {
    final where = segment.look.guide;
    final corner = where == 'corner';
    final choosing = segment.look.choose == 'colour';
    return Stack(children: [
      Positioned.fill(
        child: IgnorePointer(
          child: AnimatedOpacity(
            opacity: where == null ? 0 : 1,
            duration: const Duration(milliseconds: 900),
            child: AnimatedAlign(
              alignment: corner ? const Alignment(-0.92, -0.94) : Alignment.center,
              duration: const Duration(milliseconds: 2600),
              curve: Curves.easeInOut,
              child: TweenAnimationBuilder<double>(
                tween: Tween(end: corner ? 30 : 100),
                duration: const Duration(milliseconds: 2600),
                curve: Curves.easeInOut,
                builder: (context, base, _) => AnimatedBuilder(
                  animation: Listenable.merge([_breathCtrl, _sootheHold]),
                  builder: (context, _) {
                    final scale = _breathSize;
                    final c = _guideColour;
                    // Paper: a drop of wet colour, blooming with the breath
                    if (Look.paper) {
                      return SizedBox(
                        width: base * 1.4 * 2.2,
                        height: base * 1.4 * 2.2,
                        child: WatercolourBloom(
                          radius: base * scale,
                          colourA: c,
                          colourB: Color.lerp(c, const Color(0xFF1A2A4A), 0.3)!,
                        ),
                      );
                    }
                    return SizedBox(
                      width: base * 1.4 * 2.6,
                      height: base * 1.4 * 2.6,
                      child: Center(
                        child: BreathingSphere(
                          size: base * scale,
                          colorA: c,
                          colorB: Color.lerp(c, const Color(0xFFFFFFFF), 0.35)!,
                          core: Color.lerp(c, const Color(0xFFFFFFFF), 0.85)!,
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
          ),
        ),
      ),
      // holding anywhere here picks the soothing colour
      if (choosing && _sootheColour == null || choosing && _sootheHolding)
        Positioned.fill(
          child: Listener(
            behavior: HitTestBehavior.opaque,
            onPointerDown: (_) => _startSoothe(),
            onPointerUp: (_) => _endSoothe(),
            onPointerCancel: (_) => _endSoothe(),
          ),
        ),
    ]);
  }
  /// Press-and-hold on the body: the circle grows while held.
  late final AnimationController _holdCtrl;
  Offset? _holdSrc;
  double _holdScale = 1;
  /// After zooming in on the chosen circle, it fades away.
  bool _locCircleFading = false;
  /// Seconds the finger has been held (the controller runs for 10 minutes).
  double get _holdSecs => _holdCtrl.value * 600;
  double get _holdRadiusPx => 16 +
      104 * Curves.easeOut.transform((_holdSecs * 1e6 / HoldColour.growFor.inMicroseconds).clamp(0.0, 1.0));
  /// The chosen place's colour: held on past full size, it moves through
  /// the spectrum (grey included); the colour at release is kept.
  Color? _locColour;
  Color get _locStartColour => AppTheme.getPrimaryColor(_visualTheme);
  
  /// The drawings made in this session.
  final SessionDrawings _drawings = SessionDrawings();
  Map<int, Uint8List> get _savedDrawings => _drawings.saved;
  /// Inner Lands: the drawings decoded, for the glass figure to draw.
  final Map<int, ui.Image> _drawingImages = {};
  /// What each drawing is of (e.g. "Feet"), shown as its title when reviewing.
  Map<int, String> get _drawingNames => _drawings.names;
  /// For each drawing, the step (segment index) where it was made.
  Map<int, int> get _drawingStep => _drawings.step;
  /// Each drawing's strokes and fills, and its voice note, so going back to
  /// its step reopens it for editing (kept for this session only).
  Map<int, CanvasSnapshot> get _drawingCanvas => _drawings.canvas;
  Map<int, List<Uint8List>> get _drawingNotes => _drawings.notes;

  /// Drawings to show over the body at the current step: made at an earlier
  /// drawing step, and no later drawing step reached yet. Worked out from the
  /// position, so going back brings a faded-out drawing back. Not on the
  /// drawing's own step: a drawing shows only where the meditation shows it
  /// (its paintbrush reopens it for editing).
  List<int> get _shownDrawings {
    final m = _meditation;
    if (m == null) return const [];
    return _drawings.shownAt(m, m.cursorPosition);
  }
  late AnimationController _fadeAnimationController;
  late AppVisualTheme _visualTheme;

  @override
  void initState() {
    super.initState();
    // keep the screen on for the whole meditation (including its drawings)
    WakelockPlus.enable();
    _arrivedToday();
    
    // Load preferences from settings
    _genderPrefix = SettingsService().getGender();
    _visualTheme = SettingsService().getTheme();
    
    // Path animation controller - duration set when segment starts
    _pathAnimationController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 60),
    );
    
    // Fade animation controller for fading segments - starts at 1.0 (fully visible)
    _fadeAnimationController = AnimationController(
      vsync: this,
      value: 1.0,
      duration: const Duration(seconds: 10),
    );
    
    // HandScanAnimation disabled - all meditations use body CSV paths
    _isHandScanMeditation = false;
    _feelings.clear(); // a new session: no feelings placed yet
    
    _loadMeditation();
    
    _clockTicker = AnimationController(vsync: this, duration: const Duration(seconds: 1))
      ..repeat();
    _holdCtrl = AnimationController(vsync: this, duration: const Duration(minutes: 10));
    _breathCtrl = AnimationController(vsync: this, duration: const Duration(seconds: 10))..repeat();
    _sootheHold = AnimationController(vsync: this, duration: const Duration(minutes: 10));
  }

  Future<void> _loadMeditation() async {
    try {
      final meditation = await _meditationService.loadMeditation(widget.meditationInfo);
      if (!mounted) return;
      setState(() {
        _stage = stageFor(innerLands: Flavor.isInnerLands, paperLook: Look.paper, figure: meditation.look.figure);
        _session = SessionController(meditation, this, paperAudio: Look.paper, waterAudio: Look.water)..addListener(_sessionChanged);
      });
      // the breathing guide's pace (one breath)
      _breathCtrl
        ..duration = Duration(milliseconds: (meditation.look.breathSeconds * 1000).round())
        ..repeat();
      _startGlasses(meditation);
      // Autoplay meditation
      _play();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to load meditation: $e')),
        );
        Navigator.of(context).pop();
      }
    }
  }

  @override
  void dispose() {
    WakelockPlus.disable();
    _unfollow?.call();
    _breathTicker?.dispose();
    if (_unfollow != null) Glasses.instance?.endActivity();
    _session?.dispose();
    _sequenceTimer?.cancel();
    _clockTicker.dispose();
    _holdCtrl.dispose();
    _breathCtrl.dispose();
    _driveTick?.cancel();
    _flip.dispose();
    _sootheHold.dispose();
    _pathAnimationController.dispose();
    _fadeAnimationController.dispose();
    for (final img in _drawingImages.values) {
      img.dispose();
    }
    _sphereLevel.dispose();
    super.dispose();
  }

  /// Expands special path IDs like "body_full" into actual path IDs
  List<String> _expandPathIds(List<String> pathIds) {
    final expanded = <String>[];
    for (final id in pathIds) {
      if (id == 'body_full') {
        // Expand body_full to standard outer and inner outlines
        expanded.add('body_outer');
        expanded.add('body_inner');
      } else {
        expanded.add(id);
      }
    }
    return expanded;
  }
  
  // ---------------------------------------------------------------- pencil figure

  /// Graphite ink for the figure outline.
  static Color get _ink => AppTheme.figureInk;

  /// Body-scan regions. Everything is graphite: outlines and shading are
  /// pencil, not colour.
  static Color get _graphite => _ink;
  static Map<String, Color> get _regionColors => {
    'feet': _graphite, 'base': _graphite, 'sacral': _graphite, 'solarplexus': _graphite,
    'heart': _graphite, 'throat': _graphite, 'head': _graphite, 'crown': _graphite,
  };

  bool _isRegion(String id) => _regionColors.containsKey(id);

  /// True for the step just before a new drawing (e.g. Transformation step
  /// 33): the drawing shown over the body fades out during it.
  bool _fadesOutDrawing(MeditationSegment segment) {
    final m = _meditation;
    if (m == null || _shownDrawings.isEmpty) return false;
    final i = m.segments.indexOf(segment);
    return i >= 0 && i + 1 < m.segments.length &&
        m.segments[i + 1].segmentType == SegmentType.recording &&
        segment.segmentType != SegmentType.recording;
  }

  /// Longest a single path animation may take so that all of a step's
  /// animations finish before the step ends.
  double _animationBudget(MeditationSegment segment, int pathCount) {
    if (segment.duration <= 0) return 60.0;
    return math.max(0.5, segment.duration * 0.85 / math.max(1, pathCount));
  }

  /// Relaxation ends by tracing the whole body outline: that last step's
  /// tracing is paced to finish 10 seconds before the meditation ends.
  bool _tracingFillsStep(MeditationSegment segment) {
    final m = _meditation;
    if (m == null || m.segments.isEmpty) return false;
    return m.traceFillsLastStep &&
        identical(segment, m.segments.last) &&
        segment.graphic.animationPathIds.isNotEmpty &&
        segment.duration > 0;
  }

  /// How long to spend tracing one path of a segment.
  double _pathSeconds(MeditationSegment segment, String pathId) {
    final units = _timingUnits(pathId);
    if (_tracingFillsStep(segment)) {
      final total = _currentAnimationPaths.fold<int>(0, (a, id) => a + _timingUnits(id));
      if (units == 0 || total == 0) return 0.05; // nothing to trace
      // the whole step, less the start delay and 10 s to rest on the
      // completed figure before the meditation ends
      final available = segment.duration - segment.graphic.sequenceTiming / 1000.0 - 10.0;
      return math.max(0.5, available * units / total);
    }
    // speed-based: points / (speed / 10), kept sane
    var seconds = (units / (segment.graphic.animationSpeed.clamp(1, 9999) / 10.0)).clamp(0.5, 60.0);
    // the drawing must complete within its step (with a little time to rest)
    return math.min(seconds, _animationBudget(segment, _currentAnimationPaths.length));
  }

  /// Size of the figure area (measured in _buildPlayer).
  Size _areaSize = Size.zero;
  bool get _landscape => MediaQuery.orientationOf(context) == Orientation.landscape;

  /// The canvas for the figure: in portrait the screen width and the height
  /// above the words (as designed); in landscape, the measured figure area.
  double get _canvasW => _landscape && !_areaSize.isEmpty ? _areaSize.width : MediaQuery.sizeOf(context).width;
  double get _canvasH {
    if (_landscape && !_areaSize.isEmpty) return _areaSize.height;
    final mq = MediaQuery.of(context);
    return mq.size.height - mq.padding.top - 50 - 200 - mq.padding.bottom;
  }

  /// Point counts of the original hand-traced paths. Tracing time is
  /// points / (speed / 10), so the redrawn (densely sampled) paths keep the
  /// original timings.
  static const Map<String, int> _originalPointCounts = {
    'body_outer': 780, 'feet': 128, 'base': 350, 'sacral': 85,
    'solarplexus': 70, 'heart': 445, 'throat': 95, 'head': 75, 'crown': 30,
  };

  /// Paths drawn as a paper-filled figure (covering lines behind them).
  bool _isFilledFigure(String id) => id == 'body_outer';

  /// Open brush-stroke drawings (the seated relaxation figure).
  bool _isBrushDrawing(String id) => id.startsWith('meditating_');

  /// Draw order for layered figures: chair behind, body, then the near arm.
  int _layerRank(String id) => id.endsWith('_chair') ? 0 : (id.endsWith('_arm') ? 2 : 1);

  int _timingUnits(String pathId) {
    final pts = _loadedPaths[pathId];
    if (pts == null || pts.isEmpty) return 0; // nothing to trace
    if (pathId == 'body_inner') return 0; // zoom-only details (toenails), not traced
    // Seated figure parts: share the original ~230-point budget by length.
    if (pathId.startsWith('meditating_')) return (pathLength(pts) / 9).round();
    return _originalPointCounts[pathId] ?? countPoints(pts);
  }

  /// Region the camera should focus on: once a region's outline has been
  /// traced, and while later segments keep that region filled.
  String? get _focusRegionId {
    final segment = _meditation?.currentSegment;
    if (segment == null) return null;
    if (segment.segmentType == SegmentType.locating) return null;
    final animated = segment.graphic.animationPathIds.where(_isRegion).toList();
    if (animated.isNotEmpty) return _allAnimationsComplete ? animated.last : null;
    final filled = segment.graphic.startFillBitmapIds.where(_isRegion).toList();
    return filled.isNotEmpty ? filled.last : null;
  }

  /// What the camera frames, in body coordinates (independent of the
  /// screen): the chosen circle, a focused region, or the whole figure.
  Rect _focusTarget() {
    final segment = _meditation?.currentSegment;
    if (_focusRegionId == null && _userLocationSrc != null && segment != null) {
      // the chosen circle fills the view, for the rest of the meditation
      return focusRect(Rect.fromCircle(center: _userLocationSrc!, radius: _userRadiusSrc ?? 75),
          padding: 0.0, minHeight: 10);
    }
    final id = _focusRegionId;
    if (id == null) return kBodyFrameRect;
    final pts = _loadedPaths[id];
    final b = pts == null ? null : boundsOf(pts);
    return b == null ? kBodyFrameRect : focusRect(b);
  }

  /// Canvas that eases between the whole figure and the focused region.
  /// Only a change of focus is animated; a change of canvas size (rotating,
  /// the status bar coming back after drawing) applies at once, so the body
  /// doesn't zoom in again.
  Widget _bodyCanvas(List<Widget> Function(Rect viewport) layers) {
    return LayoutBuilder(builder: (context, constraints) {
      final size = Size(constraints.maxWidth, constraints.maxHeight);
      final target = _focusTarget();
      return TweenAnimationBuilder<Rect?>(
        tween: RectTween(end: target),
        duration: const Duration(milliseconds: 1600),
        curve: Curves.easeInOutCubic,
        builder: (context, focus, _) {
          final f = focus ?? target;
          // the whole figure is fitted as is; a focus fills the canvas's shape
          final viewport = identical(target, kBodyFrameRect) && f == kBodyFrameRect
              ? kBodyFrameRect
              : aspectViewport(f, size);
          return ClipRect(child: Stack(children: layers(viewport)));
        },
      );
    });
  }

  Widget _pencilLayer(
    List<Offset> points,
    Rect viewport, {
    required PencilStroke stroke,
    Color? color,
    double width = 2.4,
    double progress = 1.0,
    Color? fill,
    bool dotted = false,
  }) {
    return Positioned.fill(
      child: PathAnimation(
        pathPoints: points,
        progress: progress,
        strokeColor: color ?? _ink,
        strokeWidth: width,
        showFillOnComplete: fill != null,
        fillColor: fill,
        useAbsoluteCoords: true,
        stroke: stroke,
        viewport: viewport,
        visualTheme: _visualTheme,
        dotted: dotted,
      ),
    );
  }

  /// Inner Lands' Quick Scan shows the glass figure wherever Mind Art shows
  /// the body outline: no tracing round it; in the last step the mist
  /// travels through it instead.
  bool get _glassQuickScan {
    final m = _meditation;
    if (!Flavor.isInnerLands || m == null || m.glassFigure != 'route') return false;
    return [..._currentStrokePaths, ..._currentAnimationPaths].any((id) => id.startsWith('body_'));
  }

  /// Inner Lands' Transformation and Situational Processing (the meditations
  /// with a choosing step): the glass figure wherever Mind Art shows the
  /// body; the user turns it and grows a sphere inside it.
  bool get _glassChoosing {
    final m = _meditation;
    if (!Flavor.isInnerLands || m == null || m.glassFigure != 'choose') return false;
    // the review: the figure with Before and After beside it, to compare
    if (m.currentSegment.segmentType == SegmentType.reviewing && _glassSphere != null) return true;
    return [..._currentStrokePaths, ..._currentAnimationPaths].any((id) => id.startsWith('body_'));
  }

  /// The chosen sphere's height on the figure (from the glass figure), for
  /// the drawings placed beside the body.
  final ValueNotifier<double?> _sphereLevel = ValueNotifier(null);

  /// Transformation: the drawings made so far, in order (Before, After),
  /// beside the body; the one just made comes in large first.
  Widget? _sideDrawings() {
    final m = _meditation;
    if (m == null || !_glassChoosing) return null;
    final worry = _balloonDrawing;
    final made = _drawingImages.keys
        .where((k) => (_drawingStep[k] ?? 1 << 30) < m.cursorPosition && k != worry)
        .toList()
      ..sort();
    if (made.isEmpty) return null;
    final fresh = made.indexWhere((k) => _drawingStep[k] == m.cursorPosition - 1);
    return SideDrawings(
      drawings: [for (final k in made) _drawingImages[k]!],
      fresh: fresh < 0 ? null : fresh,
      level: _sphereLevel,
      figureAspect: Look.paper ? PaperFigure.frame.width / PaperFigure.frame.height : _glassCrop.width / _glassCrop.height,
      background: AppTheme.sheet,
      // Paper: each on the paper it was made on (a coloured paper is in
      // the drawing itself)
      sheets: [for (final k in made) if (_drawingCanvas[k]?.ground.colour != null) null else AppTheme.sheet],
    );
  }

  /// This step's mist colours and strength now (its look's `mist`: e.g.
  /// Tension and Release's tight red melting to blue), or null.
  (Color, Color, double)? _stepMist() => _stepLook.mist?.at(_segmentElapsed);

  /// The part of the glass figure's frames shown: the usual crop, with room
  /// below the feet when the look asks for it (Roots).
  Rect get _glassCrop => _look.roomBelow <= 0
      ? kGlassFigureCrop
      : Rect.fromLTRB(kGlassFigureCrop.left, kGlassFigureCrop.top, kGlassFigureCrop.right,
          math.min(1100, kGlassFigureCrop.bottom + 1100 * _look.roomBelow));

  /// The glass body (and the other scenes) keep their state from step to
  /// step whichever kind of step shows them, so nothing restarts or jumps:
  /// a GlobalKey carries each across to wherever the next step builds it.
  final _glassKey = GlobalKey(debugLabel: 'glass figure');
  final _turnHintKey = GlobalKey<TurnHintState>();
  final _horizonKey = GlobalKey(debugLabel: 'horizon scene');
  final _mandalaKey = GlobalKey(debugLabel: 'mandala');
  final _balloonKey = GlobalKey(debugLabel: 'balloon');

  /// Keeps orbiting orbs moving on smoothly from step to step (Moons).
  final Stopwatch _orbitClock = Stopwatch()..start();

  /// The horizon scene's drawings: those made before this step, in order,
  /// and which (if any) was made on the step just before.
  (List<ui.Image>, int?) get _sceneDrawings {
    final m = _meditation;
    if (m == null) return (const [], null);
    final made = _drawingImages.keys.where((k) => (_drawingStep[k] ?? 1 << 30) < m.cursorPosition).toList()..sort();
    final fresh = made.indexWhere((k) => _drawingStep[k] == m.cursorPosition - 1);
    return ([for (final k in made) _drawingImages[k]!], fresh < 0 ? null : fresh);
  }

  /// Feelings Mandala (Inner Lands): a circle in place of the body, the
  /// feelings placed on it (by the step that placed each).
  bool get _mandala => _stage == StageKind.mandala;
  final Map<int, MandalaFeeling> _mandalaFeelings = {};

  Widget _mandalaView() {
    final m = _meditation!;
    final step = m.cursorPosition;
    final placing = _placingFeeling && !_mandalaFeelings.containsKey(step) ? _feelingColour : null;
    return FeelingsMandala(
      key: _mandalaKey,
      feelings: [
        for (final e in _mandalaFeelings.entries)
          if (e.key <= step) e.value,
      ],
      placing: placing,
      onPlaced: (at, size) {
        HapticFeedback.lightImpact();
        setState(() {
          _mandalaFeelings[step] = (at, size, _feelingColour);
          _userLocation = Offset.zero; // marks the step as done
        });
        Future.delayed(const Duration(milliseconds: 1800), () {
          if (mounted && _meditation?.cursorPosition == step) _skipNext();
        });
      },
    );
  }

  /// Balloon: the worry's drawing has been let go (it rises away and the
  /// place in the body fades).
  bool _balloonReleased = false;

  /// Balloon: which drawing is the worry (the one made just before the
  /// bubble first shows), or null in other meditations.
  int? get _balloonDrawing {
    final m = _meditation;
    if (m == null) return null;
    final first = m.segments.indexWhere((s) => s.look.bubble != null);
    if (first < 0) return null;
    for (var i = first - 1; i >= 0; i--) {
      if (m.segments[i].segmentType == SegmentType.recording) return m.segments[i].drawingIndex;
    }
    return null;
  }

  void _releaseBalloon() {
    if (_balloonReleased) return;
    HapticFeedback.lightImpact();
    setState(() => _balloonReleased = true);
  }

  /// Inner Lands' Body Scan: the glass figure, each region filling with
  /// mist in its own colour (in place of the traced outline and wash).
  bool get _glassBodyScan {
    final m = _meditation;
    if (!Flavor.isInnerLands || m == null || m.glassFigure != 'regions') return false;
    return [..._currentStrokePaths, ..._currentAnimationPaths].any((id) => id.startsWith('body_'));
  }

  /// The Body Scan region to fill with mist now: the one being traced, or
  /// the one this step keeps filled.
  String? get _glassRegion {
    final segment = _meditation?.currentSegment;
    if (segment == null) return null;
    final traced = segment.graphic.animationPathIds.where(_isRegion).toList();
    if (traced.isNotEmpty) return traced.last;
    final filled = segment.graphic.startFillBitmapIds.where(_isRegion).toList();
    return filled.isNotEmpty ? filled.last : null;
  }

  bool get _glassFigureShown => _glassQuickScan || _glassChoosing || _glassBodyScan;

  /// The glass body's arrival (drawing back from close up) has played this
  /// session: once only, so going back or on to other steps doesn't repeat it.
  bool _glassArrived = false;

  /// The arrival from a star is a flourish: once a day, not every session
  /// (review #28, spectacle budget).
  static const _arrivalKey = 'glass_arrival_day';
  static String get _today => DateTime.now().toIso8601String().substring(0, 10);

  Future<void> _arrivedToday() async {
    try {
      final p = await SharedPreferences.getInstance();
      if (p.getString(_arrivalKey) == _today && mounted && !_glassArrived) setState(() => _glassArrived = true);
    } catch (_) {
      // (no preferences: it arrives as before)
    }
  }

  Future<void> _rememberArrival() async {
    try {
      (await SharedPreferences.getInstance()).setString(_arrivalKey, _today);
    } catch (_) {}
  }

  /// The arrival has finished: the body has settled in place.
  bool _glassSettled = false;

  /// The event horizon has opened (Body Scan's feet): it stays open for the
  /// rest of the meditation (user).
  bool _horizonOpen = false;

  /// Inner Lands: the finished drawing the glass figure shows now. Body Scan:
  /// on the step after drawing ("let the image fade"), when it goes into the
  /// body area. Transformation: the latest drawing, in the sphere.
  int? get _glassDrawing {
    final segment = _meditation?.currentSegment;
    if (segment == null) return null;
    if (_glassBodyScan) {
      return segment.segmentType == SegmentType.fading && _savedDrawings.containsKey(segment.drawingIndex)
          ? segment.drawingIndex
          : null;
    }
    return null;
  }

  /// How far the drawing has gone into the body (0 = large in the middle).
  /// Body Scan: across its fade; Transformation: over the first 3 s of the
  /// step after the drawing, then it stays in the sphere.
  double _glassDrawingProgress() {
    final m = _meditation;
    final k = _glassDrawing;
    if (m == null || k == null) return 1;
    if (_glassBodyScan) return 1 - _fadeAnimationController.value;
    final made = _drawingStep[k];
    if (made != null && m.cursorPosition == made + 1) return (_segmentElapsed / 3.0).clamp(0.0, 1.0);
    return 1;
  }

  /// Transformation: the drawing fades where the meditation fades it.
  double _glassDrawingOpacity() {
    final segment = _meditation?.currentSegment;
    if (segment == null || _glassBodyScan) return 1;
    final fading = segment.segmentType == SegmentType.fading || _fadesOutDrawing(segment);
    return fading ? _fadeAnimationController.value : 1;
  }

  /// A feeling's orb was grown and let go: it stays, in its colour, and the
  /// step moves on (to the next feeling).
  void _placedFeeling(Vec3 centre, double radius, double frame, Color? _) {
    HapticFeedback.lightImpact();
    final step = _meditation!.cursorPosition;
    setState(() {
      _feelings[step] = _Feeling(colour: _feelingColour, name: _feelingName, at: centre, radius: radius);
      _userLocation = Offset.zero; // marks the step as done
    });
    Future.delayed(const Duration(milliseconds: 1800), () {
      if (mounted && _meditation?.cursorPosition == step) _skipNext();
    });
  }

  /// Paper, Body Scan: the drawing soaking into its area (from its fading
  /// step on, at its own pace), where, and since when.
  int? _soakIndex;
  ui.Image? get _soakDrawing {
    final k = _glassDrawing;
    if (k != null && k != _soakIndex && _drawingImages[k] != null) {
      _soakIndex = k;
      _soakArea = _stepLook.area ?? _glassRegion;
      _soakAt = BodyAreas.of(_soakArea)?.centre;
      _soakClock
        ..reset()
        ..start();
    }
    final i = _soakIndex;
    if (i == null || _soakClock.elapsedMicroseconds / 1e6 > PaperFigure.soakSeconds) return null;
    return _drawingImages[i];
  }

  double? _soakAt;
  String? _soakArea;
  final Stopwatch _soakClock = Stopwatch();

  /// Inner Lands on Paper: the dotted figure with a watercolour wash, driven
  /// by the same step looks as the glass figure (no arrival from a star, no
  /// turning; the horizon a pen line).
  /// What this step shows on the body, the same whether it's the glass
  /// figure or the Paper one ([region]: the area lit; [choosing]: the
  /// locating step).
  FigureScene _figureScene(String? region, bool choosing) => FigureScene(
        // the meditation's mist (vibrant cyan-blue by default: the regions'
        // own chakra colours didn't work on the glass)
        mist: (_look.mist.first, _look.mist[_look.mist.length > 1 ? 1 : 0]),
        orb: _look.orb,
        band: BodyAreas.of(region)?.route,
        // thickening in while the region is traced
        fadeIn: region != null && (_meditation?.currentSegment.graphic.animationPathIds.contains(region) ?? false),
        progressOf: _glassQuickScan
            ? _routeProgress
            // a step's mist rising from the feet to the crown
            : _stepLook.riseSeconds != null
                ? () {
                    final v = _stepLook.riseAt(_segmentElapsed);
                    // (Paper's wash meets each part with its words too)
                    return Look.paper && _stepLook.risesInParts ? StepLook.onPaper(v) : v;
                  }
                : null,
        mistOf: _stepLook.mist != null ? _stepMist : null,
        // the first choice in the choosing step; later long presses on the
        // body redo it
        placeSphere: _glassChoosing && (choosing || _glassSphere != null),
        onSphere: _placingFeeling ? _placedFeeling : _placedSphere,
        // a feeling: its own colour, handed over as one of the marks
        sphereColours: _placingFeeling
            ? GlassMark.orbColours(_feelingColour)
            : (_placeColourNow == null ? null : GlassMark.orbColours(_placeColourNow!)),
        // held on past full size, the chosen place's colour moves through
        // the spectrum (a feeling keeps its own)
        cyclesColour: !_placingFeeling,
        keepsSphere: !_placingFeeling,
        marks: [
          for (final f in _feelings.values)
            // (the whole map names each one)
            if (f.at != null) GlassMark(f.at!, f.radius!, f.colour, label: _stepLook.namesMarks ? f.name : null),
        ],
        sphere: _glassSphere,
        sphereRadius: _glassSphereRadius,
        // the place answers the words: growing, rising and falling (G4)
        sphereScaleOf: _stepLook.orbGrow == 1 && !_stepLook.orbPulse && !_stepLook.heartPulse ? null : _orbScale,
        sphereLevel: _sphereLevel,
        // Balloon: the worry's place fades once it's let go
        sphereVisible: _balloonReleased && _balloonDrawing != null ? 0 : 1,
        // Colour Breathing: the breath carries the soothing colour in
        breath: _stepLook.descend != null
            ? BreathDescent(
                levelOf: _descent,
                phaseOf: () => _breathPhase,
                high: _look.mist.first,
                low: _look.mist.last,
                look: const BreathLook(),
                paper: Look.paper,
              )
            : _stepLook.breath != null && (_glassSphere != null || _stepLook.breath!.then == 'body')
            ? BreathFlow(
                phaseOf: () => _breathPhase,
                soothe: _breathIn(_stepLook.breath!),
                old: _placeOld,
                outColour: _breathOut(_stepLook.breath!),
                changeOf: _placeChange,
                look: _stepLook.breath!,
              )
            : null,
        // Tree of Life: the tree of light on the body (grows on the branches
        // step), with the leaves and fruit the person adds
        faceFront: _stepLook.tree != null,
        treeOf: _stepLook.tree == null
            ? null
            : () => (_stepLook.tree == 'branches' ? (_segmentElapsed / 6).clamp(0.0, 1.0) : 1.0, _leaves, _fruit),
        // roots from the soles, growing over the step (or grown)
        rootsOf: _stepLook.descend != null
            // the mist gone out of the soles, carried on through the earth
            ? () => BreathDescent.earthOf(_descent())
            : _stepLook.roots == null
            ? null
            : () {
                final grow = _stepLook.roots?.growSeconds;
                return grow == null ? 1.0 : (_segmentElapsed / grow).clamp(0.0, 1.0);
              },
        rootsColours: _stepLook.roots?.colours ??
            (_stepLook.descend != null ? [_look.mist.last, _look.mist.last] : const RootsLook().colours),
        tendrilColours: _stepLook.roots?.tendrils,
      );

  Widget _paperFigure() {
    // nothing to arrive: settled from the start
    _glassSettled = true;
    _glassArrived = true;
    final choosing = _meditation?.currentSegment.segmentType == SegmentType.locating;
    final region = _toFeet ? 'feet' : _stepLook.area ?? (_glassBodyScan ? _glassRegion : null);
    return Stack(
      fit: StackFit.expand,
      children: [
        PaperFigure.scene(
          _figureScene(region, choosing),
          key: _glassKey,
          who: SettingsService().getGender(),
          area: region,
          fill: region == null ? 0 : 1,
          ground: _horizonOpen ||
              (_horizonOpen = _look.horizonAt == 'always' || (_look.horizonAt != null && region == _look.horizonAt)),
          // Body Scan: the finished drawing going back into its area, at its
          // own pace (it may soak on into the next step)
          drawing: _soakDrawing,
          drawingAtHeight: _soakAt,
          drawingArea: _soakArea,
          drawingSecondsOf: () => _soakClock.elapsedMicroseconds / 1e6,
          // orbs in or round the body (Moons on their orbits)
          orbsOf: _stepLook.orbs.isEmpty
              ? null
              : () => [
                    for (final o in _stepLook.orbs)
                      (
                        o,
                        o.positionAt(_segmentElapsed, _orbitClock.elapsedMicroseconds / 1e6),
                        o.radiusAt(_segmentElapsed),
                        o.coloursAt(_segmentElapsed),
                      ),
                  ],
          // (paper roots go down into the ground: more room than the glass figure's)
          roomBelow: _look.roomBelow > 0 ? 0.32 : 0,
        ),
        if (_sideDrawings() case final side?) side,
        // Balloon: the worry in a painted bubble
        if (_stepLook.bubble != null && _balloonDrawing != null && _drawingImages[_balloonDrawing] != null)
          GlassBubble(
            key: _balloonKey,
            image: _drawingImages[_balloonDrawing]!,
            level: _sphereLevel,
            figureAspect: PaperFigure.frame.width / PaperFigure.frame.height,
            released: _balloonReleased,
            size: _look.bubbleSize,
            riseSeconds: _look.bubbleRiseSeconds,
            onRelease: _releaseBalloon,
          ),
      ],
    );
  }

  /// The sphere was grown and let go: the figure turns on with the sphere
  /// in place inside it (no zoom), and the step moves on.
  final Map<int, Uint8List> _faintCache = {};

  /// [png] faint and mirrored, as a drawing seen through the back of its page.
  Future<Uint8List?> _faint(Uint8List png) async {
    try {
      final codec = await ui.instantiateImageCodec(png);
      final img = (await codec.getNextFrame()).image;
      final rec = ui.PictureRecorder();
      final c = Canvas(rec);
      c.translate(img.width.toDouble(), 0);
      c.scale(-1, 1);
      c.drawImage(img, Offset.zero, Paint()..color = const Color(0x2EFFFFFF));
      final out = await rec.endRecording().toImage(img.width, img.height);
      return (await out.toByteData(format: ui.ImageByteFormat.png))?.buffer.asUint8List();
    } catch (_) {
      return null;
    }
  }

  /// Mask: the outside page lifting and turning over (0 = flat, 1 = turned).
  late final AnimationController _flip = AnimationController(vsync: this, duration: const Duration(milliseconds: 1200))
    ..addStatusListener((_) {
      if (mounted) setState(() {});
    });

  /// Clearing a Space: what's been set down, as stones beside the figure
  /// (distance from the middle, a share of the width: + right, - left).
  /// Kept for the session; going back doesn't lose them.
  final List<double> _stones = [];

  /// A step the person moves on (step look drive): how far it has been
  /// moved (seconds of the scene's own time), and whether it's moving now.
  double _driven = 0;
  bool _driving = false;
  Timer? _driveTick;
  int _drivenStep = -1;

  void _startDriving() {
    final here = _meditation?.cursorPosition ?? 0;
    if (_drivenStep != here) {
      _drivenStep = here;
      _driven = 0;
    }
    setState(() => _driving = true);
    _driveTick?.cancel();
    _driveTick = Timer.periodic(const Duration(milliseconds: 50), (_) {
      if (!mounted || !_driving) return;
      setState(() => _driven += 0.05 * 2); // (twice the scene's pace while held)
    });
  }

  void _stopDriving() {
    _driveTick?.cancel();
    if (mounted) setState(() => _driving = false);
  }

  /// Inner Helper: the helper has come (the person said so).
  bool _helperHere = false;

  /// Inner Weather: the weather the person picked, and how much kinder.
  String? _weather;
  double _kinder = 0;

  /// Wish and the Way: the way the person traced (shares of the area).
  final List<Offset> _trace = [];

  /// Tree of Life: the leaves and fruit the person has added (in order).
  int _leaves = 0, _fruit = 0;

  /// The glass figure's frame (600 x 1100) as drawn in the figure's area.
  Rect _figureBox(Size area) {
    final crop = _glassCrop;
    final k = math.min(area.width / crop.width, area.height / crop.height);
    final left = (area.width - crop.width * k) / 2, top = (area.height - crop.height * k) / 2;
    return Rect.fromLTWH(left - crop.left * k, top - crop.top * k, 600 * k, 1100 * k);
  }

  /// Where the ground is in the figure's area (the glass figure's horizon).
  double _stoneGround(Size area) {
    final crop = _glassCrop;
    final k = math.min(area.width / crop.width, area.height / crop.height);
    final top = (area.height - crop.height * k) / 2;
    return top + (kGlassFigureCrop.top + 0.915 * kGlassFigureCrop.height - crop.top) * k;
  }

  /// The chosen place's size now (a step look's orb grow and pulse).
  double _orbScale() {
    final l = _stepLook;
    final d = _meditation?.currentSegment.duration ?? 0;
    final t = d <= 0 ? 1.0 : Curves.easeInOut.transform((_segmentElapsed / math.min(d, 12)).clamp(0.0, 1.0));
    var k = 1 + (l.orbGrow - 1) * t;
    if (l.orbPulse) k *= _breathSize * 0.18 + 0.82;
    if (l.heartPulse && !_toFeet) k *= 0.85 + 0.45 * _heartSwell();
    return k;
  }

  void _placedSphere(Vec3 centre, double radius, double frame, Color? colour) {
    HapticFeedback.lightImpact();
    if (_glassSphere != null) {
      // redone with a later long press: just the new place and size
      setState(() {
        _glassSphere = centre;
        _glassSphereRadius = radius;
        _glassSphereFrame = frame;
        _glassSphereColour = colour;
      });
      return;
    }
    setState(() {
      _glassSphere = centre;
      _glassSphereRadius = radius;
      _glassSphereFrame = frame;
      _glassSphereColour = colour;
      _userLocationSrc = Offset.zero; // chosen (the outline's zoom is unused)
      _userRadiusSrc = 75;
      _userLocation = Offset.zero; // marks the locating step as done
    });
    // a moment to see it in place, then on
    Future.delayed(const Duration(milliseconds: 1800), () {
      if (mounted && _meditation?.currentSegment.segmentType == SegmentType.locating) {
        _skipNext();
      }
    });
  }

  /// How far the mist has travelled through the body (0..1) in Quick Scan's
  /// last step: the time Mind Art takes to trace round the body (the step,
  /// less its start delay and 10 s to rest on the filled figure). Null in
  /// the other steps (no mist).
  double? _routeProgress() {
    final segment = _meditation?.currentSegment;
    if (segment == null || !_tracingFillsStep(segment)) return null;
    final delay = segment.graphic.sequenceTiming / 1000.0;
    final available = math.max(1.0, segment.duration - delay - 10.0);
    return ((_segmentElapsed - delay) / available).clamp(0.0, 1.0);
  }

  /// A step's words. Inner Lands' Quick Scan has mist travelling through
  /// the glass figure instead of an outline being drawn, so its tracing
  /// step says so.
  String _wordsFor(MeditationSegment segment) {
    if (Look.paper && segment.paperDescription != null) return segment.paperDescription!;
    if (Look.water && segment.waterDescription != null) return segment.waterDescription!;
    if (Flavor.isInnerLands && segment.innerLandsDescription != null) return segment.innerLandsDescription!;
    return segment.description;
  }

  /// The scene the body is drawing (with the glasses).
  Widget _signalScene() =>
      Positioned.fill(
            child: SignalScene(
              key: ValueKey('signal-${_stepLook.signal}-${_meditation!.cursorPosition}'),
              kind: _stepLook.signal!,
              layer: _stepLook.signalLayer ?? 0,
              breath: _breath,
              memory: _signals,
              progress: () => _segmentElapsed / math.max(1, _meditation!.currentSegment.duration),
              paused: _playerState != PlayerState.playing || (_stepLook.signal == 'ridge' && _stepLook.signalLayer == null),
              onSand: _stepLook.onSand && _drawingImages.isNotEmpty ? _drawingImages.values.last : null,
            ),
          );

  /// The figure, region washes and outlines, and (optionally) the trace.
  List<Widget> _figureLayers(Rect viewport, {bool withTrace = true}) {
    // Feelings Mandala: a circle in place of the body
    if (_mandala) return [Positioned.fill(child: _mandalaView())];
    // Envision: a horizon of light, with the step's lights and paths
    if (_stage == StageKind.horizon) {
      return [
        // (Ridge Line's land stands in front of the horizon)
        if (_stepLook.signal != null && _stepLook.signal != 'ridge') _signalScene(),
        Positioned.fill(
          child: HorizonScene(
            key: _horizonKey,
            lights: _stepLook.lights,
            paths: _stepLook.paths,
            // (a step the person moves on: only while they hold)
            elapsed: () => _stepLook.drive == null ? _segmentElapsed : _driven,
            // the drawings made so far, in glass spheres in the foreground
            // (Long Shore: it lies on the sand instead)
            drawings: _stepLook.onSand ? const [] : _sceneDrawings.$1,
            fresh: _stepLook.onSand ? null : _sceneDrawings.$2,
            release: _stepLook.drawings == 'nebula',
          ),
        ),
        if (_stepLook.signal == 'ridge') _signalScene(),
      ];
    }
    if (_glassFigureShown && _stage == StageKind.paper) return [Positioned.fill(child: _paperFigure())];
    if (_glassFigureShown) {
      final choosing = _meditation?.currentSegment.segmentType == SegmentType.locating;
      // a step's own area (any glass meditation), else Body Scan's
      final region = _toFeet ? 'feet' : _stepLook.area ?? (_glassBodyScan ? _glassRegion : null);
      return [
        Positioned.fill(
          // zoomed in, the figure runs off the figure area: fade its top and
          // bottom edges into the stars rather than cutting them off
          child: ShaderMask(
            blendMode: BlendMode.dstIn,
            shaderCallback: (r) => LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: const [Colors.transparent, Colors.white, Colors.white, Colors.transparent],
              // (with room below the feet, only the very bottom fades)
              stops: [0, 0.06, _look.roomBelow > 0 ? 0.97 : 0.9, 1],
            ).createShader(r),
            child: Center(
              child: _GlassArrival(
                travel: !_glassArrived,
                onArrived: () {
                  _glassArrived = true;
                  _rememberArrival();
                },
                onSettled: () {
                  if (mounted && !_glassSettled) setState(() => _glassSettled = true);
                },
                child: GlassFigure.scene(
                _figureScene(region, choosing),
                key: _glassKey,
                folder: 'assets/innerlands/figures/${SettingsService().getGender()}',
                crop: _glassCrop,
                turn: Duration(milliseconds: (_look.turnSeconds * 1000).round()),
                turning: _stepLook.turning ?? _look.turning,
                // (once round, then still, facing south-east; choosing a place
                // sets it turning again, until it's touched: user, 28 Dec 2026)
                turnAgain: choosing || _stepLook.turning == true ? _meditation!.cursorPosition : null,
                sitting: _glassKey,
                // (a body scan's light goes up through the body; a step with
                // colours of its own, Tension and Release, changes in place)
                travels: _glassBodyScan && _stepLook.mist == null,
                onTurned: () => _turnHintKey.currentState?.known(),
                onRest: () => _turnHintKey.currentState?.show(),
                // (only once the body has settled from its arrival)
                fill: region == null || !_glassSettled ? 0 : 1,
                drawing: _glassDrawing == null ? null : _drawingImages[_glassDrawing],
                drawingAtHeight: _glassBodyScan ? BodyAreas.of(region)?.centre : null,
                drawingProgressOf: _glassDrawingProgress,
                drawingOpacityOf: _glassDrawingOpacity,
                drawingBackground: AppTheme.sheet,
                // Body Scan: the event horizon, behind the body just above the
                // heels, bursting open as the feet step begins ("Allow your
                // awareness to move down to both your feet"), once the body has
                // settled from its arrival
                ground: _horizonOpen ||
                    (_horizonOpen = _glassSettled &&
                        (_look.horizonAt == 'always' || (_look.horizonAt != null && region == _look.horizonAt))),
                // just above the heels: 0.915 of the usual crop, kept there on
                // the body when there's room below the feet
                groundLevel: (kGlassFigureCrop.top + 0.915 * kGlassFigureCrop.height - _glassCrop.top) / _glassCrop.height,
                // softer once attention has moved on from the feet
                // ('always': open from the start, at the dimmer glow)
                groundGlow: region == _look.horizonAt ? 1.0 : _look.horizonGlowAway,
                // orbs placed in or around the body, growing or shrinking
                orbsOf: _stepLook.orbs.isEmpty
                    ? null
                    : () => [
                          for (final o in _stepLook.orbs)
                            (
                              o.positionAt(_segmentElapsed, _orbitClock.elapsedMicroseconds / 1e6),
                              o.radiusAt(_segmentElapsed),
                              o.coloursAt(_segmentElapsed),
                              o.clip,
                              o.style,
                              o.fixed,
                            ),
                        ],
                sphereFrame: _glassSphereFrame,
                focus: _glassSphere != null,
              ),
              ),
            ),
          ),
        ),
        if (_glassSettled)
          Positioned(left: 0, right: 0, bottom: 8, child: IgnorePointer(
                  // (below the feet)
                  child: Transform.translate(offset: const Offset(0, 42), child: Center(child: TurnHint(key: _turnHintKey))))),
        if (_sideDrawings() case final side?) Positioned.fill(child: side),
        if (_stepLook.bubble != null &&
            _balloonDrawing != null &&
            _drawingImages[_balloonDrawing] != null)
          Positioned.fill(
            child: GlassBubble(
              key: _balloonKey,
              image: _drawingImages[_balloonDrawing]!,
              level: _sphereLevel,
              figureAspect: Look.paper ? PaperFigure.frame.width / PaperFigure.frame.height : _glassCrop.width / _glassCrop.height,
              released: _balloonReleased,
              size: _look.bubbleSize,
              riseSeconds: _look.bubbleRiseSeconds,
              onRelease: _releaseBalloon,
            ),
          ),
      ];
    }
    final layers = <Widget>[];
    final segmentAnimating = _currentAnimationPaths.isNotEmpty;

    // 1. figure outline on paper (chair behind, near arm in front)
    final strokeIds = _currentStrokePaths.where((id) => id != 'body_inner').toList()
      ..sort((a, b) => _layerRank(a).compareTo(_layerRank(b)));
    for (final id in strokeIds) {
      final pts = _loadedPaths[id];
      if (pts == null || pts.isEmpty) continue;
      // Inner Lands: the seated figure is a constellation of stars
      if (Look.glass && _isBrushDrawing(id)) {
        layers.add(Positioned.fill(child: ConstellationFigure(points: pts, viewport: viewport)));
        continue;
      }
      // the figure outline is a dotted template until it is drawn over
      final template = _isFilledFigure(id); // brush drawings are never dotted
      layers.add(_pencilLayer(pts, viewport,
          stroke: _isBrushDrawing(id)
              ? PencilStroke.brush
              : (_isFilledFigure(id) ? PencilStroke.figure : PencilStroke.region),
          width: _isBrushDrawing(id) ? 5.0 : (_isFilledFigure(id) ? 2.4 : 2.2),
          dotted: template));
    }

    // Body Scan: once the feet are filled, a horizon drawn across the whole
    // view just above the heels, behind the body (cut away wherever the
    // body is): the feet grounded, the body standing in front of it
    final feetTraced = _currentAnimationPaths.contains('feet');
    final feetFilled = (feetTraced && _allAnimationsComplete) ||
        _currentFillPaths.contains('feet') ||
        (_allAnimationsComplete && _currentFillBitmapIds.contains('feet'));
    final feetPts = _loadedPaths['feet'];
    final outline = _loadedPaths['body_outer'];
    if (feetFilled && feetPts != null && feetPts.isNotEmpty && outline != null) {
      final ankle = feetPts.where((o) => !isPathBreak(o)).fold<double>(0, (m, o) => o.dy > m ? o.dy : m) - 20; // just above the heel
      final x0 = viewport.left - viewport.width * 0.1, x1 = viewport.right + viewport.width * 0.1;
      // drawn outward from the middle to both sides (a horizon opening)
      final mid = (x0 + x1) / 2;
      final toLeft = [for (var k = 0; k <= 20; k++) Offset(mid + (x0 - mid) * k / 20, ankle)];
      final toRight = [for (var k = 0; k <= 20; k++) Offset(mid + (x1 - mid) * k / 20, ankle)];
      // drawn across after the feet are traced; already there on later steps
      layers.add(Positioned.fill(
        child: ClipPath(
          clipper: _OutsideBody(outline, viewport),
          child: TweenAnimationBuilder<double>(
            key: ValueKey('ground-${_meditation?.cursorPosition}'),
            tween: Tween(begin: feetTraced ? 0.0 : 1.0, end: 1.0),
            duration: const Duration(milliseconds: 1800),
            curve: Curves.easeInOut,
            builder: (context, p, _) => Stack(children: [
              _pencilLayer(toLeft, viewport, stroke: PencilStroke.region, color: _ink, width: 2.2, progress: p),
              _pencilLayer(toRight, viewport, stroke: PencilStroke.region, color: _ink, width: 2.2, progress: p),
            ]),
          ),
        ),
      ));
    }

    // 2. colour washes for regions (persisting, or once tracing completes)
    final washIds = <String>{
      ..._currentFillPaths.where(_isRegion),
      if (_allAnimationsComplete) ..._currentFillBitmapIds.where(_isRegion),
    };
    for (final id in washIds) {
      final pts = _loadedPaths[id];
      if (pts == null || pts.isEmpty) continue;
      layers.add(_pencilLayer(pts, viewport,
          stroke: PencilStroke.region, width: 0, fill: _regionColors[id]));
    }

    if (_currentStrokePaths.contains('body_inner') && _loadedPaths['body_inner'] != null) {
      // The nails match the outline they belong to: solid when the feet are
      // highlighted (traced / shaded in Body Scan), dotted otherwise.
      final feetHighlighted = _currentFillPaths.contains('feet') ||
          (_allAnimationsComplete && _currentFillBitmapIds.contains('feet')) ||
          (_currentAnimationPaths.contains('feet'));
      layers.add(_pencilLayer(_loadedPaths['body_inner']!, viewport,
          stroke: PencilStroke.detail, width: 2.0, dotted: !feetHighlighted));
    }

    // 3. region outlines carried over from the previous step
    for (final id in _currentFillPaths) {
      final pts = _loadedPaths[id];
      if (pts == null || pts.isEmpty) continue;
      layers.add(_pencilLayer(pts, viewport,
          stroke: PencilStroke.region, color: _regionColors[id] ?? _ink, width: 3.0));
    }

    // 4. outlines traced earlier in this step, then the one being traced
    if (withTrace && segmentAnimating) {
      final traced = <(int, Widget)>[];
      for (var i = 0; i < _currentAnimationIndex && i < _currentAnimationPaths.length; i++) {
        final id = _currentAnimationPaths[i];
        final pts = _loadedPaths[id];
        if (pts == null || pts.isEmpty) continue;
        traced.add((_layerRank(id), _tracedLayer(id, pts, viewport, 1.0)));
      }
      if (_currentPathData != null && _currentPathData!.isNotEmpty &&
          _currentAnimationIndex < _currentAnimationPaths.length) {
        final id = _currentAnimationPaths[_currentAnimationIndex];
        // dotted guide of the whole figure line, drawn over as it is traced
        if (_isFilledFigure(id) && !_currentStrokePaths.contains(id)) {
          traced.add((_layerRank(id) - 1, _pencilLayer(_currentPathData!, viewport,
              stroke: PencilStroke.region, width: _isBrushDrawing(id) ? 3.6 : 2.4, dotted: true)));
        }
        traced.add((_layerRank(id),
            _tracedLayer(id, _currentPathData!, viewport, _pathAnimationController.value)));
      }
      traced.sort((a, b) => a.$1.compareTo(b.$1));
      layers.addAll(traced.map((t) => t.$2));
    }
    // feelings placed so far: soft circles, each in its colour
    if (_feelings.values.any((f) => f.src != null)) {
      layers.add(Positioned.fill(
        child: IgnorePointer(
          child: LayoutBuilder(builder: (context, c) {
            final m = FrameMapping.fit(Size(c.maxWidth, c.maxHeight), viewport);
            return CustomPaint(
              size: Size.infinite,
              painter: _FeelingsPainter([
                for (final f in _feelings.values)
                  if (f.src != null) (m.map(f.src!), f.srcRadius! * m.scale, f.colour),
              ]),
            );
          }),
        ),
      ));
    }
    if (_holdSrc != null && _meditation?.currentSegment.segmentType == SegmentType.locating) {
      layers.add(Positioned.fill(child: _locationCircle(viewport)));
    }
    if (_userLocationSrc != null && _shownDrawings.isNotEmpty) {
      layers.add(Positioned.fill(child: _drawingOverlay(viewport)));
    }
    return layers;
  }

  /// The blue circle the user grows by holding a finger on the body. It
  /// grows while held, is zoomed into on release, then fades away.
  Widget _locationCircle(Rect viewport) {
    // a feeling grows in its own colour
    // a feeling grows in its own colour; Inner Lands: the chosen place moves
    // through the spectrum once fully grown, if held on (not Mind Art)
    final blue = _placingFeeling
        ? _feelingColour
        : !Flavor.isInnerLands
            ? _locStartColour
            : (_locColour ?? HoldColour.at(_locStartColour, _holdSecs));
    return IgnorePointer(
      child: AnimatedBuilder(
        animation: _holdCtrl,
        builder: (context, _) {
          var rSrc = _userRadiusSrc ?? (_holdRadiusPx / _holdScale);
          // a feeling: no bigger than a part of the body, so several fit
          if (_placingFeeling) rSrc = math.min(rSrc, _feelingMaxRadius);
          return LayoutBuilder(builder: (context, c) {
            final m = FrameMapping.fit(Size(c.maxWidth, c.maxHeight), viewport);
            return TweenAnimationBuilder<double>(
              tween: Tween(end: _locCircleFading ? 0.0 : 1.0),
              duration: const Duration(milliseconds: 1500),
              curve: Curves.easeInOut,
              builder: (context, opacity, _) => Opacity(
                opacity: opacity,
                child: CustomPaint(
                  size: Size.infinite,
                  painter: _BlueCirclePainter(m.map(_holdSrc!), rSrc * m.scale, blue),
                ),
              ),
            );
          });
        },
      ),
    );
  }

  /// The latest drawing, laid over the zoomed-in area of the body: centred
  /// and filling the available space (as in Body Scan). On a fading step it
  /// fades out in place.
  Widget _drawingOverlay(Rect viewport) {
    final drawing = _savedDrawings[_shownDrawings.last]!;
    final segment = _meditation?.currentSegment;
    final fading = segment != null &&
        (segment.segmentType == SegmentType.fading || _fadesOutDrawing(segment));
    final image = Image.memory(drawing, fit: BoxFit.contain, gaplessPlayback: true);
    return IgnorePointer(
      child: Center(
        child: fading ? FadeTransition(opacity: _fadeAnimationController, child: image) : image,
      ),
    );
  }

  void _startHold(Offset p, Size size) {
    if (_userLocationSrc != null) return;
    final m = FrameMapping.fit(size, kBodyFrameRect);
    setState(() {
      _holdSrc = Offset((p.dx - m.offset.dx) / m.scale, (p.dy - m.offset.dy) / m.scale);
      _holdScale = m.scale;
      _locColour = null;
      _locCircleFading = false;
    });
    _holdCtrl.forward(from: 0);
  }

  void _endHold() {
    if (_holdSrc == null || _userLocationSrc != null) return;
    _holdCtrl.stop();
    final radius = math.max(_holdRadiusPx / _holdScale, 22.0);
    HapticFeedback.lightImpact();
    if (_placingFeeling) {
      // a feeling: it stays where it was placed (no zoom), and on to the next
      final step = _meditation!.cursorPosition;
      setState(() {
        _feelings[step] = _Feeling(
            colour: _feelingColour, name: _feelingName, src: _holdSrc, srcRadius: math.min(radius, _feelingMaxRadius));
        _holdSrc = null;
        _userLocation = Offset.zero;
      });
      Future.delayed(const Duration(milliseconds: 1800), () {
        if (mounted && _meditation?.cursorPosition == step) _skipNext();
      });
      return;
    }
    setState(() {
      _locColour = HoldColour.at(_locStartColour, _holdSecs);
      _userLocationSrc = _holdSrc; // zooms in smoothly (see _focusTarget)
      _userRadiusSrc = radius;
      _userLocation = Offset.zero; // marks the locating step as done
    });
    Future.delayed(const Duration(milliseconds: 1800), () {
      if (mounted) setState(() => _locCircleFading = true);
    });
    Future.delayed(const Duration(milliseconds: 3600), () {
      if (mounted && _meditation?.currentSegment.segmentType == SegmentType.locating) {
        _skipNext();
      }
    });
  }

  Widget _tracedLayer(String id, List<Offset> pts, Rect viewport, double progress) {
    if (id == 'body_inner') {
      return _pencilLayer(pts, viewport, stroke: PencilStroke.detail, width: 2.0, progress: progress);
    }
    if (_isBrushDrawing(id)) {
      if (Look.glass) {
        // stars drifting in and settling into the seated figure
        return Positioned.fill(child: ConstellationFigure(points: pts, viewport: viewport, progress: progress));
      }
      return _pencilLayer(pts, viewport, stroke: PencilStroke.brush, width: 5.0, progress: progress);
    }
    if (!_isRegion(id)) {
      return _pencilLayer(pts, viewport,
          stroke: progress >= 1.0 && _isFilledFigure(id) ? PencilStroke.figure : PencilStroke.trace,
          width: 2.6, progress: progress);
    }
    return _pencilLayer(pts, viewport,
        stroke: PencilStroke.trace, color: _regionColors[id]!, width: 3.4, progress: progress);
  }

  Future<Map<String, List<Offset>>?> _loadSinglePath(String pathId) async {
    if (_loadedPaths.containsKey(pathId)) return {pathId: _loadedPaths[pathId]!};
    if (_loadedMultiPaths.containsKey(pathId)) return _loadedMultiPaths[pathId];
    
    try {
      // First try JSON multi-path format (e.g., assets/body_paths/man_meditate.json)
      final jsonPaths = await _meditationService.loadJsonPaths(pathId, _genderPrefix);
      if (jsonPaths.isNotEmpty) {
        // Store the multi-path data
        _loadedMultiPaths[pathId] = jsonPaths;
        debugPrint('📍 Loaded JSON multi-path $pathId with ${jsonPaths.length} sub-paths');
        return jsonPaths;
      }
    } catch (_) {
      // JSON not found or invalid, try CSV
    }
    
    try {
      // Fall back to CSV format (for older assets)
      final pathData = await _meditationService.loadAbsolutePath(pathId, _genderPrefix);
      if (pathData.isNotEmpty) {
        _loadedPaths[pathId] = pathData;
        return {pathId: pathData}; 
      }
    } catch (e) {
      debugPrint('Failed to load path $pathId: $e');
    }
    return null; // Path not found
  }
  
  /// Loads all paths needed for a segment based on its graphic configuration
  Future<void> _loadPathForSegment(MeditationSegment segment) async {
    final graphic = segment.graphic;
    
    // Expand and collect all needed path IDs
    final strokeIds = _expandPathIds(graphic.startStrokeBitmapIds);
    final fillIds = _expandPathIds(graphic.startFillBitmapIds);
    final animationIds = _expandPathIds(graphic.animationPathIds);
    
    // Load all unique paths
    final allIds = {...strokeIds, ...fillIds, ...animationIds};
    for (final id in allIds) {
      final loadedData = await _loadSinglePath(id);
      if (loadedData != null && loadedData.length == 1 && loadedData.containsKey(id)) {
        // It was a single path, already stored in _loadedPaths by _loadSinglePath
      } else if (loadedData != null && loadedData.length > 1) {
        // It was a multi-path, stored in _loadedMultiPathData by _loadSinglePath
        // We don't need to do anything here, it's already cached.
      }
    }
    
    // Multi-path expansion: check if any loaded IDs are JSON multi-paths
    // and expand them into individual path references (e.g., man_meditate_path_1)
    final finalStrokeIds = <String>[];
    for (final id in strokeIds) {
      if (_loadedMultiPaths.containsKey(id)) {
        final multiPaths = _loadedMultiPaths[id]!;
        for (final subId in multiPaths.keys) {
          final compositeId = '${id}_$subId';
          _loadedPaths[compositeId] = multiPaths[subId]!;
          finalStrokeIds.add(compositeId);
        }
      } else {
        finalStrokeIds.add(id);
      }
    }
    
    final finalFillIds = <String>[];
    for (final id in fillIds) {
      if (_loadedMultiPaths.containsKey(id)) {
        final multiPaths = _loadedMultiPaths[id]!;
        for (final subId in multiPaths.keys) {
          final compositeId = '${id}_$subId';
          _loadedPaths[compositeId] = multiPaths[subId]!;
          finalFillIds.add(compositeId);
        }
      } else {
        finalFillIds.add(id);
      }
    }
    
    final finalAnimationIds = <String>[];
    for (final id in animationIds) {
      if (_loadedMultiPaths.containsKey(id)) {
        final multiPaths = _loadedMultiPaths[id]!;
        for (final subId in multiPaths.keys) {
          final compositeId = '${id}_$subId';
          _loadedPaths[compositeId] = multiPaths[subId]!;
          finalAnimationIds.add(compositeId);
        }
      } else {
        finalAnimationIds.add(id);
      }
    }
    
    // Update current segment's path configurations
    setState(() {
      // Clear all current paths first to ensure a clean state for the new segment
      _currentStrokePaths = finalStrokeIds;
      _currentFillPaths = finalFillIds;
      _currentAnimationPaths = finalAnimationIds;
      _currentFillBitmapIds = graphic.endFillBitmapIds;
      _allAnimationsComplete = finalAnimationIds.isEmpty; // If no animations, consider complete immediately for bitmaps
      
      // Clear completed paths on segment change
      _completedPaths.clear();
      
      // Set up for first animation path
      _currentAnimationIndex = 0;
      if (finalAnimationIds.isNotEmpty && _loadedPaths.containsKey(finalAnimationIds.first)) {
        _currentPathData = _loadedPaths[finalAnimationIds.first];
      } else {
        _currentPathData = null;
      }
    });
  }

  void _sessionChanged() {
    if (mounted) setState(() {});
  }

  /// Starts the current step (the session keeps its time and voice).
  void _play() => _session?.play();

  /// A step begins: what it shows is reset and made ready.
  @override
  Future<void> enterStep(MeditationSegment segment) async {
    _glassesStep(segment);
    // Mask: the outside page lifts and turns over (still under reduced motion)
    if (segment.look.flip == 'lift' && _flip.value < 1) {
      if (MediaQuery.disableAnimationsOf(context)) {
        _flip.value = 1;
      } else {
        _flip.forward();
      }
    }
    if (segment.look.bubble == 'away') {
      _balloonReleased = true; // let go now, if it wasn't
    } else if (segment.segmentType == SegmentType.locating ||
        (segment.look.bubble == 'hold' &&
            _meditation!.cursorPosition == _meditation!.segments.indexWhere((s) => s.look.bubble != null))) {
      _balloonReleased = false; // the first bubble step (or before it): held again
    }
    if (_sootheHolding && segment.look.choose != 'colour') {
      // the step ended while the light was held: that colour is the choice
      _sootheColour = _guideColour;
      _sootheHolding = false;
      _sootheHold.stop();
    }
    if (segment.look.choose == 'colour') {
      _sootheHold.stop();
      _sootheHolding = false;
      _sootheColour = null;
    }
    // (Re)entering the choosing step: start the choice afresh
    if (segment.segmentType == SegmentType.locating) {
      _feelings.remove(_meditation!.cursorPosition); // placed afresh
      _mandalaFeelings.remove(_meditation!.cursorPosition);
      _holdCtrl.stop();
      _holdSrc = null;
      _userLocationSrc = null;
      _userRadiusSrc = null;
      _userLocation = null;
      _locCircleFading = false;
      _locColour = null;
      _glassSphere = null;
      _glassSphereRadius = null;
      _glassSphereFrame = null;
      _glassSphereColour = null;
    }
    
    // For recording segments: reset state, load paths (no time, no voice)
    if (segment.segmentType == SegmentType.recording) {
      setState(() {
        _completedPaths.clear();
        _allAnimationsComplete = (segment.graphic.animationPathIds.isEmpty);
      });
      if (!_isHandScanMeditation) {
        await _loadPathForSegment(segment);
      }
      return;
    }

    setState(() {
      _completedPaths.clear();
      _allAnimationsComplete = (segment.graphic.animationPathIds.isEmpty);
    });
    
    // Load path data for this segment based on its graphic configuration
    if (!_isHandScanMeditation) {
      await _loadPathForSegment(segment);
    }
    
    // Start path animation if this segment has animation paths
    if (segment.graphic.animationPathIds.isNotEmpty) {
      // Respect animationSpeed: calculate duration based on path length
      // If speed is 100 and points is 1000, duration = 10s
      final firstPathId = _currentAnimationPaths.first;
      final firstPathPoints = _timingUnits(firstPathId);
      final calculatedSeconds = _pathSeconds(segment, firstPathId);
      
      _pathAnimationController.duration = Duration(milliseconds: (calculatedSeconds * 1000).toInt());
      
      debugPrint('Starting animation for segment ${segment.id}: Speed ${segment.graphic.animationSpeed}, Points $firstPathPoints, Duration ${calculatedSeconds}s');
      
      // Implement sequenceTiming support
      _sequenceTimer?.cancel();
      if (segment.graphic.sequenceTiming > 0) {
        debugPrint('⏳ sequenceTiming delay: ${segment.graphic.sequenceTiming}ms');
        _sequenceTimer = Timer(Duration(milliseconds: segment.graphic.sequenceTiming), () {
          if (mounted && _playerState == PlayerState.playing) {
            _pathAnimationController.forward(from: 0.0);
          }
        });
      } else {
        _pathAnimationController.forward(from: 0.0);
      }
      
      // Remove any existing listener before adding to prevent duplicates
      _pathAnimationController.removeStatusListener(_onPathAnimationComplete);
      _pathAnimationController.addStatusListener(_onPathAnimationComplete);
      debugPrint('✅ Animation listener ATTACHED.');
    } else {
      // No animation paths - show bitmaps immediately if this segment has any
      if (segment.graphic.endFillBitmapIds.isNotEmpty) {
        setState(() {
          _allAnimationsComplete = true;
        });
      }
    }
    
    // Start fade animation for fading segments
    if (segment.segmentType == SegmentType.fading) {
      // Body Scan ("Breathe out the feeling in this area"): the drawing fades
      // in 4.5 s, leaving a pause before the next area. Transformation (a
      // chosen location) keeps its slow fade across the whole step.
      final fadeMs = _userLocationSrc == null
          // (Inner Lands: the drawing goes gradually into the body area)
          ? math.min(segment.duration * 1000, Flavor.isInnerLands ? 9000 : 4500) // (letting go takes its time)
          : segment.duration * 1000;
      _fadeAnimationController.duration = Duration(milliseconds: fadeMs);
      _fadeAnimationController.reverse(from: 1.0);
    } else if (_userLocationSrc != null && _fadesOutDrawing(segment)) {
      // before a new drawing: the previous one fades out quickly
      _fadeAnimationController.duration = const Duration(milliseconds: 1500);
      _fadeAnimationController.reverse(from: 1.0);
    }
    
  }

  void _onPathAnimationComplete(AnimationStatus status) {
    if (status == AnimationStatus.completed) {
      debugPrint('Animation completed! Index: $_currentAnimationIndex/${_currentAnimationPaths.length - 1}');
      
      // Animation path completed, check if there are more paths to animate
      if (_currentAnimationIndex + 1 < _currentAnimationPaths.length) {
        // Move to next animation path
        _currentAnimationIndex++;
        final nextPathId = _currentAnimationPaths[_currentAnimationIndex];
        
        debugPrint('Advancing to next path: $nextPathId');
        
        setState(() {
          // Persist current completed path
          if (_currentPathData != null) {
            _completedPaths.add(List.from(_currentPathData!));
          }
          // Load next path
          _currentPathData = _loadedPaths[nextPathId];
        });
        
        // Start animating the next path
        final nextPathPoints = _timingUnits(nextPathId);
        final segment = _meditation!.currentSegment;
        final nextCalculatedSeconds = _pathSeconds(segment, nextPathId);
        
        _pathAnimationController.duration = Duration(milliseconds: (nextCalculatedSeconds * 1000).toInt());
        debugPrint('Next path duration: ${nextCalculatedSeconds}s (Points: $nextPathPoints)');
        
        _pathAnimationController.forward(from: 0.0);
      } else {
        // No more paths to animate - all animations complete
        // IMPORTANT: Remove listener to prevent looping
        _pathAnimationController.removeStatusListener(_onPathAnimationComplete);
        debugPrint('\n🎉 ALL ANIMATIONS COMPLETE!');
        debugPrint('  Setting _allAnimationsComplete = true');
        debugPrint('  _currentFillBitmapIds = $_currentFillBitmapIds');
        debugPrint('  Gender prefix = $_genderPrefix');
        setState(() {
          _allAnimationsComplete = true;
        });
        debugPrint('  State updated. Bitmaps should now render.');
      }
      // If no more paths, the segment completion will be handled by audio or timer
    }
  }

  /// The current step can't end by itself: its place isn't chosen yet.
  @override
  bool waitsHere(MeditationSegment segment) =>
      segment.segmentType == SegmentType.locating && _userLocation == null;

  @override
  void leaveStep(StepExit how) {
    // going back from the turned page: it turns back down
    if (how == StepExit.previous && _stepLook.flip != null) {
      final back = (_meditation?.cursorPosition ?? 0) - 1;
      final prev = back >= 0 ? _meditation!.segments[back].look.flip : null;
      if (prev == null) {
        if (MediaQuery.disableAnimationsOf(context)) {
          _flip.value = 0;
        } else {
          _flip.reverse();
        }
      }
    }
    switch (how) {
      case StepExit.completed:
        // Remove the animation listener to avoid duplicate calls
        _pathAnimationController.removeStatusListener(_onPathAnimationComplete);
        // Persist the current animation paths to the completed list
        if (_currentPathData != null && _currentPathData!.isNotEmpty) {
          // Avoid duplicates if already added in _onPathAnimationComplete
          if (_completedPaths.isEmpty || _completedPaths.last != _currentPathData) {
            _completedPaths.add(List.from(_currentPathData!));
          }
        }
        _pathAnimationController.reset();
        _currentPathData = null;
        _currentAnimationIndex = 0;
      case StepExit.next:
        _pathAnimationController.reset();
        _currentPathData = null;
      case StepExit.previous:
        _pathAnimationController.reset();
        _currentPathData = null;
        _completedPaths.clear();
    }
  }

  @override
  void paused() => _pathAnimationController.stop();

  @override
  void resumed(MeditationSegment segment) {
    if (segment.segmentType == SegmentType.focusing) {
      // Re-attach listener for sequential animations
      _pathAnimationController.addStatusListener(_onPathAnimationComplete);
      _pathAnimationController.forward();
    }
  }

  @override
  void finished() => _showCompletionDialog();

  void _pause() => _session?.pause();
  void _resume() => _session?.resume();

  void _launchPaintScreen() async {
    final segment = _meditation!.currentSegment;
    _currentDrawingIndex = segment.drawingIndex;

    // a line picture to start from (the mandala to colour, the mask), the
    // first time only
    Uint8List? template;
    final t = segment.paintTemplate;
    if (t != null && _drawingCanvas[segment.drawingIndex] == null) {
      try {
        template = (await rootBundle.load('assets/innerlands/templates/$t.png')).buffer.asUint8List();
      } catch (_) {}
      if (!mounted) return;
    }
    // (Mask: the outside faintly through the page underneath, mirrored as
    // through paper)
    // (Ridge Line: the hills the breath drew)
    if (segment.paintScene == 'ridge' && _drawingCanvas[segment.drawingIndex] == null) {
      final land = await rangesPicture(_signals.ranges, paper: Look.paper, water: Look.water);
      final png = await land?.toByteData(format: ui.ImageByteFormat.png);
      land?.dispose();
      template = png?.buffer.asUint8List();
      if (!mounted) return;
    }
    final through = segment.paintShowThrough == null ? null : _faintCache[segment.paintShowThrough];
    if (through != null && template == null && _drawingCanvas[segment.drawingIndex] == null) template = through;

    // reopens this step's drawing, if there is one, to carry on editing it
    final result = await Navigator.of(context).push<PaintResult>(
      MaterialPageRoute(
        builder: (context) => PaintScreen(
          meditationId: widget.meditationInfo.id,
          meditationTitle: widget.meditationInfo.title,
          sessionTime: _sessionTime,
          drawingIndex: _currentDrawingIndex,
          drawingName: segment.drawingName,
          // (a step may carry on from an earlier drawing: Scribble)
          initialCanvas: _drawingCanvas[_currentDrawingIndex] ??
              (segment.paintStartFrom == null ? null : _drawingCanvas[segment.paintStartFrom]),
          startEyesClosed: segment.paintEyesClosed && _drawingCanvas[_currentDrawingIndex] == null,
          startFromImage: template,
          initialVoiceNotes: _drawingNotes[_currentDrawingIndex] ?? const [],
        ),
      ),
    );

    if (result != null && result.saved && mounted) {
      final index = _currentDrawingIndex;
      if (result.canvas != null) _drawingCanvas[index] = result.canvas!;
      _drawingNotes[index] = result.voiceNotes;
      // Store the drawing image for fading display
      if (result.display != null) {
        // already prepared by the paint screen (no sheet colour, cropped);
        // stored synchronously so the drawing replaces the body outline at once
        _savedDrawings[_currentDrawingIndex] = result.display!;
        // (Mask: made ready now, in the background, to show through the
        // page underneath later; never waited for)
        final made = _currentDrawingIndex;
        if (_meditation?.segments.any((s) => s.paintShowThrough == made) ?? false) {
          _faint(result.display!).then((f) {
            if (f != null) _faintCache[made] = f;
          });
        }
        if (Flavor.isInnerLands) {
          final k = _currentDrawingIndex;
          ui.decodeImageFromList(result.display!, (img) {
            if (!mounted) return img.dispose();
            setState(() {
              _drawingImages.remove(k)?.dispose();
              _drawingImages[k] = img;
            });
          });
        }
        _drawingStep[_currentDrawingIndex] = _meditation!.cursorPosition;
        if (segment.drawingName.isNotEmpty) {
          _drawingNames[_currentDrawingIndex] = segment.drawingName;
        }
      }
      
      // Drawing saved, continue to next segment
      _session!.drawingDone();
    }
  }

  /// The end (the session has rung the bell).
  void _showCompletionDialog() {
    // Show different message for relaxation meditations (no drawing)
    final hasDrawing = _savedDrawings.isNotEmpty;
    final message = hasDrawing
        ? 'Well done! Your artwork has been saved to your gallery.'
        : 'Well done! Take this feeling of calm with you.';
    
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: AppTheme.getSurfaceColor(_visualTheme),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text('Meditation Complete', style: TextStyle(color: AppTheme.getPrimaryColor(_visualTheme))),
        content: Text(message, style: TextStyle(color: _visualTheme == AppVisualTheme.blueNeon ? Colors.white70 : AppTheme.inkText)),
        actions: [
          TextButton(
            onPressed: () async {
              final navigator = Navigator.of(context);
              navigator.pop();
              // leave the meditation: straight back to the main menu (user: AI
              // enhance only when its button is chosen, never offered here)
              navigator.popUntil((route) => route.isFirst);
            },
            child: const Text('Finish'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final page = _page(context);
    // Inner Lands: the meditations get the full scene, nebula and horizon
    return Look.glass ? SpaceBackdrop(landscape: true, child: page) : page;
  }

  Widget _page(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.transparent, // Let Container handle background
      body: Container(
        decoration: BoxDecoration(
          gradient: AppTheme.getBackgroundGradient(_visualTheme),
          image: AppTheme.paperTextureFor(context),
        ),
        child: SafeArea(
          child: Stack(
            children: [
              // Main content
              _playerState == PlayerState.loading
                  ? const Center(child: CircularProgressIndicator())
                  : _buildPlayer(),
              // Close button top right
              Positioned(
                top: 8,
                right: 8,
                child: Material(
                  color: AppTheme.isNeon ? AppTheme.surface : Colors.white,
                  shape: const CircleBorder(),
                  elevation: 3,
                  shadowColor: Colors.black.withValues(alpha: 0.35),
                  child: IconButton(
                    icon: Icon(Icons.close, color: AppTheme.inkText),
                    onPressed: () => _showExitConfirmation(),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPlayer() {
    final segment = _meditation!.currentSegment;
    final landscape = MediaQuery.orientationOf(context) == Orientation.landscape;

    if (landscape) {
      // side by side: the figure on the left, words and controls on the right
      return Row(
        children: [
          Expanded(
            flex: 11,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(8, 8, 0, 8),
              child: _measuredArea(segment),
            ),
          ),
          Expanded(
            flex: 9,
            child: Builder(builder: (context) {
              // the words fill the space above; timer, progress, step count
              // and controls stay fixed at the bottom however long the text
              final info = _playerInfo(segment, landscape: true);
              return Padding(
                padding: const EdgeInsets.fromLTRB(0, 56, 8, 12), // room for the close button
                child: Column(
                  children: [
                    Expanded(
                      child: info.first, // fills the space; long steps shrink to fit
                    ),
                    ...info.skip(1),
                  ],
                ),
              );
            }),
          ),
        ],
      );
    }

    return Column(
      children: [
        // Flexible animation area - expands to fill available space
        const SizedBox(height: 5),
        Expanded(
          flex: 3,
          child: _measuredArea(segment),
        ),
        const SizedBox(height: 16),
        ..._playerInfo(segment, landscape: false),
        const SizedBox(height: 24),
      ],
    );
  }

  /// The figure area, remembering its size for the step builders.
  Widget _measuredArea(MeditationSegment segment) => _withGlasses
      ? Stack(children: [Positioned.fill(child: _figureArea(segment)), Positioned.fill(child: _glassesOverlay(segment))])
      : _figureArea(segment);

  Widget _figureArea(MeditationSegment segment) => LayoutBuilder(builder: (context, box) {
        _areaSize = Size(box.maxWidth, box.maxHeight);
        final area = Center(child: _buildAnimationArea(segment));
        // the gesture, shown (not said: review G2), on the glass figure's
        // choosing steps
        final hint = Flavor.isInnerLands && segment.segmentType == SegmentType.locating && _glassChoosing && _glassSphere == null;
        final stones = _stepLook.stones;
        final tree = _stepLook.tree;
        final trace = _stepLook.trace;
        final weather = _stepLook.weather;
        final drive = _stepLook.drive;
        final presence = _stepLook.presence;
        final flipping = (_stepLook.flip != null || _flip.isAnimating) && _savedDrawings[1] != null;
        if (!_hasBreathGuide && !hint && stones == null && tree == null && trace == null && weather == null && drive == null && presence == null && !flipping) {
          return area;
        }
        return Stack(children: [
          Positioned.fill(child: area),
          if (flipping)
            Positioned.fill(child: IgnorePointer(child: PageFlip(key: const ValueKey('page-flip'), png: _savedDrawings[1]!, turn: _flip))),
          if (presence != null)
            Positioned.fill(
              child: PresenceLayer(
                key: const ValueKey('presence'),
                here: _helperHere || presence == 'show',
                invite: presence == 'invite' && !_helperHere,
                onHere: () => setState(() => _helperHere = true),
              ),
            ),
          if (drive != null)
            Positioned(
              left: 16,
              right: 16,
              bottom: 10,
              child: Center(
                child: FittedBox(fit: BoxFit.scaleDown, child: Listener(
                  key: const ValueKey('drive'),
                  onPointerDown: (_) => _startDriving(),
                  onPointerUp: (_) => _stopDriving(),
                  onPointerCancel: (_) => _stopDriving(),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
                    decoration: BoxDecoration(color: Colors.black.withValues(alpha: _driving ? 0.45 : 0.28), borderRadius: BorderRadius.circular(22)),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      const Icon(Icons.touch_app_outlined, color: Colors.white70, size: 20),
                      const SizedBox(width: 6),
                      Text('Hold: $drive', style: const TextStyle(color: Colors.white, fontSize: 15)),
                    ]),
                  ),
                )),
              ),
            ),
          if (weather != null)
            Positioned.fill(
              child: WeatherLayer(
                key: const ValueKey('weather'),
                mode: weather,
                weather: _weather,
                kinder: _kinder,
                onWeather: (w) => setState(() => _weather = w),
                onKinder: (k) => setState(() => _kinder = k),
              ),
            ),
          if (trace != null)
            Positioned.fill(
              child: TraceLayer(key: const ValueKey('trace'), points: _trace, drawing: trace == 'draw', onChanged: () => setState(() {})),
            ),
          if (tree != null)
            Positioned.fill(
              child: TreeLayer(
                key: const ValueKey('tree'),
                mode: tree,
                figure: _figureBox(Size(box.maxWidth, box.maxHeight)),
                leaves: _leaves,
                fruit: _fruit,
                onChanged: () => setState(() {}),
              ),
            ),
          if (stones != null)
            Positioned.fill(
              child: StonesLayer(
                key: const ValueKey('stones'),
                stones: _stones,
                mode: stones,
                ground: _stoneGround(Size(box.maxWidth, box.maxHeight)),
                onChanged: () => setState(() {}),
              ),
            ),
          if (_hasBreathGuide) Positioned.fill(child: _breathGuide(segment)),
          if (hint)
            Positioned(
              left: 16,
              right: 16,
              bottom: 8,
              // (a feeling keeps its colour: no sliding to tell of)
              child: IgnorePointer(
                  child: Center(child: FittedBox(fit: BoxFit.scaleDown, child: _LocateHint(colour: !_placingFeeling)))),
            ),
        ]);
      });

  TextStyle get _wordsStyle => Theme.of(context).textTheme.titleMedium!.copyWith(
        color: _visualTheme == AppVisualTheme.blueNeon ? Colors.white : AppTheme.inkText,
        height: 1.3,
      );

  /// A step's words at the normal size, or smaller (down to 70%) when that
  /// is what it takes to fit the space: never cut off, never scrolled.
  Widget _fittedWords(String text) => LayoutBuilder(builder: (context, box) {
        final base = _wordsStyle;
        final scaler = MediaQuery.textScalerOf(context);
        double heightAt(double size) => (TextPainter(
              text: TextSpan(text: text, style: base.copyWith(fontSize: size)),
              textAlign: TextAlign.center,
              textDirection: TextDirection.ltr,
              textScaler: scaler,
            )..layout(maxWidth: box.maxWidth))
            .height;
        var size = base.fontSize!;
        final smallest = size * 0.7;
        if (box.maxHeight.isFinite) {
          while (size > smallest && heightAt(size) > box.maxHeight) {
            size -= 0.5;
          }
        }
        return Center(
          child: Text(
            text,
            style: base.copyWith(fontSize: size),
            textAlign: TextAlign.center,
            overflow: TextOverflow.ellipsis, // only below 70%
            maxLines: box.maxHeight.isFinite
                ? math.max(1, (box.maxHeight / scaler.scale(size * 1.3)).floor())
                : null,
          ),
        );
      });

  /// The words, time, progress and controls under (or beside) the figure.
  List<Widget> _playerInfo(MeditationSegment segment, {required bool landscape}) {
    return [
        // The words. Portrait: a fixed-height box (four lines at the
        // reader's text size, at least 100), so the figure never moves.
        // Landscape: the space above the controls. Long steps shrink to fit.
        SizedBox(
          height: landscape ? null : math.max(100.0, MediaQuery.textScalerOf(context).scale(_wordsStyle.fontSize!) * 1.3 * 4),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: _fittedWords(_wordsFor(segment)),
          ),
        ),

        const SizedBox(height: 12),

        // Time remaining (redrawn from the step clock)
        AnimatedBuilder(
          animation: _clockTicker,
          builder: (context, _) {
            final elapsed = _segmentElapsed.clamp(0.0, segment.duration.toDouble());
            final remaining = (_meditation!.timeRemaining - elapsed).ceil();
            // a step the person paces, done: it waits for them (review #24),
            // in the time's own place (the figure never moves)
            if (_session?.waitingForTap ?? false) {
              return GestureDetector(
                key: const ValueKey('continue'),
                behavior: HitTestBehavior.opaque,
                onTap: () => _session?.carryOn(),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 24),
                  child: Text(
                    'Continue when you are ready  ›',
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: AppTheme.getPrimaryColor(_visualTheme),
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              );
            }
            return Text(
              _formatTime(remaining < 0 ? 0 : remaining),
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: _visualTheme == AppVisualTheme.blueNeon ? Colors.white60 : AppTheme.inkText,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            );
          },
        ),

        const SizedBox(height: 12),

        // Progress indicator
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: AnimatedBuilder(
            animation: _clockTicker,
            builder: (context, _) => StepProgressBar(
              stepDurations: _meditation!.segments.map((seg) => seg.duration).toList(),
              currentStep: _meditation!.cursorPosition,
              stepFraction: segment.duration > 0 ? _segmentElapsed / segment.duration : 0,
              color: AppTheme.getPrimaryColor(_visualTheme),
              trackColor: AppTheme.isNeon
                  ? Colors.white.withValues(alpha: 0.12)
                  : Colors.black.withValues(alpha: 0.08),
            ),
          ),
        ),

        const SizedBox(height: 8),

        // Segment counter
        Text(
          'Step ${_meditation!.cursorPosition + 1} of ${_meditation!.totalSegments}',
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
            color: _visualTheme == AppVisualTheme.blueNeon ? Colors.white54 : AppTheme.inkTextSoft,
          ),
        ),

        const SizedBox(height: 16),

        // Navigation and play/pause controls
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            // Skip back button
            _buildNavButton(
              icon: Icons.skip_previous,
              onTap: _skipPrevious,
              enabled: _meditation!.cursorPosition > 0,
            ),
            const SizedBox(width: 32),
            // Play/pause button (paintbrush on drawing steps)
            segment.segmentType == SegmentType.recording
                ? _buildRecordButton()
                : _buildPlayButton(),
            const SizedBox(width: 32),
            // Skip forward button
            _buildNavButton(
              icon: Icons.skip_next,
              onTap: _skipNext,
              enabled: _meditation!.cursorPosition < _meditation!.totalSegments - 1,
            ),
          ],
        ),

    ];
  }

  Widget _buildAnimationArea(MeditationSegment segment) {
    // For meditation 0 & 1 focusing segments: show hand scan animation
    if (_isHandScanMeditation && segment.segmentType == SegmentType.focusing) {
      return _buildHandScanAnimation();
    }
    
    // For RECORDING segments: show segment's bitmaps with paint button on right
    if (segment.segmentType == SegmentType.recording) {
      return _buildRecordingView(segment);
    }
    
    // For LOCATING segments: show pulsing body outline, allow tap to select location
    if (segment.segmentType == SegmentType.locating) {
      return _buildLocatingAnimation(segment);
    }
    
    // For INVESTIGATING segments: show static user location circle
    // (white circle before recording, with user drawing after)
    if (segment.segmentType == SegmentType.investigating) {
      return _buildInvestigatingAnimation(segment);
    }
    
    // For ASKING segments: show slowly pulsing user location circle
    // (white circle before recording, with user drawing after)
    if (segment.segmentType == SegmentType.asking) {
      return _buildAskingAnimation(segment);
    }
    
    // For OPENING segments: show fading user location circle in a slow calming loop
    if (segment.segmentType == SegmentType.opening) {
      // (with the glasses there may be no chosen place: the scene goes on)
      if (_withGlasses) return _buildPathAnimation();
      return _buildOpeningAnimation(segment);
    }
    
    // For REVIEWING segments: show saved drawings as horizontal carousel
    if (segment.segmentType == SegmentType.reviewing) {
      // Inner Lands' Transformation: the figure with Before and After beside it
      if (_glassChoosing) return _buildPathAnimation();
      // Envision: the drawings in their spheres (tap one to look closely)
      if (_stage == StageKind.horizon) return _buildPathAnimation();
      return _buildReviewingCarousel();
    }
    
    // For FADING segments: display the saved drawing with a fade-out animation
    if (segment.segmentType == SegmentType.fading && (_userLocationSrc != null || _glassBodyScan)) {
      return _buildPathAnimation(); // the drawing fades out on the body
    }
    if (segment.segmentType == SegmentType.fading) {
      final drawingData = _savedDrawings[segment.drawingIndex];
      if (drawingData != null) {
        return FadeTransition(
          opacity: _fadeAnimationController,
          child: Image.memory(
            drawingData,
            fit: BoxFit.contain,
          ),
        );
      }
    }
    
    // For BREATHING segments: show pulsing circle animation
    if (segment.segmentType == SegmentType.breathing) {
      return _buildBreathingAnimation(segment);
    }
    
    // For APPEARING segments: fade in the path animations
    if (segment.segmentType == SegmentType.appearing) {
      return _buildAppearingAnimation(segment);
    }
    
    // For any segment with graphic configurations (stroke, fill, or animation paths):
    // show the path animation - this includes reading, appearing, focusing, etc.
    final hasGraphicConfig = segment.graphic.startStrokeBitmapIds.isNotEmpty ||
        segment.graphic.startFillBitmapIds.isNotEmpty ||
        segment.graphic.animationPathIds.isNotEmpty;
    
    if (hasGraphicConfig && !_isHandScanMeditation) {
      return _buildPathAnimation();
    }
    
    // For other segments with no graphic config: just show empty space
    return const SizedBox(height: 120);
  }

  Widget _buildPlayButton() {
    final isPlaying = _playerState == PlayerState.playing;

    return _Pressable(
      onTap: isPlaying ? _pause : (
        (_playerState == PlayerState.paused && _hasStarted) ? _resume : _play
      ),
      child: Container(
        width: 80,
        height: 80,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          boxShadow: [
            BoxShadow(
              color: AppTheme.getPrimaryColor(_visualTheme).withValues(alpha: 0.3),
              blurRadius: 15,
              spreadRadius: 2,
            ),
          ],
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: AppTheme.isNeon
                ? const [Color(0xFF5CE8F7), Color(0xFF9D7BFF)]
                : [
                    AppTheme.getPrimaryColor(_visualTheme),
                    AppTheme.getPrimaryColor(_visualTheme).withValues(alpha: 0.8),
                  ],
          ),
        ),
        child: Icon(
          isPlaying ? Icons.pause : Icons.play_arrow,
          size: 40,
          color: _visualTheme == AppVisualTheme.blueNeon ? Colors.white : Colors.white,
        ),
      ),
    );
  }

  /// Builds a navigation button (skip forward/back)
  Widget _buildNavButton({
    required IconData icon,
    required VoidCallback onTap,
    required bool enabled,
  }) {
    return _Pressable(
      onTap: enabled ? onTap : null,
      child: Container(
        width: 48,
        height: 48,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: enabled 
              ? (_visualTheme == AppVisualTheme.blueNeon ? Colors.white12 : Colors.black.withValues(alpha: 0.05))
              : (_visualTheme == AppVisualTheme.blueNeon ? Colors.white.withValues(alpha: 0.05) : Colors.black.withValues(alpha: 0.02)),
        ),
        child: Icon(
          icon,
          size: 28,
          color: enabled 
              ? (_visualTheme == AppVisualTheme.blueNeon ? Colors.white70 : AppTheme.inkTextSoft)
              : (_visualTheme == AppVisualTheme.blueNeon ? Colors.white30 : Colors.black26),
        ),
      ),
    );
  }

  /// Skip to previous segment
  void _skipPrevious() => _session?.previous();

  /// Skip to next segment
  void _skipNext() => _session?.next();

  /// Builds a record button for RECORDING segments (matching original Android RecordButton)
  Widget _buildRecordButton() {
    final primary = AppTheme.accent; // the call to action: crimson / neon pink
    return _Pressable(
      onTap: _launchPaintScreen,
      child: Container(
        width: 80,
        height: 80,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          boxShadow: [
            BoxShadow(color: primary.withValues(alpha: 0.45), blurRadius: 18, spreadRadius: 3),
          ],
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: AppTheme.isNeon
                ? const [Color(0xFFFF6FB5), Color(0xFFD62C8A)]
                : const [Color(0xFFC8364E), Color(0xFF9E1C32)],
          ),
        ),
        child: const Icon(Icons.brush, size: 36, color: Colors.white),
      ),
    );
  }

  /// Builds the recording view showing segment's bitmaps with paint button on right
  Widget _buildRecordingView(MeditationSegment segment) {
    // Calculate canvas size
    final canvasWidth = _canvasW;
    final canvasHeight = _canvasH;
    
    return Align(
      alignment: Alignment.topCenter,
      child: SizedBox(
        width: canvasWidth,
        height: canvasHeight,
        child: Stack(
          children: [
            Positioned.fill(
              child: _bodyCanvas((viewport) => _figureLayers(viewport, withTrace: false)),
            ),
          ],
        ),
      ),
    );
  }

  /// Builds the hand scan animation widget for meditation 0 & 1 focusing segments
  Widget _buildHandScanAnimation() {
    // Get current segment duration for the animation
    final currentSegment = _meditation?.currentSegment;
    final durationSeconds = currentSegment?.duration ?? 8;
    final duration = Duration(seconds: durationSeconds);
    
    return SizedBox(
      width: 260,
      height: 280,
      child: HandScanAnimation(
        duration: duration,
        traceColor: AppTheme.getPrimaryColor(_visualTheme),
        strokeWidth: 3.0,
      ),
    );
  }

  /// Builds locating animation for LOCATING segments
  /// Shows pulsing body outline, allows user to tap to select a location
  Widget _buildLocatingAnimation(MeditationSegment segment) {
    final canvasWidth = _canvasW;
    final canvasHeight = _canvasH;

    return Align(
      alignment: Alignment.topCenter,
      child: SizedBox(
        width: canvasWidth,
        height: canvasHeight,
        child: LayoutBuilder(builder: (context, c) {
          final size = Size(c.maxWidth, c.maxHeight);
          return Stack(
            children: [
              Positioned.fill(
                child: _bodyCanvas((viewport) => _figureLayers(viewport, withTrace: false)),
              ),
              // press and hold: the circle grows; release to choose (Inner
              // Lands: the glass figure takes the touches itself)
              if (_userLocationSrc == null && !_glassFigureShown && !_mandala && _look.figure != 'horizon')
                Positioned.fill(
                  child: Listener(
                    behavior: HitTestBehavior.opaque,
                    onPointerDown: (e) => _startHold(e.localPosition, size),
                    onPointerUp: (_) => _endHold(),
                    onPointerCancel: (_) => _endHold(),
                  ),
                ),
            ],
          );
        }),
      ),
    );
  }
  
  /// Helper to build the common base layout for segments with user location
  Widget _buildUserLocationSegmentBase({
    required MeditationSegment segment,
    required Widget circleWidget,
  }) {
    // If no user location was selected, show nothing
    if (_userLocation == null) {
      return const SizedBox(height: 120);
    }
    
    // Calculate canvas dimensions
    
    final canvasWidth = _canvasW;
    final canvasHeight = _canvasH;
    
    return Align(
      alignment: Alignment.topCenter,
      child: SizedBox(
        width: canvasWidth,
        height: canvasHeight,
        child: Stack(
          children: [
            Positioned.fill(
              child: _bodyCanvas((viewport) => _figureLayers(viewport, withTrace: false)),
            ),
          ],
        ),
      ),
    );
  }
  
  /// Builds the circle content - white if no drawing, drawing if available
  Widget _buildUserLocationCircle({double circleRadius = 40.0}) {
    if (_userLocation == null) return const SizedBox.shrink();
    
    final hasDrawing = _savedDrawings.isNotEmpty;
    final drawingData = hasDrawing ? _savedDrawings.values.first : null;
    
    return Positioned(
      left: _userLocation!.dx - circleRadius,
      top: _userLocation!.dy - circleRadius,
      child: Container(
        width: circleRadius * 2,
        height: circleRadius * 2,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: _visualTheme == AppVisualTheme.blueNeon ? Colors.white : AppTheme.getSurfaceColor(_visualTheme),
          border: Border.all(
            color: AppTheme.getPrimaryColor(_visualTheme).withValues(alpha: 0.5),
            width: 2,
          ),
          boxShadow: [
            BoxShadow(
              color: (_visualTheme == AppVisualTheme.blueNeon ? Colors.white : AppTheme.getPrimaryColor(_visualTheme)).withValues(alpha: 0.4),
              blurRadius: 10,
              spreadRadius: 2,
            ),
          ],
        ),
        child: hasDrawing
            ? ClipOval(
                child: Image.memory(drawingData!, fit: BoxFit.cover),
              )
            : null,
      ),
    );
  }
  
  /// Builds INVESTIGATING animation - static user location circle
  Widget _buildInvestigatingAnimation(MeditationSegment segment) {
    return _buildUserLocationSegmentBase(
      segment: segment,
      circleWidget: const SizedBox.shrink(),
    );
  }
  
  /// Builds ASKING animation - slowly pulsing user location circle
  Widget _buildAskingAnimation(MeditationSegment segment) {
    return _buildUserLocationSegmentBase(
      segment: segment,
      circleWidget: const SizedBox.shrink(),
    );
  }
  
  /// Builds OPENING animation - fading user location circle in slow calming loop
  Widget _buildOpeningAnimation(MeditationSegment segment) {
    return _buildUserLocationSegmentBase(
      segment: segment,
      circleWidget: const SizedBox.shrink(),
    );
  }
  
  /// Slowly pulsing circle for ASKING segments
  Widget _buildSlowPulsingCircle({double circleRadius = 40.0}) {
    if (_userLocation == null) return const SizedBox.shrink();
    
    return Positioned(
      left: _userLocation!.dx - circleRadius,
      top: _userLocation!.dy - circleRadius,
      child: _SlowPulsingCircle(
        circleRadius: circleRadius,
        drawingData: _savedDrawings.isNotEmpty ? _savedDrawings.values.first : null,
      ),
    );
  }
  
  /// Fading circle for OPENING segments
  Widget _buildFadingCircle({double circleRadius = 40.0}) {
    if (_userLocation == null) return const SizedBox.shrink();
    
    return Positioned(
      left: _userLocation!.dx - circleRadius,
      top: _userLocation!.dy - circleRadius,
      child: _FadingCircle(
        circleRadius: circleRadius,
        drawingData: _savedDrawings.isNotEmpty ? _savedDrawings.values.first : null,
      ),
    );
  }
  
  /// Builds the reviewing carousel for REVIEWING segments
  /// Shows saved drawings as a horizontally scrollable carousel
  Widget _buildReviewingCarousel() {
    if (_savedDrawings.isEmpty) {
      return Center(
        child: Text(
          'No drawings to review',
          textAlign: TextAlign.center,
          style: TextStyle(
            color: AppTheme.inkTextMuted, // readable on paper and on neon
            fontSize: 18,
          ),
        ),
      );
    }
    
    // Sort drawings by index
    final sortedEntries = _savedDrawings.entries.toList()
      ..sort((a, b) => a.key.compareTo(b.key));
    
    return PageView.builder(
      scrollDirection: Axis.horizontal,
      itemCount: sortedEntries.length,
      itemBuilder: (context, index) {
        final entry = sortedEntries[index];
        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Column(
            children: [
              Text(
                _drawingNames[entry.key] ?? 'Drawing ${index + 1}',
                style: TextStyle(
                  color: _visualTheme == AppVisualTheme.blueNeon ? Colors.white70 : AppTheme.inkTextSoft,
                  fontSize: 20,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 12),
              // the drawing itself, directly on the page: no card, no shadow
              Expanded(
                child: Image.memory(
                  entry.value,
                  fit: BoxFit.contain,
                ),
              ),
              const SizedBox(height: 16),
              // Scroll indicator
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: List.generate(
                  sortedEntries.length,
                  (i) => Container(
                    width: i == index ? 12 : 8,
                    height: 8,
                    margin: const EdgeInsets.symmetric(horizontal: 4),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(4),
                      color: i == index 
                          ? (_visualTheme == AppVisualTheme.blueNeon ? Colors.white : AppTheme.inkText)
                          : (_visualTheme == AppVisualTheme.blueNeon ? Colors.white.withValues(alpha: 0.4) : Colors.black26),
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
  
  /// Builds breathing animation - pulsing circle for breathing exercises
  Widget _buildBreathingAnimation(MeditationSegment segment) {
    // Colour Breathing: the guide over the area is the breathing orb
    if (_hasBreathGuide && segment.look.guide != null) return SizedBox(width: _canvasW, height: _canvasH);
    return Align(
      alignment: Alignment.topCenter,
      child: SizedBox(
        width: _canvasW,
        height: _canvasH,
        child: Center(
          child: _BreathingCircle(visualTheme: _visualTheme, look: _meditation?.look ?? const MeditationLook()),
        ),
      ),
    );
  }
  
  /// Builds appearing animation - fade in the path animations
  Widget _buildAppearingAnimation(MeditationSegment segment) {
    // Inner Lands: the glass body arrives from a star instead (once only)
    if (_glassFigureShown) return _buildPathAnimation();
    // Calculate canvas size
    final canvasWidth = _canvasW;
    final canvasHeight = _canvasH;
    
    // Use segment duration for fade-in (divide by 3 for faster fade)
    final fadeSeconds = (segment.duration > 0 ? segment.duration : 5) ~/ 3;
    final fadeDuration = Duration(seconds: fadeSeconds > 0 ? fadeSeconds : 2);
    
    return Align(
      alignment: Alignment.topCenter,
      child: SizedBox(
        width: canvasWidth,
        height: canvasHeight,
        child: TweenAnimationBuilder<double>(
          tween: Tween(begin: 0.0, end: 1.0),
          duration: fadeDuration,
          curve: Curves.easeIn,
          builder: (context, opacity, child) {
            return Opacity(
              opacity: opacity,
              child: Stack(
                children: [
                  Positioned.fill(
                    child: _bodyCanvas((viewport) => _figureLayers(viewport, withTrace: false)),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
  /// Builds path animation for body scan segments with CSV path data
  Widget _buildPathAnimation() {
    return AnimatedBuilder(
      animation: _pathAnimationController,
      builder: (context, child) {
        final canvasWidth = _canvasW;
        final canvasHeight = _canvasH;

        return Align(
          alignment: Alignment.topCenter,
          child: SizedBox(
            width: canvasWidth,
            height: canvasHeight,
            child: _bodyCanvas((viewport) => [
                  ..._figureLayers(viewport),

                ]),
          ),
        );
      },
    );
  }

  /// Builds the user location overlay for FOCUSING segments after LOCATING
  /// Shows circle if no drawing saved, shows drawing at location if drawing exists
  Widget _buildUserLocationOverlay(double canvasWidth, double canvasHeight) {
    if (_userLocation == null) return const SizedBox.shrink();
    
    // Check if any drawing has been saved (after RECORDING)
    final hasDrawing = _savedDrawings.isNotEmpty;
    
    // Circle radius for overlay (half size)
    const circleRadius = 20.0;
    
    if (hasDrawing) {
      // Show user drawing at the circle location (semi-transparent)
      final drawingData = _savedDrawings.values.first;
      return Positioned(
        left: _userLocation!.dx - circleRadius,
        top: _userLocation!.dy - circleRadius,
        child: Opacity(
          opacity: 0.7,
          child: ClipOval(
            child: SizedBox(
              width: circleRadius * 2,
              height: circleRadius * 2,
              child: Image.memory(
                drawingData,
                fit: BoxFit.cover,
              ),
            ),
          ),
        ),
      );
    } else {
      // Show circle at user location (semi-transparent)
      return Positioned(
        left: _userLocation!.dx - circleRadius,
        top: _userLocation!.dy - circleRadius,
        child: Container(
          width: circleRadius * 2,
          height: circleRadius * 2,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: Colors.white.withValues(alpha: 0.5),
            boxShadow: [
              BoxShadow(
                color: Colors.white.withValues(alpha: 0.3),
                blurRadius: 8,
                spreadRadius: 2,
              ),
            ],
          ),
        ),
      );
    }
  }


  String _formatTime(int seconds) {
    final minutes = seconds ~/ 60;
    final secs = seconds % 60;
    return '${minutes.toString().padLeft(2, '0')}:${secs.toString().padLeft(2, '0')}';
  }

  void _showExitConfirmation() {
    final isDark = _visualTheme == AppVisualTheme.blueNeon;
    final textColor = isDark ? Colors.white : AppTheme.inkText;
    
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: AppTheme.getSurfaceColor(_visualTheme),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text(
          'Exit Meditation?',
          style: TextStyle(color: AppTheme.getPrimaryColor(_visualTheme), fontWeight: FontWeight.bold),
        ),
        content: Text(
          'Your progress in this session will be lost.',
          style: TextStyle(color: textColor.withValues(alpha: 0.8)),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(
              'Continue',
              style: TextStyle(color: isDark ? Colors.white70 : AppTheme.inkTextSoft),
            ),
          ),
          TextButton(
            onPressed: () {
              Navigator.of(context).pop();
              // leave the meditation: straight back to the main menu
              Navigator.of(context).popUntil((route) => route.isFirst);
            },
            child: Text(
              'Exit',
              style: TextStyle(color: AppTheme.error, fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
    );
  }
}

/// Self-contained breathing circle with its own animation controller
class _BreathingCircle extends StatefulWidget {
  final AppVisualTheme visualTheme;
  /// The breath's length and its in/out shares (the meditation's look).
  final MeditationLook look;
  const _BreathingCircle({required this.visualTheme, this.look = const MeditationLook()});

  @override
  State<_BreathingCircle> createState() => _BreathingCircleState();
}

class _BreathingCircleState extends State<_BreathingCircle>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      // one breath (10 s: 5 in, 5 out, unless the meditation says otherwise)
      duration: Duration(milliseconds: (widget.look.breathSeconds * 1000).round()),
      vsync: this,
    )..repeat(); // Loop forever
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        // in (grow) for the look's in-share of the breath, then out (shrink)
        final progress = _controller.value;
        final breathScale = widget.look.breathScale(progress);
        
        if (Look.glass) {
          // a glass orb with mist swirling inside, swelling and shrinking
          // with the breath (sized, not scaled: the mist's shader draws in
          // its own pixels)
          return SizedBox(
            width: 100 * 1.4 * 2.6,
            height: 100 * 1.4 * 2.6,
            child: Center(child: BreathingSphere(size: 100 * breathScale)),
          );
        }
        if (Look.paper) {
          // a watercolour bloom spreading with the in-breath and drawing back
          // with the out-breath, a faint rim marking how far it reached
          final turn = widget.look.breathIn;
          final out = progress >= turn;
          return SizedBox(
            width: 100 * 1.4 * 2.2,
            height: 100 * 1.4 * 2.2,
            child: WatercolourBloom(
              radius: 100 * breathScale,
              // the rim where it reached: fading in at the top of the
              // breath, then away as it draws back
              mark: 140,
              markAlpha: out ? math.min((progress - turn) / 0.08, 1.0) * (1 - (progress - turn) / (1 - turn)) : 0,
            ),
          );
        }
        final c = AppTheme.getPrimaryColor(widget.visualTheme);
        final neon = widget.visualTheme == AppVisualTheme.blueNeon;
        return Transform.scale(
          scale: breathScale,
          child: Container(
            width: 100,
            height: 100,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              // Paper: solid ink with a slightly lighter edge, so it reads
              // clearly on the paper; Neon: a brighter fill that glows
              gradient: RadialGradient(colors: [
                c.withValues(alpha: neon ? 0.75 : 0.92),
                c.withValues(alpha: neon ? 0.5 : 0.78),
              ]),
              boxShadow: [
                BoxShadow(
                  color: c.withValues(alpha: neon ? 0.45 : 0.18),
                  blurRadius: neon ? 30 : 16,
                  spreadRadius: neon ? 10 : 2,
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// Slowly pulsing circle for ASKING segments
/// Shows white circle (or drawing if available) with slow scale animation
class _SlowPulsingCircle extends StatefulWidget {
  final double circleRadius;
  final Uint8List? drawingData;
  
  const _SlowPulsingCircle({
    required this.circleRadius,
    this.drawingData,
  });
  
  @override
  State<_SlowPulsingCircle> createState() => _SlowPulsingCircleState();
}

class _SlowPulsingCircleState extends State<_SlowPulsingCircle>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _scaleAnimation;
  
  @override
  void initState() {
    super.initState();
    // Slow pulse: 3 seconds per cycle
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 3000),
    );
    
    // Scale: gentle pulse from 1.0 to 1.15 and back
    _scaleAnimation = Tween<double>(begin: 1.0, end: 1.15).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeInOut),
    );
    
    // Repeat forever
    _controller.repeat(reverse: true);
  }
  
  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }
  
  @override
  Widget build(BuildContext context) {
    final hasDrawing = widget.drawingData != null;
    
    return ScaleTransition(
      scale: _scaleAnimation,
      child: Container(
        width: widget.circleRadius * 2,
        height: widget.circleRadius * 2,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: Colors.white,
          boxShadow: [
            BoxShadow(
              color: Colors.white.withOpacity(0.5),
              blurRadius: 8,
              spreadRadius: 2,
            ),
          ],
        ),
        child: hasDrawing
            ? ClipOval(
                child: Image.memory(widget.drawingData!, fit: BoxFit.cover),
              )
            : null,
      ),
    );
  }
}

/// Fading circle for OPENING segments
/// Shows circle fading in and out in a slow calming loop
class _FadingCircle extends StatefulWidget {
  final double circleRadius;
  final Uint8List? drawingData;
  
  const _FadingCircle({
    required this.circleRadius,
    this.drawingData,
  });
  
  @override
  State<_FadingCircle> createState() => _FadingCircleState();
}

class _FadingCircleState extends State<_FadingCircle>
    with SingleTickerProviderStateMixin {
  late AnimationController _controller;
  late Animation<double> _opacityAnimation;
  
  @override
  void initState() {
    super.initState();
    // Slow fade: 4 seconds per cycle
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 4000),
    );
    
    // Opacity: fade from 1.0 to 0.3 and back
    _opacityAnimation = Tween<double>(begin: 1.0, end: 0.3).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeInOut),
    );
    
    // Repeat forever
    _controller.repeat(reverse: true);
  }
  
  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }
  
  @override
  Widget build(BuildContext context) {
    final hasDrawing = widget.drawingData != null;
    
    return FadeTransition(
      opacity: _opacityAnimation,
      child: Container(
        width: widget.circleRadius * 2,
        height: widget.circleRadius * 2,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: Colors.white,
          boxShadow: [
            BoxShadow(
              color: Colors.white.withOpacity(0.5),
              blurRadius: 8,
              spreadRadius: 2,
            ),
          ],
        ),
        child: hasDrawing
            ? ClipOval(
                child: Image.memory(widget.drawingData!, fit: BoxFit.cover),
              )
            : null,
      ),
    );
  }
}


/// Gives a button visible and tactile feedback: it dips slightly while
/// pressed and taps the haptic engine.
class _Pressable extends StatefulWidget {
  final Widget child;
  final VoidCallback? onTap;
  const _Pressable({required this.child, required this.onTap});

  @override
  State<_Pressable> createState() => _PressableState();
}

class _PressableState extends State<_Pressable> {
  bool _down = false;

  void _set(bool v) {
    if (widget.onTap == null || _down == v) return;
    setState(() => _down = v);
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (_) => _set(true),
      onTapCancel: () => _set(false),
      onTapUp: (_) => _set(false),
      onTap: widget.onTap == null
          ? null
          : () {
              HapticFeedback.lightImpact();
              widget.onTap!();
            },
      child: AnimatedScale(
        scale: _down ? 0.88 : 1.0,
        duration: const Duration(milliseconds: 90),
        curve: Curves.easeOut,
        child: AnimatedOpacity(
          opacity: _down ? 0.75 : 1.0,
          duration: const Duration(milliseconds: 90),
          child: widget.child,
        ),
      ),
    );
  }
}


/// A soft blue circle with a glow.
class _BlueCirclePainter extends CustomPainter {
  final Offset centre;
  final double radius;
  final Color blue;
  _BlueCirclePainter(this.centre, this.radius, this.blue);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawCircle(centre, radius + 6,
        Paint()..color = blue.withValues(alpha: 0.28)..maskFilter = const MaskFilter.blur(BlurStyle.normal, 14));
    canvas.drawCircle(centre, radius, Paint()..color = blue.withValues(alpha: 0.42));
    canvas.drawCircle(
        centre,
        radius,
        Paint()
          ..color = blue.withValues(alpha: 0.85)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2);
  }

  @override
  bool shouldRepaint(covariant _BlueCirclePainter old) =>
      old.centre != centre || old.radius != radius || old.blue != blue;
}


/// Inner Lands: the glass body's arrival, the first time it appears in a
/// meditation: it starts as a single star and grows out of that point to
/// fill the view, as though travelling towards it through space. Without
/// [travel] it simply shows.
class _GlassArrival extends StatefulWidget {
  final bool travel;
  final VoidCallback onArrived;
  /// When it has finished growing (at once without [travel]).
  final VoidCallback onSettled;
  final Widget child;
  const _GlassArrival({required this.travel, required this.onArrived, required this.onSettled, required this.child});

  @override
  State<_GlassArrival> createState() => _GlassArrivalState();
}

class _GlassArrivalState extends State<_GlassArrival> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 6000),
    value: widget.travel ? 0 : 1,
  );

  @override
  void initState() {
    super.initState();
    if (widget.travel) {
      // counted as arrived at once: a rebuild mid-way, or going back,
      // shows it in place
      widget.onArrived();
      _c.forward().whenComplete(() {
        if (mounted) widget.onSettled();
      });
    } else {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) widget.onSettled();
      });
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _c,
      child: widget.child,
      builder: (context, child) {
        final v = _c.value;
        // approaching at a steady speed: the size grows exponentially, from
        // a point to full size, easing to a stop at the end
        final t = Curves.easeOut.transform(v);
        final scale = 0.015 * math.pow(1 / 0.015, t).toDouble();
        // the star: bright at first, fading as the body takes shape
        final star = 1 - ((v - 0.12) / 0.4).clamp(0.0, 1.0);
        return Stack(alignment: Alignment.center, children: [
          Opacity(
            opacity: ((v - 0.05) / 0.35).clamp(0.0, 1.0),
            child: Transform.scale(scale: scale, child: child),
          ),
          if (star > 0)
            IgnorePointer(
              child: Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(colors: [
                    Colors.white.withValues(alpha: star),
                    const Color(0xFF9FD8FF).withValues(alpha: 0.55 * star),
                    const Color(0xFF9FD8FF).withValues(alpha: 0),
                  ], stops: const [0.0, 0.18, 1.0]),
                ),
              ),
            ),
        ]);
      },
    );
  }
}


/// Everything except the body (its outline, in body-frame coordinates, drawn
/// into [viewport]): lines behind the figure don't show through it.
class _OutsideBody extends CustomClipper<Path> {
  final List<Offset> outline;
  final Rect viewport;
  _OutsideBody(this.outline, this.viewport);

  @override
  Path getClip(Size size) {
    final m = FrameMapping.fit(size, viewport);
    final body = Path();
    var start = true;
    for (final p in outline) {
      if (isPathBreak(p)) {
        body.close();
        start = true;
        continue;
      }
      final q = m.map(p);
      if (start) {
        body.moveTo(q.dx, q.dy);
        start = false;
      } else {
        body.lineTo(q.dx, q.dy);
      }
    }
    body.close();
    final view = Offset.zero & size;
    try {
      return Path.combine(PathOperation.difference, Path()..addRect(view), body);
    } on StateError {
      // path operations sometimes fail on the long outline (at some steps of
      // a zoom): an even-odd path makes the same hole without them
      return Path()
        ..fillType = PathFillType.evenOdd
        ..addRect(view)
        ..addPath(body, Offset.zero);
    }
  }

  @override
  bool shouldReclip(_OutsideBody old) => old.viewport != viewport || !identical(old.outline, outline);
}

/// A feeling placed in the body (Explore's Body Map): Inner Lands, a point
/// in the glass body ([at], [radius] in metres); Mind Art, a place on the
/// outline ([src], [srcRadius] in the figure's frame).
class _Feeling {
  final Color colour;
  /// Its word (Body Map's whole map shows it beside the mark).
  final String? name;
  final Vec3? at;
  final double? radius;
  final Offset? src;
  final double? srcRadius;
  const _Feeling({required this.colour, this.name, this.at, this.radius, this.src, this.srcRadius});
}

/// Mind Art: the feelings placed so far, soft glowing circles in their colours.
class _FeelingsPainter extends CustomPainter {
  final List<(Offset, double, Color)> marks;
  _FeelingsPainter(this.marks);

  @override
  void paint(Canvas canvas, Size size) {
    for (final (c, r, colour) in marks) {
      canvas.drawCircle(c, r + 8,
          Paint()..color = colour.withValues(alpha: 0.22)..maskFilter = const MaskFilter.blur(BlurStyle.normal, 16));
      canvas.drawCircle(
          c,
          r,
          Paint()
            ..shader = RadialGradient(colors: [colour.withValues(alpha: 0.55), colour.withValues(alpha: 0.2)])
                .createShader(Rect.fromCircle(center: c, radius: r)));
    }
  }

  @override
  bool shouldRepaint(covariant _FeelingsPainter old) => !listEquals(old.marks, marks);
}

/// How to place a feeling on the glass body, shown as a quiet picture under
/// it (review G2: the gesture manual came out of the words): a finger held
/// still = how big; sliding = its colour (not for a feeling, whose colour is
/// fixed). It fades in, stays a while, fades.
class _LocateHint extends StatefulWidget {
  const _LocateHint({this.colour = true});
  final bool colour;

  @override
  State<_LocateHint> createState() => _LocateHintState();
}

class _LocateHintState extends State<_LocateHint> with SingleTickerProviderStateMixin {
  late final AnimationController _t = AnimationController(vsync: this, duration: const Duration(seconds: 14))..forward();

  @override
  void dispose() {
    _t.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _t,
        builder: (context, _) {
          final v = _t.value;
          final a = v < 0.1 ? v / 0.1 : (v > 0.85 ? (1 - v) / 0.15 : 1.0);
          final style = Theme.of(context).textTheme.bodySmall?.copyWith(color: Colors.white.withValues(alpha: 0.85));
          return Opacity(
            key: const ValueKey('locate-hint'),
            opacity: a.clamp(0.0, 1.0),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              decoration: BoxDecoration(color: Colors.black.withValues(alpha: 0.28), borderRadius: BorderRadius.circular(18)),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                const Icon(Icons.touch_app_outlined, color: Colors.white70, size: 20),
                const SizedBox(width: 6),
                Text('Hold: its size', style: style),
                if (widget.colour) ...[
                  const SizedBox(width: 14),
                  const Icon(Icons.swap_vert_rounded, color: Colors.white70, size: 20),
                  const SizedBox(width: 4),
                  Text('Slide: its colour', style: style),
                ],
              ]),
            ),
          );
        },
      );
}

/// Clearing a Space (review #19): each concern set down as a stone on the
/// ground beside the figure. 'add': a quiet "Set one down" puts the next one
/// at the feet, and the person slides it out as far as feels right; 'keep':
/// they stay where they were left; 'back': tap one to bring it back near.
class StonesLayer extends StatelessWidget {
  final List<double> stones;
  final String mode;
  final double ground;
  final VoidCallback onChanged;
  const StonesLayer({super.key, required this.stones, required this.mode, required this.ground, required this.onChanged});

  static const near = 0.2;

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
        final w = box.maxWidth;
        final size = (w * 0.09).clamp(26.0, 54.0);
        return Stack(clipBehavior: Clip.none, children: [
          for (final (i, x) in stones.indexed)
            AnimatedPositioned(
              key: ValueKey('stone-$i'),
              duration: const Duration(milliseconds: 600),
              curve: Curves.easeOutCubic,
              left: w / 2 + x * w - size / 2,
              top: ground - size * 0.62,
              width: size,
              height: size * 0.7,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                // setting down: each tap moves it further away (as far as
                // feels right); a slide works too
                onHorizontalDragUpdate: mode == 'add'
                    ? (d) {
                        final side = x >= 0 ? 1.0 : -1.0;
                        stones[i] = side * ((x.abs() + side * d.delta.dx / w).clamp(near, 0.46));
                        onChanged();
                      }
                    : null,
                // taken back: it comes near again
                onTap: switch (mode) {
                  'add' => () {
                      final side = x >= 0 ? 1.0 : -1.0;
                      stones[i] = side * math.min(0.46, x.abs() + 0.07);
                      onChanged();
                    },
                  'back' => () {
                      stones[i] = x >= 0 ? near * 0.6 : -near * 0.6;
                      onChanged();
                    },
                  _ => null,
                },
                child: const CustomPaint(painter: _StonePainter()),
              ),
            ),
          if (mode == 'add')
            Positioned(
              left: 0,
              right: 0,
              top: 8,
              child: Center(
                child: TextButton.icon(
                  key: const ValueKey('set-one-down'),
                  onPressed: () {
                    // beside the feet, alternating sides, a little further each time
                    final n = stones.length;
                    stones.add((n.isEven ? 1 : -1) * (near + 0.06 * (n ~/ 2)));
                    onChanged();
                  },
                  icon: const Icon(Icons.add_circle_outline, size: 20),
                  label: const Text('Set one down'),
                  style: TextButton.styleFrom(
                    foregroundColor: Colors.white,
                    backgroundColor: Colors.black.withValues(alpha: 0.28),
                    shape: const StadiumBorder(),
                  ),
                ),
              ),
            ),
        ]);
      });
}

/// A smooth stone, dark and heavy, lit softly from above.
class _StonePainter extends CustomPainter {
  const _StonePainter();

  @override
  void paint(Canvas canvas, Size size) {
    final r = Offset.zero & size;
    final shape = Path()
      ..moveTo(r.left + r.width * 0.08, r.bottom * 0.92)
      ..cubicTo(r.left - r.width * 0.02, r.height * 0.35, r.width * 0.3, r.top, r.width * 0.55, r.top + r.height * 0.05)
      ..cubicTo(r.width * 0.85, r.top + r.height * 0.1, r.right + r.width * 0.02, r.height * 0.55, r.right - r.width * 0.06, r.bottom * 0.92)
      ..close();
    canvas.drawOval(Rect.fromLTWH(r.left, r.bottom * 0.85, r.width, r.height * 0.2), Paint()..color = const Color(0x55000000)..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3));
    canvas.drawPath(
        shape,
        Paint()
          ..shader = const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [
            Color(0xFFA9A2C2),
            Color(0xFF5E5873),
            Color(0xFF2A2638),
          ], stops: [0, 0.45, 1]).createShader(r));
    canvas.drawPath(shape, Paint()..style = PaintingStyle.stroke..strokeWidth = 1..color = const Color(0x66FFFFFF));
  }

  @override
  bool shouldRepaint(_StonePainter old) => false;
}

/// Tree of Life (review #18): a tree of light grown on the glass figure,
/// which stands facing front: the trunk up the body, branches out and UP
/// from the shoulders (where you are reaching), a canopy over the head with
/// a leaf for each person who matters and fruit for each gift received,
/// added by the person ("Add a leaf" / "Add a fruit"). [figure] is the
/// figure's 600 x 1100 frame on screen.
class TreeLayer extends StatefulWidget {
  final String mode;
  final Rect figure;
  final int leaves, fruit;
  final VoidCallback onChanged;
  const TreeLayer({super.key, required this.mode, required this.figure, required this.leaves, required this.fruit, required this.onChanged});

  @override
  State<TreeLayer> createState() => _TreeLayerState();
}

class _TreeLayerState extends State<TreeLayer> with SingleTickerProviderStateMixin {
  late final AnimationController _grow =
      AnimationController(vsync: this, duration: const Duration(seconds: 6))..value = widget.mode == 'branches' ? 0 : 1;

  @override
  void initState() {
    super.initState();
    if (widget.mode == 'branches') _grow.forward();
  }

  @override
  void dispose() {
    _grow.dispose();
    super.dispose();
  }

  void _add() {
    final state = context.findAncestorStateOfType<_MeditationPlayerScreenState>();
    if (state == null) return;
    if (widget.mode == 'leaves') state._leaves++;
    if (widget.mode == 'fruit') state._fruit++;
    widget.onChanged();
  }

  @override
  Widget build(BuildContext context) => Stack(children: [
        if (widget.mode == 'leaves' || widget.mode == 'fruit')
          Positioned(
            left: 0,
            right: 0,
            // (low down: the canopy is up by the head)
            bottom: 12,
            child: Center(
              child: TextButton.icon(
                key: ValueKey('add-${widget.mode}'),
                onPressed: _add,
                icon: const Icon(Icons.add_circle_outline, size: 20),
                label: Text(widget.mode == 'leaves' ? 'Add a leaf' : 'Add a fruit'),
                style: TextButton.styleFrom(
                  foregroundColor: Colors.white,
                  backgroundColor: Colors.black.withValues(alpha: 0.28),
                  shape: const StadiumBorder(),
                ),
              ),
            ),
          ),
      ]);
}

/// Wish and the Way (review #27): the person traces the way themselves, a
/// line of warm light from where they stand towards the wish, through or
/// round the fog of the obstacle; it stays for the rest of the practice.
/// [points] are shares of the area (kept by the player).
class TraceLayer extends StatelessWidget {
  final List<Offset> points;
  final bool drawing;
  final VoidCallback onChanged;
  const TraceLayer({super.key, required this.points, required this.drawing, required this.onChanged});

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, box) {
        final size = box.biggest;
        Offset share(Offset p) => Offset(p.dx / size.width, p.dy / size.height);
        final paint = CustomPaint(size: size, painter: _TracePainter(points));
        if (!drawing) return IgnorePointer(child: paint);
        return Stack(children: [
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              // (a new trace replaces the old: try again freely)
              onPanStart: (d) {
                points
                  ..clear()
                  ..add(share(d.localPosition));
                onChanged();
              },
              onPanUpdate: (d) {
                final p = share(d.localPosition);
                if ((p - points.last).distance > 0.004) {
                  points.add(p);
                  onChanged();
                }
              },
              child: paint,
            ),
          ),
          if (points.isEmpty)
            const Positioned(
              left: 0,
              right: 0,
              bottom: 12,
              child: IgnorePointer(
                child: Center(
                  child: Icon(Icons.gesture_rounded, key: ValueKey('trace-hint'), color: Colors.white60, size: 30),
                ),
              ),
            ),
        ]);
      });
}

class _TracePainter extends CustomPainter {
  final List<Offset> points;
  _TracePainter(this.points);

  /// The trace as drawn, rounded (Chaikin, twice): never straightened.
  static List<Offset> _smooth(List<Offset> pts) {
    var out = pts;
    for (var k = 0; k < 2; k++) {
      if (out.length < 3) break;
      final next = <Offset>[out.first];
      for (var i = 0; i + 1 < out.length; i++) {
        next.add(Offset.lerp(out[i], out[i + 1], 0.25)!);
        next.add(Offset.lerp(out[i], out[i + 1], 0.75)!);
      }
      next.add(out.last);
      out = next;
    }
    return out;
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (points.length < 2) return;
    final pts = [for (final p in _smooth(points)) Offset(p.dx * size.width, p.dy * size.height)];
    final w = size.width * 0.011;
    // in short pieces, each glowing more as the way nears its end (the wish)
    for (var i = 0; i + 1 < pts.length; i++) {
      final t = i / (pts.length - 1);
      final a = 0.35 + 0.65 * t;
      canvas.drawLine(pts[i], pts[i + 1], Paint()
        ..strokeCap = StrokeCap.round
        ..strokeWidth = w * (2.2 + 2.2 * t)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, w * (1 + 1.5 * t))
        ..color = const Color(0xFFFFD9A0).withValues(alpha: 0.4 * a));
      canvas.drawLine(pts[i], pts[i + 1], Paint()
        ..strokeCap = StrokeCap.round
        ..strokeWidth = w * (0.8 + 0.4 * t)
        ..color = const Color(0xFFFFF1D6).withValues(alpha: a));
    }
  }

  @override
  bool shouldRepaint(_TracePainter old) => true;
}

/// Inner Weather (review #27): the weather that is like how the person
/// feels, picked by them and playing softly over the scene (sun, mist, rain,
/// storm, a still grey day); later a slider makes it a little kinder (the
/// rain thins, the cloud parts, a little warmth), only as far as feels right.
class WeatherLayer extends StatefulWidget {
  final String mode;
  final String? weather;
  final double kinder;
  final ValueChanged<String> onWeather;
  final ValueChanged<double> onKinder;
  const WeatherLayer({
    super.key,
    required this.mode,
    required this.weather,
    required this.kinder,
    required this.onWeather,
    required this.onKinder,
  });

  static const kinds = {'sun': 'Sun', 'mist': 'Mist', 'rain': 'Rain', 'storm': 'Storm', 'grey': 'Still grey'};

  @override
  State<WeatherLayer> createState() => _WeatherLayerState();
}

class _WeatherLayerState extends State<WeatherLayer> with SingleTickerProviderStateMixin {
  late final AnimationController _t = AnimationController(vsync: this, duration: const Duration(seconds: 60))..repeat();

  @override
  void dispose() {
    _t.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Stack(children: [
        Positioned.fill(
          child: IgnorePointer(
            child: AnimatedBuilder(
              animation: _t,
              builder: (context, _) => CustomPaint(painter: _WeatherPainter(widget.weather, widget.kinder, _t.value * 60)),
            ),
          ),
        ),
        if (widget.mode == 'choose')
          Positioned(
            left: 8,
            right: 8,
            top: 8,
            child: Wrap(alignment: WrapAlignment.center, spacing: 8, runSpacing: 8, children: [
              for (final MapEntry(:key, :value) in WeatherLayer.kinds.entries)
                ChoiceChip(
                  key: ValueKey('weather-$key'),
                  label: Text(value),
                  selected: widget.weather == key,
                  onSelected: (_) => widget.onWeather(key),
                ),
            ]),
          ),
        if (widget.mode == 'kinder' && widget.weather != null)
          Positioned(
            left: 24,
            right: 24,
            top: 8,
            child: Row(children: [
              const Text('As it is', style: TextStyle(color: Colors.white70, fontSize: 13)),
              Expanded(
                child: Slider(key: const ValueKey('kinder'), value: widget.kinder, onChanged: widget.onKinder),
              ),
              const Text('Kinder', style: TextStyle(color: Colors.white70, fontSize: 13)),
            ]),
          ),
      ]);
}

class _WeatherPainter extends CustomPainter {
  final String? kind;
  final double kinder, seconds;
  _WeatherPainter(this.kind, this.kinder, this.seconds);

  @override
  void paint(Canvas canvas, Size size) {
    final k = kind;
    if (k == null) return;
    final strong = 1 - 0.7 * kinder;
    final r = Offset.zero & size;
    final rnd = math.Random(20);
    switch (k) {
      case 'sun':
        final c = Offset(size.width * 0.72, size.height * 0.2);
        canvas.drawCircle(c, size.width * (0.5 + 0.15 * kinder), Paint()
          ..shader = RadialGradient(colors: [const Color(0xFFFFE6A0).withValues(alpha: 0.55), const Color(0x00FFE6A0)])
              .createShader(Rect.fromCircle(center: c, radius: size.width * 0.6)));
        canvas.drawCircle(c, size.width * 0.07, Paint()..color = const Color(0xFFFFF4D0).withValues(alpha: 0.9));
      case 'mist':
      case 'grey':
        final grey = k == 'grey';
        for (var i = 0; i < 5; i++) {
          final y = size.height * (0.15 + 0.17 * i) + math.sin(seconds * 0.2 + i) * 8;
          final x = (seconds * (6 + i * 2) + i * 140) % (size.width * 1.6) - size.width * 0.3;
          final band = Rect.fromCenter(center: Offset(x, y), width: size.width * 1.2, height: size.height * 0.16);
          canvas.drawOval(band, Paint()
            ..color = (grey ? const Color(0xFF9AA3B5) : const Color(0xFFDCE6F2)).withValues(alpha: 0.16 * strong)
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 30));
        }
        if (grey) canvas.drawRect(r, Paint()..color = const Color(0xFF5A6273).withValues(alpha: 0.25 * strong));
      case 'rain':
      case 'storm':
        final storm = k == 'storm';
        if (storm) canvas.drawRect(r, Paint()..color = const Color(0xFF151A2A).withValues(alpha: 0.35 * strong));
        final n = ((storm ? 140 : 80) * strong).round();
        final p = Paint()
          ..strokeWidth = storm ? 1.6 : 1.2
          ..strokeCap = StrokeCap.round
          ..color = const Color(0xFFCFE2FF).withValues(alpha: storm ? 0.55 : 0.4);
        for (var i = 0; i < n; i++) {
          final x0 = rnd.nextDouble() * size.width;
          final speed = 0.6 + rnd.nextDouble() * 0.5;
          final y = ((rnd.nextDouble() + seconds * speed) % 1.0) * size.height;
          final x = x0 + (storm ? -0.08 : -0.03) * y;
          canvas.drawLine(Offset(x, y), Offset(x + (storm ? -6 : -3), y + (storm ? 22 : 16)), p);
        }
        // a far flash now and then, softer as it eases
        if (storm && (seconds % 9) < 0.15) {
          canvas.drawRect(r, Paint()..color = Colors.white.withValues(alpha: 0.18 * strong));
        }
    }
    // kinder: a little warmth comes in from above
    if (kinder > 0 && k != 'sun') {
      final c = Offset(size.width * 0.5, 0);
      canvas.drawCircle(c, size.width * 0.8, Paint()
        ..shader = RadialGradient(colors: [const Color(0xFFFFE2B0).withValues(alpha: 0.3 * kinder), const Color(0x00FFE2B0)])
            .createShader(Rect.fromCircle(center: c, radius: size.width * 0.8)));
    }
  }

  @override
  bool shouldRepaint(_WeatherPainter old) => true;
}

/// Inner Helper (review #27/#15): the helper as a presence of stars standing
/// beside the glass body, arriving when the person says it's here ("It's
/// here"), not before; then it stays.
class PresenceLayer extends StatelessWidget {
  final bool here, invite;
  final VoidCallback onHere;
  const PresenceLayer({super.key, required this.here, required this.invite, required this.onHere});

  @override
  Widget build(BuildContext context) => Stack(children: [
        Positioned.fill(
          child: IgnorePointer(
            child: TweenAnimationBuilder<double>(
              tween: Tween(end: here ? 1 : 0),
              duration: const Duration(seconds: 3),
              curve: Curves.easeInOut,
              builder: (context, t, _) => CustomPaint(painter: _PresencePainter(t)),
            ),
          ),
        ),
        if (invite)
          Positioned(
            left: 0,
            right: 0,
            bottom: 10,
            child: Center(
              child: TextButton(
                key: const ValueKey('helper-here'),
                onPressed: onHere,
                style: TextButton.styleFrom(
                  foregroundColor: Colors.white,
                  backgroundColor: Colors.black.withValues(alpha: 0.28),
                  shape: const StadiumBorder(),
                  padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
                ),
                child: const Text("It's here"),
              ),
            ),
          ),
      ]);
}

class _PresencePainter extends CustomPainter {
  final double t;
  _PresencePainter(this.t);

  @override
  void paint(Canvas canvas, Size size) {
    if (t <= 0) return;
    // beside the body, a little smaller, as if a step behind; stars only
    final r = math.min(size.height * 0.3, size.width * 0.2);
    final c = Offset(size.width - r * 0.75, size.height * 0.55);
    paintStarPerson(canvas, c, r, const [Color(0xFFFFFFFF), Color(0xFFFFE9B8), Color(0x00FFE9B8)],
        DateTime.now().millisecondsSinceEpoch / 1000, t);
  }

  @override
  bool shouldRepaint(_PresencePainter old) => old.t != t;
}

/// Mask (review #27): the outside page (the face shown) lifting and turning
/// over like a mask being lifted, to the page underneath, where the outside
/// shows faintly through, mirrored. [turn] 0 flat .. 1 turned.
class PageFlip extends StatelessWidget {
  final Uint8List png;
  final Animation<double> turn;
  const PageFlip({super.key, required this.png, required this.turn});

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: turn,
        builder: (context, _) {
          final t = Curves.easeInOut.transform(turn.value);
          final a = t * math.pi;
          final back = a > math.pi / 2;
          final page = AspectRatio(
            aspectRatio: 0.75,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: AppTheme.sheet,
                borderRadius: BorderRadius.circular(14),
                boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.35), blurRadius: 18 + 20 * math.sin(a), offset: Offset(0, 6 + 10 * math.sin(a)))],
              ),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: back
                    // the page underneath: the outside faintly through it
                    ? Transform(
                        alignment: Alignment.center,
                        transform: Matrix4.identity()..scaleByDouble(-1, 1, 1, 1),
                        child: Opacity(opacity: 0.18, child: Image.memory(png, fit: BoxFit.contain, gaplessPlayback: true)),
                      )
                    : Image.memory(png, fit: BoxFit.contain, gaplessPlayback: true),
              ),
            ),
          );
          return Center(
            child: FractionallySizedBox(
              widthFactor: 0.62,
              child: Transform(
                // turning about its left edge, lifting towards the viewer
                alignment: Alignment.centerLeft,
                transform: Matrix4.identity()
                  ..setEntry(3, 2, 0.0012)
                  ..rotateY(-a)
                  ..translateByDouble(0, -12 * math.sin(a), 0, 1),
                child: back
                    ? Transform(alignment: Alignment.center, transform: Matrix4.identity()..rotateY(math.pi), child: page)
                    : page,
              ),
            ),
          );
        },
      );
}

