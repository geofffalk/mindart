import 'look.dart';
/// Types of meditation segments
enum SegmentType {
  focusing,
  recording,
  reviewing,
  locating,
  scanning,
  opening,
  investigating,
  asking,
  fading,
  contracting,
  relaxing,
  appearing,
  breathing,
  reading;

  static SegmentType? fromString(String name) {
    for (final type in values) {
      if (type.name == name) return type;
    }
    return null;
  }
}

/// Graphics configuration for a meditation segment
class SegmentGraphic {
  final List<String> startStrokeBitmapIds;
  final List<String> startFillBitmapIds;
  final int sequenceTiming;
  final List<String> animationPathIds;
  final int animationStyle;
  final int animationSpeed;
  final List<String> endFillBitmapIds;
  final List<String> endStrokeBitmapIds;

  const SegmentGraphic({
    this.startStrokeBitmapIds = const [],
    this.startFillBitmapIds = const [],
    this.sequenceTiming = 0,
    this.animationPathIds = const [],
    this.animationStyle = 0,
    this.animationSpeed = 100,
    this.endFillBitmapIds = const [],
    this.endStrokeBitmapIds = const [],
  });

  factory SegmentGraphic.fromJson(Map<String, dynamic> json) {
    return SegmentGraphic(
      startStrokeBitmapIds: List<String>.from(json['startStrokeBitmapIds'] ?? []),
      startFillBitmapIds: List<String>.from(json['startFillBitmapIds'] ?? []),
      sequenceTiming: json['sequenceTiming'] ?? 0,
      animationPathIds: List<String>.from(json['animationPathIds'] ?? []),
      animationStyle: json['animationStyle'] ?? 0,
      animationSpeed: json['animationSpeed'] ?? 100,
      endFillBitmapIds: List<String>.from(json['endFillBitmapIds'] ?? []),
      endStrokeBitmapIds: List<String>.from(json['endStrokeBitmapIds'] ?? []),
    );
  }
}

/// A single segment within a meditation
class MeditationSegment {
  final int id;
  final String title;
  final String description;
  final SegmentType segmentType;
  final int drawingIndex;
  final String drawingName;
  final String audioLocation;
  final int duration;
  final SegmentGraphic graphic;
  /// A reflective step the person paces (review #24, Inner Lands' Explore
  /// and Envision; JSON "advance": "tap"): when its voice and time are done
  /// it waits, with a quiet Continue, and goes on by itself only after a
  /// long grace. Breathing steps stay timed.
  final bool waitsForTap;
  /// A line picture the drawing starts from (paint "template": a name in
  /// assets/innerlands/templates/, e.g. the Feelings Mandala's mandala).
  final String? paintTemplate;
  /// The drawing starts with an earlier one faintly showing through, as if
  /// through the page (paint "showThrough": its drawing index; Mask).
  final int? paintShowThrough;
  /// It starts from what the body drew in this session (paint "scene":
  /// 'ridge': Ridge Line's hills).
  final String? paintScene;
  /// A locating step that places a feeling (Explore's Body Map): its name
  /// and colour (0xAARRGGBB). Each such step adds its own coloured orb;
  /// null on ordinary locating steps (one place, chosen once).
  final String? feelingName;
  final int? feelingColour;
  /// How this step looks in Inner Lands (area, mist, guide, breath,
  /// bubble...), only where it differs from the meditation's look.
  final StepLook look;
  /// A drawing step's options: start with eyes closed; start from an
  /// earlier drawing of this session (its number) to carry it on.
  final bool paintEyesClosed;
  final int? paintStartFrom;

  /// Inner Lands' words for this step, where they differ (e.g. the mist
  /// travelling where Mind Art draws an outline).
  final String? innerLandsDescription;
  /// Inner Lands on Paper: its words where they speak of light, mist or
  /// glass (e.g. "the colour" for "the light").
  final String? paperDescription;
  /// Inner Lands in Deep Blue: its words where they speak of stars or sky
  /// (e.g. rising "until it reaches the surface").
  final String? waterDescription;
  /// Inner Lands on Paper: its own recording (e.g. the Paper words read),
  /// if it has one; otherwise [audioLocation] plays.
  final String? paperAudioLocation;
  /// Inner Lands' Deep Blue: its own recording (its words read), if it has one.
  final String? waterAudioLocation;

  /// The recording to play in the look in use.
  String audioFor({required bool paper, bool water = false}) {
    if (paper && (paperAudioLocation?.isNotEmpty ?? false)) return paperAudioLocation!;
    if (water && (waterAudioLocation?.isNotEmpty ?? false)) return waterAudioLocation!;
    return audioLocation;
  }

  const MeditationSegment({
    required this.id,
    required this.title,
    required this.description,
    required this.segmentType,
    required this.drawingIndex,
    required this.drawingName,
    required this.audioLocation,
    required this.duration,
    required this.graphic,
    this.feelingName,
    this.feelingColour,
    this.look = StepLook.none,
    this.innerLandsDescription,
    this.paperDescription,
    this.paperAudioLocation,
    this.waterAudioLocation,
    this.waterDescription,
    this.paintEyesClosed = false,
    this.paintStartFrom,
    this.waitsForTap = false,
    this.paintTemplate,
    this.paintShowThrough,
    this.paintScene,
  });

  factory MeditationSegment.fromJson(Map<String, dynamic> json) {
    return MeditationSegment(
      id: json['id'] ?? 0,
      title: json['title'] ?? '',
      description: json['description'] ?? '',
      segmentType: SegmentType.fromString(json['segmentName'] ?? '') ?? SegmentType.reading,
      drawingIndex: json['drawingIndex'] ?? 0,
      drawingName: json['drawingName'] ?? '',
      audioLocation: json['audioLocation'] ?? '',
      duration: json['duration'] ?? 0,
      graphic: SegmentGraphic.fromJson(json['graphic'] ?? {}),
      feelingName: (json['feeling'] as Map?)?['name'] as String?,
      feelingColour: _colour((json['feeling'] as Map?)?['colour'] as String?),
      look: StepLook.fromJson(json['look']),
      innerLandsDescription: json['innerLandsDescription'] as String?,
      paperDescription: json['paperDescription'] as String?,
      paperAudioLocation: json['paperAudioLocation'] as String?,
      waterAudioLocation: json['waterAudioLocation'] as String?,
      waterDescription: json['waterDescription'] as String?,
      paintEyesClosed: (json['paint'] as Map?)?['eyesClosed'] as bool? ?? false,
      paintStartFrom: (json['paint'] as Map?)?['startFrom'] as int?,
      waitsForTap: json['advance'] == 'tap',
      paintTemplate: (json['paint'] as Map?)?['template'] as String?,
      paintShowThrough: (json['paint'] as Map?)?['showThrough'] as int?,
      paintScene: (json['paint'] as Map?)?['scene'] as String?,
    );
  }

  /// '#RRGGBB' -> 0xFFRRGGBB.
  static int? _colour(String? hex) {
    if (hex == null || !hex.startsWith('#') || hex.length != 7) return null;
    final v = int.tryParse(hex.substring(1), radix: 16);
    return v == null ? null : 0xFF000000 | v;
  }

  /// Places a feeling's coloured orb (see [feelingName]).
  bool get placesFeeling => segmentType == SegmentType.locating && (feelingName != null || feelingColour != null);

  /// Whether this segment requires user to draw
  bool get isRecordingSegment => segmentType == SegmentType.recording;
}
