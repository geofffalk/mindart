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
        ('locating', 'Press and hold that place. Keep holding until the colour matches the feeling, then let go.', 40, {'guide': 'corner'}),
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
        ('locating', 'Press and hold that place. Keep holding until the colour matches the worry, then let go.', 40),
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
        ('locating', 'Press and hold that place. Keep holding until the colour matches the weather, then let go.', 40),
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
    20: "Your feelings as weather, drawn as they are, then a little kinder"
}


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
    look = step_look(opts)
    if look:
        seg['look'] = look
    return seg


# Tension and Release's mist: tight warm red while tensed, melting to the
# Body Scan's soft blue as it's let go, then thinning.
TIGHT = ['#FF4A3D', '#FF9A3C']
EASE = ['#2EE6FF', '#3D7BFF']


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
    return look


def main():
    for mid, (title, steps) in MEDITATIONS.items():
        doc = {
            'title': title,
            'id': mid,
            'description': f'Explore: {title}',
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
            'look': ({'figure': 'choose'} if any(s[0] in ('locating', 'feel') for s in steps)
                     else {'figure': 'regions', 'horizon': {'at': 'feet'}}),
            'segments': [segment(s) for s in steps],
        }
        path = os.path.join(ROOT, 'assets', 'meditations', f'meditation_{mid}.json')
        with open(path, 'w') as f:
            json.dump(doc, f, indent=2, ensure_ascii=False)
        mins = sum((s[4] if s[0] == 'feel' else s[2]) for s in steps if s[0] != 'recording') / 60
        print(f'{path}: {title}, {len(steps)} steps, ~{mins:.0f} min without drawing')
    write_index()


def write_index():
    """These meditations in the index, and the Explore group listing them
    (the rest of the index is edited by hand)."""
    path = os.path.join(ROOT, 'assets', 'meditations', 'index.json')
    with open(path) as f:
        index = json.load(f)
    ours = [{'id': mid, 'title': f'Explore - {title}', 'name': 'Explore', 'description': DESCRIPTIONS[mid],
             'file': f'meditation_{mid}.json'} for mid, (title, _) in MEDITATIONS.items()]
    index['meditations'] = [m for m in index['meditations'] if m['id'] not in MEDITATIONS] + ours
    index['meditations'].sort(key=lambda m: m['id'])
    group = next(g for g in index['groups'] if g['title'] == 'Explore')
    group['options'] = [{'meditation': mid, 'label': title} for mid, (title, _) in MEDITATIONS.items()]
    with open(path, 'w') as f:
        json.dump(index, f, indent=2, ensure_ascii=False)
        f.write('\n')
    print(f'{path}: {len(ours)} Explore meditations listed')


if __name__ == '__main__':
    main()
