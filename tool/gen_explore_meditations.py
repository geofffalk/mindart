#!/usr/bin/env python3
"""The "Explore" meditations: body-awareness art-making practices drawn from
art therapy (Focusing-Oriented Art Therapy's felt sense and clearing a space,
safe-place imagery, body mapping, breath before/after drawing, an inner
helper), written for the app's steps: breathing, appearing, scanning,
locating, focusing, recording, opening, reviewing.

The words are original (written for the app, not copied from any source) and
make no therapeutic claims; they need review (Dekyi-Lee) before release. No
audio yet: each step runs for its `duration` with the words on screen. When
recordings exist, set each step's "audio" below (an asset name, as the other
meditations use) and re-run.

    python3 tool/gen_explore_meditations.py      # writes assets/meditations/meditation_9..20.json
"""
import json
import os

from story_lines import STORY  # noqa: E402

ROOT = os.path.join(os.path.dirname(__file__), '..')

# the graphic each kind of step uses (as in the Transformation meditations)
BODY = ['body_full']
GRAPHIC = {
    'breathing': dict(start=[], style=1, speed=100),
    'appearing': dict(start=BODY, style=1, speed=50),
    'scanning': dict(start=BODY, style=1, speed=100),
    'locating': dict(start=BODY, style=2, speed=600, seq=5),
    'focusing': dict(start=BODY, style=2, speed=100),
    'recording': dict(start=BODY, style=2, speed=100),
    'opening': dict(start=BODY, style=2, speed=100, seq=5),
    'reviewing': dict(start=BODY, style=2, speed=100),
}
GRAPHIC_ID = {'breathing': 1, 'appearing': 1, 'scanning': 1, 'locating': 1, 'focusing': 8,
              'recording': 8, 'opening': 2, 'reviewing': 17}

# shared openings
SETTLE = [
    ('breathing', 'Take a deep breath.', 12),
    ('breathing', 'Let your breath find its own easy rhythm.', 15),
]
SAFE = ('focusing', 'If at any point this feels like too much, open your eyes, feel your feet on the ground '
        'and look around the room.', 12)
BEGIN = ('recording', 'Press the paintbrush button to begin.', 120)
READY = ('recording', "Press the paintbrush button when you're ready.", 120)

# Moons: dim, heavy moons circling close round the body (each at its own
# height, spaced round), drifting out to a wide, high orbit where each is a
# faint star. Not kept to the body's outline.
MOON = ['#B4ADCC', '#6E6789', '#24212F']  # light, mid, dark
STAR = ['#FFFFFF', '#CFE2FF', '#9DBBEA']
MOON_AT = [(0.55, 0.0), (0.7, 0.33), (0.85, 0.66)]  # height, phase


def moons(away=(), going=None, appear=False):
    out = []
    for i, (h, phase) in enumerate(MOON_AT):
        far = i in away
        moving = i == going
        orbit = {'radius': [0.3, 0.72] if moving else (0.72 if far else 0.3),
                 'height': [h, h + 0.22] if moving else (h + 0.22 if far else h),
                 'periodSeconds': 24, 'phase': phase}
        o = {'at': [0, 0, h], 'orbit': orbit, 'style': 'moon', 'seconds': 12 if moving else 4,
             'size': [0.065, 0.012] if moving else (0.012 if far else ([0, 0.065] if appear else 0.065)),
             'colours': STAR if far and not moving else MOON}
        if moving:
            o['to'] = STAR
        out.append(o)
    return out


# Envision's meditations (their own group on the Meditate screen).
ENVISION_IDS = range(28, 33)

# ---- Envision's horizon scene (no body): positions are fractions of the
# area (x across, y down; the horizon at 0.62, drawings float at 0.78),
# sizes fractions of its width.
WISH = ['#FFD27A', '#FFE9B8', '#FFFFFF']
DIM_MOON = ['#A9A2C2', '#5E5873', '#201D2B']
PATH = ['#FFD9A0']
DAWN_FROM = ['#FF8A4C', '#FFB27A', '#FFE6CC']
DAWN = ['#FFC46B', '#FFE1A8', '#FFF8EC']
WALKER = ['#FFFFFF', '#CFE2FF', '#9DBBEA']
SEEDC = ['#9CFFB0', '#D8FFE0', '#FFFFFF']


def NEBULA(look):
    """The last step: the drawings rise into the sky and burst into nebulae of
    their own colours (they are kept in the Journal)."""
    look['look']['drawings'] = 'nebula'
    return ('reviewing', 'Now let your drawings go out among the stars. They are kept safe in your journal.', 48, look)


def scene(*lights, paths=()):
    return {'look': {'lights': list(lights), 'paths': list(paths)}}


def wish(appear=False, grow=False, big=False):
    size = [0, 0.035] if appear else ([0.035, 0.06] if grow else (0.06 if big else 0.035))
    return {'at': [0.62, 0.57], 'size': size, 'seconds': 10 if grow else 6, 'colours': WISH}


def obstacle(appear=False):
    return {'at': [0.42, 0.47], 'size': [0, 0.05] if appear else 0.05, 'seconds': 6, 'colours': DIM_MOON,
            'style': 'moon'}


def way(grow=None):
    p = {'points': [[0.5, 0.98], [0.26, 0.72], [0.36, 0.6], [0.62, 0.57]], 'colours': PATH}
    if grow:
        p['growSeconds'] = grow
    return p


def dawn(rising=False):
    if rising:
        return {'at': [0.5, 0.66], 'moveTo': [0.5, 0.4], 'size': [0.05, 0.08], 'seconds': 30,
                'colours': DAWN_FROM, 'to': DAWN}
    return {'at': [0.5, 0.4], 'size': 0.08, 'colours': DAWN}


ROAD = [[0.5, 0.98], [0.62, 0.8], [0.42, 0.7], [0.56, 0.6]]
ROAD_AT = [(0.5, 0.92), (0.46, 0.72), (0.56, 0.61)]  # start, middle, end


def road(grow=None):
    p = {'points': ROAD, 'colours': ['#9DBBEA'], 'width': 0.006}
    if grow:
        p['growSeconds'] = grow
    return p


def walker(at, to=None):
    w = {'at': list(ROAD_AT[at]), 'size': 0.012, 'colours': WALKER, 'style': 'star'}
    if to is not None:
        w['moveTo'] = list(ROAD_AT[to])
        w['seconds'] = 30
    return w


def setback(appear=False, leave=False):
    size = [0, 0.03] if appear else ([0.03, 0] if leave else 0.03)
    return {'at': [0.6, 0.68], 'size': size, 'seconds': 6, 'colours': DIM_MOON, 'style': 'moon'}


def future_self(coming=False):
    if coming:
        return {'at': [0.5, 0.6], 'moveTo': [0.5, 0.42], 'size': [0.015, 0.07], 'seconds': 25, 'colours': WISH}
    return {'at': [0.5, 0.42], 'size': 0.07, 'colours': WISH}


def thanks(appear=False):
    return {'at': [0.24, 0.3], 'size': [0, 0.014] if appear else 0.014, 'seconds': 5, 'colours': WALKER,
            'style': 'star'}


