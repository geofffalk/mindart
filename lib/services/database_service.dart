import 'dart:typed_data';
import 'package:sqflite/sqflite.dart';
import 'package:path/path.dart';
import '../models/saved_session.dart';

/// Database service for saving and loading meditation sessions
class DatabaseService {
  /// drawing1..drawing10 columns per entry.
  static const _maxDrawings = 10;

  static const String _databaseName = 'mindart_sessions.db';
  static const int _databaseVersion = 5;
  static const String _tableName = 'sessions';
  static const String _notesTable = 'voice_notes';

  /// For tests: another database factory (e.g. ffi) and file.
  final DatabaseFactory? _factory;
  final String? _path;

  DatabaseService({DatabaseFactory? factory, String? path})
      : _factory = factory,
        _path = path;

  Database? _database;

  /// Get the database, initializing if necessary
  Future<Database> get database async {
    _database ??= await _initDatabase();
    return _database!;
  }

  Future<Database> _initDatabase() async {
    final path = _path ?? join(await getDatabasesPath(), _databaseName);
    final options = OpenDatabaseOptions(
      version: _databaseVersion,
      onCreate: _onCreate,
      onUpgrade: _onUpgrade,
    );
    return (_factory ?? databaseFactory).openDatabase(path, options: options);
  }

  Future<void> _onCreate(Database db, int version) async {
    await db.execute('''
      CREATE TABLE $_tableName (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        meditation_id INTEGER NOT NULL,
        meditation_title TEXT NOT NULL,
        session_time INTEGER NOT NULL,
        location_x INTEGER,
        location_y INTEGER,
        ${[for (var i = 1; i <= 10; i++) 'drawing$i BLOB, drawing${i}_label TEXT,'].join('\n        ')}
        ${[for (var i = 1; i <= 10; i++) 'audio$i BLOB,'].join('\n        ')}
        source_session_time INTEGER,
        source_drawing_index INTEGER,
        sheet_colour INTEGER
      )
    ''');
    await _createNotes(db);
  }

  /// Voice notes: any number per drawing (drawing_index is 1-based, like
  /// the drawingN columns), in the order recorded.
  static Future<void> _createNotes(DatabaseExecutor db) async {
    await db.execute('''
      CREATE TABLE $_notesTable (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        session_time INTEGER NOT NULL,
        drawing_index INTEGER NOT NULL,
        position INTEGER NOT NULL,
        audio BLOB NOT NULL
      )
    ''');
    await db.execute('CREATE INDEX ${_notesTable}_session ON $_notesTable(session_time)');
  }

  Future<void> _onUpgrade(Database db, int oldVersion, int newVersion) async {
    if (oldVersion < 2) {
      // Add audio columns for version 2
      for (int i = 1; i <= 10; i++) {
        await db.execute('ALTER TABLE $_tableName ADD COLUMN audio$i BLOB');
      }
    }
    if (oldVersion < 3) {
      // AI-enhanced images name the drawing they were made from
      await db.execute('ALTER TABLE $_tableName ADD COLUMN source_session_time INTEGER');
      await db.execute('ALTER TABLE $_tableName ADD COLUMN source_drawing_index INTEGER');
    }
    if (oldVersion < 5) {
      // the sheet colour the drawings were made on (Inner Lands' looks)
      await db.execute('ALTER TABLE $_tableName ADD COLUMN sheet_colour INTEGER');
    }
    if (oldVersion < 4) {
      // several voice notes per drawing: the one note each drawing had is
      // copied into the new table (the old columns are left as they were)
      await _createNotes(db);
      for (var i = 1; i <= 10; i++) {
        await db.execute('''
          INSERT INTO $_notesTable (session_time, drawing_index, position, audio)
          SELECT session_time, $i, 0, audio$i FROM $_tableName
          WHERE audio$i IS NOT NULL AND length(audio$i) > 0
        ''');
      }
    }
  }

  /// Every note of the given entries (all entries if null), grouped by
  /// entry and drawing (0-based).
  Future<Map<int, List<List<Uint8List>>>> _notes(DatabaseExecutor db, [int? sessionTime]) async {
    final rows = await db.query(
      _notesTable,
      columns: ['session_time', 'drawing_index', 'audio'],
      where: sessionTime == null ? null : 'session_time = ?',
      whereArgs: sessionTime == null ? null : [sessionTime],
      orderBy: 'session_time, drawing_index, position, id',
    );
    final out = <int, List<List<Uint8List>>>{};
    for (final r in rows) {
      final slots = out.putIfAbsent(r['session_time'] as int, () => []);
      final i = (r['drawing_index'] as int) - 1;
      while (slots.length <= i) {
        slots.add([]);
      }
      slots[i].add(r['audio'] as Uint8List);
    }
    return out;
  }

