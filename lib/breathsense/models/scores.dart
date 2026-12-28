/// Scores computed on the headset, from its K line (about once a second). Since 15 Nov 2026 (user: focus and
/// meditation dropped, blood oxygen added):
/// K,{stress},{heart_stress},{breath_stress},{nose_worn},{heart_worn},{calibrating},{bpm},{hrv_ms},{breath_rate_x10},
///   {coherence},{spo2}
/// stress, heart_stress and breath_stress are 0-100. The app only displays them.
class Scores {
  final int stress;
  final int heartStress;
  final int breathStress;
  final bool noseWorn;
  final bool heartWorn;
  final bool calibrating;
  final int bpm; // Heart rhythm shown on the headset; 0 = no pulse
  final int hrvMs; // HRV (RMSSD); 0 = not yet
  final double breathRate; // Breaths per minute; 0 = no breaths recently
  final int coherence; // 0-100; -1 = not known yet
  final int spo2; // Blood oxygen estimate %; -1 = none yet (a reading every ~2 minutes)

  const Scores({
    this.stress = 0,
    this.heartStress = 0,
    this.breathStress = 0,
    this.noseWorn = false,
    this.heartWorn = false,
    this.calibrating = true,
    this.bpm = 0,
    this.hrvMs = 0,
    this.breathRate = 0,
    this.coherence = -1,
    this.spo2 = -1,
  });

  static Scores? fromMessage(String line) {
    final p = line.trim().split(',');
    if (p.length < 2 || p[0] != 'K') return null;
    final v = p.sublist(1).map(int.tryParse).toList();
    if (v.any((x) => x == null)) return null;
    if (v.length < 11) return null;
    return Scores(
      stress: v[0]!, heartStress: v[1]!, breathStress: v[2]!, noseWorn: v[3] == 1, heartWorn: v[4] == 1,
      calibrating: v[5] == 1, bpm: v[6]!, hrvMs: v[7]!, breathRate: v[8]! / 10.0, coherence: v[9]!, spo2: v[10]!);
  }

  /// Combined stress on the app's old -5 (serene) .. +5 (anxious) scale, for the existing widgets
  int get stressScale => ((stress / 10.0) - 5).round().clamp(-5, 5);

  String get stressLabel {
    if (calibrating) return 'Reading...';
    final s = stressScale;
    if (s <= -4) return 'SERENE';
    if (s <= -2) return 'CALM';
    if (s <= 1) return 'BALANCED';
    if (s <= 3) return 'TENSE';
    return 'ANXIOUS';
  }

  /// Coherence bands on the 0-100 score (100 r / (r + 1) of the coherence ratio r: r 0.5 -> 33, r 3 -> 75)
  String get coherenceLabel {
    if (coherence < 0) return 'Measuring...';
    if (coherence >= 75) return 'HIGH';
    if (coherence >= 35) return 'MEDIUM';
    return 'LOW';
  }

}
