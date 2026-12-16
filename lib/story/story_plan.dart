import 'dart:math' as math;
import 'dart:typed_data';

import 'dart:ui' show Color;

import '../models/canvas_items.dart';
import '../widgets/drawing_sheet.dart';
import '../widgets/paint_canvas.dart' show CanvasSnapshot;
import '../models/meditation.dart';
import '../models/saved_session.dart';

/// The shape of the video or picture: Instagram/Snapchat/TikTok stories
/// and reels (9:16), a feed post (4:5) or a square.
enum StoryFormat { story, post, square }

extension StoryFormatInfo on StoryFormat {
  String get label => switch (this) {
        StoryFormat.story => 'Story 9:16',
        StoryFormat.post => 'Post 4:5',
        StoryFormat.square => 'Square',
      };

  /// Width / height.
  double get aspect => switch (this) {
        StoryFormat.story => 9 / 16,
        StoryFormat.post => 4 / 5,
        StoryFormat.square => 1,
      };

  /// The video's size: multiples of 16 (video encoders want them).
  (int, int) get videoSize => switch (this) {
        StoryFormat.story => (720, 1280),
        StoryFormat.post => (1024, 1280),
        StoryFormat.square => (1024, 1024),
      };

  /// A shared picture's size (no encoder: full resolution).
  (int, int) get pictureSize => switch (this) {
        StoryFormat.story => (1080, 1920),
        StoryFormat.post => (1080, 1350),
        StoryFormat.square => (1080, 1080),
      };
}

/// What's behind the pictures.
enum StoryBackground { space, horizon, blur, night, sheet }

extension StoryBackgroundInfo on StoryBackground {
  String get label => switch (this) {
        StoryBackground.space => 'Stars',
        StoryBackground.horizon => 'Horizon',
        StoryBackground.blur => 'Blurred',
        StoryBackground.night => 'Night',
        StoryBackground.sheet => 'Paper',
      };
}

/// How a clip arrives (from the one before).
enum ClipTransition { mist, star, fade, zoom, slide, wipe, cut }

extension ClipTransitionInfo on ClipTransition {
  String get label => switch (this) {
        ClipTransition.mist => 'Mist',
        ClipTransition.star => 'Star',
        ClipTransition.fade => 'Fade',
        ClipTransition.zoom => 'Zoom',
        ClipTransition.slide => 'Slide',
        ClipTransition.wipe => 'Rise',
        ClipTransition.cut => 'Cut',
      };
}

/// How the picture moves while it's on show (the "Ken Burns" effect).
enum ClipMotion { drift, zoomIn, zoomOut, panLeft, panRight, still }

extension ClipMotionInfo on ClipMotion {
  String get label => switch (this) {
        ClipMotion.drift => 'Float',
        ClipMotion.zoomIn => 'Zoom in',
        ClipMotion.zoomOut => 'Zoom out',
        ClipMotion.panLeft => 'Pan left',
        ClipMotion.panRight => 'Pan right',
        ClipMotion.still => 'Still',
      };
}

/// How the words come in.
enum TextAnimation { fade, rise, type, words }

extension TextAnimationInfo on TextAnimation {
  String get label => switch (this) {
        TextAnimation.fade => 'Fade',
        TextAnimation.rise => 'Rise',
        TextAnimation.type => 'Typewriter',
        TextAnimation.words => 'Word by word',
      };
}

enum TextPlace { top, middle, bottom }

extension TextPlaceInfo on TextPlace {
  String get label => switch (this) {
        TextPlace.top => 'Top',
        TextPlace.middle => 'Middle',
        TextPlace.bottom => 'Bottom',
      };
}

/// How the words sit on the picture.
enum TextLook { glow, band, plain }

extension TextLookInfo on TextLook {
  String get label => switch (this) {
        TextLook.glow => 'Glow',
        TextLook.band => 'Band',
        TextLook.plain => 'Plain',
      };
}

/// A colour filter on a picture.
enum ClipFilter { none, glow, dream, warm, cool, mono }

extension ClipFilterInfo on ClipFilter {
  String get label => switch (this) {
        ClipFilter.none => 'None',
        ClipFilter.glow => 'Glow',
        ClipFilter.dream => 'Dream',
        ClipFilter.warm => 'Warm',
        ClipFilter.cool => 'Cool',
        ClipFilter.mono => 'Mono',
      };
}

/// The music under a video, made by the app itself (no outside tracks).
enum StoryMusic { none, drift, starlight, tide }

extension StoryMusicInfo on StoryMusic {
  String get label => switch (this) {
        StoryMusic.none => 'None',
        StoryMusic.drift => 'Drift',
        StoryMusic.starlight => 'Starlight',
        StoryMusic.tide => 'Tide',
      };
}

/// How quickly it moves: Calm lingers on each picture with misty
/// transitions; Lively cuts quickly, for a fast song added in the app the
/// video is shared to.
enum StoryPace { calm, lively }