  /// Replaces the voice notes of one drawing (1-based [drawingIndex]).
  Future<void> _replaceNotes(DatabaseExecutor db, int sessionTime, int drawingIndex, List<Uint8List> notes) async {
    await db.delete(_notesTable,
        where: 'session_time = ? AND drawing_index = ?', whereArgs: [sessionTime, drawingIndex]);
    for (var p = 0; p < notes.length; p++) {
      await db.insert(_notesTable, {
        'session_time': sessionTime,
        'drawing_index': drawingIndex,
        'position': p,
        'audio': notes[p],
      });
    }
  }

  /// Adds one voice note to a drawing (1-based [drawingIndex]), after its others.
  Future<void> addVoiceNote(int sessionTime, int drawingIndex, Uint8List audio) async {
    final db = await database;
    final last = await db.rawQuery(
      'SELECT MAX(position) AS p FROM $_notesTable WHERE session_time = ? AND drawing_index = ?',
      [sessionTime, drawingIndex],
    );
    final p = last.first['p'] as int?;
    await db.insert(_notesTable, {
      'session_time': sessionTime,
      'drawing_index': drawingIndex,
      'position': p == null ? 0 : p + 1,
      'audio': audio,
    });
  }

  /// Save or update a session (its drawings; notes are saved per drawing)
  Future<int> saveSession(SavedSession session) async {
    final db = await database;
    final values = session.toMap();

    if (session.id != null) {
      await db.update(_tableName, values, where: 'id = ?', whereArgs: [session.id]);
      return session.id!;
    }
    final existing = await db.query(_tableName, where: 'session_time = ?', whereArgs: [session.sessionTime]);
    if (existing.isNotEmpty) {
      final id = existing.first['id'] as int;
      await db.update(_tableName, values, where: 'id = ?', whereArgs: [id]);
      return id;
    }
    return db.insert(_tableName, values);
  }

  /// Renames one drawing of a session (Inner Beasties: a worry monster
  /// given its name after it was drawn).
  Future<void> setDrawingLabel(int sessionTime, int drawingIndex, String label) async {
    final db = await database;
    await db.update(_tableName, {'drawing${drawingIndex}_label': label}, where: 'session_time = ?', whereArgs: [sessionTime]);
  }

  /// Save a drawing to an existing session. [voiceNotes], when given,
  /// replace the drawing's notes (an empty list removes them).
  Future<void> saveDrawing({
    required int meditationId,
    required String meditationTitle,
    required int sessionTime,
    required int drawingIndex,
    required String? drawingName,
    required Uint8List drawing,
    List<Uint8List>? voiceNotes,
    /// Also rename an existing entry (a free drawing given a new title).
    bool updateTitle = false,
    /// The sheet's colour it was drawn on (ARGB), shown behind it in a look
    /// whose sheet differs.
    int? sheetColour,
  }) async {
    final db = await database;
    await db.transaction((txn) async {
      final values = <String, dynamic>{
        'drawing$drawingIndex': drawing,
        'drawing${drawingIndex}_label': drawingName,
        if (sheetColour != null) 'sheet_colour': sheetColour,
      };
      final existing = await txn.query(_tableName, where: 'session_time = ?', whereArgs: [sessionTime]);
      if (existing.isNotEmpty) {
        if (updateTitle) values['meditation_title'] = meditationTitle;
        await txn.update(_tableName, values, where: 'session_time = ?', whereArgs: [sessionTime]);
      } else {
        values['meditation_id'] = meditationId;
        values['meditation_title'] = meditationTitle;
        values['session_time'] = sessionTime;
        await txn.insert(_tableName, values);
      }
      if (voiceNotes != null) await _replaceNotes(txn, sessionTime, drawingIndex, voiceNotes);
    });
  }

