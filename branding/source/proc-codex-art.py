"""Codex art: the proc art beside your character, one original piece per proc Codex knows (ProcArt.lua, look "codex").

  python proc-codex-art.py <codexDir> [sheet.png]

Writes Modules/QoL/Media/ProcArt/<key>.tga: 128x256 coloured RGBA for the LEFT side (the right side is the same file
mirrored, like the game's side art). Each is the arc of the "arc" look (the circle round (230, 128), radius 190, a "("
fading out at both ends) in the proc's own colours, the proc's emblem just inside the arc's middle (drawn shapes, a
soft glow and a lighter inner edge). All drawn here, nothing taken from the game's art. With a second argument it
also writes a contact sheet of every piece (for a look, with the particles as they were baked in before).

The particles along the arc move in game (2026-11-29, the user's "can we make those sparkles in art moving?"): they
are no longer in the pieces but drawn by ProcArt.lua (A.DUST) from four small white textures written here too:
Dust_spark.tga (a four-pointed star), Dust_ember.tga (a tall oval), Dust_mote.tga (a dot) and Dust_halo.tga (the soft
glow round each), 32x32, the shape filling a 12 px radius (the halo the whole 16). PARTICLES below is the same list of
kinds ProcArt.lua's A.DUST keeps per key: keep the two in step.

The emblems move too (2026-11-29, the user's "can we add this kind of movement to any proc one? like move swords or
sparkles in stars or lightning"): MOTION below splits each emblem into its still part (drawn in <key>.tga) and the
parts that move, each written as a square texture of its own centred on its pivot (<key>_m<n>.tga, 128 or 256 px,
1 px per file px, a soft round edge), so a plain SetRotation turns it round the pivot. The motions go to
Modules/QoL/ProcArtMotion.lua (generated: A.MOTION, read by ProcArt.lua): swords clash, an axe and a hammer swing,
rays and seal rings turn, flames flicker, a bolt of lightning flashes, an arrow and missiles surge, fangs bite.

Stacking procs (STAGED: Heating Up and the seal echoes, 3 stacks) are built up in steps (2026-11-24, the user's
"one stack the inner arc, the second arc with the second, and the symbol when the stacks are full"): their inner arc
is a little brighter (as thin as the others'), and two more files show the steps: <key>_s1.tga = the inner arc alone,
<key>_s2.tga = both arcs; <key>.tga (full) adds the emblem.

Counters (COUNTERS: Arcane Blast, 4 stacks, 2026-12-20) build up as a gauge instead: the outer arc in one segment per
stack lit from the bottom up and one diamond per stack under the orb, the rest faintly drawn; <key>_s1 .. _s3 = 1-3
stacks, <key>.tga = all four. Maelstrom Weapon (5 stacks, same day) is one too: five segments and five diamonds under
the storm's eye, <key>_s1 .. _s4 = 1-4 stacks (STEPS), the full piece = five with a bolt in the eye.

Upright on top and bottom (2026-11-29, the user's "when top or bottom selected can we rotate icons to look normal"):
ProcArt.lua turns a side piece a quarter for the top and bottom places, which laid the emblem on its side. Every full
piece is written twice more with its emblem turned back (`turned`): <key>_up.tga for the top places and <key>_dn.tga
for the bottom ones (the same arc, the emblem as it stands on the left side). The moving parts keep their files;
ProcArt.lua moves their pivots the same way (A.UprightPoint) and draws them unturned.

Keys (ProcArt.lua, A.CODEX): overpower, revenge, execute, victory_rush, riposte, counterattack, mongoose_bite,
hammer_of_wrath, unsealed_wrath, shadow_trance, clearcasting_mage, clearcasting_druid, clearcasting_shaman,
missile_barrage, heating_up, arcane_blast, maelstrom_weapon, fingers_of_frost, eclipse, infusion_of_light, decimation
(2026-12-20: the procs competitors cover that Forever players can get from their talent trees; Maelstrom Weapon is a
counter of five).
"""
import io
import math
import os
import random
import sys

from PIL import Image, ImageChops, ImageDraw, ImageFilter

W, H, S = 128, 256, 4  # final size; drawn at S times
CX, CY, R = 230, 128, 190  # the arc (as ProcSide.tga)
EX, EY = 70, 128  # the emblem's middle, just inside the arc (76 put long rays against the inner edge)
EDGE_FADE = 16  # px: every piece fades to nothing towards the texture's inner (right) edge, 6 px at the outer one
EMBLEM = 1.3  # emblem shapes are drawn in units of this many px


OFFSET = [0.0, 0.0]  # file px added to every point (MOTION parts are drawn on their own canvas round their pivot)


def P(x, y, cx=EX, cy=EY):
    return ((cx + x * EMBLEM + OFFSET[0]) * S, (cy + y * EMBLEM + OFFSET[1]) * S)


def rotate(points, degrees):
    a = math.radians(degrees)
    c, s = math.cos(a), math.sin(a)
    return [(x * c - y * s, x * s + y * c) for x, y in points]


def poly(draw, points, degrees=0, dx=0, dy=0, fill=255):
    pts = rotate(points, degrees) if degrees else points
    draw.polygon([P(x + dx, y + dy) for x, y in pts], fill=fill)


def disc(draw, x, y, r, fill=255):
    draw.ellipse([P(x - r, y - r)[0], P(x - r, y - r)[1], P(x + r, y + r)[0], P(x + r, y + r)[1]], fill=fill)


def ring(draw, x, y, r, width, fill=255):
    box = [P(x - r, y - r)[0], P(x - r, y - r)[1], P(x + r, y + r)[0], P(x + r, y + r)[1]]
    draw.ellipse(box, outline=fill, width=int(width * S * EMBLEM))


def stroke(draw, points, width0, width1, fill=255):
    """A tapering stroke along points (a curve), as overlapping discs."""
    n = len(points)
    for i in range(n - 1):
        (x0, y0), (x1, y1) = points[i], points[i + 1]
        steps = 6
        for k in range(steps):
            t = (i + k / steps) / (n - 1)
            x, y = x0 + (x1 - x0) * k / steps, y0 + (y1 - y0) * k / steps
            disc(draw, x, y, (width0 + (width1 - width0) * t) / 2, fill)


def bezier(p0, p1, p2, count=24):
    out = []
    for i in range(count + 1):
        t = i / count
        x = (1 - t) ** 2 * p0[0] + 2 * (1 - t) * t * p1[0] + t * t * p2[0]
        y = (1 - t) ** 2 * p0[1] + 2 * (1 - t) * t * p1[1] + t * t * p2[1]
        out.append((x, y))
    return out


def lens(length, width, segments=16):
    """A leaf / blade lens pointing up, centred on 0,0."""
    pts = []
    for i in range(segments + 1):
        t = i / segments
        y = -length / 2 + length * t
        pts.append((width / 2 * math.sin(math.pi * t), y))
    for i in range(segments, -1, -1):
        t = i / segments
        y = -length / 2 + length * t
        pts.append((-width / 2 * math.sin(math.pi * t), y))
    return pts


def star(points, outer, inner, offset=-90):
    pts = []
    for i in range(points * 2):
        r = outer if i % 2 == 0 else inner
        a = math.radians(offset + i * 180 / points)
        pts.append((r * math.cos(a), r * math.sin(a)))
    return pts


# Emblems: each draws white on an L mask (`d`) round the emblem's middle, in final px --------------------------------

def sword(d, degrees, length=1.0):
    k = length
    blade = [(0, -34 * k), (3, -28 * k), (3, 10), (-3, 10), (-3, -28 * k)]
    guard = [(-11, 10), (11, 10), (11, 14), (-11, 14)]
    grip = [(-2, 14), (2, 14), (2, 24), (-2, 24)]
    for part in (blade, guard, grip):
        poly(d, part, degrees)
    x, y = rotate([(0, 27)], degrees)[0]
    disc(d, x, y, 3.2)


def e_overpower(d):
    sword(d, -32)
    sword(d, 32)


def e_revenge(d):
    poly(d, star(10, 31, 20, -90))
    # the shield cut out of the burst, then drawn again inside it with a rim
    shield = [(-17, -21), (17, -21), (17, 1), (0, 25), (-17, 1)]
    poly(d, [(x * 1.18, y * 1.18) for x, y in shield], fill=0)
    poly(d, shield)
    poly(d, [(x * 0.62, y * 0.62 - 2) for x, y in shield], fill=0)
    poly(d, [(-2, -11), (2, -11), (2, 9), (-2, 9)])


