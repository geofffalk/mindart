"""Link sentences for shared story videos, taken from each meditation's own
words (lightly shortened). Each meditation's "story" block:

  intro:    lines for the opening card (the first is the default)
  drawings: per drawing number (1-based, as drawingIndex), lines shown with
            that drawing (the first is the default)
  outro:    lines for the closing card

Meditations 9-35 get theirs from tool/gen_explore_meditations.py (which
imports STORY); run this file to write 0-8 (hand-made JSON, patched in place
so nothing else in them changes).

    python3 tool/story_lines.py
"""
import json
import os
import re

ROOT = os.path.join(os.path.dirname(__file__), '..')

_TRANSFORM = {
    'intro': ['Explore this area more deeply.', 'Take a deep breath and focus on the body area that needs attention.'],
    'drawings': {
        '1': ['Ask the sensation to show itself in more detail.', 'What is its shape?',
              'If it had a color, what would that be?', 'Do you still need it in its current form?'],
        '2': ['Like a door, you only need to be a little open.', 'Relax and observe any changes in the image or feeling.',
              'Ask for help and let it come in any way that seems appropriate.', '...love and compassion...'],
    },
    'outro': ['What differences are there between the two images?', 'You only need to be a little willing.'],
}

_EMOTION = dict(_TRANSFORM, intro=['No need to understand it. Just identify the feeling.',
                                   'Scan for where the thoughts and emotions seem to reside in your body.'])
_SITUATION = dict(_TRANSFORM, intro=['How does this situation make you feel?',
                                     'Trust your intuition to direct you to the most appropriate area.'])
_DISCOMFORT = dict(_TRANSFORM, intro=['Which area is asking for your attention first?',
                                      'Scan your body, looking for areas of discomfort or pain.'])

_SCAN = {
    'intro': ['Bring your attention to your body.', 'Gently breathe in and out three times.'],
    'drawings': {
        '1': ['Feet', 'Check your connection to the ground.'],
        '2': ['Base of the spine', 'Let it show itself as an image, color or shape.'],
        '3': ['Sacral', 'Simply accept whatever you experience.'],
        '4': ['Solar plexus', 'Simply sense the feelings there.'],
        '5': ['Heart', 'Notice the emotions and feelings. Listen for words.'],
        '6': ['Throat', 'Is this area trying to say something, or holding something back?'],
        '7': ['Head', 'Listen for images, colors, words and feelings.'],
        '8': ['Crown', 'If it had a color or shape, what would that be?'],
    },
    'outro': ['Which area needs your attention right now?', 'Bring your mind to a stillness.'],
}

_QUICK = {
    'intro': ['Bring your attention to your body.'],
    'drawings': {},
    'outro': ['Notice the sensations as you journey around your body.'],
}


def two(intro, first, second, outro):
    return {'intro': intro, 'drawings': {'1': first, '2': second}, 'outro': outro}


def one(intro, first, outro):
    return {'intro': intro, 'drawings': {'1': first}, 'outro': outro}


