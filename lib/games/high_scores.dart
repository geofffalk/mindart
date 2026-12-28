import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

class HighScore {
  final int score, breaths;
  final DateTime at;
  const HighScore(this.score, this.breaths, this.at);
}

/// The best five of each course, kept on this phone.
class HighScores {
  static const keep = 5;
  static String _key(String game) => 'high_scores_$game';

  static Future<List<HighScore>> of(String game) async {
    final raw = (await SharedPreferences.getInstance()).getString(_key(game));
    if (raw == null) return const [];
    try {
      return [
        for (final j in jsonDecode(raw) as List)
          HighScore(j['score'] as int, j['breaths'] as int, DateTime.fromMillisecondsSinceEpoch(j['at'] as int)),
      ];
    } catch (_) {
      return const [];
    }
  }

  /// Adds a flight; its place among the best (0 the very best), or null.
  static Future<int?> add(String game, HighScore s) async {
    if (s.score <= 0) return null;
    final all = [...await of(game), s]..sort((a, b) => b.score.compareTo(a.score));
    final kept = all.take(keep).toList();
    await (await SharedPreferences.getInstance()).setString(
        _key(game),
        jsonEncode([
          for (final h in kept) {'score': h.score, 'breaths': h.breaths, 'at': h.at.millisecondsSinceEpoch},
        ]));
    final place = kept.indexOf(s);
    return place < 0 ? null : place;
  }
}