def seed_light(appear=False):
    return {'at': [0.5, 0.66], 'size': [0, 0.022] if appear else 0.022, 'seconds': 6, 'colours': SEEDC}


def shoot(grow=None):
    stem = {'points': [[0.5, 0.66], [0.49, 0.56], [0.51, 0.48], [0.5, 0.42]], 'colours': ['#9CFFB0'], 'width': 0.007}
    leaf_l = {'points': [[0.495, 0.53], [0.45, 0.5], [0.43, 0.47]], 'colours': ['#9CFFB0'], 'width': 0.005}
    leaf_r = {'points': [[0.505, 0.47], [0.55, 0.44], [0.57, 0.41]], 'colours': ['#9CFFB0'], 'width': 0.005}
    out = [stem, leaf_l, leaf_r]
    if grow:
        for i, p in enumerate(out):
            p['growSeconds'] = grow if i == 0 else grow * 0.8
    return out


# Roots: tendrils of the horizon's blue light growing in to meet them.
TENDRILS = ['#5CC8FF', '#3D7BFF']

# Tree of Life's fruit, in the hands.
FRUIT = ['#FF8A5B', '#FFC38A', '#FFF0E0']


def fruit(size, to=None, seconds=3):
    return [{'at': [x, -0.03, 0.47], 'size': [size, size if to is None else to], 'seconds': seconds,
             'colours': FRUIT} for x in (0.39, -0.39)]


