import 'dart:math' as math;
import 'dart:typed_data';

import 'story_plan.dart';

/// The music under a story video, made by the app (no outside recordings,
/// so nothing to license): slow pads and soft bells that suit the
/// meditations. 16-bit stereo PCM, fading in and out, exactly as long as
/// the video. Run it off the main isolate (it's a second or so of work).
class StoryMusicRequest {
  final StoryMusic music;
  final double seconds;
  /// When the bell rings (the closing card), or null for none.
  final double? bellAt;
  const StoryMusicRequest(this.music, this.seconds, this.bellAt);
}

const storySampleRate = 44100;

double _midi(int note) => 440 * math.pow(2, (note - 69) / 12).toDouble();

/// Interleaved stereo samples.
Int16List makeStoryMusic(StoryMusicRequest r) {
  final n = (r.seconds * storySampleRate).round();
  final left = Float64List(n);
  final right = Float64List(n);
  switch (r.music) {
    case StoryMusic.none:
      break;
    case StoryMusic.drift:
      _pad(left, right, gain: 1, octave: 0);
    case StoryMusic.starlight:
      _pad(left, right, gain: 0.5, octave: 12);
      _plucks(left, right);
    case StoryMusic.tide:
      _tide(left, right);
  }
  final bell = r.bellAt;
  if (bell != null) _bell(left, right, bell);
  // fade in and out, and keep it soft
  final fadeIn = 1.5 * storySampleRate;
  final fadeOut = 2.5 * storySampleRate;
  final out = Int16List(n * 2);
  for (var i = 0; i < n; i++) {
    var g = 1.0;
    if (i < fadeIn) g *= i / fadeIn;
    if (i > n - fadeOut) g *= math.max(0, (n - i) / fadeOut);
    out[i * 2] = (_soft(left[i] * g) * 32000).round();
    out[i * 2 + 1] = (_soft(right[i] * g) * 32000).round();
  }
  return out;
}

double _soft(double x) {
  // gentle limiting (tanh)
  final e = math.exp(2 * x);
  return (e - 1) / (e + 1);
}

/// Warm chords, one every 8 s, crossfading.
const _chords = [
  [48, 55, 64, 71, 74], // C maj9
  [45, 52, 60, 67, 71], // A min9
  [41, 48, 57, 64, 67], // F maj9
  [43, 50, 59, 62, 69], // G6/9
];

void _pad(Float64List l, Float64List r, {required double gain, required int octave}) {
  const chordSeconds = 8.0;
  const fade = 3.0;
  final n = l.length;
  final count = (n / storySampleRate / chordSeconds).ceil() + 1;
  for (var c = 0; c < count; c++) {
    final notes = _chords[c % _chords.length];
    final start = c * chordSeconds - fade / 2;
    final end = start + chordSeconds + fade;
    final i0 = math.max(0, (start * storySampleRate).floor());
    final i1 = math.min(n, (end * storySampleRate).ceil());
    for (var v = 0; v < notes.length; v++) {
      final f = _midi(notes[v] + octave);
      final amp = gain * 0.07 / (1 + v * 0.15);
      // a slight detune between the ears: wide and slow
      final wl = 2 * math.pi * (f - 0.18) / storySampleRate;
      final wr = 2 * math.pi * (f + 0.18) / storySampleRate;
      final w2 = 2 * math.pi * 2 * f / storySampleRate;
      final wob = 2 * math.pi * (0.07 + v * 0.013) / storySampleRate;
      for (var i = i0; i < i1; i++) {
        final t = i / storySampleRate;
        var env = 1.0;
        if (t < start + fade) env = (t - start) / fade;
        if (t > end - fade) env = (end - t) / fade;
        env = env.clamp(0.0, 1.0);
        env = env * env * (3 - 2 * env);
        final a = amp * env * (0.8 + 0.2 * math.sin(wob * i + v));
        final h = 0.22 * math.sin(w2 * i);
        l[i] += a * (math.sin(wl * i) + h);
        r[i] += a * (math.sin(wr * i) + h);
      }
    }
  }
}

/// Soft, sparse bells in a high pentatonic, with a faint echo.
void _plucks(Float64List l, Float64List r) {
  const scale = [72, 74, 76, 79, 81, 84, 86, 88];
  final rnd = math.Random(7);
  final n = l.length;
  var t = 0.8;
  while (t * storySampleRate < n) {
    final note = scale[rnd.nextInt(scale.length)];
    final pan = rnd.nextDouble();
    _strike(l, r, t, _midi(note), 0.1, pan);
    _strike(l, r, t + 0.38, _midi(note), 0.035, 1 - pan);
    t += 0.7 + rnd.nextDouble() * 1.1;
  }
}

