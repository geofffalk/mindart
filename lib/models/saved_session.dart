import '../services/meditation_service.dart';
import 'dart:typed_data';

/// A saved meditation session with drawings
class SavedSession {
  final int? id;
  final int meditationId;

  /// The meditation id of a free drawing (from the Draw tab): a journal entry
  /// of its own, not from a meditation. Only these can be edited later.
  static const freeDrawingId = -1;
  bool get isFreeDrawing => meditationId == freeDrawingId;

  /// The meditation id of an AI-enhanced image: a new entry made from one
  /// of the person's drawings (which itself is never changed).
  static const aiImageId = -2;
  bool get isAiImage => meditationId == aiImageId;

  /// The meditation id of a story video (or picture post) saved to the
  /// Journal from the story maker: an entry of its own, its cover as its
  /// picture (the video itself in [StoryStore]).
  static const storyId = -3;
  bool get isStory => meditationId == storyId;

  /// A drawing of the person's own making (free, AI-enhanced or a story
  /// made from them), as opposed to a meditation session: the Journal's
  /// "Drawings".
  bool get isDrawingEntry => isFreeDrawing || isAiImage || isStory;

  /// The name shown to people: the meditation's name in the index (e.g.
  /// "Quick Scan" for "Relaxation - Short"), else its title without the
  /// version; a free drawing's own title.
  String get displayTitle {
    if (isFreeDrawing || isAiImage || isStory) return meditationTitle;
    return MeditationService.loaded?.byId(meditationId)?.name ?? meditationTitle.split(' - ').first.trim();
  }

  final String meditationTitle;
  final int sessionTime;
  final List<Uint8List?> drawings;
  final List<String?> drawingLabels;
  /// Voice notes of each drawing (same indexes as [drawings]), oldest first.
  final List<List<Uint8List>> voiceNotes;

  /// The notes of drawing [index] (0-based).
  List<Uint8List> notesFor(int index) => index < voiceNotes.length ? voiceNotes[index] : const [];

  bool get hasVoiceNotes => voiceNotes.any((n) => n.isNotEmpty);
  final int? locationX;
  final int? locationY;

  /// An AI image's source: the entry and drawing (1-based) it was made from.
  final int? sourceSessionTime;
  final int? sourceDrawingIndex;

  const SavedSession({
    this.id,
    required this.meditationId,
    required this.meditationTitle,
    required this.sessionTime,
    this.drawings = const [],
    this.drawingLabels = const [],
    this.voiceNotes = const [],
    this.locationX,
    this.locationY,
    this.sourceSessionTime,
    this.sourceDrawingIndex,
    this.sheetColour,
  });

  /// The colour of the sheet its drawings were made on (ARGB); null for
  /// entries from before it was kept (Inner Lands: the dark Space sheet).
  final int? sheetColour;

  /// Create from database row
  /// From a database row; voice notes live in their own table.
  factory SavedSession.fromMap(Map<String, dynamic> map, {List<List<Uint8List>> voiceNotes = const []}) {
    final drawings = <Uint8List?>[];
    final labels = <String?>[];

    for (int i = 1; i <= 10; i++) {
      drawings.add(map['drawing$i'] as Uint8List?);
      labels.add(map['drawing${i}_label'] as String?);
    }

    return SavedSession(
      id: map['id'] as int?,
      meditationId: map['meditation_id'] as int,
      meditationTitle: map['meditation_title'] as String,
      sessionTime: map['session_time'] as int,
      drawings: drawings,
      drawingLabels: labels,
      voiceNotes: voiceNotes,
      locationX: map['location_x'] as int?,
      locationY: map['location_y'] as int?,
      sourceSessionTime: map['source_session_time'] as int?,
      sourceDrawingIndex: map['source_drawing_index'] as int?,
      sheetColour: map['sheet_colour'] as int?,
    );
  }

  /// Convert to database map for saving
  Map<String, dynamic> toMap() {
    final map = <String, dynamic>{
      'meditation_id': meditationId,
      'meditation_title': meditationTitle,
      'session_time': sessionTime,
      'location_x': locationX,
      'location_y': locationY,
      'source_session_time': sourceSessionTime,
      'source_drawing_index': sourceDrawingIndex,
      'sheet_colour': sheetColour,
    };

    for (int i = 0; i < drawings.length && i < 10; i++) {
      map['drawing${i + 1}'] = drawings[i];
      if (i < drawingLabels.length) {
        map['drawing${i + 1}_label'] = drawingLabels[i];
      }
    }

    return map;
  }

  /// Get formatted date from session time (Unix timestamp)
  DateTime get sessionDate => DateTime.fromMillisecondsSinceEpoch(sessionTime);

  /// Get list of non-null drawings
  List<Uint8List> get validDrawings => 
    drawings.where((d) => d != null).cast<Uint8List>().toList();

  /// Number of drawings in this session
  int get drawingCount => validDrawings.length;

  /// Copy with an updated drawing (and, if given, its voice notes)
  SavedSession copyWithDrawing(int index, Uint8List drawing, String? label, {List<Uint8List>? voiceNotes}) {
    final newDrawings = List<Uint8List?>.from(drawings);
    final newLabels = List<String?>.from(drawingLabels);
    final newNotes = [for (final n in this.voiceNotes) List<Uint8List>.from(n)];

    while (newDrawings.length <= index) {
      newDrawings.add(null);
      newLabels.add(null);
    }
    while (newNotes.length <= index) {
      newNotes.add([]);
    }

    newDrawings[index] = drawing;
    if (label != null) newLabels[index] = label;
    if (voiceNotes != null) newNotes[index] = List.of(voiceNotes);
    
    return SavedSession(
      id: id,
      meditationId: meditationId,
      meditationTitle: meditationTitle,
      sessionTime: sessionTime,
      drawings: newDrawings,
      drawingLabels: newLabels,
      voiceNotes: newNotes,
      locationX: locationX,
      locationY: locationY,
      sourceSessionTime: sourceSessionTime,
      sourceDrawingIndex: sourceDrawingIndex,
    );
  }
}
