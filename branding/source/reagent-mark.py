"""The reagent bag mark of Codex's bag window (2026-12-12, the user's request: "generate an icon that makes the
player understand this is in the reagent bag", instead of the bag's own item icon).

  python reagent-mark.py <codexDir> [preview.png]

Writes Modules/Bags/Media/ReagentMark.tga (64x64 RGBA, drawn at 8x and scaled down): a green disc with a light
pouch (the bag) carrying a green leaf (the reagent). Original art, no game files. The optional preview shows it at
the sizes the bag window uses over a dark slot.
"""
import math
import os
import sys

from PIL import Image, ImageDraw

SIZE, SCALE = 64, 8
BIG = SIZE * SCALE

EDGE = (14, 24, 14, 255)        # dark outer line: reads on bright item icons
DISC = (46, 125, 58, 255)       # green fill
RING = (126, 211, 138, 255)     # light green inner ring
POUCH = (244, 238, 220, 255)    # the bag
POUCH_SHADE = (196, 184, 156, 255)
TIE = (120, 84, 46, 255)        # the drawstring
LEAF = (58, 160, 70, 255)
LEAF_DARK = (30, 96, 40, 255)


def P(x, y):
    """Design units (0-64) to canvas pixels."""
    return (x * SCALE, y * SCALE)


def leaf(cx, cy, length, width, angle):
    """Points of a leaf (two arcs meeting in points) round (cx, cy), turned by angle degrees."""
    points = []
    steps = 40
    for side in (1, -1):
        for i in range(steps + 1):
            t = i / steps if side == 1 else 1 - i / steps
            x = (t - 0.5) * length
            y = side * math.sin(math.pi * t) * width / 2
            points.append((x, y))
    a = math.radians(angle)
    return [P(cx + x * math.cos(a) - y * math.sin(a), cy + x * math.sin(a) + y * math.cos(a)) for x, y in points]


def render():
    image = Image.new("RGBA", (BIG, BIG), (0, 0, 0, 0))
    d = ImageDraw.Draw(image)
    # disc: dark edge, light ring, green fill
    d.ellipse((*P(1, 1), *P(63, 63)), fill=EDGE)
    d.ellipse((*P(4, 4), *P(60, 60)), fill=RING)
    d.ellipse((*P(7, 7), *P(57, 57)), fill=DISC)
    # pouch: the top frill, the neck, the round body
    d.polygon([P(22, 13), P(42, 13), P(37, 22), P(27, 22)], fill=POUCH, outline=EDGE, width=SCALE)
    d.ellipse((*P(13, 21), *P(51, 55)), fill=POUCH, outline=EDGE, width=SCALE)
    # a soft shade on the body's lower right
    d.chord((*P(13, 21), *P(51, 55)), 10, 100, fill=POUCH_SHADE)
    d.ellipse((*P(13, 21), *P(51, 55)), outline=EDGE, width=SCALE)
    # the drawstring round the neck
    d.rounded_rectangle((*P(24, 19.5), *P(40, 24.5)), radius=2 * SCALE, fill=TIE, outline=EDGE, width=SCALE // 2)
    # the leaf on the pouch, with its midrib
    d.polygon(leaf(32, 39, 26, 13, -35), fill=LEAF, outline=LEAF_DARK, width=SCALE)
    a = math.radians(-35)
    d.line([P(32 - 11 * math.cos(a), 39 - 11 * math.sin(a)), P(32 + 11 * math.cos(a), 39 + 11 * math.sin(a))],
           fill=LEAF_DARK, width=int(1.4 * SCALE))
    return image.resize((SIZE, SIZE), Image.LANCZOS)


def preview(mark, path):
    sizes = (12, 14, 16, 28, 64)
    width = sum(s + 40 for s in sizes) + 20
    sheet = Image.new("RGBA", (width, 110), (20, 18, 16, 255))
    x = 20
    for s in sizes:
        slot = Image.new("RGBA", (s + 26, s + 26), (52, 46, 40, 255))
        sheet.paste(slot, (x - 4, 20))
        sheet.alpha_composite(mark.resize((s, s), Image.LANCZOS), (x, 20 + s + 26 - s - 4))
        x += s + 40
    sheet.save(path)
    print("wrote", path)


if __name__ == "__main__":
    root = sys.argv[1] if len(sys.argv) > 1 else os.path.join(os.path.dirname(__file__), "..", "..")
    mark = render()
    out = os.path.join(root, "Modules", "Bags", "Media", "ReagentMark.tga")
    os.makedirs(os.path.dirname(out), exist_ok=True)
    mark.save(out)
    print("wrote", out)
    if len(sys.argv) > 2:
        preview(mark, sys.argv[2])
