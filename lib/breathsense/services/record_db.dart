import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';

import '../models/minute.dart';
import 'profiles.dart';

/// The long-term record on the phone (THERAPY_PROPOSAL.md 5.1): the glasses' minute log, still checks, coach events,
/// check-ins, daily tags and marked periods. Minute rows are kept 90 days; everything else for good. Phone only, with
/// export/import (decided 22 Nov 2026).
/// One database per profile (record_<profile id>.db): each person's history stays separate on a shared phone.
class RecordDb {
  static Future<Database>? _db;
  static String? _dbProfile;
  static const minuteDays = 90;

  /// The active profile's database. Opened once, however many ask at the same moment; after a change of profile the old
  /// one closes a little later, so whatever was still being written to it finishes.
  static Future<Database> get db {
    final profile = Profiles.instance.active.id;
    if (_db != null && _dbProfile == profile) return _db!;
    final old = _db;
    if (old != null) Timer(const Duration(seconds: 5), () async => (await old).close());
    _dbProfile = profile;
    return _db = _open(profile);
  }

  static Future<Database> _open(String profile) async {
    final dir = await getApplicationDocumentsDirectory();
    return openDatabase(p.join(dir.path, 'record_$profile.db'), version: 1, onCreate: (d, _) async {
      // dev: which glasses' log ("<chip id>.<epoch>"): a new board, or a log that restarted, counts seq from 0 again
      await d.execute('''CREATE TABLE minutes(dev TEXT, seq INTEGER, unix INTEGER, boot INTEGER, up_min INTEGER,
        worn_s INTEGER, flags INTEGER, hr INTEGER, rmssd INTEGER, br10 INTEGER, ex10 INTEGER, ie10 INTEGER,
        stress INTEGER, heart_stress INTEGER, coherence INTEGER, activity INTEGER, talk_s INTEGER, holds INTEGER,
        sighs INTEGER, prompts INTEGER, followed INTEGER, spo2 INTEGER, PRIMARY KEY(dev, seq))''');
      await d.execute('CREATE INDEX minutes_unix ON minutes(unix)');
      await d.execute('CREATE TABLE boots(dev TEXT, boot INTEGER, base INTEGER, last_seq INTEGER, PRIMARY KEY(dev, boot))');
      await d.execute('''CREATE TABLE still(id INTEGER PRIMARY KEY AUTOINCREMENT, unix INTEGER, result INTEGER,
        rmssd REAL, hr REAL, br REAL)''');
      await d.execute('''CREATE TABLE events(id INTEGER PRIMARY KEY AUTOINCREMENT, unix INTEGER, type TEXT,
        a INTEGER, b INTEGER, c INTEGER, d INTEGER, e INTEGER)''');
      await d.execute('''CREATE TABLE checkins(id INTEGER PRIMARY KEY AUTOINCREMENT, unix INTEGER, episode_unix INTEGER,
        answer TEXT)''');
      await d.execute('''CREATE TABLE tags(day TEXT PRIMARY KEY, sleep INTEGER, caffeine INTEGER, alcohol INTEGER,
        exercise INTEGER, note TEXT)''');
      await d.execute('''CREATE TABLE periods(id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT, start_unix INTEGER,
        end_unix INTEGER, report_id TEXT)''');
      await d.execute('CREATE TABLE kv(k TEXT PRIMARY KEY, v TEXT)');
    });
  }

  // ---------------------------------------------------------------- minutes
  static Future<void> addMinutes(String dev, List<MinuteRow> rows) async {
    if (rows.isEmpty) return;
    final d = await db;
    final batch = d.batch();
    for (final r in rows) {
      batch.insert('minutes', {'dev': dev, ...r.toDb()}, conflictAlgorithm: ConflictAlgorithm.replace);
    }
    await batch.commit(noResult: true);
    await _fillTimes(d);
  }

  /// The glasses' clock for a boot (T reply): base = unix time at that boot's start. Minutes logged before the phone
  /// set the clock get their time from it
  static Future<void> setBootBase(String dev, int boot, int base) async {
    final d = await db;
    final r = await d.rawQuery('SELECT IFNULL(MAX(seq), -1) AS m FROM minutes WHERE dev = ? AND boot != ?', [dev, boot]);
    await d.insert('boots', {'dev': dev, 'boot': boot, 'base': base, 'last_seq': (r.first['m'] as int?) ?? -1},
        conflictAlgorithm: ConflictAlgorithm.replace);
    await _fillTimes(d);
  }

  static Future<void> _fillTimes(Database d) async {
    final boots = await d.query('boots');
    for (final b in boots) {
      await d.rawUpdate('UPDATE minutes SET unix = ? + up_min * 60 WHERE dev = ? AND boot = ? AND unix = 0 AND seq > ?',
          [b['base'], b['dev'], b['boot'], b['last_seq']]);
    }
  }