extension StoryPaceInfo on StoryPace {
  String get label => switch (this) {
        StoryPace.calm => 'Calm',
        StoryPace.lively => 'Lively',
      };
}

/// A card (opening or closing words), one of the pictures, or a drawing
/// being made (its replay).
enum ClipKind { intro, picture, replay, outro }

/// One step of the story.
class StoryClip {
  final ClipKind kind;
  /// The picture (PNG) for a picture clip.
  final Uint8List? picture;
  /// What it is, e.g. "Before" or "Before (Enhanced)": shown in the editor.
  final String name;
  /// Lines from the meditation to choose from (the first is the default).
  final List<String> suggestions;
  /// A replay's rounds (how the drawing was made, see [Replay]).
  final List<CanvasSnapshot>? rounds;
  /// The sheet the drawing was made on, shown behind it when it differs
  /// from the look's (see sheetBehind).
  final Color? sheet;

  String text;
  double seconds;
  ClipTransition transition;
  ClipMotion motion;
  TextAnimation textAnimation;
  TextPlace textPlace;
  ClipFilter filter;
  bool included;

  StoryClip({
    required this.kind,
    this.picture,
    required this.name,
    this.suggestions = const [],
    this.rounds,
    this.sheet,
    this.text = '',
    this.seconds = 4,
    this.transition = ClipTransition.mist,
    this.motion = ClipMotion.drift,
    this.textAnimation = TextAnimation.fade,
    this.textPlace = TextPlace.bottom,
    this.filter = ClipFilter.none,
    this.included = true,
  });

  bool get isCard => kind == ClipKind.intro || kind == ClipKind.outro;

  /// A replay's speed: 1 = the usual [replaySeconds]; 2 = twice as fast
  /// (half as long). Sets its length.
  double get replaySpeed => replaySeconds / seconds;
  set replaySpeed(double v) => seconds = replaySeconds / v.clamp(0.25, 4.0);
  static const replaySeconds = 7.0;

  /// How long its arrival takes (overlapping the end of the clip before):
  /// quicker for short clips.
  double get transitionSeconds => transition == ClipTransition.cut ? 0 : math.min(0.9, seconds * 0.3);
}

/// A whole story: its clips in order and how it looks and sounds.
class StoryPlan {
  final String title;
  final List<StoryClip> clips;
  StoryFormat format;
  StoryBackground background;
  StoryMusic music;
  /// A soft bell as the closing card comes in.
  bool bell;
  TextFont font;
  TextLook textLook;
  /// "Made with Inner Lands" on the closing card.
  bool mark;
  StoryPace pace;
  /// The moment chosen as the cover (the thumbnail), in seconds.
  double cover;

  StoryPlan({
    required this.title,
    required this.clips,
    this.format = StoryFormat.story,
    this.background = StoryBackground.space,
    // none by default: most people add a song in Instagram / TikTok itself
    this.music = StoryMusic.none,
    this.bell = false,
    this.font = TextFont.outfit,
    this.textLook = TextLook.glow,
    this.mark = true,
    this.pace = StoryPace.calm,
    this.cover = -1,
  });

  /// The cover moment: chosen, or the first picture fully in.
  double get coverTime {
    if (cover >= 0) return cover.clamp(0.0, math.max(0.0, duration - 0.05));
    final first = shown.where((c) => !c.isCard).firstOrNull ?? shown.firstOrNull;
    if (first == null) return 0;
    final (starts, _) = timeline;
    final i = shown.indexOf(first);
    return starts[i] + first.seconds * 0.7;
  }

  /// Sets every clip's timing and transitions for [pace] (the words and
  /// look each clip has are kept).
  void applyPace(StoryPace p) {
    pace = p;
    var n = 0;
    for (final c in clips) {
      switch (c.kind) {
        case ClipKind.intro:
          c.seconds = p == StoryPace.calm ? 2.2 : 1.4;
          c.transition = ClipTransition.fade;
        case ClipKind.outro:
          c.seconds = p == StoryPace.calm ? 3.0 : 1.8;
          c.transition = ClipTransition.fade;
        case ClipKind.replay:
          c.replaySpeed = p == StoryPace.calm ? 1 : 2;
          c.transition = n == 0 ? (p == StoryPace.calm ? ClipTransition.star : ClipTransition.zoom) : ClipTransition.fade;
          c.textAnimation = p == StoryPace.calm ? TextAnimation.rise : TextAnimation.fade;
          n++;
        case ClipKind.picture:
          final enhanced = c.name.endsWith('(Enhanced)');
          if (p == StoryPace.calm) {
            c.seconds = enhanced ? 3.5 : 4.5;
            c.transition = n == 0 ? ClipTransition.star : ClipTransition.mist;
            c.textAnimation = TextAnimation.rise;
          } else {
            c.seconds = enhanced ? 1.4 : 1.8;
            c.transition = n == 0 ? ClipTransition.zoom : (n.isOdd ? ClipTransition.cut : ClipTransition.zoom);
            c.textAnimation = TextAnimation.fade;
          }
          n++;
      }
    }
  }


