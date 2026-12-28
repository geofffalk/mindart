import 'dart:math' as math;

/// One second of the headset's readings (from its K line, ~1 Hz). 0 or -1 means "not detected / not known".
class Sample {
  final double t; // Seconds since the session started
  final int bpm;
  final int hrvMs;
  final double breathRate; // Breaths per minute
  final int stress; // Combined, 0-100
  final int coherence; // 0-100, -1 = not known
  final int spo2; // %, -1 = none
  final bool heartOn; // Heart detected
  final bool breathOn; // Breath detected

  const Sample(this.t, this.bpm, this.hrvMs, this.breathRate, this.stress, this.coherence, this.spo2, this.heartOn,
      this.breathOn);
}

/// Averages over one minute of a session, for charts. Null = nothing detected that minute.
class MinuteStat {
  final int minute;
  final double? bpm, hrv, breathRate, stress, coherence, spo2;
  const MinuteStat(this.minute, {this.bpm, this.hrv, this.breathRate, this.stress, this.coherence, this.spo2});

  Map<String, dynamic> toJson() => {
        'm': minute,
        if (bpm != null) 'bpm': _r(bpm!),
        if (hrv != null) 'hrv': _r(hrv!),
        if (breathRate != null) 'br': _r(breathRate!),
        if (stress != null) 'st': _r(stress!),
        if (coherence != null) 'co': _r(coherence!),
        if (spo2 != null) 'o2': _r(spo2!),
      };

  factory MinuteStat.fromJson(Map<String, dynamic> j) => MinuteStat(j['m'] as int,
      bpm: _d(j['bpm']), hrv: _d(j['hrv']), breathRate: _d(j['br']), stress: _d(j['st']), coherence: _d(j['co']),
      spo2: _d(j['o2']));
}

/// Mean, lowest and highest of a measure over a session; null fields when it was never detected.
class Stat {
  final double? mean, min, max;
  const Stat(this.mean, this.min, this.max);
  bool get known => mean != null;

  static Stat of(Iterable<double> v) {
    final l = v.toList();
    if (l.isEmpty) return const Stat(null, null, null);
    return Stat(l.reduce((a, b) => a + b) / l.length, l.reduce(math.min), l.reduce(math.max));
  }

  Map<String, dynamic> toJson() => {if (mean != null) 'mean': _r(mean!), if (min != null) 'min': _r(min!), if (max != null) 'max': _r(max!)};
  factory Stat.fromJson(Map<String, dynamic>? j) =>
      j == null ? const Stat(null, null, null) : Stat(_d(j['mean']), _d(j['min']), _d(j['max']));
}

/// A session's report: the summary of every heart and breath reading recorded in it, minute by minute averages, and
/// the warnings the glasses gave. Saved reports are these, as JSON (ReportStore).
class SessionRecord {
  final String id;
  final DateTime start;
  final DateTime end;
  final double heartSeconds; // Time with the heart detected
  final double breathSeconds; // Time with breathing detected
  final Stat bpm, hrv, breathRate, stress, coherence, spo2;
  final int beats; // Real heartbeats received
  final double calmShare; // Share of the measured time with stress under 35 (0-1); -1 = no stress readings
  final double tenseShare; // ... over 65
  final double inStepShare; // Share of the time heart and breath were at least partly in step (coherence >= 35)
  final int holdWarnings, shallowWarnings;
  final List<MinuteStat> minutes;

  const SessionRecord({
    required this.id,
    required this.start,
    required this.end,
    required this.heartSeconds,
    required this.breathSeconds,
    required this.bpm,
    required this.hrv,
    required this.breathRate,
    required this.stress,
    required this.coherence,
    required this.spo2,
    required this.beats,
    required this.calmShare,
    required this.tenseShare,
    required this.inStepShare,
    required this.holdWarnings,
    required this.shallowWarnings,
    required this.minutes,
  });

  Duration get duration => end.difference(start);

