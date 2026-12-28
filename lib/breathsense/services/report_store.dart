import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

import '../models/session_record.dart';
import 'profiles.dart';

/// Saved reports, one JSON file each in the app's documents folder (kept on the phone only), per profile.
class ReportStore {
  static Future<Directory> _dir() async {
    final d = Directory('${(await getApplicationDocumentsDirectory()).path}/reports_${Profiles.instance.active.id}');
    if (!await d.exists()) await d.create(recursive: true);
    return d;
  }

  static Future<void> save(SessionRecord r) async {
    final f = File('${(await _dir()).path}/${r.id}.json');
    await f.writeAsString(jsonEncode(r.toJson()));
  }

  /// All saved reports, newest first
  static Future<List<SessionRecord>> all() async {
    final out = <SessionRecord>[];
    await for (final e in (await _dir()).list()) {
      if (e is File && e.path.endsWith('.json')) {
        try {
          out.add(SessionRecord.fromJson(jsonDecode(await e.readAsString()) as Map<String, dynamic>));
        } catch (_) {
          // A damaged file: skip it rather than lose the rest
        }
      }
    }
    out.sort((a, b) => b.start.compareTo(a.start));
    return out;
  }

  static Future<void> delete(SessionRecord r) async {
    final f = File('${(await _dir()).path}/${r.id}.json');
    if (await f.exists()) await f.delete();
  }
}