MEDITATIONS = {
    9: ('Felt Sense', [
        *SETTLE,
        ('appearing', 'Bring your attention gently inside, to the middle of your body.', 20),
        SAFE,
        ('scanning', 'Ask yourself, "How am I, right now?" Don\'t answer straight away.', 25),
        ('scanning', 'Let a feeling come, in its own time. It may be vague at first.', 25),
        ('locating', 'Touch the place on the screen where you feel it most.', 22),
        ('focusing', 'Stay with it in a friendly way, as you would with a shy animal.', 20),
        ('focusing', 'How big is it? Where are its edges?', 20),
        ('focusing', 'Does it have a shape?', 18),
        ('focusing', 'If it had a colour, what would it be?', 20),
        ('focusing', 'What is its texture? Is it heavy or light, still or moving?', 25),
        ('focusing', 'Is there a word, a phrase or an image that fits it just right?', 30),
        ('focusing', 'Check it against the feeling. Does it fit? If not, let a better one come.', 30),
        ('focusing', 'Now draw the feeling, or its image, just as it is.', 15),
        (*BEGIN, 1, 'Felt sense'),
        ('opening', 'Look at your drawing, then back at the feeling in your body.', 20),
        ('opening', 'Does the drawing fit the feeling? What is it like now?', 25),
        ('opening', 'Ask it gently: what does it need?', 30),
        ('opening', 'Listen, without needing an answer. Notice if anything shifts.', 40),
        ('focusing', 'Now draw the feeling as it is now.', 15),
        (*READY, 2, 'Now'),
        ('reviewing', 'Swipe between your drawings to compare them. What has changed?', 120),
    ]),
    10: ('Clearing a Space', [
        *SETTLE,
        ('appearing', 'Turn your attention to the middle of your body, your chest and belly.', 20),
        SAFE,
        ('scanning', 'Ask yourself, "How am I right now? What is between me and feeling all right?"', 25),
        ('scanning', "Let one concern come. You don't need to go into it.", 20),
        ('focusing', 'Give it a simple image: a box, a stone, a parcel, a colour.', 20),
        ('focusing', 'Now imagine setting it down outside you, at whatever distance feels comfortable.', 25),
        ('focusing', "It hasn't gone. It's waiting there, a little way off.", 15),
        ('focusing', 'Is there anything else between you and feeling all right?', 20),
        ('focusing', 'Let each one come, give it an image, and set it down beside the first.', 40),
        ('opening', 'When the space feels clear, ask: "Apart from all these, can I feel all right?"', 25),
        ('scanning', 'Notice where in your body that all-right feeling is.', 25),
        ('locating', 'Touch the place where you feel it.', 22),
        ('focusing', 'Let it spread a little. Notice its colour, its warmth, its texture.', 30),
        ('focusing', 'Now draw the place that feels all right, as an image, colour or words.', 15),
        (*BEGIN, 1, 'All right'),
        ('opening', "Look at what you set aside. Is there one you'd like to take back now, or leave for later?", 30),
        ('opening', 'Whatever you choose is fine.', 10),
        ('reviewing', 'Take a moment with your drawing. You can come back to this place whenever you need.', 60),
    ]),
    11: ('Safe Place', [
        *SETTLE,
        ('appearing', 'Bring your attention to your body, from your feet up to the top of your head.', 25),
        SAFE,
        ('scanning', 'Imagine a place where you feel completely safe and at ease. It can be real or imagined.', 25),
        ('scanning', 'Look around it. What do you see? What can you hear? Is it warm or cool?', 30),
        ('scanning', 'Notice how your body feels as you rest there.', 25),
        ('locating', 'Touch the place in your body where you feel that ease most.', 22),
        ('focusing', 'What colour is the feeling?', 18),
        ('focusing', 'Is it soft or firm, warm or cool, still or flowing?', 25),
        ('focusing', 'Breathe into it and let it grow a little, as far as feels comfortable.', 30),
        ('focusing', 'Is there a word or a small gesture that could bring this feeling back?', 25),
        ('focusing', 'Now draw your safe place, or the feeling of it, as an image, colour or words.', 15),
        (*BEGIN, 1, 'Safe place'),
        ('opening', 'Look at your drawing and notice the feeling in your body again.', 25),
        ('opening', 'This place is yours. You can return to it whenever you need.', 20),
        ('reviewing', 'Take a moment with your drawing before you finish.', 60),
    ]),
    # several feelings in turn, each placed in the body in its own colour
    # (a 'feel' step: locating, with the feeling's name and colour); any can
    # be skipped; then the whole map is shown before drawing
    12: ('Body Map', [
        *SETTLE,
        ('appearing', 'Bring your attention to your body, from your feet up to the top of your head.', 25),
        SAFE,
        ('scanning', 'Bring to mind how you feel today. Several feelings may be here at once.', 25),
        ('scanning', "We'll look for a few of them in turn. Hold your finger where you feel each one. "
                     "If one isn't there today, skip ahead.", 20),
        ('feel', 'Calm', '#6FB7FF', 'Calm. Where do you feel calm, if anywhere?', 30),
        ('feel', 'Discomfort', '#D7263D', 'Discomfort. Where do you feel any discomfort?', 30),
        ('feel', 'Excitement', '#FFB627', 'Excitement. Where do you feel excitement or energy?', 30),
        ('feel', 'Sadness', '#8E6CFF', 'Sadness. Where do you feel any sadness?', 30),
        ('feel', 'Tension', '#FF7A1A', 'Tension. Where do you feel tension or holding?', 30),
        ('focusing', 'Look at the map of your feelings. Notice where they are, and where there is space.', 30),
        ('focusing', 'Which one is asking for your attention most? Notice its colour, its shape, its texture.', 30),
        ('focusing', 'Now draw your body map: the feelings, their colours, and where they live.', 15),
        (*BEGIN, 1, 'Body map'),
        ('opening', 'Look at your map. Is there a place that feels calm or neutral? Rest your attention there for a moment.', 30),
        ('reviewing', 'Take a moment with your map before you finish.', 60),
    ]),
    13: ('Breath', [
        ('breathing', 'Take a deep breath.', 12),
        ('appearing', 'Notice how you feel right now, just as you are.', 20),
        SAFE,
        ('focusing', 'Before you begin, draw how you feel right now, quickly, without thinking too much.', 15),
        (*BEGIN, 1, 'Before'),
        ('breathing', 'Now breathe slowly in... and slowly out.', 20),
        ('breathing', 'Let each out-breath be a little longer than the in-breath.', 30),
        ('scanning', 'Feel the breath moving in your body.', 25),
        ('locating', 'Touch the place where you feel your breath most clearly.', 22),
        ('focusing', 'Rest your attention there. Feel it rise and fall.', 30),
        ('focusing', 'Notice its rhythm, its temperature, its texture.', 30),
        ('focusing', 'With each out-breath, let your body soften a little.', 40),
        ('focusing', 'Now draw how you feel now.', 15),
        (*READY, 2, 'After'),
        ('reviewing', 'Swipe between your two drawings. What is different?', 120),
    ]),
    14: ('Inner Helper', [
        *SETTLE,
        ('appearing', 'Bring your attention to your body, from your feet up to the top of your head.', 25),
        SAFE,
        ('scanning', 'Imagine a presence that is wise and kind towards you: a person, an animal, a light, or simply a feeling.', 30),
        ('scanning', "Let it come in its own way. If what comes doesn't feel kind, let it go and invite another.", 30),
        ('scanning', 'Notice how your body responds to its presence.', 25),
        ('locating', 'Touch the place in your body where you feel its support.', 22),
        ('focusing', 'What is that support like there? Warm, steady, light?', 25),
        ('focusing', "Is there something you'd like to ask it?", 20),
        ('focusing', 'Ask, and listen for an answer. It may come as words, an image or a feeling.', 40),
        ('focusing', 'Thank it, and know you can return to it.', 15),
        ('focusing', 'Now draw your helper, or how its support feels, as an image, colour or words.', 15),
        (*BEGIN, 1, 'Helper'),
        ('opening', 'Look at your drawing and feel that support in your body again.', 25),
        ('reviewing', 'Take a moment with your drawing before you finish.', 60),
    ]),
    # Focusing-based (Gendlin's method; the words are our own): sensing a
    # whole bodily feeling, finding words or an image that fit it, asking
    # what it needs, noticing it shift. Transformation's shape: Before, After.
    15: ('Inner Listening', [
        ('breathing', 'Take a slow breath in, and let it go.', 12),
        ('breathing', 'Let your body be held by whatever is underneath you.', 15),
        ('appearing', 'Bring your attention inside, to your throat, your chest and your belly.', 20),
        SAFE,
        ('scanning', 'Ask quietly inside, "What is here for me right now?" Then wait.', 25),
        ('scanning', 'Notice whatever comes, without sorting it or trying to fix it.', 20),
        ('scanning', 'If several things come, set each one down beside you for now, and choose one to be with.', 30),
        ('locating', 'Touch the place in your body where this one lives.', 22),
        ('focusing', 'Keep it company, as you would sit with a friend who is still finding their words.', 20),
        ('focusing', 'It may be hazy at first: a whole feeling about the matter, not yet clear.', 20),
        ('focusing', 'Is it heavy or light? Tight, jumpy, warm, cold?', 25),
        ('focusing', 'Let a word, a picture or a phrase come that describes it.', 30),
        ('focusing', 'Offer that word back to the feeling. Does it match? If not, wait for a truer one.', 30),
        ('focusing', 'Now draw it, just as it is.', 15),
        (*BEGIN, 1, 'Before'),
        ('focusing', 'Come back to the place in your body, and greet the feeling again.', 20),
        ('focusing', 'Gently wonder: what is it about all this that makes it feel this way?', 30),
        ('focusing', 'Then ask it: what would help you feel a little easier?', 30),
        ('opening', 'Wait, and welcome whatever answer comes, even if it is small or unexpected.', 40),
        ('opening', 'Notice any easing, shifting or release in your body, however slight.', 30),
        ('opening', 'Thank this part of you for what it showed you.', 15),
        ('focusing', 'Now draw how it is now.', 15),
        (*READY, 2, 'After'),
        ('reviewing', 'Swipe between your drawings to compare them. What has changed?', 120),
    ]),
    # The four movements of RAIN (recognise, allow, investigate, care), in
    # words of our own: meeting a difficult feeling with kindness.
    16: ('Turning Toward', [
        *SETTLE,
        ('appearing', 'Bring your attention to your body, from your feet up to the top of your head.', 25),
        SAFE,
        ('scanning', 'Think of something that has been weighing on you lately. Choose something that is not overwhelming.', 25),
        ('scanning', 'Notice which feeling arrives with it. Give it a simple name, if you can: worry, hurt, anger...', 25),
        ('locating', 'Touch the place in your body where you feel it most.', 22),
        ('focusing', "Now let it be here. You don't need to like it or change it. Just let it stay.", 25),
        ('focusing', 'You might say to yourself, "This can be here for now."', 15),
        ('focusing', 'Breathe gently around it, as if making a little more room.', 25),
        ('focusing', 'Draw this feeling as it is right now.', 15),
        (*BEGIN, 1, 'Before'),
        ('focusing', 'Look at the feeling with curiosity, as you would at something new.', 20),
        ('focusing', 'How does it feel in your body? Where are its edges? Does it move?', 30),
        ('focusing', 'What might this feeling be trying to protect?', 30),
        ('focusing', 'What would comfort it most right now? Company, patience, gentleness, reassurance?', 30),
        ('opening', 'Offer it that, as warmly as you can. You might rest a hand over the place you touched.', 30),
        ('opening', 'If warmth is hard to find, imagine someone who cares about you offering it instead.', 25),
        ('opening', 'Rest here, and notice how your body feels as it receives this care.', 40),
        ('focusing', 'Draw the feeling as it is now.', 15),
        (*READY, 2, 'After'),
        ('reviewing', 'Swipe between your drawings. What has changed, and what has stayed?', 120),
    ]),
    # Colour Breathing (Inner Lands): a soothing colour breathed in to the
    # place where a feeling sits. The mist orb paces the breath, in the
    # middle at first, then in the corner as a guide. Step options (a dict
    # as the last item): guide 'centre'/'corner', colourBreath 'choose'
    # (hold the orb to pick the colour) or 'flow' (the breath carries it in).
    17: ('Colour Breathing', [
        ('breathing', 'Take a deep breath.', 12, {'guide': 'centre'}),
        ('breathing', 'Let your breathing follow the light: in as it grows, out as it fades.', 25, {'guide': 'centre'}),
        ('appearing', 'Bring your attention to your body, from your feet up to the top of your head.', 25, {'guide': 'corner'}),
        (*SAFE, {'guide': 'corner'}),
        ('scanning', 'Think of a feeling you would like to ease. Choose something that is not overwhelming.', 25, {'guide': 'corner'}),
        ('scanning', 'Notice where in your body you feel it.', 20, {'guide': 'corner'}),
        ('locating', 'Press and hold that place. Let go when the mist is the size of the feeling; move your finger up or down to change its colour, left or right to darken or lighten it.', 40, {'guide': 'corner'}),
        ('focusing', 'Notice its colour, its size, and how heavy or light it feels.', 20, {'guide': 'corner'}),
        ('focusing', 'Draw the feeling just as it is.', 15),
        (*BEGIN, 1, 'Before'),
        ('breathing', 'Now imagine a colour that would soothe this feeling. Press and hold the light until it turns '
                      'that colour, then let go.', 40, {'guide': 'centre', 'colourBreath': 'choose'}),
        ('focusing', 'Breathe in slowly as the light grows. Imagine the soothing colour coming in with your breath, '
                     'down your throat and filling your lungs.', 30, {'guide': 'corner', 'colourBreath': 'flow'}),
        ('focusing', 'As you breathe in, let it flow on from your lungs to the place you chose, and gather there.',
         30, {'guide': 'corner', 'colourBreath': 'flow'}),
        ('focusing', 'As you breathe out, let a little of the old colour rise and leave with your breath.', 30,
         {'guide': 'corner', 'colourBreath': 'flow'}),
        ('focusing', 'With each breath, a little more of the soothing colour gathers there.', 40,
         {'guide': 'corner', 'colourBreath': 'flow'}),
        ('focusing', 'Keep breathing at your own pace. Notice how the place feels as its colour changes.', 40,
         {'guide': 'corner', 'colourBreath': 'flow'}),
        ('focusing', 'Rest for a moment. Notice the colour there now, and how your body feels.', 25, {'guide': 'corner'}),
        ('focusing', 'Draw the place as it is now.', 15),
        (*READY, 2, 'After'),
        ('reviewing', 'Swipe between your drawings. What has changed?', 120),
    ]),

    # Progressive relaxation (a public-domain method; the words are ours):
    # each area tensed gently, then let go. Inner Lands: the area's mist goes
    # a tight warm red while tensed and melts to soft blue as it's released.
    18: ('Tension and Release', [
        *SETTLE,
        ('appearing', 'Bring your attention to your body, from your feet up to the top of your head.', 25),
        SAFE,
        ('focusing', 'Before you begin, draw how your body feels right now: where it is tight, and where it is easy.', 15),
        (*BEGIN, 1, 'Before'),
        ('scanning', 'We will move up through the body, gently tightening each part, then letting it go. '
                     'Use about half your strength, and skip any part that hurts.', 20),
        *[step for (area, tense, release) in [
            ('feet', 'Your feet. Curl your toes and tighten your feet. Hold, and notice the tension.',
             'And let go. Let your feet soften and spread. Notice the difference.'),
            ('base', 'Your legs. Tighten your thighs and calves. Hold it there.',
             'And release. Feel your legs grow heavy and warm as they let go.'),
            ('solarplexus', 'Your belly. Draw it in and hold it firm.',
             'And let it go. Let your belly be soft, and your breath move freely.'),
            (('heart', 'arms'), 'Your hands and arms. Make fists and tighten your arms. Hold.',
             'And release. Let your hands open and your arms rest.'),
            (('heart', 'shoulders'), 'Your shoulders. Lift your shoulders up towards your ears, and hold them there.',
             'And drop them. Let your shoulders fall, a little lower than before.'),
            ('head', 'Your face. Squeeze your eyes, wrinkle your nose, tighten your jaw. Hold.',
             'And let go. Let your forehead smooth, your jaw loosen, your eyes rest.'),
        ] for (fill, part) in [area if isinstance(area, tuple) else (area, None)] for step in [
            ('focusing', tense, 12, {'fill': fill, 'tension': 'tense', **({'part': part} if part else {})}),
            ('focusing', release, 20, {'fill': fill, 'tension': 'release', **({'part': part} if part else {})}),
        ]],
        ('scanning', 'Now rest, and feel your whole body. If any part is still holding on, breathe into it and let it soften.', 30),
        ('focusing', 'Draw how your body feels now.', 15),
        (*READY, 2, 'After'),
        ('reviewing', 'Swipe between your drawings. What has changed?', 120),
    ]),
    # Letting a worry go: drawn, held in a glass bubble, released into the stars.
    19: ('Balloon', [
        *SETTLE,
        ('appearing', 'Bring your attention to your body, from your feet up to the top of your head.', 25),
        SAFE,
        ('scanning', 'Bring to mind a worry that has been with you lately. Choose something that is not overwhelming.', 25),
        ('scanning', 'Notice where in your body you carry it.', 20),
        ('locating', 'Press and hold that place. Let go when the mist is the size of the worry; move your finger up or down to change its colour, left or right to darken or lighten it.', 40),
        ('focusing', 'Notice its size, its weight, its colour.', 20),
        ('focusing', 'Now draw the worry: as a picture, a shape, a colour or words.', 15),
        (*BEGIN, 1, 'Worry'),
        ('focusing', "Your worry is held in a glass bubble, light as air. Look at it for a moment. You don't need to solve it now.",
         25, {'balloon': 'hold'}),
        ('focusing', 'When you are ready, swipe the bubble upwards to let it go.', 45, {'balloon': 'hold'}),
        ('focusing', 'Watch it rise, higher and smaller, until it is one of the stars.', 25, {'balloon': 'away'}),
        ('focusing', 'Notice the place in your body where you carried it. What is it like now?', 25),
        ('focusing', 'If the worry comes back later, that is all right. You can let it go again.', 15),
        ('focusing', 'Draw how you feel now.', 15),
        (*READY, 2, 'Now'),
        ('reviewing', 'Take a moment with your drawing before you finish.', 60),
    ]),
    # An inner landscape or weather, drawn as it is, then a little kinder.
    20: ('Inner Weather', [
        *SETTLE,
        ('appearing', 'Bring your attention to your body, from your feet up to the top of your head.', 25),
        SAFE,
        ('scanning', 'If how you feel right now were weather, what would it be? Sunshine, mist, a storm, a still grey day...', 30),
        ('scanning', 'Or perhaps a landscape: wide or narrow, wild or frozen, bare or green. Let an image come.', 25),
        ('scanning', 'Where in your body do you feel this weather most?', 20),
        ('locating', 'Press and hold that place. Let go when the mist is the size of the weather; move your finger up or down to change its colour, left or right to darken or lighten it.', 40),
        ('focusing', 'Look around this inner landscape. What is the light like? Is there wind? What is underfoot?', 30),
        ('focusing', 'Draw your inner weather just as it is.', 15),
        (*BEGIN, 1, 'Now'),
        ('focusing', 'Look at your weather with kindness. There is no right or wrong weather.', 20),
        ('focusing', 'Imagine it changing a little, only as far as feels right: a gap in the clouds, a softer wind, a little warmth.', 35),
        ('opening', 'Notice how your body feels as the weather changes.', 30),
        ('focusing', 'Draw the weather as it is now, a little kinder.', 15),
        (*READY, 2, 'Kinder'),
        ('reviewing', 'Swipe between your drawings. What has changed?', 120),
    ]),

    # Grounding: roots grow from the soles into the ground; strength is
    # drawn up through them (mist rising from the feet to the crown).
    21: ('Roots', [
        *SETTLE,
        ('appearing', 'Bring your attention to your body, from your feet up to the top of your head.', 25),
        SAFE,
        ('scanning', 'Feel the weight of your body, and where it meets the ground beneath you.', 25, {'look': {'area': 'feet'}}),
        ('focusing', 'Bring your attention to the soles of your feet.', 20, {'look': {'area': 'feet'}}),
        ('focusing', 'Imagine roots growing from the soles of your feet, down into the ground.', 30,
         {'look': {'area': 'feet', 'roots': {'growSeconds': 25, 'tendrils': TENDRILS}}}),
        ('focusing', 'Let them spread out wide and deep, holding you steady.', 30, {'look': {'roots': {'tendrils': TENDRILS}}}),
        ('focusing', 'Feel how firmly you are held. Let the ground take your weight.', 25, {'look': {'roots': {'tendrils': TENDRILS}}}),
        ('focusing', 'As you breathe in, imagine drawing strength up through your roots, into your feet and legs, '
                     'and all the way up your body.', 30, {'look': {'roots': {'tendrils': TENDRILS}, 'rise': {'seconds': 25}}}),
        ('focusing', 'And again: up from the earth, through your whole body.', 30,
         {'look': {'roots': {'tendrils': TENDRILS}, 'rise': {'seconds': 25}}}),
        ('focusing', 'Draw your roots, and what they reach into.', 15, {'look': {'roots': {'tendrils': TENDRILS}}}),
        (*BEGIN, 1, 'Roots'),
        ('focusing', 'Look at your drawing. Notice how it feels to be held by the ground.', 25, {'look': {'roots': {'tendrils': TENDRILS}}}),
        ('reviewing', 'Take a moment with your drawing before you finish.', 60, {'look': {'roots': {'tendrils': TENDRILS}}}),
    ]),
    # What you carry, as small heavy moons circling close round the body;
    # one by one each drifts out to a wider, higher orbit and becomes a faint
    # star: still there, just further off.
    22: ('Moons', [
        *SETTLE,
        ('appearing', 'Bring your attention to your body, from your feet up to the top of your head.', 25),
        SAFE,
        ('scanning', "Think of what you are carrying at the moment: worries, tasks, old feelings, other people's "
                     "expectations.", 30, {'look': {'orbs': moons(appear=True)}}),
        ('scanning', 'Imagine each one as a small moon, circling close around you. Notice its pull, and how heavy '
                     'it feels.', 30, {'look': {'orbs': moons()}}),
        ('focusing', 'Draw what you are carrying, and how it pulls on you.', 15, {'look': {'orbs': moons()}}),
        (*BEGIN, 1, 'Carrying'),
        ('focusing', "Choose one you don't need to hold so close right now.", 20, {'look': {'orbs': moons()}}),
        ('focusing', 'Let it drift out, slowly, into a wider orbit. It is still there, just further away.', 25,
         {'look': {'orbs': moons(away=[0], going=0)}}),
        ('focusing', 'Choose another, and let it drift out too.', 25, {'look': {'orbs': moons(away=[0, 1], going=1)}}),
        ('focusing', 'And one more, if there is one.', 25, {'look': {'orbs': moons(away=[0, 1, 2], going=2)}}),
        ('focusing', 'Notice the space around you now, and how much lighter you feel.', 25,
         {'look': {'orbs': moons(away=[0, 1, 2])}}),
        ('focusing', 'Draw how you feel now, with more space around you.', 15),
        (*READY, 2, 'Space'),
        ('reviewing', 'Swipe between your drawings. What has moved further away?', 120,
         {'look': {'orbs': moons(away=[0, 1, 2])}}),
    ]),
    # The bridge drawing (an art therapy exercise): where you are, where you
    # want to be, the way across; then the first step.
    23: ('The Bridge', [
        *SETTLE,
        ('appearing', 'Bring your attention to your body, from your feet up to the top of your head.', 25),
        SAFE,
        ('scanning', 'Think about where you are in your life right now.', 25),
        ('scanning', 'And where you would like to be: a place, a feeling, a way of living.', 25),
        ('scanning', 'Notice where in your body you feel the distance between the two.', 20),
        ('locating', 'Press and hold that place. Let go when the mist is the size of the feeling; move your finger up or down to change its colour, left or right to darken or lighten it.', 40),
        ('focusing', 'Imagine a bridge from where you are to where you would like to be. What is it made of? '
                     'Is it long or short, steady or swaying?', 35),
        ('focusing', 'What is underneath it? Where are you on it?', 25),
        ('focusing', 'Draw your bridge: where you are, where you want to be, and the way across.', 15),
        (*BEGIN, 1, 'Bridge'),
        ('focusing', 'Look at your drawing. What would help you take one step along the bridge?', 30),
        ('opening', 'Imagine taking that step. Notice how your body feels.', 30),
        ('focusing', 'Draw that first step.', 15),
        (*READY, 2, 'First step'),
        ('reviewing', 'Swipe between your drawings.', 120),
    ]),
    # Tree of Life (from narrative practice; our own words), felt in the
    # body: roots from the feet, the trunk, the branching arms, the leaves
    # of the head, fruit in the hands.
    24: ('Tree of Life', [
        *SETTLE,
        ('appearing', 'Bring your attention to your body, from your feet up to the top of your head.', 25),
        SAFE,
        ('scanning', 'Imagine your body as a tree.', 20, {'look': {'area': 'feet'}}),
        ('focusing', 'Your roots: where you come from. The people, places and things that have shaped you.', 35,
         {'look': {'area': 'feet', 'roots': {'growSeconds': 25, 'tendrils': TENDRILS}}}),
        ('focusing', 'Your trunk: what holds you up. Your strengths, your values, what you are good at.', 35,
         {'look': {'area': 'trunk', 'roots': {'tendrils': TENDRILS}}}),
        ('focusing', 'Your branches: where you are reaching. Your hopes and dreams.', 35,
         {'look': {'area': 'arms', 'roots': {'tendrils': TENDRILS}}}),
        ('focusing', 'Your leaves: the people who matter to you, and those you matter to.', 35,
         {'look': {'area': 'head', 'roots': {'tendrils': TENDRILS}}}),
        ('focusing', 'Your fruit: the gifts you give to others, and what you have made.', 35,
         {'look': {'roots': {'tendrils': TENDRILS}, 'orbs': fruit(0, 0.05, 6)}}),
        ('focusing', 'Now draw your tree of life: roots, trunk, branches, leaves and fruit.', 15,
         {'look': {'roots': {'tendrils': TENDRILS}, 'orbs': fruit(0.05)}}),
        (*BEGIN, 1, 'Tree'),
        ('focusing', 'Look at your tree. What do you notice? What would you like to grow?', 30,
         {'look': {'roots': {'tendrils': TENDRILS}, 'orbs': fruit(0.05)}}),
        ('reviewing', 'Take a moment with your tree before you finish.', 60, {'look': {'roots': {'tendrils': TENDRILS}, 'orbs': fruit(0.05)}}),
    ]),
    # Body Map's feelings placed on a circle instead of the body: the longer
    # the hold, the more of you each takes up.
    25: ('Feelings Mandala', [
        *SETTLE,
        ('appearing', 'Bring your attention to how you feel, right now.', 20),
        SAFE,
        ('scanning', 'This circle is you, as you are today. Several feelings may be here at once.', 25),
        ('scanning', "We'll place a few of them in turn. Hold your finger where each belongs in the circle: the longer "
                     "you hold, the more of you it takes up. If one isn't here today, skip ahead.", 25),
        ('feel', 'Calm', '#6FB7FF', 'Calm. Where does calm belong in your circle, and how much of you does it fill?', 30),
        ('feel', 'Joy', '#FFD23F', 'Joy. Is there joy today? Place it, as large as it is.', 30),
        ('feel', 'Worry', '#B07CFF', 'Worry. Where does worry sit, and how much room does it take?', 30),
        ('feel', 'Sadness', '#4F7BFF', 'Sadness. Is there sadness? Place it, as large as it is.', 30),
        ('feel', 'Anger', '#FF4A3D', 'Anger or frustration. Where does it sit, and how big is it?', 30),
        ('feel', 'Tiredness', '#9AA6BC', 'Tiredness. How much of you is tired today?', 30),
        ('focusing', 'Look at your mandala. Which feelings take up the most room? Where is there space?', 30),
        ('focusing', 'Draw your mandala: the feelings, their colours, and how they sit together.', 15),
        (*BEGIN, 1, 'Mandala'),
        ('reviewing', 'Take a moment with your mandala before you finish.', 60),
    ]),
    # A scribble made with eyes closed, then an image found in it and drawn
    # out of it (over the scribble itself).
    26: ('Scribble', [
        *SETTLE,
        ('appearing', 'Bring your attention to your body, from your feet up to the top of your head.', 25),
        SAFE,
        ('scanning', 'Notice how you feel right now, without needing to name it.', 25),
        ('focusing', 'In a moment the page will go dark. Let your hand move freely: loops, lines, scribbles. '
                     'Let the feeling move your hand.', 25),
        (*BEGIN, 1, 'Scribble', {'paint': {'eyesClosed': True}}),
        ('focusing', 'Now look at your scribble. Turn it in your mind, and look at it from different sides.', 25),
        ('focusing', 'Can you find a shape in it: a creature, a face, a place? Let it find you.', 30),
        ('focusing', 'Draw over your scribble to bring out what you found.', 15),
        (*READY, 2, 'Found', {'paint': {'startFrom': 1}}),
        ('reviewing', 'Swipe between your drawings. What did you find?', 120),
    ]),
    # The mask: the face shown to the world, and what lies underneath.
    27: ('Mask', [
        *SETTLE,
        ('appearing', 'Bring your attention to your body, from your feet up to the top of your head.', 25),
        SAFE,
        ('scanning', 'Think about the face you show the world: how you seem to others.', 25),
        ('scanning', 'And what lies underneath it, that others may not see.', 25),
        ('scanning', 'Notice where in your body you feel the part that stays hidden.', 20),
        ('locating', 'Press and hold that place. Let go when the mist is the size of the feeling; move your finger up or down to change its colour, left or right to darken or lighten it.', 40),
        ('focusing', 'Draw your mask: the face you show.', 15),
        (*BEGIN, 1, 'Mask'),
        ('focusing', 'Now gently turn towards what is underneath. What does it look like? How does it feel?', 30),
        ('focusing', 'There is no need to share it with anyone. Just let it be seen, here, by you.', 25),
        ('focusing', 'Draw what is underneath.', 15),
        (*READY, 2, 'Underneath'),
        ('reviewing', 'Swipe between your drawings. What do the two have to say to each other?', 120),
    ]),
    # ---- Envision (Inner Lands): picturing what you hope for, felt in the
    # body, always with a way towards it. From the research on goal-setting
    # and imagery (no claims that thinking makes things happen): mental
    # contrasting with an if-then plan (Oettingen's WOOP; Gollwitzer's
    # implementation intentions), the Best Possible Self exercise, mental
    # rehearsal of the process, connecting with your future self, and
    # values-based intention with gratitude. Words are our own.
    28: ('Wish and the Way', [
        *SETTLE,
        SAFE,
        ('scanning', 'Think of a wish you have at the moment: something that matters to you, and that is within your '
                     'influence. Choose one that is challenging but possible.', 30, scene(wish(appear=True))),
        ('scanning', 'Put it into a few words.', 15, scene(wish())),
        ('focusing', 'Now imagine the best outcome. If your wish came true, what would be the best thing about it? '
                     'Picture it as clearly as you can.', 30, scene(wish(grow=True))),
        ('focusing', 'Notice how it feels to imagine it.', 25, scene(wish(big=True))),
        ('focusing', 'Draw the outcome you imagined.', 15, scene(wish(big=True))),
        (*BEGIN, 1, 'Wish'),
        ('focusing', 'Now ask: what is it in me that holds me back? A habit, a feeling, a thought. Find the main one.', 30,
         scene(wish(big=True), obstacle(appear=True))),
        ('focusing', 'Picture it clearly. When does it show up, and how?', 30, scene(wish(big=True), obstacle())),
        ('focusing', 'What could you do when it shows up? One action, or one thought.', 30,
         scene(wish(big=True), obstacle(), paths=[way(grow=12)])),
        ('focusing', 'Make a plan in your own words: "When this happens, I will do that." Say it to yourself twice.', 30,
         scene(wish(big=True), obstacle(), paths=[way()])),
        ('focusing', 'Draw the way: the obstacle, and what you will do.', 15,
         scene(wish(big=True), obstacle(), paths=[way()])),
        (*READY, 2, 'Way'),
        ('reviewing', 'Tap your drawings to look at them closely: the wish, and the way.', 90,
         scene(wish(big=True), obstacle(), paths=[way()])),
        NEBULA(scene(wish(big=True), obstacle(), paths=[way()])),
    ]),
    29: ('Best Possible Self', [
        *SETTLE,
        SAFE,
        ('scanning', 'Choose one part of your life: your relationships, your work, your health, or something else.', 25,
         scene()),
        ('scanning', 'Imagine yourself a few years from now. Things have gone as well as they could, through your own '
                     'effort. You have done what you set out to do.', 35, scene(dawn(rising=True))),
        ('scanning', 'Look around this future. Where are you? Who is with you? What are you doing?', 35, scene(dawn())),
        ('focusing', 'Notice how it feels to be there. Stay with it for a moment.', 30, scene(dawn())),
        ('focusing', 'Draw a scene from this future.', 15, scene(dawn())),
        (*BEGIN, 1, 'Future'),
        ('focusing', 'Look at your drawing. What does it tell you about what you value?', 30, scene(dawn())),
        ('focusing', 'Is there one small thing you could do this week that points that way?', 30, scene(dawn())),
        ('reviewing', 'Take a moment with your drawing. Tap it to look closely.', 60, scene(dawn())),
        NEBULA(scene(dawn())),
    ]),
    30: ('Rehearsal', [
        *SETTLE,
        SAFE,
        ('scanning', 'Think of something coming up that matters to you: a conversation, an interview, a first step.', 25,
         scene(paths=[road(grow=10)])),
        ('scanning', 'Picture the start of it: where you are, who is there, what you can see and hear.', 30,
         scene(walker(0), paths=[road()])),
        ('scanning', 'Now walk through it slowly, step by step, as it might really go.', 35,
         scene(walker(0, 1), paths=[road()])),
        ('focusing', 'Notice any tension as you do. Breathe into it, and as you breathe out, let it soften a little.', 30,
         scene(walker(1), paths=[road()])),
        ('focusing', 'Now imagine something not going to plan. See yourself pausing, breathing, and responding calmly.', 35,
         scene(walker(1), setback(appear=True), paths=[road()])),
        ('focusing', 'Carry on through to the end, at your own steady pace.', 30,
         scene(walker(1, 2), setback(leave=True), paths=[road()])),
        ('focusing', 'Draw the way from here to there, with your first step on it.', 15, scene(walker(2), paths=[road()])),
        (*BEGIN, 1, 'Rehearsal'),
        ('focusing', 'What is the first thing you will do? When will you do it?', 30, scene(walker(2), paths=[road()])),
        ('reviewing', 'Take a moment with your drawing. Tap it to look closely.', 60, scene(walker(2), paths=[road()])),
        NEBULA(scene(walker(2), paths=[road()])),
    ]),
    # Meeting your future self: a warm light far off on the horizon that
    # comes nearer.
    31: ('Letter from Further On', [
        *SETTLE,
        SAFE,
        ('scanning', 'Imagine yourself some years from now: kind, steady, a little wiser. Picture them coming towards '
                     'you.', 30, scene(future_self(coming=True))),
        ('scanning', 'Notice how you feel in their presence.', 25, scene(future_self())),
        ('focusing', 'Ask them: what do you want me to know? Listen for one sentence.', 35, scene(future_self())),
        ('focusing', 'Ask them: what would help me now?', 30, scene(future_self())),
        ('focusing', 'Thank them.', 15, scene(future_self())),
        ('focusing', 'Draw or write what they told you.', 15, scene(future_self())),
        (*BEGIN, 1, 'Further on'),
        ('focusing', 'What is one small kindness you could do today for the person you are becoming?', 30,
         scene(future_self())),
        ('reviewing', 'Take a moment with your drawing. Tap it to look closely.', 60, scene(future_self())),
        NEBULA(scene(future_self())),
    ]),
    # Grounding, gratitude, a value planted as a seed, and an intention that
    # grows from it.
    32: ('Intention Seed', [
        *SETTLE,
        SAFE,
        ('focusing', 'Feel your feet on the ground, and the ground holding you.', 25, scene()),
        ('scanning', 'Bring to mind something you are grateful for today, however small.', 30, scene(thanks(appear=True))),
        ('focusing', 'Let yourself feel it for a moment.', 25, scene(thanks())),
        ('scanning', 'Now choose a value you want to live by today: courage, patience, kindness, honesty, or another.', 30,
         scene(thanks())),
        ('focusing', 'Imagine it as a seed, planted in good ground.', 30, scene(thanks(), seed_light(appear=True))),
        ('focusing', 'Set an intention: one way you will act on it today. Watch it begin to grow.', 30,
         scene(thanks(), seed_light(), paths=shoot(grow=20))),
        ('focusing', 'Draw your seed, and what it might grow into.', 15, scene(thanks(), seed_light(), paths=shoot())),
        (*BEGIN, 1, 'Seed'),
        ('reviewing', 'Take a moment with your drawing. Come back another day and draw it again, to see how it has grown.',
         60, scene(thanks(), seed_light(), paths=shoot())),
        NEBULA(scene(thanks(), seed_light(), paths=shoot())),
    ]),
}

