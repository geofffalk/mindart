import 'dart:math' as math;

import '../models/minute.dart';
import 'record_db.dart';

/// Day parts and their numbers, from the minute log (THERAPY_PROPOSAL.md 5.1). Only worn minutes count.
enum DayPart { morning, afternoon, evening }

extension DayPartName on DayPart {
  String get label => const ['Morning', 'Afternoon', 'Evening'][index];
}

/// Part boundaries (hours). The day starts at [dayStartHour] (before it, the previous day's evening)
class PartTimes {
  static int dayStartHour = 4, afternoonHour = 12, eveningHour = 18;

  static DateTime dayOf(DateTime t) {
    final d = t.hour < dayStartHour ? t.subtract(const Duration(days: 1)) : t;
    return DateTime(d.year, d.month, d.day);
  }

  static DayPart partOf(DateTime t) {
    final h = t.hour;
    if (h >= dayStartHour && h < afternoonHour) return DayPart.morning;
    if (h >= afternoonHour && h < eveningHour) return DayPart.afternoon;
    return DayPart.evening;
  }

  static DateTime startOf(DateTime day) => DateTime(day.year, day.month, day.day, dayStartHour);
  static DateTime endOf(DateTime day) => startOf(day).add(const Duration(days: 1));
}

/// The wearer's own stress scale, from the diagnosis minutes: [calm] reads as load 0, [high] as 100
class StressScale {
  final double calm, high;
  const StressScale(this.calm, this.high);
  static const fallback = StressScale(20, 70);

  double load(double stress) => ((stress - calm) / math.max(10, high - calm) * 100).clamp(0, 100).toDouble();
  double get recovered => calm + 0.25 * (high - calm);

  static StressScale from(List<MinuteRow> diag) {
    final s = diag.where((m) => m.worn && m.stressOrNull != null && !m.has(MinuteRow.walking)).map((m) => m.stress.toDouble()).toList()
      ..sort();
    if (s.length < 120) return fallback;
    double q(double p) => s[(p * (s.length - 1)).round()];
    return StressScale(q(0.2), math.max(q(0.9), q(0.2) + 15));
  }
}

class PartSummary {
  final DateTime day;
  final DayPart part;
  final int wornMin, heartMin, noseMin;
  final double? stressLoad; // 0-100 against the wearer's own scale; null without readings
  final int calmMin, raisedMin, highMin;
  final int episodes, episodeMin, longestEpisodeMin;
  final double? recoveryMin; // Median minutes from an episode's peak back to the wearer's calm
  final double? hrStill, rmssdCalm, coherence;
  final double? calmBreathRate, slowShare, exhale; // slowShare: share of breath minutes under 10/min
  final double holdsPerHour, sighsPerHour;
  final int prompts, promptsFollowed, calmSessions, calmWorked;
  final int activeMin, talkingMin, pausedMin;

  const PartSummary({
    required this.day,
    required this.part,
    required this.wornMin,
    required this.heartMin,
    required this.noseMin,
    required this.stressLoad,
    required this.calmMin,
    required this.raisedMin,
    required this.highMin,
    required this.episodes,
    required this.episodeMin,
    required this.longestEpisodeMin,
    required this.recoveryMin,
    required this.hrStill,
    required this.rmssdCalm,
    required this.coherence,
    required this.calmBreathRate,
    required this.slowShare,
    required this.exhale,
    required this.holdsPerHour,
    required this.sighsPerHour,
    required this.prompts,
    required this.promptsFollowed,
    required this.calmSessions,
    required this.calmWorked,
    required this.activeMin,
    required this.talkingMin,
    required this.pausedMin,
  });

  static const minWorn = 60; // Under this: shown faded, "not enough wear"
  bool get enough => wornMin >= minWorn;

  Map<String, Object?> toAi() => {
        'part': part.name,
        'worn_min': wornMin,
        if (!enough) 'note': 'not enough wear to judge',
        if (stressLoad != null) 'stress_load': stressLoad!.round(),
        'calm_min': calmMin,
        'raised_min': raisedMin,
        'high_min': highMin,
        'episodes': episodes,
        if (episodes > 0) 'episode_min': episodeMin,
        if (recoveryMin != null) 'recovery_min': _r(recoveryMin),
        if (hrStill != null) 'hr_still': _r(hrStill),
        if (rmssdCalm != null) 'rmssd_calm': _r(rmssdCalm),
        if (coherence != null) 'coherence': _r(coherence),
        if (calmBreathRate != null) 'calm_breath_rate': _r(calmBreathRate),
        if (slowShare != null) 'slow_breathing_share': _r(slowShare),
        if (exhale != null) 'exhale_s': _r(exhale),
        'holds_per_hour': _r(holdsPerHour),
        'sighs_per_hour': _r(sighsPerHour),
        'pacer_prompts': prompts,
        'pacer_followed': promptsFollowed,
        'calm_sessions': calmSessions,
        'calm_sessions_worked': calmWorked,
        'active_min': activeMin,
        'talking_min': talkingMin,
      };
}

double? _r(double? v) => v == null ? null : (v * 10).round() / 10;