  /// Summarise a session from its samples
  static SessionRecord build({
    required DateTime start,
    required DateTime end,
    required List<Sample> samples,
    required int beats,
    required int holdWarnings,
    required int shallowWarnings,
  }) {
    final heart = samples.where((s) => s.heartOn && s.bpm > 0).toList();
    final breath = samples.where((s) => s.breathOn && s.breathRate > 0).toList();
    final stressed = samples.where((s) => s.heartOn || s.breathOn).toList();
    final coh = samples.where((s) => s.coherence >= 0).toList();
    double share(Iterable<Sample> sub, Iterable<Sample> all) => all.isEmpty ? -1 : sub.length / all.length;

    final byMinute = <int, List<Sample>>{};
    for (final s in samples) {
      byMinute.putIfAbsent(s.t ~/ 60, () => []).add(s);
    }
    double? mean(Iterable<double> v) => v.isEmpty ? null : v.reduce((a, b) => a + b) / v.length;
    final minutes = (byMinute.keys.toList()..sort()).map((m) {
      final l = byMinute[m]!;
      return MinuteStat(m,
          bpm: mean(l.where((s) => s.heartOn && s.bpm > 0).map((s) => s.bpm.toDouble())),
          hrv: mean(l.where((s) => s.hrvMs > 0).map((s) => s.hrvMs.toDouble())),
          breathRate: mean(l.where((s) => s.breathOn && s.breathRate > 0).map((s) => s.breathRate)),
          stress: mean(l.where((s) => s.heartOn || s.breathOn).map((s) => s.stress.toDouble())),
          coherence: mean(l.where((s) => s.coherence >= 0).map((s) => s.coherence.toDouble())),
          spo2: mean(l.where((s) => s.spo2 > 0).map((s) => s.spo2.toDouble())));
    }).toList();

    return SessionRecord(
      id: start.millisecondsSinceEpoch.toString(),
      start: start,
      end: end,
      heartSeconds: heart.length.toDouble(),
      breathSeconds: breath.length.toDouble(),
      bpm: Stat.of(heart.map((s) => s.bpm.toDouble())),
      hrv: Stat.of(samples.where((s) => s.hrvMs > 0).map((s) => s.hrvMs.toDouble())),
      breathRate: Stat.of(breath.map((s) => s.breathRate)),
      stress: Stat.of(stressed.map((s) => s.stress.toDouble())),
      coherence: Stat.of(coh.map((s) => s.coherence.toDouble())),
      spo2: Stat.of(_distinctSpo2(samples)),
      beats: beats,
      calmShare: share(stressed.where((s) => s.stress < 35), stressed),
      tenseShare: share(stressed.where((s) => s.stress > 65), stressed),
      inStepShare: share(coh.where((s) => s.coherence >= 35), coh),
      holdWarnings: holdWarnings,
      shallowWarnings: shallowWarnings,
      minutes: minutes,
    );
  }

  /// Blood oxygen arrives about every 2 minutes and is repeated each second until the next: one value per reading
  static Iterable<double> _distinctSpo2(List<Sample> samples) sync* {
    var last = -1;
    for (final s in samples) {
      if (s.spo2 > 0 && s.spo2 != last) yield s.spo2.toDouble();
      last = s.spo2;
    }
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'start': start.toIso8601String(),
        'end': end.toIso8601String(),
        'heartS': heartSeconds,
        'breathS': breathSeconds,
        'bpm': bpm.toJson(),
        'hrv': hrv.toJson(),
        'breathRate': breathRate.toJson(),
        'stress': stress.toJson(),
        'coherence': coherence.toJson(),
        'spo2': spo2.toJson(),
        'beats': beats,
        'calm': _r(calmShare),
        'tense': _r(tenseShare),
        'inStep': _r(inStepShare),
        'holds': holdWarnings,
        'shallow': shallowWarnings,
        'minutes': minutes.map((m) => m.toJson()).toList(),
      };

  factory SessionRecord.fromJson(Map<String, dynamic> j) => SessionRecord(
        id: j['id'] as String,
        start: DateTime.parse(j['start'] as String),
        end: DateTime.parse(j['end'] as String),
        heartSeconds: _d(j['heartS']) ?? 0,
        breathSeconds: _d(j['breathS']) ?? 0,
        bpm: Stat.fromJson(j['bpm']),
        hrv: Stat.fromJson(j['hrv']),
        breathRate: Stat.fromJson(j['breathRate']),
        stress: Stat.fromJson(j['stress']),
        coherence: Stat.fromJson(j['coherence']),
        spo2: Stat.fromJson(j['spo2']),
        beats: (j['beats'] as num?)?.toInt() ?? 0,
        calmShare: _d(j['calm']) ?? -1,
        tenseShare: _d(j['tense']) ?? -1,
        inStepShare: _d(j['inStep']) ?? -1,
        holdWarnings: (j['holds'] as num?)?.toInt() ?? 0,
        shallowWarnings: (j['shallow'] as num?)?.toInt() ?? 0,
        minutes: ((j['minutes'] as List?) ?? []).map((m) => MinuteStat.fromJson(m as Map<String, dynamic>)).toList(),
      );

  /// The numbers an assessment works from (and what is sent to the AI: summaries only, no beat-by-beat data)
  Map<String, dynamic> summaryForAi() => {
        'date': start.toIso8601String().substring(0, 16),
        'minutes': (duration.inSeconds / 60).round(),
        'heart_detected_minutes': (heartSeconds / 60).round(),
        'breath_detected_minutes': (breathSeconds / 60).round(),
        'heart_rate_bpm': bpm.toJson(),
        'hrv_rmssd_ms': hrv.toJson(),
        'breaths_per_minute': breathRate.toJson(),
        'stress_0_100': stress.toJson(),
        'share_of_time_calm': _r(calmShare),
        'share_of_time_tense': _r(tenseShare),
        'heart_breath_coherence_0_100': coherence.toJson(),
        'share_of_time_heart_breath_in_step': _r(inStepShare),
        'blood_oxygen_percent_estimate': spo2.toJson(),
        'breath_hold_warnings': holdWarnings,
        'shallow_breathing_warnings': shallowWarnings,
      };
}

double _r(double v) => (v * 100).roundToDouble() / 100;
double? _d(dynamic v) => v == null ? null : (v as num).toDouble();
