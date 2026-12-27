#!/usr/bin/env python3
"""Inner Lands' closing bell, made here (no recording): a soft singing-bowl
strike, the same bowl as the story music's bell (lib/story/story_music.dart
_bell: partials at 0.5, 1, 2, 2.76, 5.4 and 8.93 of the note, each dying
away at its own rate), a little lower and slower, with a gentle beat and a
soft mallet attack, 7 s, faded out at the end, peak-normalised to -6 dBFS
(the voices peak near -5).

    python3 tool/gen_bell.py      # writes assets/audio/innerlands/bell.mp3 (needs numpy, ffmpeg)
"""
import os
import subprocess
import tempfile
import wave

import numpy as np

ROOT = os.path.join(os.path.dirname(__file__), '..')
RATE = 44100
SECONDS = 7.0
F0 = 330.0  # E4: warm, not piercing
RATIOS = [0.5, 1.0, 2.0, 2.76, 5.4, 8.93]
AMPS = [0.45, 1.0, 0.38, 0.24, 0.09, 0.03]   # the high partials kept quiet (not harsh)
DECAY = [0.35, 0.55, 0.9, 1.3, 2.4, 3.8]      # per second


def bell():
    t = np.arange(int(RATE * SECONDS)) / RATE
    s = np.zeros_like(t)
    for k, (r, a, d) in enumerate(zip(RATIOS, AMPS, DECAY)):
        # each partial a pair a fraction of a hertz apart: the bowl's slow beat
        f = F0 * r
        s += a * np.exp(-t * d) * (np.sin(2 * np.pi * f * t + k) + 0.6 * np.sin(2 * np.pi * (f + 0.9) * t + 2 * k)) / 1.6
    attack = np.minimum(1.0, t / 0.025)        # a felt mallet, no click
    fade = np.clip((SECONDS - t) / 1.2, 0, 1) ** 2  # the last of it fades to silence
    s *= attack * fade
    s /= np.max(np.abs(s))
    return s * 10 ** (-6 / 20)


def main():
    s = bell()
    out = os.path.join(ROOT, 'assets', 'audio', 'innerlands', 'bell.mp3')
    with tempfile.NamedTemporaryFile(suffix='.wav', delete=False) as f:
        path = f.name
    try:
        with wave.open(path, 'wb') as w:
            w.setnchannels(1)
            w.setsampwidth(2)
            w.setframerate(RATE)
            w.writeframes((s * 32767).astype('<i2').tobytes())
        subprocess.run(['ffmpeg', '-loglevel', 'error', '-y', '-i', path, '-ac', '1', '-b:a', '128k', out], check=True)
    finally:
        os.remove(path)
    print(out)


if __name__ == '__main__':
    main()