def e_execute(d):
    # a great axe: the haft, a broad crescent blade on one side, a spike on the other
    poly(d, [(-2.2, -32), (2.2, -32), (2.2, 32), (-2.2, 32)], 18)
    blade = [(2, -26)]
    for i in range(13):
        a = math.radians(-70 + i * 140 / 12)
        blade.append((8 + 24 * math.cos(a), -12 + 24 * math.sin(a)))
    blade.append((2, 2))
    poly(d, blade, 18)
    # the cut that leaves a crescent: towards the haft, so the blade stays broad at its edge
    poly(d, [(-2 + 13 * math.cos(math.radians(-90 + i * 15)), -12 + 13 * math.sin(math.radians(-90 + i * 15)))
             for i in range(13)], 18, fill=0)
    poly(d, [(-2.2, -32), (2.2, -32), (2.2, 32), (-2.2, 32)], 18)
    poly(d, [(-2, -22), (-13, -16), (-2, -10)], 18)


def e_victory_rush(d):
    for side in (-1, 1):
        for i in range(6):
            t = i / 5
            x = 22 * math.cos(math.radians(110 + t * 120)) if side < 0 else 22 * math.cos(math.radians(70 - t * 120))
            y = 22 * math.sin(math.radians(110 + t * 120)) if side < 0 else 22 * math.sin(math.radians(70 - t * 120))
            degrees = math.degrees(math.atan2(y, x)) + 90 + (25 if side < 0 else -25)
            poly(d, lens(13, 6), degrees, x, y + 2)
    poly(d, [(0, -22), (11, -8), (5, -8), (5, 10), (-5, 10), (-5, -8), (-11, -8)])


def e_riposte(d):
    poly(d, [(0, -38), (2.4, -32), (2.4, 12), (-2.4, 12), (-2.4, -32)], -20)
    x, y = rotate([(0, 15)], -20)[0]
    ring(d, x, y, 7.5, 2.2)
    stroke(d, bezier(rotate([(-8, 12)], -20)[0], rotate([(-14, 22)], -20)[0], rotate([(-4, 26)], -20)[0]), 2.6, 1.4)
    x, y = rotate([(0, 26)], -20)[0]
    disc(d, x, y, 2.8)


def e_counterattack(d):
    for i, off in enumerate((-12, 0, 12)):
        pts = bezier((off - 8, -26), (off + 10, -2), (off - 4, 28))
        stroke(d, pts, 7.5 - abs(i - 1) * 1.2, 0.6)


def e_mongoose_bite(d):
    for side in (-1, 1):
        fang = [(side * 4, -20), (side * 16, -20), (side * 12, -4), (side * 8, 10), (side * 4, 22)]
        fang = fang + [(side * 2, 8), (side * 2, -8)]
        poly(d, fang)
    stroke(d, bezier((-20, -24), (0, -30), (20, -24)), 4, 4)


def e_hammer_of_wrath(d):
    for i in range(12):
        a = math.radians(i * 30 + 15)
        poly(d, [(0, -2), (2.2, 0), (0, 2), (-2.2, 0)], 0, 0, 0)
        poly(d, [(-1.6, 0), (1.6, 0), (0.6, -36), (-0.6, -36)], math.degrees(a))
    poly(d, [(-2.6, -6), (2.6, -6), (2.6, 30), (-2.6, 30)], -15, 0, 0, fill=0)
    poly(d, [(-2.6, -6), (2.6, -6), (2.6, 30), (-2.6, 30)], -15)
    head = [(-17, -24), (17, -24), (19, -20), (19, -9), (17, -5), (-17, -5), (-19, -9), (-19, -20)]
    poly(d, [(x * 1.15, y * 1.12) for x, y in head], -15, fill=0)
    poly(d, head, -15)


def e_unsealed_wrath(d):
    for i in range(16):
        a = i * 22.5
        long = i % 2 == 0
        poly(d, [(-1.8, -24), (1.8, -24), (0.4, -36 if long else -31), (-0.4, -36 if long else -31)], a)
    ring(d, 0, 0, 21, 3)
    ring(d, 0, 0, 14, 1.6)
    poly(d, [(-2.4, -10), (2.4, -10), (2.4, 10), (-2.4, 10)])
    poly(d, [(-10, -2.4), (10, -2.4), (10, 2.4), (-10, 2.4)])
    disc(d, 0, 0, 4)


# Unsealed Wrath: one piece per seal's echo, each on a thin seal ring (the family's mark)
def seal_ring(d):
    ring(d, 0, 0, 30, 1.3)
    for i in range(8):
        a = math.radians(i * 45 + 22.5)
        disc(d, 30 * math.cos(a), 30 * math.sin(a), 1.6)


def e_echo_of_command(d):
    seal_ring(d)
    poly(d, [(-18, 6), (18, 6), (18, 14), (-18, 14)])
    poly(d, [(-18, 6), (-18, -10), (-9, -1), (0, -18), (9, -1), (18, -10), (18, 6)])
    for x, y in ((-18, -12), (0, -21), (18, -12)):
        disc(d, x, y, 3)
    disc(d, 0, 10, 2, fill=0)


def e_echo_of_righteousness(d):
    seal_ring(d)
    sword(d, 180, 0.95)


def e_echo_of_justice(d):
    seal_ring(d)
    poly(d, [(-1.6, -22), (1.6, -22), (1.6, 20), (-1.6, 20)])
    poly(d, [(-20, -15), (20, -15), (20, -12), (-20, -12)])
    poly(d, [(-8, 20), (8, 20), (8, 23), (-8, 23)])
    disc(d, 0, -23, 3)
    for side in (-1, 1):
        x = side * 17
        stroke(d, [(x, -13), (x - 6, 4)], 1, 1)
        stroke(d, [(x, -13), (x + 6, 4)], 1, 1)
        poly(d, [(x - 9, 4)] + [(x + 9 * math.cos(math.radians(a)), 4 + 6 * math.sin(math.radians(a)))
                                 for a in range(0, 181, 20)] + [(x + 9, 4)])


def e_echo_of_fury(d):
    seal_ring(d)
    flame(d, 0, 50, 22, 0.15)
    flame(d, -9, 30, 11, -0.6)
    flame(d, 9, 30, 11, 0.6)


def e_echo_of_light(d):
    seal_ring(d)
    for i in range(12):
        long = i % 2 == 0
        poly(d, [(-2.2, -13), (2.2, -13), (0, -25 if long else -20)], i * 30)
    disc(d, 0, 0, 11)
    disc(d, 0, 0, 6.5, fill=0)
    disc(d, 0, 0, 4)


def e_echo_of_wisdom(d):
    seal_ring(d)
    poly(d, [(-1.5, -8), (-20, -12), (-20, 12), (-1.5, 16)])
    poly(d, [(1.5, -8), (20, -12), (20, 12), (1.5, 16)])
    for y in (-4, 1, 6):
        stroke(d, [(-16, y - 2), (-5, y)], 1, 1, fill=0)
        stroke(d, [(5, y), (16, y - 2)], 1, 1, fill=0)
    poly(d, star(4, 6, 2, -90), 0, 0, -19)


def flame(d, x0, height, width, lean):
    pts = []
    for i in range(21):
        t = i / 20
        y = 24 - height * t
        w = width * math.sin(math.pi * (1 - t) ** 0.8) * (1 - t * 0.35)
        x = x0 + lean * t * t * height * 0.4
        pts.append((x + w / 2, y))
    for i in range(20, -1, -1):
        t = i / 20
        y = 24 - height * t
        w = width * math.sin(math.pi * (1 - t) ** 0.8) * (1 - t * 0.35)
        x = x0 + lean * t * t * height * 0.4
        pts.append((x - w / 2, y))
    poly(d, pts)


def e_shadow_trance(d):
    flame(d, -11, 40, 15, -0.5)
    flame(d, 11, 38, 15, 0.5)
    flame(d, 0, 56, 20, 0.1)
    poly(d, lens(14, 7), 0, 0, 10, fill=0)
    disc(d, -4, 6, 2.2, fill=0)
    disc(d, 4, 6, 2.2, fill=0)


