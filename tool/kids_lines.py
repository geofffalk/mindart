#!/usr/bin/env python3
"""Every line Inner Beasties says, for its generated voice: read from the
places the words live in lib/kids (each exercise's `_words`, the becoming
and stepping-out words, the grown-up line, the chooser), with a feeling's
name filled in for each of the eight feelings, and a worry as "your worry
monster" (a name the child gives can't be recorded ahead: the worry screen
says that version instead). Writes assets/kids/voice/lines.json (each line
and its clip's name, from the words themselves); then
  ~/.cache/mindart-tts/bin/python tool/gen_tts_audio.py kids
makes the clips. test/kids_voice_test.dart checks every line the
exercises say is in the list.

    python3 tool/kids_lines.py
"""
import hashlib
import json
import os
import re

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), '..'))
KIDS = os.path.join(ROOT, 'lib', 'kids')
FEELINGS = ['happy', 'excited', 'calm', 'sad', 'lonely', 'worried', 'cross', 'scared']

# (file, the start of the code holding the words; it runs to the next '};' or '}\n')
SOURCES = [
    ('checkin_screen.dart', 'String get _words =>'),
    ('where_screen.dart', 'String get _words =>'),
    ('worry_screen.dart', 'String get _words =>'),
    ('head_screen.dart', 'String get _words =>'),
    ('balloon_screen.dart', 'String _words(bool inward) =>'),
    ('kids_ritual.dart', 'String get becomeWords {'),
    ('kids_ritual.dart', 'String? get stepOutWords {'),
    ('kids_widgets.dart', 'String? grownUpWords('),
    ('choose_beastie.dart', "words: chosen == null"),
    ('calm_screen.dart', 'String get _words =>'),
    ('break_screen.dart', 'String get _words =>'),
    ('glow_screen.dart', 'static const parts ='),
    ('glow_screen.dart', 'String get _words =>'),
    ('squeeze_screen.dart', 'static const parts ='),
    ('squeeze_screen.dart', 'String get _words =>'),
    ('tree_feet_screen.dart', 'String get _words =>'),
    ('pizza_screen.dart', 'String get _words =>'),
    ('before_after_screen.dart', 'String get _words =>'),
    ('before_after_screen.dart', "_tell = '"),
]

# a Dart string literal, single or double quoted (escapes kept simple)
LITERAL = re.compile(r"'((?:[^'\\]|\\.)*)'|\"((?:[^\"\\]|\\.)*)\"")


def block(text, start):
    i = text.index(start)
    semi = text.index(';', i)
    if start.endswith('=>') and 'switch (' not in text[i:semi]:
        return text[i:semi]  # a one-line getter
    ends = [e for e in (text.find('\n      };', i), text.find('\n  }\n', i), text.find('\n        return KidsStage', i),
                        text.find('\n  ];', i)) if e > 0]
    j = min(ends) if ends else len(text)
    if start.startswith(('words:', "_tell = '")):
        j = text.index('\n', i)
    return text[i:j]


def expand(s):
    s = s.replace("\\'", "'").replace('\\"', '"')
    out = [s]
    if '$_it' in s:
        out = [x.replace('$_it', 'your worry monster') for x in out]
    name = re.compile(r'\$\{[^}]*\.name\}')
    if any(name.search(x) for x in out):
        out = [name.sub(f, x) for x in out for f in FEELINGS]
    return out


def lines():
    found = []
    for file, start in SOURCES:
        text = open(os.path.join(KIDS, file)).read()
        for m in LITERAL.finditer(block(text, start)):
            s = m.group(1) if m.group(1) is not None else m.group(2)
            if not re.search(r'[A-Za-z]{2}', s) or s.startswith(('package:', 'assets/')):
                continue
            # a few literals in these blocks aren't words said (keys, ids)
            if re.fullmatch(r'[a-z_]+', s):
                continue
            for x in expand(s):
                if x not in found:
                    found.append(x)
    return found


if __name__ == '__main__':
    out = lines()
    path = os.path.join(ROOT, 'assets', 'kids', 'voice', 'lines.json')
    os.makedirs(os.path.dirname(path), exist_ok=True)
    named = {t: 'line_' + hashlib.sha1(t.encode('utf-8')).hexdigest()[:12] for t in out}
    with open(path, 'w') as f:
        json.dump(named, f, indent=1, ensure_ascii=False)
    print(len(out), 'lines ->', os.path.relpath(path, ROOT))