# Meditations whose look isn't the usual (see main()).
LOOKS = {
    21: {'figure': 'regions', 'roomBelow': 0.05},
    22: {'figure': 'regions'},
    24: {'figure': 'regions', 'mist': ['#7CFFB2', '#2EE6A0'], 'roomBelow': 0.05},
    25: {'figure': 'mandala'},
    26: {'figure': 'regions'},
    **{mid: {'figure': 'horizon'} for mid in range(28, 33)},
}


# One line each for the meditation index (assets/meditations/index.json).
DESCRIPTIONS = {
    9: "Sensing a feeling in the body, drawing it, and noticing it shift",
    10: "Setting concerns down and drawing the place that feels all right",
    11: "A calm inner place, felt in the body and drawn",
    12: "Mapping a feeling onto the body in colour, shape and line",
    13: "Drawing before and after a short breath practice",
    14: "A wise, kind presence, felt in the body and drawn",
    15: "Listening to a feeling in the body until it shifts (Focusing)",
    16: "Meeting a difficult feeling with kindness (RAIN)",
    17: "Breathing a soothing colour in to where a feeling sits",
    18: "Gently tightening and letting go, part by part",
    19: "Letting a worry float away",
    20: "Your feelings as weather, drawn as they are, then a little kinder",
    21: "Roots from your feet into the ground, and strength drawn up through them",
    22: "What you carry as moons, let drift out to a wider orbit",
    23: "Where you are, where you want to be, and the bridge between",
    24: "Your body as a tree: roots, trunk, branches, leaves and fruit",
    25: "Placing today's feelings on a circle, each as large as it is",
    26: "A scribble made with eyes closed, and an image found in it",
    27: "The face you show, and what lies underneath",
    28: "Picture a wish, then the inner obstacle, then a plan for meeting it",
    29: "Imagining your life going well, felt in the body, and what it says you value",
    30: "Walking through something ahead, step by step, and meeting a setback calmly",
    31: "Meeting your future self, and hearing what they want you to know",
    32: "Grounding, gratitude, and a value planted as a seed for the day",
}