def e_clearcasting_mage(d):
    ring(d, 0, 0, 25, 2.2)
    ring(d, 0, 0, 19, 1.2)
    poly(d, star(6, 17, 7, -90))
    for i in range(6):
        a = math.radians(-90 + i * 60 + 30)
        disc(d, 22 * math.cos(a), 22 * math.sin(a), 1.8)
    disc(d, 0, 0, 3.2, fill=0)


def e_clearcasting_druid(d):
    disc(d, -2, -6, 20)
    disc(d, 7, -10, 17, fill=0)
    poly(d, lens(26, 11), 35, 6, 14)
    stroke(d, [(6 - 7, 14 + 10), (6 + 6, 14 - 9)], 1.4, 0.6, fill=0)


def e_clearcasting_shaman(d):
    bolt = [(6, -34), (-10, -2), (1, -2), (-7, 32), (13, -8), (2, -8), (12, -34)]
    poly(d, bolt)
    for x, y, r in ((-16, -18, 1.8), (16, 12, 1.6), (-14, 20, 1.3)):
        disc(d, x, y, r)


def e_missile_barrage(d):
    # three arcane missiles flying up and out: a thin trail widening to a bright round head
    for dx, dy, length in ((-11, 9, 26), (0, 0, 32), (11, -9, 26)):
        tail = rotate([(0, length / 2)], -40)[0]
        head = rotate([(0, -length / 2)], -40)[0]
        stroke(d, [(dx + tail[0], dy + tail[1]), (dx + head[0], dy + head[1])], 1.4, 3.6)
        disc(d, dx + head[0], dy + head[1], 4.6)
        disc(d, dx + head[0], dy + head[1], 1.6, fill=0)


def e_heating_up(d):
    # a fireball: a solid orb with a tall flame rising from it, and three pips under it (the three stacks)
    flame(d, 0, 58, 22, 0.15)
    flame(d, -9, 36, 11, -0.6)
    flame(d, 9, 34, 11, 0.6)
    disc(d, 0, 10, 15)
    disc(d, -3, 7, 5, fill=0)
    for x, y in ((-13, 33), (0, 36), (13, 33)):
        disc(d, x, y, 3.6)


def _arcane_burst(d):
    # the burst behind the orb (it turns in game: MOTION)
    poly(d, star(8, 30, 8.5, -90))


ARCANE_PIPS = (-18, -6, 6, 18)  # the four stacks' diamonds under the orb, left to right


def _arcane_pip_at(d, x, y):
    poly(d, [(x, y - 5), (x + 3.6, y), (x, y + 5), (x - 3.6, y)])


def _arcane_pip(d, x):
    _arcane_pip_at(d, x, 37 - abs(x) * 0.25)


def _arcane_orb(d, lit=4):
    # the orb in its ring and the diamonds of the stacks so far (all four: the full piece). Building up, the orb is a
    # spark that grows with each stack inside the ring
    ring(d, 0, 0, 17, 1.6)
    if lit >= 4:
        disc(d, 0, 0, 11)
        disc(d, -3, -3, 3.6, fill=0)
    else:
        disc(d, 0, 0, 2.5 + 2.2 * lit)
    for x in ARCANE_PIPS[:lit]:
        _arcane_pip(d, x)


def _arcane_unlit(lit):
    def draw(d):
        for x in ARCANE_PIPS[lit:]:
            _arcane_pip(d, x)
    return draw


def e_arcane_blast(d):
    # Arcane Blast (the user's request, 2026-12-20: Forever's buff 400573 stacks up to 4): an arcane orb bursting
    _arcane_burst(d)
    _arcane_orb(d)


# The procs competitors cover that Forever players can get (2026-12-20: Forever's talent trees): Maelstrom Weapon,
# Fingers of Frost, Eclipse, Infusion of Light, Decimation.

MAELSTROM_PIPS = (-18, -9, 0, 9, 18)  # Maelstrom Weapon's five stacks, left to right under the eye
MAELSTROM_BOLT = [(3, -15), (-5, -1), (0.5, -1), (-3.5, 14), (6.5, -4), (1, -4), (6, -15)]


def _maelstrom_swirl(d):
    # the storm's three arms round the eye (they turn in game: MOTION)
    for i in range(3):
        a = i * 120
        pts = [rotate([(0, -(21 + 10 * t))], a + 75 * t)[0] for t in (k / 12 for k in range(13))]
        stroke(d, pts, 3.4, 0.8)


def _maelstrom_pip(d, x):
    y = 38 - abs(x) * 0.3
    poly(d, [(x, y - 4.4), (x + 3, y), (x, y + 4.4), (x - 3, y)])


def _maelstrom_eye(d, lit=5):
    # the eye of the storm in its ring and a diamond per stack so far (all five: the full piece, a bolt in the eye).
    # Building up, a spark in the ring grows with each stack
    ring(d, 0, 0, 17, 1.6)
    if lit >= 5:
        poly(d, MAELSTROM_BOLT)
    else:
        disc(d, 0, 0, 2.4 + 1.8 * lit)
    for x in MAELSTROM_PIPS[:lit]:
        _maelstrom_pip(d, x)


def _maelstrom_unlit(lit):
    def draw(d):
        for x in MAELSTROM_PIPS[lit:]:
            _maelstrom_pip(d, x)
    return draw


def e_maelstrom_weapon(d):
    # Maelstrom Weapon (Forever shaman talent 408498: buff 408505 stacks up to 5, then Lightning Bolt is instant)
    _maelstrom_swirl(d)
    _maelstrom_eye(d)


def _frost_fingers(d):
    # three ice shards rising side by side like fingers, leaning a little apart
    for x0, degrees, length in ((-11, -12, 30), (0, 0, 36), (11, 12, 30)):
        x, y = rotate([(0, -length / 2)], degrees)[0]
        poly(d, lens(length, 8.5), degrees, x0 + x, 28 + y)


def _snowflake(d):
    # a six-armed snowflake above the shards (it turns in game: MOTION)
    for i in range(6):
        poly(d, [(-1.4, 0), (1.4, 0), (0.8, -13), (-0.8, -13)], i * 60, 0, -20)
        for side in (-1, 1):
            bx, by = rotate([(0, -7.5)], i * 60)[0]
            poly(d, [(-0.9, 0), (0.9, 0), (0.5, -5), (-0.5, -5)], i * 60 + side * 50, bx, by - 20)
    disc(d, 0, -20, 3)


def e_fingers_of_frost(d):
    # Fingers of Frost (Forever mage talent 400647: your next spells treat the target as frozen)
    _frost_fingers(d)
    _snowflake(d)


def _corona(d):
    # the sun's corona round the eclipse (it turns in game: MOTION)
    for i in range(16):
        long = i % 2 == 0
        poly(d, [(-1.8, -18), (1.8, -18), (0, -31 if long else -25)], i * 22.5)


def _eclipse_moon(d):
    # the sun covered by the moon: a bright rim, the moon's dark face, two small stars
    disc(d, 0, 0, 16)
    disc(d, 4, -3, 14, fill=0)
    disc(d, 4, -3, 11)
    disc(d, 5, -4, 9.5, fill=0)
    poly(d, star(4, 4.5, 1.4, -90), 0, -20, 22)
    poly(d, star(4, 3.2, 1, -90), 0, 22, 18)


def e_eclipse(d):
    # Eclipse (Forever druid talent 408248: Wrath shortens your next Starfires, charges up to 4)
    _corona(d)
    _eclipse_moon(d)


def _light_drop(d):
    # a drop of light falling: the drop with a bright core, a small halo of dots
    drop = []
    for i in range(25):
        a = math.radians(-90 + i * 15)
        r = 13
        drop.append((r * math.cos(a), 8 + r * math.sin(a)))
    drop = [(0, -26)] + [p for p in drop if p[1] > -1] + [(0, -26)]
    poly(d, drop)
    poly(d, [(x * 0.55, 8 + (y - 8) * 0.55) for x, y in drop], fill=0)
    disc(d, 0, 10, 3.6)


def _light_halo(d):
    for i in range(8):
        a = math.radians(i * 45 + 22.5)
        disc(d, 27 * math.cos(a), 6 + 27 * math.sin(a), 1.8 if i % 2 else 2.4)
    for i in range(8):
        poly(d, [(-1.6, -20), (1.6, -20), (0, -27)], i * 45, 0, 6)