void _strike(Float64List l, Float64List r, double at, double f, double gain, double pan) {
  final n = l.length;
  final i0 = (at * storySampleRate).floor();
  final i1 = math.min(n, i0 + (2.5 * storySampleRate).round());
  final w = 2 * math.pi * f / storySampleRate;
  for (var i = math.max(0, i0); i < i1; i++) {
    final t = (i - i0) / storySampleRate;
    final attack = math.min(1.0, t / 0.004);
    final s = attack * gain * (math.exp(-t * 2.2) * math.sin(w * i) + 0.2 * math.exp(-t * 6) * math.sin(2 * w * i));
    l[i] += s * (1 - pan * 0.6);
    r[i] += s * (0.4 + pan * 0.6);
  }
}

/// A low drone swelling like a slow breath (in 4 s, out 6 s), with soft
/// waves of filtered noise.
void _tide(Float64List l, Float64List r) {
  final n = l.length;
  const notes = [36, 43, 48, 64];
  const amps = [0.12, 0.08, 0.06, 0.025];
  final rnd = math.Random(3);
  var nl = 0.0, nr = 0.0;
  for (var i = 0; i < n; i++) {
    final t = i / storySampleRate;
    final phase = t % 10;
    final swell = phase < 4 ? math.sin(phase / 4 * math.pi / 2) : math.cos((phase - 4) / 6 * math.pi / 2);
    final s2 = swell * swell;
    var tone = 0.0;
    for (var v = 0; v < notes.length; v++) {
      tone += amps[v] * math.sin(2 * math.pi * _midi(notes[v]) * t + v);
    }
    tone *= 0.55 + 0.45 * swell;
    // noise through a one-pole filter that opens as the wave comes in
    final k = 0.01 + 0.05 * s2;
    nl += k * (rnd.nextDouble() * 2 - 1 - nl);
    nr += k * (rnd.nextDouble() * 2 - 1 - nr);
    final wave = 1.6 * s2;
    l[i] += tone + wave * nl;
    r[i] += tone * 0.97 + wave * nr;
  }
}

/// A soft singing bowl.
void _bell(Float64List l, Float64List r, double at) {
  const ratios = [0.5, 1.0, 2.0, 2.76, 5.4, 8.93];
  const amps = [0.5, 1.0, 0.45, 0.32, 0.16, 0.07];
  const decay = [0.5, 0.8, 1.2, 1.7, 2.6, 3.6];
  const f0 = 392.0;
  final n = l.length;
  final i0 = (at * storySampleRate).floor();
  for (var i = math.max(0, i0); i < n; i++) {
    final t = (i - i0) / storySampleRate;
    final attack = math.min(1.0, t / 0.01);
    var s = 0.0;
    for (var k = 0; k < ratios.length; k++) {
      s += amps[k] * math.exp(-t * decay[k]) * math.sin(2 * math.pi * f0 * ratios[k] * t + k);
    }
    s *= 0.09 * attack * (1 + 0.15 * math.sin(2 * math.pi * 3.2 * t));
    l[i] += s;
    r[i] += s;
  }
}

/// The samples as a WAV file (for the editor's preview).
Uint8List storyWav(Int16List stereo) {
  final data = stereo.buffer.asUint8List(stereo.offsetInBytes, stereo.lengthInBytes);
  final b = BytesBuilder();
  void u32(int v) => b.add((ByteData(4)..setUint32(0, v, Endian.little)).buffer.asUint8List());
  void u16(int v) => b.add((ByteData(2)..setUint16(0, v, Endian.little)).buffer.asUint8List());
  b.add('RIFF'.codeUnits);
  u32(36 + data.length);
  b.add('WAVEfmt '.codeUnits);
  u32(16);
  u16(1);
  u16(2);
  u32(storySampleRate);
  u32(storySampleRate * 4);
  u16(4);
  u16(16);
  b.add('data'.codeUnits);
  u32(data.length);
  b.add(data);
  return b.toBytes();
}

/// When the bell rings: as the closing card arrives.
double? bellTime(StoryPlan plan) {
  if (!plan.bell) return null;
  final shown = plan.shown;
  if (shown.isEmpty) return null;
  final (starts, _) = plan.timeline;
  final i = shown.lastIndexWhere((c) => c.kind == ClipKind.outro);
  return i < 0 ? null : starts[i] + 0.2;
}