  static Future<int> lastSeq(String dev) async {
    final d = await db;
    final r = await d.rawQuery('SELECT MAX(seq) AS m FROM minutes WHERE dev = ?', [dev]);
    return (r.first['m'] as int?) ?? -1;
  }

  static Future<List<MinuteRow>> minutes(DateTime from, DateTime to) async {
    final d = await db;
    final rows = await d.query('minutes',
        where: 'unix >= ? AND unix < ?',
        whereArgs: [from.millisecondsSinceEpoch ~/ 1000, to.millisecondsSinceEpoch ~/ 1000],
        orderBy: 'unix');
    return rows.map(MinuteRow.fromDb).toList();
  }

  static Future<int> undatedMinutes() async {
    final d = await db;
    final r = await d.rawQuery('SELECT COUNT(*) AS n FROM minutes WHERE unix = 0');
    return (r.first['n'] as int?) ?? 0;
  }

  static Future<DateTime?> firstDay() async {
    final d = await db;
    final r = await d.rawQuery('SELECT MIN(unix) AS m FROM minutes WHERE unix > 0');
    final m = r.first['m'] as int?;
    return m == null ? null : DateTime.fromMillisecondsSinceEpoch(m * 1000);
  }

  static Future<void> prune() async {
    final d = await db;
    final cut = DateTime.now().subtract(const Duration(days: minuteDays)).millisecondsSinceEpoch ~/ 1000;
    await d.delete('minutes', where: 'unix > 0 AND unix < ?', whereArgs: [cut]);
  }

  // ---------------------------------------------------------------- still checks, events, check-ins
  static Future<void> addStill(int result, double rmssd, double hr, double br) async {
    final d = await db;
    await d.insert('still', {'unix': _now(), 'result': result, 'rmssd': rmssd, 'hr': hr, 'br': br});
  }

  static Future<List<Map<String, Object?>>> still(DateTime from, DateTime to) async {
    final d = await db;
    return d.query('still', where: 'unix >= ? AND unix < ? AND result = 1', whereArgs: [_s(from), _s(to)], orderBy: 'unix');
  }

  static Future<void> addEvent(String type, List<int> v) async {
    final d = await db;
    final m = <String, Object?>{'unix': _now(), 'type': type};
    const keys = ['a', 'b', 'c', 'd', 'e'];
    for (var i = 0; i < 5; i++) {
      m[keys[i]] = i < v.length ? v[i] : 0;
    }
    await d.insert('events', m);
  }

  static Future<List<Map<String, Object?>>> events(DateTime from, DateTime to, {String? type}) async {
    final d = await db;
    return d.query('events',
        where: type == null ? 'unix >= ? AND unix < ?' : 'unix >= ? AND unix < ? AND type = ?',
        whereArgs: type == null ? [_s(from), _s(to)] : [_s(from), _s(to), type],
        orderBy: 'unix');
  }

  static Future<void> addCheckin(int episodeUnix, String answer) async {
    final d = await db;
    await d.insert('checkins', {'unix': _now(), 'episode_unix': episodeUnix, 'answer': answer});
  }

  /// "Not me": remove a stretch from this person's record (someone else wore the glasses)
  static Future<int> deleteMinutes(DateTime from, DateTime to) async {
    final d = await db;
    return d.delete('minutes', where: 'unix >= ? AND unix < ?', whereArgs: [_s(from), _s(to)]);
  }

  static Future<List<Map<String, Object?>>> checkins(DateTime from, DateTime to) async {
    final d = await db;
    return d.query('checkins', where: 'episode_unix >= ? AND episode_unix < ?', whereArgs: [_s(from), _s(to)]);
  }

  static Future<int> checkinsOn(DateTime day) async {
    final d = await db;
    final from = DateTime(day.year, day.month, day.day);
    final r = await d.rawQuery('SELECT COUNT(*) AS n FROM checkins WHERE unix >= ? AND unix < ?',
        [_s(from), _s(from.add(const Duration(days: 1)))]);
    return (r.first['n'] as int?) ?? 0;
  }