def e_infusion_of_light(d):
    # Infusion of Light (Forever paladin talent 426065: your next Holy Light casts faster)
    _light_halo(d)
    _light_drop(d)


def _skull(d):
    disc(d, 0, 2, 14)
    poly(d, [(-8, 10), (8, 10), (7, 21), (-7, 21)])
    disc(d, -5.5, 2, 4.2, fill=0)
    disc(d, 5.5, 2, 4.2, fill=0)
    poly(d, [(0, 7), (2.2, 11.5), (-2.2, 11.5)], fill=0)
    for x in (-3.4, 0, 3.4):
        poly(d, [(x - 0.7, 15), (x + 0.7, 15), (x + 0.7, 21), (x - 0.7, 21)], fill=0)


DECIMATION_FLAMES = ((-12, 44, 15, -0.55, 0.47), (12, 42, 15, 0.55, 0.53), (0, 60, 22, 0.1, 0.6))


def e_decimation(d):
    # Decimation (Forever warlock talent 440870: a soul fire for the dying, faster and free of shards)
    for x0, height, width, lean, _ in DECIMATION_FLAMES:
        flame(d, x0, height, width, lean)
    _skull(d)


# The procs: key -> emblem, colours { core, glow, arc, particles }, particle kind -----------------------------------

ARTS = {
    "overpower": (e_overpower, (255, 214, 170), (255, 92, 36), (255, 140, 60), "embers"),
    "revenge": (e_revenge, (255, 226, 190), (240, 110, 40), (255, 165, 70), "embers"),
    "execute": (e_execute, (255, 200, 200), (210, 20, 30), (240, 60, 50), "embers"),
    "victory_rush": (e_victory_rush, (255, 244, 200), (230, 180, 40), (250, 210, 90), "sparks"),
    "riposte": (e_riposte, (235, 245, 255), (120, 170, 255), (170, 200, 255), "sparks"),
    "counterattack": (e_counterattack, (255, 236, 200), (230, 150, 40), (250, 190, 90), "sparks"),
    "mongoose_bite": (e_mongoose_bite, (236, 255, 210), (120, 210, 60), (170, 230, 110), "motes"),
    "hammer_of_wrath": (e_hammer_of_wrath, (255, 248, 220), (255, 196, 60), (255, 220, 120), "sparks"),
    "echo_of_command": (e_echo_of_command, (255, 246, 214), (255, 150, 30), (255, 196, 90), "sparks"),
    "echo_of_righteousness": (e_echo_of_righteousness, (255, 252, 236), (255, 206, 90), (255, 232, 160), "sparks"),
    "echo_of_justice": (e_echo_of_justice, (232, 242, 255), (90, 150, 255), (170, 200, 255), "motes"),
    "echo_of_fury": (e_echo_of_fury, (255, 228, 200), (240, 60, 30), (255, 120, 60), "embers"),
    "echo_of_light": (e_echo_of_light, (255, 255, 236), (255, 226, 80), (255, 240, 150), "sparks"),
    "echo_of_wisdom": (e_echo_of_wisdom, (230, 248, 255), (70, 170, 240), (150, 210, 255), "motes"),
    "shadow_trance": (e_shadow_trance, (232, 200, 255), (130, 40, 220), (170, 90, 255), "motes"),
    "clearcasting_mage": (e_clearcasting_mage, (226, 236, 255), (90, 120, 255), (150, 170, 255), "motes"),
    "clearcasting_druid": (e_clearcasting_druid, (230, 255, 225), (60, 190, 90), (130, 225, 140), "motes"),
    "clearcasting_shaman": (e_clearcasting_shaman, (225, 252, 255), (40, 180, 240), (120, 220, 255), "sparks"),
    # (new pieces go last: each piece's particles come from its place in this list)
    "missile_barrage": (e_missile_barrage, (255, 228, 255), (200, 80, 255), (225, 145, 255), "sparks"),
    "heating_up": (e_heating_up, (255, 236, 196), (255, 96, 20), (255, 160, 60), "embers"),
    "arcane_blast": (e_arcane_blast, (255, 230, 248), (255, 70, 200), (255, 140, 225), "sparks"),
    "maelstrom_weapon": (e_maelstrom_weapon, (232, 240, 255), (70, 110, 255), (140, 172, 255), "sparks"),
    "fingers_of_frost": (e_fingers_of_frost, (240, 252, 255), (110, 215, 255), (185, 235, 255), "motes"),
    "eclipse": (e_eclipse, (245, 240, 255), (150, 120, 255), (200, 186, 255), "motes"),
    "infusion_of_light": (e_infusion_of_light, (255, 252, 232), (255, 186, 92), (255, 226, 160), "sparks"),
    "decimation": (e_decimation, (240, 255, 214), (130, 222, 40), (186, 240, 110), "embers"),
}


def fade_mask():
    """The arc's fade towards both ends (as ProcSide.tga)."""
    column = []
    for y in range(H * S):
        t = abs(y + 0.5 - H * S / 2) / (H * S / 2)
        column.append(int(255 * max(0.0, 1 - t ** 2.2) ** 1.4))
    strip = Image.new("L", (1, H * S))
    strip.putdata(column)
    return strip.resize((W * S, H * S))


STAGED = {"heating_up", "echo_of_command", "echo_of_righteousness", "echo_of_justice", "echo_of_fury",
          "echo_of_light", "echo_of_wisdom", "arcane_blast", "maelstrom_weapon"}
# steps before the full piece (default 2: 3 stacks). Arcane Blast stacks to 4: a third step, both arcs and the emblem's
# glow without the emblem itself (ProcArt.lua A.STAGED keeps the same numbers)
STEPS = {"arcane_blast": 3, "maelstrom_weapon": 4}  # (Maelstrom Weapon stacks to 5: four steps)
# Counters (2026-12-20, the user: "since arcane blast can take 4 stacks we need a different style to show that 4 stacks
# progressively"): the steps are a gauge instead of the arcs-then-emblem build-up: the outer arc is cut into one segment
# per stack, lit from the bottom up, and the emblem's diamonds light one per stack (the orb grows with them); unlit
# segments and diamonds stay faintly drawn, so what is still to come shows. key -> (stacks, emblem(d, lit), unlit(lit))
COUNTERS = {"arcane_blast": (4, _arcane_orb, _arcane_unlit),
            "maelstrom_weapon": (5, _maelstrom_eye, _maelstrom_unlit)}  # (2026-12-20: five segments, five diamonds)
COUNTER_SPAN, COUNTER_GAP = 38, 2.6  # degrees either side of the arc's middle the segments cover; the gap between two


def arc_masks(strong=False):
    """The outer arc (core) and the thin inner one (echo); `strong`: the inner one as a full arc of its own (the
    first stack of a stacking proc)."""
    core = Image.new("L", (W * S, H * S), 0)
    d = ImageDraw.Draw(core)
    box = [(CX - R) * S, (CY - R) * S, (CX + R) * S, (CY + R) * S]
    d.ellipse(box, outline=255, width=int(3 * S))
    echo = Image.new("L", (W * S, H * S), 0)
    d = ImageDraw.Draw(echo)
    r2 = R - 18
    d.ellipse([(CX - r2) * S, (CY - r2) * S, (CX + r2) * S, (CY + r2) * S], outline=170 if strong else 95,
              width=int(2 * S))  # (thin as ever: a thicker one looked too big, the user 2026-11-24)
    fade = fade_mask()
    core = ImageChops.multiply(core, fade)
    echo = ImageChops.multiply(echo, fade)
    return core, echo