STORY = {
    0: _QUICK,
    1: _QUICK,
    2: _SCAN,
    3: _SCAN,
    4: _TRANSFORM,
    5: _TRANSFORM,
    6: _EMOTION,
    7: _SITUATION,
    8: _DISCOMFORT,
    9: two(['How am I, right now?', 'Let a feeling come, in its own time.'],
           ['Stay with it in a friendly way, as you would with a shy animal.', 'Is there a word or an image that fits it just right?'],
           ['What does it need?', 'Notice if anything shifts.'],
           ['What has changed?']),
    10: one(['What is between me and feeling all right?', 'Let one concern come.'],
            ['Apart from all these, can I feel all right?', 'Notice where in your body that all-right feeling is.'],
            ['You can come back to this place whenever you need.']),
    11: one(['Imagine a place where you feel calm and at ease.'],
            ['This place is yours.', 'Is it soft or firm, warm or cool, still or flowing?'],
            ['You can return to it whenever you need.']),
    12: one(['Several feelings may be here at once.', 'Bring to mind how you feel today.'],
            ['The feelings, their colours, and where they live.', 'Notice where they are, and where there is space.'],
            ['Is there a place that feels calm?']),
    13: two(['Notice how you feel right now, just as you are.'],
            ['How I feel right now.', 'Quickly, without thinking too much.'],
            ['With each out-breath, let your body soften a little.', 'How I feel now.'],
            ['What is different?']),
    14: one(['A presence that is wise and kind towards you.'],
            ['Ask, and listen for an answer.', 'Warm, steady, light?'],
            ['You can return to it.']),
    15: two(['What is here for me right now?'],
            ['Keep it company, as you would sit with a friend.', 'Let a word, a picture or a phrase come.'],
            ['What would help you feel a little easier?', 'Notice any easing, shifting or release, however slight.'],
            ['Thank this part of you for what it showed you.']),
    16: two(['This can be here for now.'],
            ['You don\'t need to like it or change it. Just let it stay.', 'Breathe gently around it.'],
            ['What would comfort it most right now?', 'Notice how your body feels as it receives this care.'],
            ['What has changed, and what has stayed?']),
    17: two(['Let your breathing follow the light.'],
            ['Notice its colour, its size, and how heavy or light it feels.'],
            ['With each breath, a little more of the soothing colour gathers there.', 'Notice the colour there now.'],
            ['What has changed?']),
    18: two(['Gently tightening each part, then letting it go.'],
            ['Where it is tight, and where it is easy.'],
            ['Let your shoulders fall, a little lower than before.', 'Let your forehead smooth, your jaw loosen.'],
            ['What has changed?']),
    19: two(['You don\'t need to solve it now.'],
            ['Held in a glass bubble, light as air.', 'Notice its size, its weight, its colour.'],
            ['Watch it rise, higher and smaller, until it is one of the stars.', 'You can let it go again.'],
            ['Take a moment before you finish.']),
    20: two(['If how you feel were weather, what would it be?'],
            ['There is no right or wrong weather.', 'What is the light like? Is there wind?'],
            ['A gap in the clouds, a softer wind, a little warmth.', 'A little kinder.'],
            ['What has changed?']),
    21: one(['Feel the weight of your body, and where it meets the ground.'],
            ['Spread out wide and deep, holding you steady.', 'Let the ground take your weight.'],
            ['Held by the ground.']),
    22: two(['What are you carrying at the moment?'],
            ['Each one a small moon, circling close around you.', 'Notice its pull, and how heavy it feels.'],
            ['It is still there, just further away.', 'Notice the space around you now.'],
            ['What has moved further away?']),
    23: two(['Where you are, and where you would like to be.'],
            ['The bridge from here to there.', 'What is it made of?'],
            ['The first step.', 'Notice how your body feels.'],
            ['One step along the bridge.']),
    24: one(['Imagine your body as a tree.'],
            ['Roots, trunk, branches, leaves and fruit.', 'Where you come from, and where you are reaching.'],
            ['What would you like to grow?']),
    25: one(['This circle is you, as you are today.'],
            ['The feelings, their colours, and how they sit together.', 'Which feelings take up the most room?'],
            ['Where is there space?']),
    26: two(['Let the feeling move your hand.'],
            ['Loops, lines, scribbles.'],
            ['Let it find you.', 'What I found.'],
            ['What did you find?']),
    27: two(['The face you show the world.'],
            ['The face I show.', 'How you seem to others.'],
            ['What lies underneath.', 'Just let it be seen, here, by you.'],
            ['Is there something kind the outside could say to the inside?']),
    28: two(['A wish that matters to me.'],
            ['If your wish came true, what would be the best thing about it?', 'The wish.'],
            ['When this happens, I will do that.', 'The way.'],
            ['The wish, and the way.']),
    29: one(['A few years from now, things have gone as well as they could.'],
            ['A scene from this future.', 'Where are you? Who is with you?'],
            ['One small thing this week that points that way.']),
    30: one(['Something coming up that matters to me.'],
            ['The way from here to there.', 'At your own steady pace.'],
            ['What is the first thing you will do?']),
    31: one(['Kind, steady, a little wiser.'],
            ['What do you want me to know?', 'What would help me now?'],
            ['One small kindness for the person you are becoming.']),
    32: one(['Something I am grateful for today, however small.'],
            ['A seed, planted in good ground.', 'Watch it begin to grow.'],
            ['Come back another day, to see how it has grown.']),
    # Inner Lands' own three (their own words)
    33: {'intro': ['A soft light travelling up through my body.', 'Notice whatever you find.'],
         'drawings': {},
         'outro': ['Feel your whole body now, all of it at once.']},
    34: {'intro': ['Six parts of my body, one at a time.', 'Notice what is there, draw it, then let it go.'],
         'drawings': {
             '1': ['Feet and legs', 'Warm or cool, heavy or light, still or tingling?'],
             '2': ['Hips and lower belly', 'Tight or loose, warm or cool, moving or still?'],
             '3': ['Tummy', 'Settled or fluttery, full or empty?'],
             '4': ['Chest, shoulders and arms', 'Any tightness, any ease, any warmth?'],
             '5': ['Neck, throat and jaw', 'Open or tight, clenched or loose?'],
             '6': ['Face and head', 'Busy or quiet, tense or soft?'],
         },
         'outro': ['One for each part of my body.', 'Is there one that asks for more attention?']},
    35: two(['Something I am feeling right now.', 'Where does it sit in your body?'],
            ['Just as I sense it.', 'Close to the skin, or further in?'],
            ['Turn toward it with kindness.', 'Only a little open is enough.'],
            ['Notice any difference, or none. Both are fine.']),
    # with the glasses
    36: {'intro': ['My own breath, coming and going.'], 'drawings': {}, 'outro': ['At whatever pace is mine.']},
    37: {'intro': ['Everything busy in me, gathered up high.'], 'drawings': {},
         'outro': ['Breathed down, and out into the earth.']},
    38: two(['A place that is asking for some care.'],
            ['Just as it is.', 'Its size, its edges, its weight.'],
            ['Breath by breath, in goes the new.', 'One breath at a time.'],
            ['Changed, or not. Both are fine.']),
    39: one(['Each breath in raises a hill.'],
            ['The land my breath made.', 'Nobody has ever seen it before.'],
            ['Somewhere to rest for a while.']),
    40: one(['Somewhere in me, my heart is beating.'],
            ['My heartbeat.', 'Its shape, its colour, its rhythm.'],
            ['Keeping me company all my life.']),
    41: one(['A long, quiet shore.'],
            ['Left on the sand.', 'Something I have carried for long enough.'],
            ['Each breath out, a wave.']),
    42: one(['My breath, and the pace of my heart.'],
            ['How would they be together?', 'Two old companions.'],
            ['What might they say to one another?']),
    43: one(['A small lantern, a path I half remember.'],
            ['Where the path led.', 'A place that is glad of me.'],
            ['Another night it may lead somewhere else.']),
    44: two(['If the whole day were one sky.'],
            ['My day, as I felt it.'],
            ['My day, remembered again.', 'Two ways of remembering.'],
            ['That was today.']),
    45: two(['A moment from today.'],
            ['That moment.', 'What did my body notice first?'],
            ['What it needed.', 'A word, a hand, a breath, a little more time.'],
            ['I can offer that to myself now.']),
}


def main():
    """Writes the story block into meditations 0-8 (just after "author")."""
    for mid in range(9):
        path = os.path.join(ROOT, 'assets', 'meditations', f'meditation_{mid}.json')
        text = open(path).read()
        block = json.dumps(STORY[mid], indent=4, ensure_ascii=False).replace('\n', '\n    ')
        text = re.sub(r'\n    "story": \{.*?\n    \},', '', text, flags=re.S)
        new, n = re.subn(r'(\n    "author": [^\n]*,)', lambda m: m.group(1) + f'\n    "story": {block},', text, count=1)
        assert n == 1, path
        json.loads(new)  # still valid
        open(path, 'w').write(new)
        print(path)


if __name__ == '__main__':
    main()