# Paper look: words that speak of light, mist or glass, said for paper
PAPER_WORDS = [
    ('follow the light', 'follow the colour'),
    ('hold the light', 'hold the bloom'),
    ('as the light grows', 'as the bloom grows'),
    ('the mist is the size of', 'the colour is the size of'),
    ('a glass bubble', 'a bubble'),
    ('until it is one of the stars', 'until it is a tiny star'),
    ('go out among the stars', 'go into the sky'),
]


# Deep Blue look: words that speak of stars and sky, said for deep water
WATER_WORDS = [
    ('until it is one of the stars', 'until it reaches the surface, far above'),
    ('go out among the stars', 'drift away into the deep blue'),
]


def water_words(text):
    out = text
    for a, b in WATER_WORDS:
        out = out.replace(a, b)
    return out if out != text else None


def paper_words(text):
    out = text
    for a, b in PAPER_WORDS:
        out = out.replace(a, b)
    return out if out != text else None


def segment(step):
    opts = {}
    if isinstance(step[-1], dict):
        opts, step = step[-1], step[:-1]
    feeling = None
    if step[0] == 'feel':
        _, fname, colour, text, duration = step
        kind, index, name = 'locating', 0, ''
        feeling = {'name': fname, 'colour': colour}
    else:
        kind, text, duration = step[:3]
        index, name = (step[3], step[4]) if len(step) > 3 else (0, '')
    g = GRAPHIC[kind]
    seg = {
        'title': '',
        'description': text,
        'id': GRAPHIC_ID[kind],
        'segmentName': kind,
        'drawingIndex': index,
        'drawingName': name,
        'graphic': {
            'startStrokeBitmapIds': list(g['start']),
            'startFillBitmapIds': [],
            'sequenceTiming': g.get('seq', 0),
            'animationSpeed': g['speed'],
            'animationPathIds': [],
            'animationStyle': g['style'],
            'endStrokeBitmapIds': list(g['start']),
        },
        'audioLocation': '',  # no recording yet: the words show, the step runs its duration
        'duration': duration,
    }
    if feeling:
        seg['feeling'] = feeling
    if paper_words(text):
        seg['paperDescription'] = paper_words(text)
    if water_words(text):
        seg['waterDescription'] = water_words(text)
    look = step_look(opts)
    look = {**words_look(text, duration), **look}
    if look:
        seg['look'] = look
    if 'paint' in opts:
        seg['paint'] = opts['paint']
    return seg


