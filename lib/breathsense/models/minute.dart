/// One minute from the glasses' minute log (Y line, THERAPY_PROPOSAL.md 2.8 / 5.1). Only minutes with the glasses on
/// are logged; a missing minute means not worn.
class MinuteRow {
  final int seq;
  final int unix; // Start of the minute (UTC seconds); 0 until the glasses' clock for that boot is known
  final int boot, upMin, wornS, flags;
  final int hr, rmssd, br10, ex10, ie10;
  final int stress, heartStress, coherence, activity; // 255 = none
  final int talkS, holds, sighs, prompts, promptsFollowed, spo2;

  const MinuteRow({
    required this.seq,
    required this.unix,
    required this.boot,
    required this.upMin,
    required this.wornS,
    required this.flags,
    required this.hr,
    required this.rmssd,
    required this.br10,
    required this.ex10,
    required this.ie10,
    required this.stress,
    required this.heartStress,
    required this.coherence,
    required this.activity,
    required this.talkS,
    required this.holds,
    required this.sighs,
    required this.prompts,
    required this.promptsFollowed,
    required this.spo2,
  });

  // Flags (baseline.h MR_*)
  static const nose = 1, heart = 2, onHead = 4, walking = 8, talking = 16, episode = 32, pacer = 64, calm = 128,
      paused = 256, still = 512, calmMin = 1024, diag = 2048, noImu = 4096;

  bool has(int f) => flags & f != 0;
  DateTime? get time => unix > 0 ? DateTime.fromMillisecondsSinceEpoch(unix * 1000) : null;
  double? get breathRate => br10 > 0 ? br10 / 10.0 : null;
  double? get exhale => ex10 > 0 ? ex10 / 10.0 : null;
  double? get ie => ie10 > 0 ? ie10 / 50.0 : null;
  int? get stressOrNull => stress == 255 ? null : stress;
  int? get coherenceOrNull => coherence == 255 ? null : coherence;
  int? get hrOrNull => hr > 0 ? hr : null;
  int? get rmssdOrNull => rmssd > 0 ? rmssd : null;
  bool get worn => wornS >= 30;

  /// Y,{seq},{unix},{boot},{up_min},{worn_s},{flags},{hr},{rmssd},{br10},{ex10},{ie10},{stress},{heart_stress},
  /// {coherence},{activity},{talk_s},{holds},{sighs},{prompts},{followed},{spo2}
  static MinuteRow? parse(String line) {
    final p = line.split(',');
    if (p.length < 22 || p[0] != 'Y') return null;
    final v = <int>[];
    for (var i = 1; i < 22; i++) {
      final n = int.tryParse(p[i].trim());
      if (n == null) return null;
      v.add(n);
    }
    return MinuteRow(
        seq: v[0], unix: v[1], boot: v[2], upMin: v[3], wornS: v[4], flags: v[5], hr: v[6], rmssd: v[7], br10: v[8],
        ex10: v[9], ie10: v[10], stress: v[11], heartStress: v[12], coherence: v[13], activity: v[14], talkS: v[15],
        holds: v[16], sighs: v[17], prompts: v[18], promptsFollowed: v[19], spo2: v[20]);
  }

  Map<String, Object?> toDb() => {
        'seq': seq, 'unix': unix, 'boot': boot, 'up_min': upMin, 'worn_s': wornS, 'flags': flags, 'hr': hr,
        'rmssd': rmssd, 'br10': br10, 'ex10': ex10, 'ie10': ie10, 'stress': stress, 'heart_stress': heartStress,
        'coherence': coherence, 'activity': activity, 'talk_s': talkS, 'holds': holds, 'sighs': sighs,
        'prompts': prompts, 'followed': promptsFollowed, 'spo2': spo2,
      };

  static MinuteRow fromDb(Map<String, Object?> m) => MinuteRow(   // (dev column ignored)
      seq: m['seq'] as int, unix: m['unix'] as int, boot: m['boot'] as int, upMin: m['up_min'] as int,
      wornS: m['worn_s'] as int, flags: m['flags'] as int, hr: m['hr'] as int, rmssd: m['rmssd'] as int,
      br10: m['br10'] as int, ex10: m['ex10'] as int, ie10: m['ie10'] as int, stress: m['stress'] as int,
      heartStress: m['heart_stress'] as int, coherence: m['coherence'] as int, activity: m['activity'] as int,
      talkS: m['talk_s'] as int, holds: m['holds'] as int, sighs: m['sighs'] as int, prompts: m['prompts'] as int,
      promptsFollowed: m['followed'] as int, spo2: m['spo2'] as int);
}

/// The glasses' diagnosis report (D line)
class DiagInfo {
  final bool done;
  final int wornMin, sessions, calmMin, stillChecks, settleMin;
  final double restBpm, rmssd, calmRate, calmExhale, ie, resonance, roomC;
  const DiagInfo(this.done, this.wornMin, this.sessions, this.calmMin, this.restBpm, this.rmssd, this.calmRate,
      this.calmExhale, this.ie, this.resonance, this.stillChecks, this.roomC, [this.settleMin = 0]);

  // Firmware (config.h, 23 Nov 2026): calibrated after 10 calm minutes of wear (or the optional sit); thresholds
  // then settle over a week of ~4 h days of wear
  static const targetCalmMin = 10, settleWornMin = 7 * 240;

  /// Calm minutes towards calibrating without the sit, 0..1
  double get progress => done ? 1 : (calmMin / targetCalmMin).clamp(0.0, 1.0);
  bool get heartKnown => restBpm > 0;
  bool get hrvKnown => rmssd > 0;
  bool get breathKnown => calmRate > 0;
  double get settle => done ? (settleMin / settleWornMin).clamp(0.0, 1.0) : 0;

  /// D,{done},{worn min},{sessions},{calm min},{rest bpm},{rmssd},{calm rate x10},{exhale x10},{ie x100},
  /// {resonance x10},{still checks},{room C x10}
  static DiagInfo? parse(String line) {
    final p = line.split(',');
    if (p.length < 13 || p[0] != 'D') return null;
    double d(int i) => double.tryParse(p[i].trim()) ?? 0;
    int n(int i) => int.tryParse(p[i].trim()) ?? 0;
    return DiagInfo(n(1) == 1, n(2), n(3), n(4), d(5), d(6), d(7) / 10, d(8) / 10, d(9) / 100, d(10) / 10, n(11),
        d(12) / 10, p.length > 13 ? n(13) : 0);
  }
}