  // ---------------------------------------------------------------- tags
  static String dayKey(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  static Future<DayTags?> tags(DateTime day) async {
    final d = await db;
    final r = await d.query('tags', where: 'day = ?', whereArgs: [dayKey(day)]);
    return r.isEmpty ? null : DayTags.fromDb(r.first);
  }

  static Future<Map<String, DayTags>> tagsBetween(DateTime from, DateTime to) async {
    final d = await db;
    final r = await d.query('tags', where: 'day >= ? AND day < ?', whereArgs: [dayKey(from), dayKey(to)]);
    return {for (final m in r) m['day'] as String: DayTags.fromDb(m)};
  }

  static Future<void> setTags(DateTime day, DayTags t) async {
    final d = await db;
    await d.insert('tags', {'day': dayKey(day), ...t.toDb()}, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  // ---------------------------------------------------------------- marked periods
  static Future<int> addPeriod(String name, DateTime start, DateTime? end, {String? reportId}) async {
    final d = await db;
    return d.insert('periods',
        {'name': name, 'start_unix': _s(start), 'end_unix': end == null ? null : _s(end), 'report_id': reportId});
  }

  static Future<void> endPeriod(int id, DateTime end, {String? reportId}) async {
    final d = await db;
    await d.update('periods', {'end_unix': _s(end), if (reportId != null) 'report_id': reportId}, where: 'id = ?', whereArgs: [id]);
  }

  static Future<void> renamePeriod(int id, String name) async {
    final d = await db;
    await d.update('periods', {'name': name}, where: 'id = ?', whereArgs: [id]);
  }

  static Future<void> deletePeriod(int id) async {
    final d = await db;
    await d.delete('periods', where: 'id = ?', whereArgs: [id]);
  }

  static Future<List<Period>> periods() async {
    final d = await db;
    final r = await d.query('periods', orderBy: 'start_unix DESC');
    return r.map(Period.fromDb).toList();
  }

  // ---------------------------------------------------------------- key/value
  static Future<String?> get(String k) async {
    final d = await db;
    final r = await d.query('kv', where: 'k = ?', whereArgs: [k]);
    return r.isEmpty ? null : r.first['v'] as String?;
  }

  static Future<void> put(String k, String v) async {
    final d = await db;
    await d.insert('kv', {'k': k, 'v': v}, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  // ---------------------------------------------------------------- export / import
  static const _tables = ['minutes', 'boots', 'still', 'events', 'checkins', 'tags', 'periods', 'kv'];

  /// Everything as one JSON file in the app's documents folder; returns it (for sharing)
  static Future<File> export() async {
    final d = await db;
    final out = <String, Object?>{'format': 'breathsense-record', 'version': 1, 'exported': _now()};
    for (final t in _tables) {
      out[t] = await d.query(t);
    }
    final dir = await getApplicationDocumentsDirectory();
    final f = File(p.join(dir.path, 'breathsense_record_${dayKey(DateTime.now())}.json'));
    await f.writeAsString(jsonEncode(out));
    return f;
  }

  /// Merge an exported file (rows already present are replaced)
  static Future<int> import(File f) async {
    final j = jsonDecode(await f.readAsString()) as Map<String, dynamic>;
    if (j['format'] != 'breathsense-record') throw 'not a BreathSense record file';
    final d = await db;
    var n = 0;
    final batch = d.batch();
    for (final t in _tables) {
      for (final row in (j[t] as List? ?? [])) {
        final m = Map<String, Object?>.from(row as Map);
        if (t == 'still' || t == 'events' || t == 'checkins' || t == 'periods') m.remove('id');
        batch.insert(t, m, conflictAlgorithm: ConflictAlgorithm.replace);
        n++;
      }
    }
    await batch.commit(noResult: true);
    return n;
  }

  static int _now() => DateTime.now().millisecondsSinceEpoch ~/ 1000;
  static int _s(DateTime t) => t.millisecondsSinceEpoch ~/ 1000;
}

class DayTags {
  final int sleep; // 0 unset, 1 poor, 2 ok, 3 good
  final bool caffeine, alcohol, exercise;
  final String note;
  const DayTags({this.sleep = 0, this.caffeine = false, this.alcohol = false, this.exercise = false, this.note = ''});

  bool get isEmpty => sleep == 0 && !caffeine && !alcohol && !exercise && note.isEmpty;

  Map<String, Object?> toDb() =>
      {'sleep': sleep, 'caffeine': caffeine ? 1 : 0, 'alcohol': alcohol ? 1 : 0, 'exercise': exercise ? 1 : 0, 'note': note};

  static DayTags fromDb(Map<String, Object?> m) => DayTags(
      sleep: (m['sleep'] as int?) ?? 0,
      caffeine: m['caffeine'] == 1,
      alcohol: m['alcohol'] == 1,
      exercise: m['exercise'] == 1,
      note: (m['note'] as String?) ?? '');

  DayTags copyWith({int? sleep, bool? caffeine, bool? alcohol, bool? exercise, String? note}) => DayTags(
      sleep: sleep ?? this.sleep,
      caffeine: caffeine ?? this.caffeine,
      alcohol: alcohol ?? this.alcohol,
      exercise: exercise ?? this.exercise,
      note: note ?? this.note);
}

class Period {
  final int id;
  final String name;
  final DateTime start;
  final DateTime? end;
  final String? reportId; // A detailed report saved with it (ReportStore), when marked live
  const Period(this.id, this.name, this.start, this.end, this.reportId);

  static Period fromDb(Map<String, Object?> m) => Period(
      m['id'] as int,
      m['name'] as String? ?? 'Period',
      DateTime.fromMillisecondsSinceEpoch((m['start_unix'] as int) * 1000),
      m['end_unix'] == null ? null : DateTime.fromMillisecondsSinceEpoch((m['end_unix'] as int) * 1000),
      m['report_id'] as String?);
}