  /// The clips that are in the video, in order.
  List<StoryClip> get shown => [for (final c in clips) if (c.included) c];

  /// Each shown clip's start, and the whole length. A clip's transition
  /// overlaps the end of the one before.
  (List<double>, double) get timeline {
    final starts = <double>[];
    var t = 0.0;
    final list = shown;
    for (var i = 0; i < list.length; i++) {
      if (i > 0) t -= list[i].transitionSeconds;
      starts.add(t);
      t += list[i].seconds;
    }
    return (starts, t);
  }

  double get duration => timeline.$2;

  /// Made from a session: an opening card, each drawing (followed by any AI
  /// versions of it) with the meditation's own words, and a closing card.
  /// [lines] are the meditation's "story" lines (none for a free drawing).
  factory StoryPlan.auto({
    required SavedSession session,
    List<SavedSession> versions = const [],
    StoryLines lines = const StoryLines(),
    String? title,
    Map<int, List<CanvasSnapshot>> replays = const {},
  }) {
    final clips = <StoryClip>[];
    final introLines = lines.intro.isNotEmpty ? lines.intro : [session.displayTitle];
    clips.add(StoryClip(
      kind: ClipKind.intro,
      name: 'Opening',
      suggestions: introLines,
      text: introLines.first,
      // short: the first seconds decide whether people keep watching
      seconds: 2.2,
      transition: ClipTransition.fade,
      motion: ClipMotion.still,
      textPlace: TextPlace.middle,
      textAnimation: TextAnimation.words,
    ));
    var n = 0;
    for (var i = 0; i < session.drawings.length; i++) {
      final png = session.drawings[i];
      if (png == null) continue;
      final label = _labelOf(session, i);
      final own = lines.forDrawing(i + 1);
      // a Body Scan area is a name ("Feet"): the line under it is its words
      final suggestions = [...own, if (label != null && !own.contains(label)) label];
      // how it was made, if that was kept: shown instead of the still (and
      // its AI versions, which appear in the replay as they were made)
      final rounds = replays[i];
      final replayed = rounds != null && rounds.isNotEmpty;
      if (replayed) {
        clips.add(StoryClip(
          kind: ClipKind.replay,
          picture: png,
          rounds: rounds,
          sheet: sheetBehind(session),
          name: '${label ?? 'Drawing ${i + 1}'} being made',
          suggestions: suggestions,
          text: suggestions.isEmpty ? '' : suggestions.first,
          seconds: 7,
          transition: n == 0 ? ClipTransition.star : ClipTransition.fade,
          motion: ClipMotion.still,
          textAnimation: TextAnimation.rise,
        ));
      }
      clips.add(StoryClip(
        kind: ClipKind.picture,
        picture: png,
        sheet: sheetBehind(session),
        name: label ?? 'Drawing ${i + 1}',
        suggestions: suggestions,
        text: suggestions.isEmpty ? '' : suggestions.first,
        seconds: 4.5,
        transition: n == 0 ? ClipTransition.star : ClipTransition.mist,
        motion: n.isEven ? ClipMotion.zoomIn : ClipMotion.drift,
        textAnimation: TextAnimation.rise,
        included: !replayed,
      ));
      n++;
      // its AI versions straight after it, dissolving in
      for (final v in versions) {
        if (v.sourceDrawingIndex != i + 1) continue;
        for (var j = 0; j < v.drawings.length; j++) {
          final ai = v.drawings[j];
          if (ai == null) continue;
          clips.add(StoryClip(
            kind: ClipKind.picture,
            picture: ai,
            name: '${label ?? 'Drawing ${i + 1}'} (Enhanced)',
            suggestions: suggestions,
            seconds: 3.5,
            transition: ClipTransition.mist,
            motion: ClipMotion.zoomOut,
            included: !(replayed && rounds.length > 1),
          ));
        }
      }
    }
    final outroLines = lines.outro;
    clips.add(StoryClip(
      kind: ClipKind.outro,
      name: 'Closing',
      suggestions: outroLines,
      text: outroLines.isEmpty ? '' : outroLines.first,
      seconds: 3.0,
      transition: ClipTransition.fade,
      motion: ClipMotion.still,
      textPlace: TextPlace.middle,
      textAnimation: TextAnimation.fade,
    ));
    return StoryPlan(title: title ?? session.displayTitle, clips: clips);
  }

  static String? _labelOf(SavedSession s, int i) {
    final l = i < s.drawingLabels.length ? s.drawingLabels[i]?.trim() : null;
    if (l == null || l.isEmpty || l == s.displayTitle) return null;
    return l;
  }
}