def particles(kind, seed):
    rng = random.Random(seed)
    mask = Image.new("L", (W * S, H * S), 0)
    d = ImageDraw.Draw(mask)
    count = {"embers": 16, "sparks": 12, "motes": 14}[kind]
    for _ in range(count):
        a = math.radians(rng.uniform(150, 210))
        r = R + rng.uniform(-30, 8)
        x, y = CX + r * math.cos(a), CY + r * math.sin(a)
        if not (6 < x < W - 6 and 18 < y < H - 18):
            continue
        fade = max(0.0, 1 - (abs(y - CY) / CY) ** 2)
        value = int(255 * fade * rng.uniform(0.45, 1))
        if kind == "embers":
            size = rng.uniform(0.9, 2.0)
            d.ellipse([(x - size) * S, (y - size * 1.5) * S, (x + size) * S, (y + size * 1.5) * S], fill=value)
        elif kind == "sparks":
            size = rng.uniform(1.6, 3.4)
            pts = [(x, y - size), (x + size * 0.3, y - size * 0.3), (x + size, y), (x + size * 0.3, y + size * 0.3),
                   (x, y + size), (x - size * 0.3, y + size * 0.3), (x - size, y), (x - size * 0.3, y - size * 0.3)]
            d.polygon([(px * S, py * S) for px, py in pts], fill=value)
        else:
            size = rng.uniform(0.8, 1.8)
            d.ellipse([(x - size) * S, (y - size) * S, (x + size) * S, (y + size) * S], fill=value)
    return mask


def layer(color, mask):
    image = Image.new("RGBA", mask.size, color + (0,))
    image.putalpha(mask)
    return image


def scaled(mask, factor):
    return mask.point(lambda v: min(255, int(v * factor)))


def turned(mask, turn):
    """The emblem upright on the top or bottom place (2026-11-29, the user's "when top or bottom selected can we rotate
    icons to look normal"): ProcArt.lua turns a side piece a quarter for those places (A.Corners), so `turn` "up"
    turns the emblem a quarter the other way round its middle (EX, EY) and "dn" (the bottom, whose piece is also
    mirrored) mirrors it across that diagonal. ProcArt.lua A.UprightPoint moves the moving parts' pivots the same way;
    keep both in step."""
    if turn is None:
        return mask
    centre = (EX * S, EY * S)
    if turn == "up":
        return mask.rotate(90, resample=Image.BICUBIC, center=centre)
    return mask.rotate(-90, resample=Image.BICUBIC, center=centre).transpose(Image.FLIP_TOP_BOTTOM)  # (EY = H / 2)


def counter_arcs(lit, stacks):
    """The outer arc in `stacks` segments from the bottom up: (the lit ones, the others), and the thin inner arc."""
    size = (W * S, H * S)
    lit_mask, dim_mask = Image.new("L", size, 0), Image.new("L", size, 0)
    box = [(CX - R) * S, (CY - R) * S, (CX + R) * S, (CY + R) * S]
    length = (2 * COUNTER_SPAN - COUNTER_GAP * (stacks - 1)) / stacks
    for i in range(stacks):
        start = 180 - COUNTER_SPAN + i * (length + COUNTER_GAP)  # (PIL: y down, so 142 degrees is the bottom end)
        ImageDraw.Draw(lit_mask if i < lit else dim_mask).arc(box, start, start + length, fill=255,
                                                               width=int(3.4 * S))
    echo = Image.new("L", size, 0)
    r2 = R - 18
    ImageDraw.Draw(echo).ellipse([(CX - r2) * S, (CY - r2) * S, (CX + r2) * S, (CY + r2) * S], outline=110,
                                 width=int(2 * S))
    return lit_mask, dim_mask, ImageChops.multiply(echo, fade_mask())


def render_counter(key, core, glow, arc, lit, turn=None):
    """A counter's piece (COUNTERS) at `lit` stacks; all of them lit = the full piece (its moving parts drawn apart)."""
    stacks, emblem, unlit = COUNTERS[key]
    size = (W * S, H * S)
    arc_lit, arc_dim, echo = counter_arcs(lit, stacks)
    bright = Image.new("L", size, 0)
    emblem(ImageDraw.Draw(bright), lit)
    bright = turned(bright, turn)
    dim = Image.new("L", size, 0)
    unlit(lit)(ImageDraw.Draw(dim))
    dim = turned(dim, turn)
    strength = lit / stacks
    out = Image.new("RGBA", size, (0, 0, 0, 0))
    out.alpha_composite(layer(glow, scaled(bright.filter(ImageFilter.GaussianBlur(16 * S)), 0.4 + 0.8 * strength)))
    out.alpha_composite(layer(glow, scaled(arc_lit.filter(ImageFilter.GaussianBlur(9 * S)), 1.2 + 0.6 * strength)))
    out.alpha_composite(layer(arc, echo))
    out.alpha_composite(layer(arc, scaled(arc_dim, 0.3)))
    out.alpha_composite(layer(arc, arc_lit))
    out.alpha_composite(layer(core, scaled(arc_lit, 0.55)))
    out.alpha_composite(layer(arc, scaled(dim, 0.2)))
    out.alpha_composite(layer(glow, scaled(bright.filter(ImageFilter.GaussianBlur(6 * S)), 2.2)))
    out.alpha_composite(layer(arc, bright))
    out.alpha_composite(layer(core, scaled(bright.filter(ImageFilter.MinFilter(int(3 * S) | 1)), 0.9)))
    out.putalpha(ImageChops.multiply(out.getchannel("A"), edge_mask()))
    return out.resize((W, H), Image.LANCZOS)


def render(key, emblem, core, glow, arc, kind, seed, stage=None, bake=False, still=None, turn=None):
    """stage: None = the full piece; 1 = the inner arc alone, 2 = both arcs, 3 = both arcs and the emblem's glow
    (stacking procs, STAGED / STEPS). bake: bake the
    particles in (the contact sheet only; the game draws them moving). turn: the emblem upright for the top ("up")
    or bottom ("dn") place (turned)."""
    if key in COUNTERS:  # a gauge: one segment and one diamond per stack (stage = the stacks so far)
        return render_counter(key, core, glow, arc, COUNTERS[key][0] if stage is None else stage, turn)
    size = (W * S, H * S)
    strong = key in STAGED
    arc_core, arc_echo = arc_masks(strong)
    arc_glow = arc_core.filter(ImageFilter.GaussianBlur(9 * S))
    mark = Image.new("L", size, 0)
    emblem(ImageDraw.Draw(mark))
    mark = turned(mark, turn)
    mark_halo = mark.filter(ImageFilter.GaussianBlur(16 * S))  # (the whole emblem's: it stays still)
    if still is not None:  # only the emblem's still part in the piece; the moving ones are textures of their own
        mark = Image.new("L", size, 0)
        still(ImageDraw.Draw(mark))
        mark = turned(mark, turn)
    mark_glow = mark.filter(ImageFilter.GaussianBlur(6 * S))
    inner = mark.filter(ImageFilter.MinFilter(int(3 * S) | 1))  # the inner part: lighter
    dust = particles(kind, seed)
    dust_glow = dust.filter(ImageFilter.GaussianBlur(2 * S))

    full = stage is None
    out = Image.new("RGBA", size, (0, 0, 0, 0))
    if full:
        out.alpha_composite(layer(glow, scaled(mark_halo, 1.1)))
    if full or stage >= 2:
        out.alpha_composite(layer(glow, scaled(arc_glow, 1.6)))
    out.alpha_composite(layer(arc, arc_echo))
    if full or stage >= 2:
        out.alpha_composite(layer(arc, arc_core))
        out.alpha_composite(layer(core, scaled(arc_core, 0.55)))
    if full and bake:
        out.alpha_composite(layer(glow, scaled(dust_glow, 1.4)))
        out.alpha_composite(layer(core, dust))
    if stage == 3:  # the last step before a four-stack proc is full: the emblem's glow, not the emblem
        out.alpha_composite(layer(glow, scaled(mark_halo, 0.8)))
        out.alpha_composite(layer(glow, scaled(mark_glow, 1.4)))
    if full:
        out.alpha_composite(layer(glow, scaled(mark_glow, 2.2)))
        out.alpha_composite(layer(arc, mark))
        out.alpha_composite(layer(core, scaled(inner, 0.9)))
    # a glow reaching the texture's edge was cut there in a straight line (the user's "glow is cut and looks
    # square", Hammer of Wrath, 2026-11-21): fade every piece out towards both edges
    alpha = out.getchannel("A")
    out.putalpha(ImageChops.multiply(alpha, edge_mask()))
    return out.resize((W, H), Image.LANCZOS)