# Tension and Release's mist: tight warm red while tensed, melting to the
# Body Scan's soft blue as it's let go, then thinning.
TIGHT = ['#FF4A3D', '#FF9A3C']
EASE = ['#2EE6FF', '#3D7BFF']


def words_look(text, duration):
    """What a step's words ask for, shown on the glass body (user): attention
    moving from the feet up to the head = mist rising through the body (as
    in Quick Scan), starting once the body has arrived; attention on the
    chest and belly (the middle of the body) = that area lit."""
    t = text.lower()
    if 'from your feet up to the top of your head' in t:
        return {'rise': {'seconds': max(8, duration - 9), 'delay': 6}}
    if 'chest and belly' in t or 'chest and your belly' in t or 'middle of your body' in t:
        return {'area': 'core'}
    return {}


def step_look(opts):
    """A step's look in Inner Lands (see lib/models/look.dart)."""
    look = {}
    if 'guide' in opts:
        look['guide'] = opts['guide']
    if opts.get('colourBreath') == 'choose':
        look['choose'] = 'colour'  # holding the guide picks the colour breathed in
    if opts.get('colourBreath') == 'flow':
        # in at the nostrils, the lungs fill, then it diffuses through the
        # whole body (user: not straight to the place); the place's old
        # colour leaves on the breath out
        look['breath'] = {'enter': 'nostrils', 'lungs': True, 'then': 'body', 'in': 'chosen', 'out': 'place'}
    if 'fill' in opts:  # a body area this step fills with mist
        look['area'] = opts.get('part') or opts['fill']
    if opts.get('tension') == 'tense':
        look['mist'] = {'colours': TIGHT, 'strength': [0.55, 1], 'strengthSeconds': [0, 4]}
    if opts.get('tension') == 'release':
        look['mist'] = {'colours': TIGHT, 'to': EASE, 'changeSeconds': 4,
                        'strength': [1, 0.55], 'strengthSeconds': [3, 10]}
    if 'balloon' in opts:
        look['bubble'] = opts['balloon']
    look.update(opts.get('look', {}))  # written out in full
    return look


