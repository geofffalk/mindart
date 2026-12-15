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
  /// A locating step that places a feeling (Explore's Body Map): its name
  /// and colour (0xAARRGGBB). Each such step adds its own coloured orb;
  /// null on ordinary locating steps (one place, chosen once).
  final String? feelingName;
  final int? feelingColour;
  /// Colour Breathing: where the breathing guide (a mist orb) is on this
  /// step: 'centre' or 'corner'; null = none.
  final String? breathGuide;
  /// Colour Breathing: 'choose' = hold the guide to pick the soothing
  /// colour; 'flow' = the breath carries it in to the chosen place.
  final String? colourBreath;
  /// Tension and Release: 'tense' or 'release' the area this step fills.
  final String? tension;
  /// Balloon: 'hold' = the worry's drawing in a glass bubble, swiped up to
  /// let go; 'away' = it rises into the stars (let go now if it wasn't).
  final String? balloon;
  /// A part narrower than this step's Body Scan area (RegionColours.partBands).
  final String? bodyPart;
  /// Inner Lands' words for this step, where they differ (e.g. the mist
  /// travelling where Mind Art draws an outline).
  final String? innerLandsDescription;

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
    this.breathGuide,
    this.colourBreath,
    this.tension,
    this.balloon,
    this.bodyPart,
    this.innerLandsDescription,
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
      breathGuide: json['breathGuide'] as String?,
      colourBreath: json['colourBreath'] as String?,
      tension: json['tension'] as String?,
      balloon: json['balloon'] as String?,
      bodyPart: json['part'] as String?,
      innerLandsDescription: json['innerLandsDescription'] as String?,
    );
  }

  /// '#RRGGBB' -> 0xFFRRGGBB.
  static int? _colour(String? hex) {
    if (hex == null || !hex.startsWith('#') || hex.length != 7) return null;
    final v = int.tryParse(hex.substring(1), radix: 16);
    return v == null ? null : 0xFF000000 | v;
  }

  /// Places a feeling's coloured orb (see [feelingName]).
  bool get placesFeeling => segmentType == SegmentType.locating && feelingColour != null;

  /// Whether this segment requires user to draw
  bool get isRecordingSegment => segmentType == SegmentType.recording;
}