double? _median(List<double> v) {
  if (v.isEmpty) return null;
  v.sort();
  final n = v.length;
  return n.isOdd ? v[n ~/ 2] : (v[n ~/ 2 - 1] + v[n ~/ 2]) / 2;
}

class DaySummary {
  final DateTime day;
  final Map<DayPart, PartSummary> parts;
  final Map<String, Object?>? still; // That morning's still check: rmssd, hr, br
  final DayTags? tags;
  const DaySummary(this.day, this.parts, this.still, this.tags);

  int get wornMin => parts.values.fold(0, (a, p) => a + p.wornMin);
  double? get stressLoad {
    final p = parts.values.where((p) => p.enough && p.stressLoad != null).toList();
    if (p.isEmpty) return null;
    return p.fold<double>(0, (a, x) => a + x.stressLoad! * x.wornMin) / p.fold<int>(0, (a, x) => a + x.wornMin);
  }

  Map<String, Object?> toAi() => {
        'date': RecordDb.dayKey(day),
        'weekday': const ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'][day.weekday - 1],
        if (still != null) 'still_check': {'rmssd': _r((still!['rmssd'] as num).toDouble()), 'hr': _r((still!['hr'] as num).toDouble())},
        if (tags != null && !tags!.isEmpty)
          'tags': {
            if (tags!.sleep > 0) 'sleep': const ['', 'poor', 'ok', 'good'][tags!.sleep],
            if (tags!.caffeine) 'caffeine': true,
            if (tags!.alcohol) 'alcohol': true,
            if (tags!.exercise) 'exercise': true,
          },
        'parts': [for (final p in parts.values) if (p.wornMin > 0) p.toAi()],
      };
}

class Longitudinal {
  static StressScale? _scale;

  /// The wearer's stress scale (from the diagnosis minutes), cached
  static Future<StressScale> scale() async {
    if (_scale != null) return _scale!;
    final first = await RecordDb.firstDay();
    if (first == null) return StressScale.fallback;
    final rows = await RecordDb.minutes(first, first.add(const Duration(days: 14)));
    final diag = rows.where((m) => m.has(MinuteRow.diag)).toList();
    _scale = StressScale.from(diag.isNotEmpty ? diag : rows);
    return _scale!;
  }

  static void invalidate() => _scale = null;

  static Future<DaySummary> day(DateTime day) async {
    final from = PartTimes.startOf(day), to = PartTimes.endOf(day);
    final rows = await RecordDb.minutes(from, to);
    final events = await RecordDb.events(from, to, type: 'E');
    final still = await RecordDb.still(from, DateTime(day.year, day.month, day.day, PartTimes.afternoonHour));
    final tags = await RecordDb.tags(day);
    final sc = await scale();
    final parts = <DayPart, PartSummary>{};
    for (final part in DayPart.values) {
      final r = rows.where((m) => PartTimes.partOf(m.time!) == part).toList();
      final ev = events.where((e) => PartTimes.partOf(DateTime.fromMillisecondsSinceEpoch((e['unix'] as int) * 1000)) == part).toList();
      parts[part] = summarise(day, part, r, ev, sc);
    }
    return DaySummary(day, parts, still.isEmpty ? null : still.first, tags);
  }

  static Future<List<DaySummary>> days(DateTime from, DateTime to) async {
    final out = <DaySummary>[];
    for (var d = DateTime(from.year, from.month, from.day); d.isBefore(to); d = d.add(const Duration(days: 1))) {
      out.add(await day(d));
    }
    return out;
  }