def main():
    for mid, (title, steps) in MEDITATIONS.items():
        doc = {
            'title': title,
            'id': mid,
            'description': f'{group_of(mid)}: {title}',
            'author': 'Mind Art (draft for review)',
            'touchRegionElement': 'body_outer',
            'coordinateBounds': [580, 756],
            'pathOnlyInventory': [],
            'fillBitmapInventory': ['body_full', 'feet', 'base', 'sacral', 'solarplexus', 'heart', 'throat', 'head', 'crown'],
            'fillBitmapColors': ['brown', 'red', 'orange', 'yellow', 'green', 'aqua', 'blue', 'purple'],
            'strokeBitmapInventory': ['body_outer'],
            'strokeBitmapColors': ['white', 'white'],
            # Inner Lands' look: the glass figure with a place chosen in it,
            # or (with no locating step) its areas filling with mist, the
            # horizon opening at the feet as in Body Scan
            # (the horizon opens once the body has arrived: the default)
            'look': LOOKS.get(mid) or ({'figure': 'choose'} if any(s[0] in ('locating', 'feel') for s in steps)
                                       else {'figure': 'regions'}),
            # link sentences for shared story videos (tool/story_lines.py)
            'story': STORY[mid],
            'segments': [segment(s) for s in steps],
        }
        path = os.path.join(ROOT, 'assets', 'meditations', f'meditation_{mid}.json')
        with open(path, 'w') as f:
            json.dump(doc, f, indent=2, ensure_ascii=False)
        mins = sum((s[4] if s[0] == 'feel' else s[2]) for s in steps if s[0] != 'recording') / 60
        print(f'{path}: {title}, {len(steps)} steps, ~{mins:.0f} min without drawing')
    write_index()