def edge_mask():
    """1 inside, falling to 0 over EDGE_FADE px at the inner (right) edge and 6 px at the outer one."""
    row = []
    for x in range(W * S):
        px = (x + 0.5) / S
        right = min(1.0, (W - px) / EDGE_FADE)
        left = min(1.0, px / 6)
        t = max(0.0, min(right, left))
        row.append(int(255 * t * t * (3 - 2 * t)))  # smoothstep
    strip = Image.new("L", (W * S, 1))
    strip.putdata(row)
    return strip.resize((W * S, H * S))


# Moving parts -----------------------------------------------------------------------------------------------------
# key -> (still part, [ (part, pivot in emblem units, texture px, motion) ]). Motions (ProcArt.lua A.MotionStep):
# swing = degrees each way, spin = seconds a turn (negative: the other way), bob = { dx, dy } emblem units at the
# top of its move, pulse = how much bigger at its top, flame = flicker (scale and alpha), flash = { low, high }
# (one bright moment a period), bolt = lightning (dim, flashing now and then); period in seconds, phase 0-1;
# below = under the piece (a burst behind a shield).

def _nothing(d):
    pass


def _sword_l(d):
    sword(d, -32)


def _sword_r(d):
    sword(d, 32)


def _burst(d):
    poly(d, star(10, 31, 20, -90))


def _shield(d):
    shield = [(-17, -21), (17, -21), (17, 1), (0, 25), (-17, 1)]
    poly(d, [(x * 1.18, y * 1.18) for x, y in shield])
    poly(d, [(x * 1.06, y * 1.06) for x, y in shield], fill=0)
    poly(d, shield)
    poly(d, [(x * 0.62, y * 0.62 - 2) for x, y in shield], fill=0)
    poly(d, [(-2, -11), (2, -11), (2, 9), (-2, 9)])


def _laurel(d):
    for side in (-1, 1):
        for i in range(6):
            t = i / 5
            x = 22 * math.cos(math.radians(110 + t * 120)) if side < 0 else 22 * math.cos(math.radians(70 - t * 120))
            y = 22 * math.sin(math.radians(110 + t * 120)) if side < 0 else 22 * math.sin(math.radians(70 - t * 120))
            degrees = math.degrees(math.atan2(y, x)) + 90 + (25 if side < 0 else -25)
            poly(d, lens(13, 6), degrees, x, y + 2)


def _arrow(d):
    poly(d, [(0, -22), (11, -8), (5, -8), (5, 10), (-5, 10), (-5, -8), (-11, -8)])


def _claw(i):
    off = (-12, 0, 12)[i]

    def draw(d):
        stroke(d, bezier((off - 8, -26), (off + 10, -2), (off - 4, 28)), 7.5 - abs(i - 1) * 1.2, 0.6)
    return draw


def _fang(side):
    def draw(d):
        fang = [(side * 4, -20), (side * 16, -20), (side * 12, -4), (side * 8, 10), (side * 4, 22)]
        poly(d, fang + [(side * 2, 8), (side * 2, -8)])
    return draw


def _bite_arc(d):
    stroke(d, bezier((-20, -24), (0, -30), (20, -24)), 4, 4)


def _rays12(d):
    for i in range(12):
        poly(d, [(-1.6, 0), (1.6, 0), (0.6, -36), (-0.6, -36)], i * 30 + 15)
    poly(d, [(0, -2), (2.2, 0), (0, 2), (-2.2, 0)])


def _hammer(d):
    poly(d, [(-2.6, -6), (2.6, -6), (2.6, 30), (-2.6, 30)], -15)
    poly(d, [(-17, -24), (17, -24), (19, -20), (19, -9), (17, -5), (-17, -5), (-19, -9), (-19, -20)], -15)


def _crown(d):
    poly(d, [(-18, 6), (18, 6), (18, 14), (-18, 14)])
    poly(d, [(-18, 6), (-18, -10), (-9, -1), (0, -18), (9, -1), (18, -10), (18, 6)])
    for x, y in ((-18, -12), (0, -21), (18, -12)):
        disc(d, x, y, 3)
    disc(d, 0, 10, 2, fill=0)


def _seal_sword(d):
    sword(d, 180, 0.95)


def _justice_post(d):
    poly(d, [(-1.6, -22), (1.6, -22), (1.6, 20), (-1.6, 20)])
    poly(d, [(-8, 20), (8, 20), (8, 23), (-8, 23)])
    disc(d, 0, -23, 3)


def _justice_beam(d):
    poly(d, [(-20, -15), (20, -15), (20, -12), (-20, -12)])
    for side in (-1, 1):
        x = side * 17
        stroke(d, [(x, -13), (x - 6, 4)], 1, 1)
        stroke(d, [(x, -13), (x + 6, 4)], 1, 1)
        poly(d, [(x - 9, 4)] + [(x + 9 * math.cos(math.radians(a)), 4 + 6 * math.sin(math.radians(a)))
                                 for a in range(0, 181, 20)] + [(x + 9, 4)])


def _flame(x0, height, width, lean, cuts=None):
    def draw(d):
        flame(d, x0, height, width, lean)
        if cuts:
            cuts(d)
    return draw


def _trance_face(d):
    poly(d, lens(14, 7), 0, 0, 10, fill=0)
    disc(d, -4, 6, 2.2, fill=0)
    disc(d, 4, 6, 2.2, fill=0)


def _light_rays(d):
    for i in range(12):
        long = i % 2 == 0
        poly(d, [(-2.2, -13), (2.2, -13), (0, -25 if long else -20)], i * 30)


def _light_sun(d):
    disc(d, 0, 0, 11)
    disc(d, 0, 0, 6.5, fill=0)
    disc(d, 0, 0, 4)


def _book(d):
    poly(d, [(-1.5, -8), (-20, -12), (-20, 12), (-1.5, 16)])
    poly(d, [(1.5, -8), (20, -12), (20, 12), (1.5, 16)])
    for y in (-4, 1, 6):
        stroke(d, [(-16, y - 2), (-5, y)], 1, 1, fill=0)
        stroke(d, [(5, y), (16, y - 2)], 1, 1, fill=0)


def _book_star(d):
    poly(d, star(4, 6, 2, -90), 0, 0, -19)


def _mage_rings(d):
    ring(d, 0, 0, 25, 2.2)
    ring(d, 0, 0, 19, 1.2)
    for i in range(6):
        a = math.radians(-90 + i * 60 + 30)
        disc(d, 22 * math.cos(a), 22 * math.sin(a), 1.8)


def _mage_star(d):
    poly(d, star(6, 17, 7, -90))
    disc(d, 0, 0, 3.2, fill=0)


def _moon(d):
    disc(d, -2, -6, 20)
    disc(d, 7, -10, 17, fill=0)


def _leaf(d):
    poly(d, lens(26, 11), 35, 6, 14)
    stroke(d, [(6 - 7, 14 + 10), (6 + 6, 14 - 9)], 1.4, 0.6, fill=0)


def _bolt(d):
    poly(d, [(6, -34), (-10, -2), (1, -2), (-7, 32), (13, -8), (2, -8), (12, -34)])


def _bolt_dots(d):
    for x, y, r in ((-16, -18, 1.8), (16, 12, 1.6), (-14, 20, 1.3)):
        disc(d, x, y, r)


MISSILES = ((-11, 9, 26), (0, 0, 32), (11, -9, 26))


def _missile(i):
    dx, dy, length = MISSILES[i]

    def draw(d):
        tail = rotate([(0, length / 2)], -40)[0]
        head = rotate([(0, -length / 2)], -40)[0]
        stroke(d, [(dx + tail[0], dy + tail[1]), (dx + head[0], dy + head[1])], 1.4, 3.6)
        disc(d, dx + head[0], dy + head[1], 4.6)
        disc(d, dx + head[0], dy + head[1], 1.6, fill=0)
    return draw


def _orb(d):
    disc(d, 0, 10, 15)
    disc(d, -3, 7, 5, fill=0)


FORWARD = rotate([(0, -2.6)], -40)[0]  # the missiles' way, a step
THRUST = rotate([(0, -2.6)], -20)[0]  # the rapier's
LEAF_BASE = (6 + rotate([(0, 13)], 35)[0][0], 14 + rotate([(0, 13)], 35)[0][1])
SEAL = (seal_ring, (0, 0), 128, {"spin": 24})


