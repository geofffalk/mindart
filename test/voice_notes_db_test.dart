import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:mindart_flutter/models/saved_session.dart';
import 'package:mindart_flutter/services/database_service.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

Uint8List _b(int n) => Uint8List.fromList(List.filled(4, n));

void main() {
  sqfliteFfiInit();
  final factory = databaseFactoryFfi;
  late Directory dir;
  setUp(() => dir = Directory.systemTemp.createTempSync('notes'));
  tearDown(() => dir.deleteSync(recursive: true));

  test('upgrading a version 3 database keeps every voice note', () async {
    final path = '${dir.path}/old.db';
    // as the app's database was before several notes (one audioN per drawing)
    final old = await factory.openDatabase(path,
        options: OpenDatabaseOptions(
          version: 3,
          onCreate: (db, _) => db.execute('''
            CREATE TABLE sessions (
              id INTEGER PRIMARY KEY AUTOINCREMENT, meditation_id INTEGER NOT NULL,
              meditation_title TEXT NOT NULL, session_time INTEGER NOT NULL,
              location_x INTEGER, location_y INTEGER,
              ${[for (var i = 1; i <= 10; i++) 'drawing$i BLOB, drawing${i}_label TEXT, audio$i BLOB,'].join(' ')}
              source_session_time INTEGER, source_drawing_index INTEGER)'''),
        ));
    await old.insert('sessions', {
      'meditation_id': 2,
      'meditation_title': 'Body Scan - Long',
      'session_time': 100,
      'drawing1': _b(1),
      'audio1': _b(11),
      'drawing3': _b(3),
      'audio3': _b(33),
    });
    await old.insert('sessions', {'meditation_id': -1, 'meditation_title': 'Mine', 'session_time': 200, 'drawing1': _b(2)});
    await old.close();

    final db = DatabaseService(factory: factory, path: path);
    final all = await db.getAllSessions();
    final med = all.firstWhere((s) => s.sessionTime == 100);
    expect(med.notesFor(0), [_b(11)]);
    expect(med.notesFor(1), isEmpty);
    expect(med.notesFor(2), [_b(33)]);
    expect(all.firstWhere((s) => s.sessionTime == 200).hasVoiceNotes, isFalse);
    await db.close();
  });

  test('several notes per drawing: replace, add, delete with the entry', () async {
    final db = DatabaseService(factory: factory, path: '${dir.path}/new.db');
    await db.saveDrawing(
      meditationId: SavedSession.freeDrawingId,
      meditationTitle: 'Mine',
      sessionTime: 5,
      drawingIndex: 1,
      drawingName: 'Mine',
      drawing: _b(1),
      voiceNotes: [_b(1), _b(2)],
    );
    expect((await db.getSession(5))!.notesFor(0), [_b(1), _b(2)]);

    await db.addVoiceNote(5, 1, _b(3)); // e.g. recorded in Enhance
    expect((await db.getSession(5))!.notesFor(0), [_b(1), _b(2), _b(3)]);

    // saving again without notes leaves them; with a list replaces them
    await db.saveDrawing(
        meditationId: -1, meditationTitle: 'Mine', sessionTime: 5, drawingIndex: 1, drawingName: 'Mine', drawing: _b(9));
    expect((await db.getSession(5))!.notesFor(0), hasLength(3));
    await db.saveDrawing(
        meditationId: -1,
        meditationTitle: 'Mine',
        sessionTime: 5,
        drawingIndex: 1,
        drawingName: 'Mine',
        drawing: _b(9),
        voiceNotes: [_b(3)]);
    expect((await db.getSession(5))!.notesFor(0), [_b(3)]);

    final ai = await db.saveAiImage(
        title: 'Mine', image: _b(7), sourceSessionTime: 5, sourceDrawingIndex: 1, sessionTime: 5, voiceNotes: [_b(4)]);
    expect(ai, 6); // never reuses an entry's time
    expect((await db.getSession(ai))!.notesFor(0), [_b(4)]);

    await db.deleteSession(5);
    expect(await db.getSession(5), isNull);
    expect((await db.getSession(ai))!.notesFor(0), [_b(4)]); // the AI image keeps its own
    await db.close();
  });
}