def group_of(mid):
    """The Meditate group a meditation is offered in."""
    return 'Envision' if mid in ENVISION_IDS else 'Explore'


# Each group's icon (home_screen's _icons), for a group not yet in the index.
GROUP_ICONS = {'Explore': 'explore', 'Envision': 'envision'}


def write_index():
    """These meditations in the index, and the groups listing them (Explore,
    Envision: Inner Lands only); the rest of the index is edited by hand."""
    path = os.path.join(ROOT, 'assets', 'meditations', 'index.json')
    with open(path) as f:
        index = json.load(f)
    ours = [{'id': mid, 'title': f'{group_of(mid)} - {title}', 'name': group_of(mid),
             'description': DESCRIPTIONS[mid], 'file': f'meditation_{mid}.json'}
            for mid, (title, _) in MEDITATIONS.items()]
    index['meditations'] = [m for m in index['meditations'] if m['id'] not in MEDITATIONS] + ours
    index['meditations'].sort(key=lambda m: m['id'])
    for name in ('Explore', 'Envision'):
        group = next((g for g in index['groups'] if g['title'] == name), None)
        if group is None:
            group = {'title': name, 'icon': GROUP_ICONS[name], 'apps': ['innerlands'], 'options': []}
            index['groups'].append(group)
        group['options'] = [{'meditation': mid, 'label': title}
                            for mid, (title, _) in MEDITATIONS.items() if group_of(mid) == name]
    with open(path, 'w') as f:
        json.dump(index, f, indent=2, ensure_ascii=False)
        f.write('\n')
    print(f'{path}: {len(ours)} meditations listed')


if __name__ == '__main__':
    main()