def _flames(spec, cuts=None):
    """Three flames (x0, height, width, lean, period) flickering at their foot."""
    out = []
    for i, (x0, height, width, lean, period) in enumerate(spec):
        out.append((_flame(x0, height, width, lean, cuts if i == len(spec) - 1 else None), (x0, 24), 256,
                    {"flame": 0.06, "period": period, "phase": i * 0.37}))
    return out


MOTION = {
    "overpower": (_nothing, [(_sword_l, (0, 0), 128, {"swing": 6, "period": 1.3}),
                             (_sword_r, (0, 0), 128, {"swing": -6, "period": 1.3})]),
    "revenge": (_shield, [(_burst, (0, 0), 128, {"spin": 14, "below": True})]),
    "execute": (_nothing, [(e_execute, (0, 6), 256, {"swing": 6, "period": 1.8})]),
    "victory_rush": (_laurel, [(_arrow, (0, -6), 128, {"bob": (0, -2.8), "period": 1.2})]),
    "riposte": (_nothing, [(e_riposte, (0, -6), 256, {"bob": THRUST, "period": 0.9})]),
    "counterattack": (_nothing, [(_claw(i), ((-12, 0, 12)[i], 0), 128,
                                  {"flash": (0.65, 1), "period": 1.4, "phase": i * 0.18}) for i in range(3)]),
    "mongoose_bite": (_bite_arc, [(_fang(side), (side * 10, 0), 128, {"bob": (-side * 1.6, 0), "period": 0.8})
                                  for side in (-1, 1)]),
    "hammer_of_wrath": (_nothing, [(_rays12, (0, 0), 128, {"spin": 16, "below": True}),
                                   (_hammer, (0, 8), 128, {"swing": 7, "period": 1.6})]),
    "echo_of_command": (_nothing, [SEAL, (_crown, (0, 0), 128, {"pulse": 0.07, "period": 1.6})]),
    "echo_of_righteousness": (_nothing, [SEAL, (_seal_sword, (0, 0), 128, {"bob": (0, -2.2), "period": 1.5})]),
    "echo_of_justice": (_justice_post, [SEAL, (_justice_beam, (0, -13.5), 128, {"swing": 6, "period": 2.4})]),
    "echo_of_fury": (_nothing, [SEAL] + _flames(((-9, 30, 11, -0.6, 0.45), (9, 30, 11, 0.6, 0.52),
                                                 (0, 50, 22, 0.15, 0.6)))),
    "echo_of_light": (_light_sun, [SEAL, (_light_rays, (0, 0), 128, {"spin": 10})]),
    "echo_of_wisdom": (_book, [SEAL, (_book_star, (0, -19), 128, {"spin": 5, "pulse": 0.25, "period": 1.4})]),
    "shadow_trance": (_nothing, _flames(((-11, 40, 15, -0.5, 0.5), (11, 38, 15, 0.5, 0.56), (0, 56, 20, 0.1, 0.62)),
                                        _trance_face)),
    "clearcasting_mage": (_mage_rings, [(_mage_star, (0, 0), 128, {"spin": 9})]),
    "clearcasting_druid": (_moon, [(_leaf, LEAF_BASE, 128, {"swing": 8, "period": 2.6})]),
    "clearcasting_shaman": (_bolt_dots, [(_bolt, (0, 0), 128, {"bolt": 0.65})]),
    "missile_barrage": (_nothing, [(_missile(i), MISSILES[i][:2], 128, {"bob": FORWARD, "period": 1.0,
                                                                        "phase": i * 0.22}) for i in range(3)]),
    "heating_up": (_nothing, _flames(((-9, 36, 11, -0.6, 0.45), (9, 34, 11, 0.6, 0.5), (0, 58, 22, 0.15, 0.58)))
                   + [(_orb, (0, 10), 128, {"pulse": 0.05, "period": 1.2})]),
    "arcane_blast": (_arcane_orb, [(_arcane_burst, (0, 0), 128, {"spin": 12, "below": True})]),
    "maelstrom_weapon": (_maelstrom_eye, [(_maelstrom_swirl, (0, 0), 128, {"spin": -6, "below": True})]),
    "fingers_of_frost": (_frost_fingers, [(_snowflake, (0, -20), 128, {"spin": 18, "pulse": 0.06, "period": 2.2})]),
    "eclipse": (_eclipse_moon, [(_corona, (0, 0), 128, {"spin": 30, "below": True})]),
    "infusion_of_light": (_light_drop, [(_light_halo, (0, 6), 128, {"spin": 20, "pulse": 0.08, "period": 1.8,
                                                                   "below": True})]),
    "decimation": (_skull, [(_flame(x0, height, width, lean), (x0, 24), 256,
                             {"flame": 0.06, "period": period, "phase": i * 0.37, "below": True})
                            for i, (x0, height, width, lean, period) in enumerate(DECIMATION_FLAMES)]),
}


def round_fade(size):
    """1 inside, to 0 at the square's inscribed circle (a part's texture never shows a straight edge)."""
    mask = Image.new("L", (size, size), 0)
    px = mask.load()
    c = size / 2
    for y in range(size):
        for x in range(size):
            r = math.hypot(x + 0.5 - c, y + 0.5 - c) / c
            t = max(0.0, min(1.0, (1 - r) / 0.18))
            px[x, y] = int(255 * t * t * (3 - 2 * t))
    return mask


_FADES = {}


def render_part(draw, pivot, size, core, glow, arc):
    """A moving part: the emblem look (glow, shape, lighter inside) on a size x size texture centred on its pivot."""
    px, py = EX + pivot[0] * EMBLEM, EY + pivot[1] * EMBLEM
    OFFSET[0], OFFSET[1] = size / 2 - px, size / 2 - py
    try:
        mark = Image.new("L", (size * S, size * S), 0)
        draw(ImageDraw.Draw(mark))
    finally:
        OFFSET[0], OFFSET[1] = 0.0, 0.0
    mark_glow = mark.filter(ImageFilter.GaussianBlur(6 * S))
    inner = mark.filter(ImageFilter.MinFilter(int(3 * S) | 1))
    out = Image.new("RGBA", mark.size, (0, 0, 0, 0))
    out.alpha_composite(layer(glow, scaled(mark_glow, 2.2)))
    out.alpha_composite(layer(arc, mark))
    out.alpha_composite(layer(core, scaled(inner, 0.9)))
    out = out.resize((size, size), Image.LANCZOS)
    if size not in _FADES:
        _FADES[size] = round_fade(size)
    out.putalpha(ImageChops.multiply(out.getchannel("A"), _FADES[size]))
    return out, (px, py)


# Arcane Blast's show layers (2026-12-20, the user's "work on a burst in animation and moving animation for that
# too"): ProcShowArcs.lua's two moving designs (arcane_blast_a / _b) are drawn from these, written to
# Media/ProcArt/Show/ab_*.tga and registered there by hand (the gallery's generated ProcShowTex.lua has no Arcane Blast).
# Pieces are side files (128 x 256, as the Codex pieces): the faint gauge and one lit segment per stack. Parts are
# squares drawn at emblem scale 1 (the engine shows a part of N px as N emblem units, 1.3 file px each).
AB_COLOURS = ((255, 230, 248), (255, 70, 200), (255, 140, 225))  # core, glow, arc (as ARTS["arcane_blast"])


def ab_piece(arc_mask, glow_mask=None, faint=1.0):
    core, glow, arc = AB_COLOURS
    out = Image.new("RGBA", (W * S, H * S), (0, 0, 0, 0))
    if glow_mask is not None:
        out.alpha_composite(layer(glow, scaled(glow_mask.filter(ImageFilter.GaussianBlur(9 * S)), 1.8)))
    out.alpha_composite(layer(arc, scaled(arc_mask, faint)))
    if glow_mask is not None:
        out.alpha_composite(layer(core, scaled(arc_mask, 0.55)))
    out.putalpha(ImageChops.multiply(out.getchannel("A"), edge_mask()))
    return out.resize((W, H), Image.LANCZOS)


def ab_part(draw, size):
    global EMBLEM
    core, glow, arc = AB_COLOURS
    old, EMBLEM = EMBLEM, 1.0
    try:
        image, _ = render_part(draw, (0, 0), size, core, glow, arc)
    finally:
        EMBLEM = old
    return image