  static PartSummary summarise(DateTime day, DayPart part, List<MinuteRow> rows, List<Map<String, Object?>> endEvents,
      StressScale sc) {
    final worn = rows.where((m) => m.worn).toList();
    final judged = worn.where((m) => m.stressOrNull != null && !m.has(MinuteRow.walking) && !m.has(MinuteRow.talking));
    final loads = judged.map((m) => sc.load(m.stress.toDouble())).toList();
    int calm = 0, raised = 0, high = 0;
    for (final l in loads) {
      if (l < 33) {
        calm++;
      } else if (l < 66) {
        raised++;
      } else {
        high++;
      }
    }
    // Episodes: runs of minutes flagged in an episode (a gap of up to 2 minutes joins them)
    final runs = <List<MinuteRow>>[];
    for (final m in rows) {
      if (!m.has(MinuteRow.episode)) continue;
      if (runs.isNotEmpty && m.unix - runs.last.last.unix <= 180) {
        runs.last.add(m);
      } else {
        runs.add([m]);
      }
    }
    final recoveries = <double>[];
    for (final run in runs) {
      final peak = run.reduce((a, b) => (a.stressOrNull ?? 0) >= (b.stressOrNull ?? 0) ? a : b);
      final after = rows.where((m) => m.unix > peak.unix && m.stressOrNull != null && m.stress <= sc.recovered);
      if (after.isNotEmpty) recoveries.add((after.first.unix - peak.unix) / 60.0);
    }
    final calmRuns = <int>[];
    MinuteRow? prev;
    for (final m in rows) {
      if (m.has(MinuteRow.calm) && (prev == null || !prev.has(MinuteRow.calm) || m.unix - prev.unix > 120)) {
        calmRuns.add(m.unix);
      }
      prev = m;
    }
    final breathMin = worn.where((m) => m.breathRate != null).toList();
    final calmBreath = worn.where((m) => m.has(MinuteRow.calmMin) && m.breathRate != null).map((m) => m.breathRate!).toList();
    final hours = math.max(worn.length / 60.0, 1 / 60);
    double? mean(Iterable<double> v) => v.isEmpty ? null : v.reduce((a, b) => a + b) / v.length;
    return PartSummary(
      day: day,
      part: part,
      wornMin: worn.length,
      heartMin: worn.where((m) => m.has(MinuteRow.heart)).length,
      noseMin: worn.where((m) => m.has(MinuteRow.nose)).length,
      stressLoad: mean(loads),
      calmMin: calm,
      raisedMin: raised,
      highMin: high,
      episodes: runs.length,
      episodeMin: runs.fold(0, (a, r) => a + r.length),
      longestEpisodeMin: runs.fold(0, (a, r) => math.max(a, r.length)),
      recoveryMin: _median(recoveries),
      hrStill: _median(worn.where((m) => m.hrOrNull != null && !m.has(MinuteRow.walking)).map((m) => m.hr.toDouble()).toList()),
      rmssdCalm: _median(worn.where((m) => m.has(MinuteRow.calmMin) && m.rmssdOrNull != null).map((m) => m.rmssd.toDouble()).toList()),
      coherence: _median(worn.where((m) => m.coherenceOrNull != null).map((m) => m.coherence.toDouble()).toList()),
      calmBreathRate: _median(calmBreath),
      slowShare: breathMin.isEmpty ? null : breathMin.where((m) => m.breathRate! < 10).length / breathMin.length,
      exhale: _median(worn.where((m) => m.exhale != null).map((m) => m.exhale!).toList()),
      holdsPerHour: worn.fold<int>(0, (a, m) => a + m.holds) / hours,
      sighsPerHour: worn.fold<int>(0, (a, m) => a + m.sighs) / hours,
      prompts: rows.fold(0, (a, m) => a + m.prompts),
      promptsFollowed: rows.fold(0, (a, m) => a + m.promptsFollowed),
      calmSessions: calmRuns.length,
      calmWorked: endEvents.where((e) => e['a'] == 1).length,
      activeMin: worn.where((m) => m.has(MinuteRow.walking)).length,
      talkingMin: worn.where((m) => m.has(MinuteRow.talking)).length,
      pausedMin: rows.where((m) => m.has(MinuteRow.paused)).length,
    );
  }

  /// A measure per day for trend charts (null on days without enough wear)
  static double? measure(DaySummary d, String key) {
    final p = d.parts.values.where((p) => p.enough).toList();
    double? wmean(double? Function(PartSummary) f) {
      final v = p.where((x) => f(x) != null).toList();
      if (v.isEmpty) return null;
      return v.fold<double>(0, (a, x) => a + f(x)! * x.wornMin) / v.fold<int>(0, (a, x) => a + x.wornMin);
    }

    switch (key) {
      case 'stress':
        return d.stressLoad;
      case 'rmssd_morning':
        return d.still == null ? null : (d.still!['rmssd'] as num).toDouble();
      case 'hr_rest':
        return d.still == null ? wmean((x) => x.hrStill) : (d.still!['hr'] as num).toDouble();
      case 'calm_breath':
        return wmean((x) => x.calmBreathRate);
      case 'slow_minutes':
        return p.isEmpty ? null : p.fold<double>(0, (a, x) => a + (x.slowShare ?? 0) * x.noseMin);
      case 'episodes':
        return p.isEmpty ? null : p.fold<int>(0, (a, x) => a + x.episodes).toDouble();
      case 'recovery':
        return wmean((x) => x.recoveryMin);
      case 'prompts':
        return p.isEmpty ? null : p.fold<int>(0, (a, x) => a + x.prompts).toDouble();
      case 'coherence':
        return wmean((x) => x.coherence);
    }
    return null;
  }

  static const measures = {
    'stress': 'Stress load',
    'rmssd_morning': 'Morning HRV (ms)',
    'hr_rest': 'Resting heart rate',
    'calm_breath': 'Calm breath rate (/min)',
    'slow_minutes': 'Minutes under 10 breaths/min',
    'episodes': 'Stress episodes',
    'recovery': 'Recovery time (min)',
    'prompts': 'Pacer prompts',
    'coherence': 'Coherence',
  };

  static const lowerIsBetter = {'stress', 'hr_rest', 'calm_breath', 'episodes', 'recovery', 'prompts'};

  /// Mean of a measure over a span of days (days without it are skipped)
  static double? meanOf(List<DaySummary> days, String key) {
    final v = days.map((d) => measure(d, key)).whereType<double>().toList();
    if (v.isEmpty) return null;
    return v.reduce((a, b) => a + b) / v.length;
  }

  /// Days with enough wear in a list
  static int enoughDays(List<DaySummary> days) => days.where((d) => d.parts.values.any((p) => p.enough)).length;
}