  /// Keeps an AI-enhanced image in the Journal, linked to the drawing it
  /// came from (which is left as it was). A drawing has one AI entry: each
  /// image kept from it is added there as the next version (up to 10; then
  /// a new entry starts). Returns the entry's sessionTime.
  Future<int> saveAiImage({
    required String title,
    required Uint8List image,
    required int sourceSessionTime,
    required int sourceDrawingIndex,
    String? label,
    int? sessionTime,
    List<Uint8List> voiceNotes = const [],
    /// Update the newest version instead of adding one (the same enhanced
    /// drawing saved again).
    bool replaceLast = false,
  }) async {
    final db = await database;
    var time = sessionTime ?? DateTime.now().millisecondsSinceEpoch;
    return db.transaction((txn) async {
      // a later version of the same drawing's AI image: into its entry
      final rows = await txn.query(_tableName,
          where: 'meditation_id = ? AND source_session_time = ? AND source_drawing_index = ?',
          whereArgs: [SavedSession.aiImageId, sourceSessionTime, sourceDrawingIndex],
          orderBy: 'session_time DESC',
          limit: 1);
      if (rows.isNotEmpty) {
        final row = rows.first;
        final used = [for (var i = 1; i <= _maxDrawings; i++) if (row['drawing$i'] != null) i];
        final next = replaceLast && used.isNotEmpty ? used.last : (used.isEmpty ? 0 : used.last) + 1;
        if (next <= _maxDrawings) {
          final at = row['session_time'] as int;
          await txn.update(_tableName, {'drawing$next': image, 'drawing${next}_label': label ?? title},
              where: 'session_time = ?', whereArgs: [at]);
          await _replaceNotes(txn, at, next, voiceNotes);
          return at;
        }
      }
      // session times identify entries: never reuse one
      while ((await txn.query(_tableName, where: 'session_time = ?', whereArgs: [time])).isNotEmpty) {
        time++;
      }
      await txn.insert(_tableName, {
        'meditation_id': SavedSession.aiImageId,
        'meditation_title': title,
        'session_time': time,
        'drawing1': image,
        'drawing1_label': label ?? title,
        'source_session_time': sourceSessionTime,
        'source_drawing_index': sourceDrawingIndex,
      });
      await _replaceNotes(txn, time, 1, voiceNotes);
      return time;
    });
  }

  /// The newest AI image kept from a drawing (1-based [drawingIndex]), if any:
  /// the last version in its newest AI entry.
  Future<Uint8List?> latestAiImageFor(int sessionTime, int drawingIndex) async {
    final db = await database;
    final rows = await db.query(
      _tableName,
      columns: [for (var i = 1; i <= _maxDrawings; i++) 'drawing$i'],
      where: 'meditation_id = ? AND source_session_time = ? AND source_drawing_index = ?',
      whereArgs: [SavedSession.aiImageId, sessionTime, drawingIndex],
      orderBy: 'session_time DESC',
      limit: 1,
    );
    if (rows.isEmpty) return null;
    for (var i = _maxDrawings; i >= 1; i--) {
      final d = rows.first['drawing$i'] as Uint8List?;
      if (d != null) return d;
    }
    return null;
  }

  List<SavedSession> _withNotes(List<Map<String, Object?>> rows, Map<int, List<List<Uint8List>>> notes) => [
        for (final row in rows) SavedSession.fromMap(row, voiceNotes: notes[row['session_time']] ?? const []),
      ];

  /// Get all saved sessions
  Future<List<SavedSession>> getAllSessions() async {
    final db = await database;
    final results = await db.query(_tableName, orderBy: 'session_time DESC');
    return _withNotes(results, await _notes(db));
  }

  /// Get sessions for a specific meditation
  Future<List<SavedSession>> getSessionsForMeditation(int meditationId) async {
    final db = await database;
    final results = await db.query(
      _tableName,
      where: 'meditation_id = ?',
      whereArgs: [meditationId],
      orderBy: 'session_time DESC',
    );
    return _withNotes(results, await _notes(db));
  }

  /// Get a specific session
  Future<SavedSession?> getSession(int sessionTime) async {
    final db = await database;
    final results = await db.query(_tableName, where: 'session_time = ?', whereArgs: [sessionTime]);
    if (results.isEmpty) return null;
    return _withNotes(results, await _notes(db, sessionTime)).first;
  }

  /// Takes one drawing out of a session (Inner Beasties' My book); with
  /// none left, the session goes.
  Future<void> deleteDrawing(int sessionTime, int drawingIndex) async {
    final db = await database;
    await db.update(_tableName, {'drawing$drawingIndex': null, 'drawing${drawingIndex}_label': null},
        where: 'session_time = ?', whereArgs: [sessionTime]);
    final left = await getSession(sessionTime);
    if (left == null || left.drawings.every((d) => d == null)) await deleteSession(sessionTime);
  }

  /// Delete a session, with its voice notes
  Future<bool> deleteSession(int sessionTime) async {
    final db = await database;
    return db.transaction((txn) async {
      await txn.delete(_notesTable, where: 'session_time = ?', whereArgs: [sessionTime]);
      final count = await txn.delete(_tableName, where: 'session_time = ?', whereArgs: [sessionTime]);
      return count > 0;
    });
  }

  /// Close the database
  Future<void> close() async {
    final db = _database;
    if (db != null) {
      await db.close();
      _database = null;
    }
  }
}
