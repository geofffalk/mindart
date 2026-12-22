#!/usr/bin/env python3
"""Spoken recordings, generated on this machine with Kokoro (an open speech
model, Apache-2.0: free for commercial use; check its voices' terms before a
release). Nothing is sent anywhere.

  Inner Lands (Explore and Envision, meditations 9+): a CALM British woman
  (bf_emma, a little slower). Each step's words as the app shows them in
  Space, plus Paper's and Deep Blue's own words where they differ, into
  assets/audio/innerlands/ (Inner Lands only). Then re-run
  tool/gen_explore_meditations.py, which sets each step's recordings from
  the files present.

  Inner Beasties: a FRIENDLY British woman (bf_isabella), from the list of
  lines the app says (assets/kids/voice/lines.json) into assets/kids/voice/.

Setup (once):
  brew install espeak-ng
  python3.11 -m venv ~/.cache/mindart-tts && ~/.cache/mindart-tts/bin/pip install "kokoro>=0.9" soundfile

  ~/.cache/mindart-tts/bin/python tool/gen_tts_audio.py samples      # a few lines in each voice
  ~/.cache/mindart-tts/bin/python tool/gen_tts_audio.py innerlands   # only clips not made yet
  ~/.cache/mindart-tts/bin/python tool/gen_tts_audio.py kids
  (add --force to remake every clip)
"""
import hashlib
import json
import os
import subprocess
import sys
import tempfile

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), '..'))
CALM = dict(voice='bf_emma', speed=0.86, pause=0.5)
FRIENDLY = dict(voice='bf_isabella', speed=1.0, pause=0.3)

_pipeline = None


def pipeline():
    global _pipeline
    if _pipeline is None:
        from kokoro import KPipeline
        _pipeline = KPipeline(lang_code='b', repo_id='hexgrad/Kokoro-82M')  # 'b' = British English
    return _pipeline


def speak(text, out_mp3, voice, speed, pause, force=False):
    """[text] spoken into [out_mp3] (mono, 96 kbps), with [pause] seconds of
    quiet before and after. Skips clips already made unless [force]."""
    if os.path.exists(out_mp3) and not force:
        return False
    import numpy as np
    import soundfile as sf
    parts = [a for _, _, a in pipeline()(text, voice=voice, speed=speed)]
    rate = 24000
    gap = np.zeros(int(rate * pause), dtype=np.float32)
    joined = [gap]
    for a in parts:
        joined += [np.asarray(a, dtype=np.float32), np.zeros(int(rate * 0.25), dtype=np.float32)]
    joined.append(gap)
    audio = np.concatenate(joined)
    os.makedirs(os.path.dirname(out_mp3), exist_ok=True)
    with tempfile.NamedTemporaryFile(suffix='.wav', delete=False) as t:
        wav = t.name
    try:
        sf.write(wav, audio, rate)
        subprocess.run(['ffmpeg', '-loglevel', 'error', '-y', '-i', wav, '-ac', '1', '-b:a', '96k', out_mp3],
                       check=True)
    finally:
        os.remove(wav)
    return True


def innerlands_clips():
    """(asset name, words) for every Explore/Envision step: its own words in
    Space, and Paper's / Deep Blue's where those differ."""
    index = json.load(open(os.path.join(ROOT, 'assets/meditations/index.json')))
    clips = []
    for m in index['meditations']:
        if m['id'] < 9:
            continue  # the original meditations have their own recordings
        doc = json.load(open(os.path.join(ROOT, 'assets/meditations', m['file'])))
        for i, s in enumerate(doc['segments']):
            base = f"innerlands/m{m['id']}_{i + 1:02d}"
            clips.append((base, s['description']))
            if s.get('paperDescription'):
                clips.append((base + '_paper', s['paperDescription']))
            if s.get('waterDescription'):
                clips.append((base + '_water', s['waterDescription']))
    return clips


def kids_clips():
    """(asset name, words) for every line Inner Beasties says (the list and
    each clip's name from tool/kids_lines.py)."""
    lines = json.load(open(os.path.join(ROOT, 'assets/kids/voice/lines.json')))
    return [(name, text) for text, name in lines.items()]


def main():
    args = sys.argv[1:]
    force = '--force' in args
    what = (args or ['samples'])[0]
    if what == 'samples':
        out = os.path.join(ROOT, 'build', 'tts_samples')
        lines = ["Take a deep breath. Let your breath find its own easy rhythm.",
                 "Press and hold that place. Let go when the mist is the size of the feeling."]
        kid = ["Your beastie feels worried.", "Draw it! Any colours you like."]
        for v in ['bf_emma', 'bf_isabella', 'bf_alice', 'bf_lily']:
            speak(' '.join(lines), os.path.join(out, f'calm_{v}.mp3'), v, CALM['speed'], CALM['pause'], True)
            speak(' '.join(kid), os.path.join(out, f'friendly_{v}.mp3'), v, FRIENDLY['speed'], FRIENDLY['pause'], True)
        print('samples in', out)
        return
    if what == 'innerlands':
        clips, folder, style = innerlands_clips(), os.path.join(ROOT, 'assets/audio'), CALM
    elif what == 'kids':
        clips, folder, style = kids_clips(), os.path.join(ROOT, 'assets/kids/voice'), FRIENDLY
    else:
        sys.exit(__doc__)
    # what each clip says (and in which voice): changed words are spoken again
    record_path = os.path.join(ROOT, 'tool', 'tts_records', what + '.json')
    os.makedirs(os.path.dirname(record_path), exist_ok=True)
    record = json.load(open(record_path)) if os.path.exists(record_path) else {}
    made = 0
    for n, (name, text) in enumerate(clips):
        said = hashlib.sha1(f"{style['voice']}|{style['speed']}|{text}".encode('utf-8')).hexdigest()[:12]
        out = os.path.join(folder, name + '.mp3')
        if os.path.exists(out) and name not in record:
            record[name] = said  # made before the record was kept: taken as it is
        changed = record.get(name) != said
        if speak(text, out, force=force or changed, **style):
            made += 1
        record[name] = said
        if n % 25 == 0:
            print(f'{n + 1}/{len(clips)}', flush=True)
    with open(record_path, 'w') as f:
        json.dump(record, f, indent=1, sort_keys=True)
    print(f'{made} made, {len(clips) - made} already there')


if __name__ == '__main__':
    main()