def ab_runes(d):
    # a ring of eight short rune strokes and dots round the orb (design B turns it)
    ring(d, 0, 0, 34, 1.2)
    for i in range(8):
        a = math.radians(i * 45)
        x, y = 40 * math.cos(a), 40 * math.sin(a)
        poly(d, rotate([(-1.2, -5), (1.2, -5), (1.2, 5), (-1.2, 5)], i * 45 + 90), dx=x, dy=y)
        a2 = math.radians(i * 45 + 22.5)
        disc(d, 40 * math.cos(a2), 40 * math.sin(a2), 1.6)


def arcane_show_layers(folder):
    os.makedirs(folder, exist_ok=True)
    stacks = COUNTERS["arcane_blast"][0]
    _, frame, echo = counter_arcs(0, stacks)
    frame_mask = ImageChops.add(scaled(frame, 0.3), echo)
    files = {"ab_frame": ab_piece(frame_mask)}
    for i in range(stacks):
        lit_i, _, _ = counter_arcs(i + 1, stacks)
        lit_before, _, _ = counter_arcs(i, stacks)
        segment = ImageChops.subtract(lit_i, lit_before)
        files["ab_seg%d" % (i + 1)] = ab_piece(segment, segment)
    files["ab_orb"] = ab_part(lambda d: (disc(d, 0, 0, 11), disc(d, -3, -3, 3.6, fill=0)), 64)
    files["ab_ring"] = ab_part(lambda d: ring(d, 0, 0, 17, 1.6), 64)
    files["ab_pip"] = ab_part(lambda d: _arcane_pip_at(d, 0, 0), 32)
    files["ab_burst"] = ab_part(_arcane_burst, 128)
    files["ab_runes"] = ab_part(ab_runes, 128)
    for name, image in files.items():
        image.save(os.path.join(folder, name + ".tga"))
    print("wrote", len(files), "Arcane Blast show layers in", folder)


def lua_value(value):
    if isinstance(value, bool):
        return "true" if value else "false"
    if isinstance(value, (int, float)):
        return ("%.3f" % value).rstrip("0").rstrip(".") if isinstance(value, float) else str(value)
    if isinstance(value, (tuple, list)):
        return "{ " + ", ".join(lua_value(v) for v in value) + " }"
    return '"%s"' % value


def write_motion_lua(root, table, filename="ProcArtMotion.lua", script="proc-codex-art.py", what="Codex art piece"):
    lines = ["local _, ns = ...", "",
             "-- Generated by branding/source/%s (MOTION): do not edit. The moving parts of each" % script,
             "-- %s: file, pivot in the side file (x, y px), texture size (px), motion (ProcArt.lua A.MotionStep)." % what,
             "local A = ns.qol and ns.qol.procglow and ns.qol.procglow.art",
             "if not A then", "  return", "end", "A.MOTION = A.MOTION or {}", "local M = A.MOTION"]
    for key in table:
        lines.append("M.%s = {" % key)
        for entry in table[key]:
            fields = ", ".join("%s = %s" % (k, lua_value(v)) for k, v in entry.items())
            lines.append("  { %s }," % fields)
        lines.append("}")
    path = os.path.join(root, "Modules", "QoL", filename)
    io.open(path, "w", encoding="utf-8", newline="\n").write("\n".join(lines) + "\n")
    print("wrote", path)


DUST_SIZE, DUST_S = 32, 8


def dust_textures(folder):
    """The moving particles' textures (white, tinted in game): star, ember, mote and the halo."""
    size = DUST_SIZE * DUST_S
    c = size / 2
    r = 12 * DUST_S
    shapes = {}
    star = Image.new("L", (size, size), 0)
    d = ImageDraw.Draw(star)
    pts = [(c, c - r), (c + r * 0.3, c - r * 0.3), (c + r, c), (c + r * 0.3, c + r * 0.3), (c, c + r),
           (c - r * 0.3, c + r * 0.3), (c - r, c), (c - r * 0.3, c - r * 0.3)]
    d.polygon(pts, fill=255)
    shapes["spark"] = star
    ember = Image.new("L", (size, size), 0)
    ImageDraw.Draw(ember).ellipse([c - r * 0.66, c - r, c + r * 0.66, c + r], fill=255)
    shapes["ember"] = ember
    mote = Image.new("L", (size, size), 0)
    ImageDraw.Draw(mote).ellipse([c - r, c - r, c + r, c + r], fill=255)
    shapes["mote"] = mote
    halo = Image.new("L", (size, size), 0)
    ImageDraw.Draw(halo).ellipse([c - r * 0.45, c - r * 0.45, c + r * 0.45, c + r * 0.45], fill=255)
    halo = halo.filter(ImageFilter.GaussianBlur(4.2 * DUST_S))
    peak = halo.getextrema()[1] or 1
    shapes["halo"] = halo.point(lambda v: min(255, int(v * 255 / peak)))
    for name, mask in shapes.items():
        if name != "halo":
            mask = mask.filter(ImageFilter.GaussianBlur(0.5 * DUST_S))  # a soft edge, no hard pixels
        image = Image.new("RGBA", (size, size), (255, 255, 255, 0))
        image.putalpha(mask)
        image = image.resize((DUST_SIZE, DUST_SIZE), Image.LANCZOS)
        path = os.path.join(folder, "Dust_%s.tga" % name)
        image.save(path)
        print("wrote", path)


def main():
    root = sys.argv[1] if len(sys.argv) > 1 else os.path.join(os.path.dirname(__file__), "..", "..")
    folder = os.path.join(root, "Modules", "QoL", "Media", "ProcArt")
    os.makedirs(folder, exist_ok=True)
    dust_textures(folder)
    images = []
    motions = {}
    for index, (key, (emblem, core, glow, arc, kind)) in enumerate(ARTS.items()):
        if key in STAGED:
            for stage in range(1, STEPS.get(key, 2) + 1):
                step = render(key, emblem, core, glow, arc, kind, 1000 + index, stage)
                path = os.path.join(folder, "%s_s%d.tga" % (key, stage))
                step.save(path)
                images.append(("%s_s%d" % (key, stage), step))
                print("wrote", path)
        still, parts = MOTION.get(key, (None, []))
        image = render(key, emblem, core, glow, arc, kind, 1000 + index, still=still)
        path = os.path.join(folder, key + ".tga")
        image.save(path)
        for turn in ("up", "dn"):  # the same piece with its emblem upright on the top / bottom place
            render(key, emblem, core, glow, arc, kind, 1000 + index, still=still, turn=turn).save(
                os.path.join(folder, "%s_%s.tga" % (key, turn)))
        sheet = render(key, emblem, core, glow, arc, kind, 1000 + index, bake=True, still=still)
        entries = []
        for n, (draw, pivot, size, motion) in enumerate(parts, 1):
            part, (px, py) = render_part(draw, pivot, size, core, glow, arc)
            name = "%s_m%d" % (key, n)
            part.save(os.path.join(folder, name + ".tga"))
            entry = {"file": name, "x": round(px, 2), "y": round(py, 2), "size": size}
            entry.update({k: v for k, v in motion.items()})
            if "bob" in entry:
                entry["bob"] = tuple(round(v * EMBLEM, 2) for v in entry["bob"])
            entries.append(entry)
            rest = Image.new("RGBA", (W * 2 + size * 2, H * 2 + size * 2), (0, 0, 0, 0))
            rest.alpha_composite(part, (int(round(px - size / 2)) + W + size, int(round(py - size / 2)) + H + size))
            sheet.alpha_composite(rest.crop((W + size, H + size, W * 2 + size, H * 2 + size)))
        if entries:
            motions[key] = entries
        images.append((key, sheet))
        print("wrote", path)
    write_motion_lua(root, motions)
    arcane_show_layers(os.path.join(folder, "Show"))
    if len(sys.argv) > 2:
        cols = 7
        rows = (len(images) + cols - 1) // cols
        sheet = Image.new("RGBA", (cols * (W * 2 + 20), rows * (H + 20)), (24, 22, 28, 255))
        for i, (key, image) in enumerate(images):
            x, y = (i % cols) * (W * 2 + 20), (i // cols) * (H + 20)
            sheet.alpha_composite(image, (x, y))
            sheet.alpha_composite(image.transpose(Image.FLIP_LEFT_RIGHT), (x + W, y))
        sheet.save(sys.argv[2])
        print("sheet", sys.argv[2])


if __name__ == "__main__":
    main()
