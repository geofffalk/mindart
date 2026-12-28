/// The standard breathing exercises (guided; each a pattern of seconds).
/// None is longer than ten minutes, or holds the breath over 7 s.
class BreathExercise {
  final String id, name, words, about;
  final double inFor, topUp, full, out, empty;
  final int minutes;
  /// Holds the breath: not for everyone (see the advice shown first).
  bool get holds => full > 3 || empty > 3;
  const BreathExercise(this.id, this.name, this.words, this.about,
      {required this.inFor, this.topUp = 0, this.full = 0, required this.out, this.empty = 0, this.minutes = 5});

  double get length => inFor + topUp + full + out + empty;

  /// Each part with its word and seconds; [breathe] true in, false out, null
  /// a hold.
  List<(String, double, bool?)> get parts => [
        ('Breathe in', inFor, true),
        if (topUp > 0) ('A little more', topUp, true),
        if (full > 0) ('Hold', full, null),
        ('Breathe out', out, false),
        if (empty > 0) ('Hold', empty, null),
      ];

  /// Where in the exercise [t] seconds is: the part, seconds left of it, and
  /// how full the lungs are (0..1).
  (int, double, double) at(double t) {
    var u = t % length, full = 0.0;
    final list = parts;
    final inAll = inFor + topUp;
    for (final (i, (_, secs, way)) in list.indexed) {
      if (u < secs || i == list.length - 1) {
        final k = (u / secs).clamp(0.0, 1.0);
        if (way == true) return (i, secs - u, full + k * secs / inAll);
        if (way == false) return (i, secs - u, 1 - k);
        return (i, secs - u, full);
      }
      u -= secs;
      if (way == true) full += secs / inAll;
      if (way == false) full = 0;
    }
    return (0, 0, 0);
  }
}

const breathExercises = [
  BreathExercise('long', 'Longer Out-breath', 'In 4, out 6', 'A good one to start with, any time of day.',
      inFor: 4, out: 6),
  BreathExercise('even', 'Even Breathing', 'In 5, out 5', 'Six slow breaths a minute, smooth and round.', inFor: 5, out: 5),
  BreathExercise('sigh', 'Sighing', 'In 3, a little more, out 6', 'A breath in, a small top-up, then let it all go.',
      inFor: 3, topUp: 1, out: 6, minutes: 5),
  BreathExercise('box', 'Box Breathing', 'In 4, hold 4, out 4, hold 4', 'Four equal sides, steady and square.',
      inFor: 4, full: 4, out: 4, empty: 4, minutes: 4),
  BreathExercise('478', '4-7-8', 'In 4, hold 7, out 8', 'A few rounds, often used at bedtime.',
      inFor: 4, full: 7, out: 8, minutes: 2),
];
