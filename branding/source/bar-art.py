"""The art of Codex's cast bar looks and the liquid experience bar (2026-12-13, the user's "add all" after the cast
bar and experience bar design canvases).

  python bar-art.py <codexDir> [sheet.png]

Writes Modules/Bars/Media/*.tga, all original drawings (no game files), drawn at 8x and scaled down:
  pat_*   tiling patterns (white on clear; the bars tint and scroll them with SetTexCoord, wrap "REPEAT")
  spr_*   sprites for the moving edge and the particles (white unless named in COLOURED)
  cap_*   the ornate looks' end caps, a white body with a grey rim, so one tint gives two tones
The optional sheet shows every file over a dark ground.
"""
import math
import os
import random
import sys

from PIL import Image, ImageDraw, ImageFilter

S = 8  # drawing scale
WHITE = (255, 255, 255, 255)
RIM = (150, 150, 150, 255)


def canvas(w, h):
    return Image.new("RGBA", (w * S, h * S), (0, 0, 0, 0))


def down(image, w, h, blur=0):
    if blur:
        image = image.filter(ImageFilter.GaussianBlur(blur * S))
    return image.resize((w, h), Image.LANCZOS)


def tile(draw_fn, w, h, blur=0):
    """A seamless tile: drawn three times wide/high and the middle cut out, so shapes crossing an edge wrap."""
    big = Image.new("RGBA", (w * 3 * S, h * 3 * S), (0, 0, 0, 0))
    d = ImageDraw.Draw(big)
    for ox in (0, w, 2 * w):
        for oy in (0, h, 2 * h):
            draw_fn(d, ox, oy)
    if blur:
        big = big.filter(ImageFilter.GaussianBlur(blur * S))
    middle = big.crop((w * S, h * S, 2 * w * S, 2 * h * S))
    return middle.resize((w, h), Image.LANCZOS)


def P(x, y):
    return (x * S, y * S)


def soft_dot(d, cx, cy, r, alpha=255):
    for i in range(8, 0, -1):
        a = int(alpha * (1 - i / 9) ** 1.2)
        rr = r * i / 8
        d.ellipse((*P(cx - rr, cy - rr), *P(cx + rr, cy + rr)), fill=(255, 255, 255, a))


# Patterns ---------------------------------------------------------------------------------------------------

def pat_embers():
    rnd = random.Random(3)
    dots = [(rnd.uniform(0, 64), rnd.uniform(0, 32), rnd.uniform(0.6, 1.3)) for _ in range(14)]

    def draw(d, ox, oy):
        for x, y, r in dots:
            d.ellipse((*P(ox + x - r, oy + y - r), *P(ox + x + r, oy + y + r)), fill=WHITE)
    return tile(draw, 64, 32, blur=0.4)


def lines(angle, gap, width, w, h, alpha=255):
    def draw(d, ox, oy):
        a = math.radians(angle)
        dx, dy = math.cos(a), math.sin(a)
        nx, ny = -dy, dx
        for k in range(-20, 20):
            cx, cy = ox + w / 2 + nx * k * gap, oy + h / 2 + ny * k * gap
            d.line((*P(cx - dx * 80, cy - dy * 80), *P(cx + dx * 80, cy + dy * 80)), fill=(255, 255, 255, alpha),
                   width=max(1, int(width * S)))
    return draw


def pat_facets():
    # gaps chosen so both line sets repeat within the tile (64 wide, 32 high at 60 degrees)
    a = lines(60, 32 * math.cos(math.radians(30)) / 3, 0.5, 64, 32)
    b = lines(-60, 32 * math.cos(math.radians(30)) / 2, 0.4, 64, 32, 170)

    def draw(d, ox, oy):
        a(d, ox, oy)
        b(d, ox, oy)
    return tile(draw, 64, 32)


def pat_veins():
    a = lines(35, 64 * math.sin(math.radians(35)) / 6, 0.45, 64, 32)
    b = lines(-35, 64 * math.sin(math.radians(35)) / 4, 0.35, 64, 32, 120)

    def draw(d, ox, oy):
        a(d, ox, oy)
        b(d, ox, oy)
    return tile(draw, 64, 32)


def pat_runes():
    def draw(d, ox, oy):
        # a short tall mark, a gap, a small zigzag rune
        d.rectangle((*P(ox + 1, oy + 3), *P(ox + 2.5, oy + 13)), fill=WHITE)
        d.line((*P(ox + 8, oy + 4), *P(ox + 11, oy + 8), *P(ox + 8, oy + 12)), fill=(255, 255, 255, 200), width=S)
        d.line((*P(ox + 18, oy + 4), *P(ox + 18, oy + 12)), fill=(255, 255, 255, 150), width=S)
        d.line((*P(ox + 16, oy + 8), *P(ox + 20, oy + 8)), fill=(255, 255, 255, 150), width=S)
        d.ellipse((*P(ox + 25, oy + 7), *P(ox + 27, oy + 9)), fill=(255, 255, 255, 190))
    return tile(draw, 32, 16)


def pat_smoke():
    rnd = random.Random(7)
    blobs = [(rnd.uniform(0, 64), rnd.uniform(0, 32), rnd.uniform(5, 10), rnd.uniform(2.5, 4)) for _ in range(6)]

    def draw(d, ox, oy):
        for x, y, rx, ry in blobs:
            d.ellipse((*P(ox + x - rx, oy + y - ry), *P(ox + x + rx, oy + y + ry)), fill=(255, 255, 255, 200))
    return tile(draw, 64, 32, blur=2.2)


def pat_sheen():
    image = canvas(128, 32)
    d = ImageDraw.Draw(image)
    d.polygon([P(52, -4), P(70, -4), P(60, 36), P(42, 36)], fill=WHITE)
    return down(image, 128, 32, blur=3)


def pat_brushed():
    rnd = random.Random(11)
    rows = [(rnd.uniform(0, 32), rnd.randint(60, 200)) for _ in range(16)]

    def draw(d, ox, oy):
        for y, a in rows:
            d.line((*P(ox - 1, oy + y), *P(ox + 65, oy + y)), fill=(255, 255, 255, a), width=int(0.4 * S))
    return tile(draw, 64, 32)


def pat_hoof():
    def hoof(d, x, y):
        d.arc((*P(x - 3, y - 4), *P(x + 3, y + 3)), 200, 340, fill=WHITE, width=int(1.6 * S))
        d.arc((*P(x - 3, y - 4), *P(x + 3, y + 3)), 20, 160, fill=WHITE, width=int(1.6 * S))

    def draw(d, ox, oy):
        hoof(d, ox + 16, oy + 11)
        hoof(d, ox + 48, oy + 22)
    return tile(draw, 64, 32, blur=0.2)


def pat_cracks():
    def draw(d, ox, oy):
        d.line((*P(ox + 4, oy + 2), *P(ox + 12, oy + 12), *P(ox + 9, oy + 20), *P(ox + 18, oy + 30)),
               fill=(255, 255, 255, 170), width=int(0.6 * S))
        d.line((*P(ox + 36, oy + 0), *P(ox + 40, oy + 9), *P(ox + 52, oy + 14), *P(ox + 50, oy + 26)),
               fill=(255, 255, 255, 140), width=int(0.5 * S))
        for x, y in ((24, 8), (58, 22), (30, 24)):
            soft_dot(d, ox + x, oy + y, 1.6)
    return tile(draw, 64, 32)


def pat_stitch():
    image = canvas(32, 8)
    d = ImageDraw.Draw(image)
    d.rounded_rectangle((*P(2, 3), *P(20, 5)), radius=S, fill=WHITE)
    return down(image, 32, 8)


def pat_ripple():
    image = canvas(32, 8)
    d = ImageDraw.Draw(image)
    d.arc((*P(4, 1), *P(28, 14)), 200, 340, fill=WHITE, width=int(1.2 * S))
    return down(image, 32, 8, blur=0.2)


def pat_wave():
    """The liquid's surface: solid below a gentle wave (top of the fill)."""
    image = canvas(32, 8)
    d = ImageDraw.Draw(image)
    points = [P(x / 4, 4 + 1.6 * math.sin(x / 4 / 32 * 2 * math.pi)) for x in range(0, 32 * 4 + 1)]
    d.polygon(points + [P(32, 8), P(0, 8)], fill=WHITE)
    return down(image, 32, 8)


def pat_seams():
    def draw(d, ox, oy):
        d.line((*P(ox + 0, oy + 8), *P(ox + 10, oy + 14), *P(ox + 20, oy + 10), *P(ox + 32, oy + 18), *P(ox + 44, oy + 12),
                *P(ox + 64, oy + 8)), fill=WHITE, width=int(0.9 * S))
        d.line((*P(ox + 14, oy + 14), *P(ox + 12, oy + 24), *P(ox + 22, oy + 32)), fill=(255, 255, 255, 200),
               width=int(0.7 * S))
        d.line((*P(ox + 44, oy + 12), *P(ox + 50, oy + 22), *P(ox + 46, oy + 32)), fill=(255, 255, 255, 180),
               width=int(0.7 * S))
    return tile(draw, 64, 32, blur=0.6)


def pat_stars():
    rnd = random.Random(5)
    stars = [(rnd.uniform(0, 64), rnd.uniform(0, 32), rnd.uniform(0.4, 1.0)) for _ in range(12)]

    def draw(d, ox, oy):
        for x, y, r in stars:
            d.ellipse((*P(ox + x - r, oy + y - r), *P(ox + x + r, oy + y + r)), fill=WHITE)
    return tile(draw, 64, 32, blur=0.15)


def pat_stripes():
    def draw(d, ox, oy):
        for k in range(-2, 4):
            x = ox + k * 16
            d.polygon([P(x, oy + 32), P(x + 8, oy + 32), P(x + 40, oy), P(x + 32, oy)], fill=WHITE)
    return tile(draw, 32, 32)


def pat_lightning():
    image = canvas(128, 32)
    d = ImageDraw.Draw(image)
    pts = [(0, 16), (12, 8), (22, 22), (36, 10), (48, 24), (62, 9), (74, 20), (88, 6), (100, 22), (114, 12), (128, 16)]
    d.line([P(x, y) for x, y in pts], fill=WHITE, width=int(1.4 * S), joint="curve")
    glow = down(image, 128, 32, blur=1.5)
    sharp = down(image, 128, 32)
    glow.alpha_composite(sharp)
    return glow


# Sprites ----------------------------------------------------------------------------------------------------

def spr_glow():
    image = canvas(64, 64)
    soft_dot(ImageDraw.Draw(image), 32, 32, 31)
    return down(image, 64, 64, blur=2)


def spr_flame():
    image = canvas(32, 64)
    d = ImageDraw.Draw(image)
    pts = []
    for i in range(0, 101):
        t = i / 100
        # a teardrop: wide round bottom, pointed flickering top
        y = 60 - t * 56
        w = 14.5 * math.sin(math.pi * min(1, t * 1.25)) ** 0.7 * (1 - t * 0.5)
        pts.append((16 + w, y))
    pts += [(32 - x, y) for x, y in reversed(pts)]
    d.polygon([P(x, y) for x, y in pts], fill=(255, 255, 255, 190))
    inner = [(16 + (x - 16) * 0.5, 60 - (60 - y) * 0.62) for x, y in pts]
    d.polygon([P(x, y) for x, y in inner], fill=WHITE)
    return down(image, 32, 64, blur=1.2)


def star_points(cx, cy, n, outer, inner, turn=0):
    pts = []
    for i in range(n * 2):
        r = outer if i % 2 == 0 else inner
        a = math.pi * i / n + turn
        pts.append(P(cx + r * math.sin(a), cy - r * math.cos(a)))
    return pts


def spr_star4():
    image = canvas(64, 64)
    d = ImageDraw.Draw(image)
    soft_dot(d, 32, 32, 18, 150)
    d.polygon(star_points(32, 32, 4, 30, 6), fill=WHITE)
    return down(image, 64, 64, blur=0.4)


def spr_shard():
    image = canvas(64, 64)
    d = ImageDraw.Draw(image)
    for k in range(3):
        a = math.pi * k / 3
        dx, dy = math.sin(a) * 28, -math.cos(a) * 28
        d.line((*P(32 - dx, 32 - dy), *P(32 + dx, 32 + dy)), fill=WHITE, width=int(3.2 * S))
        for side in (-1, 1):
            for f in (0.55,):
                bx, by = 32 + dx * f * side, 32 + dy * f * side
                for twist in (-0.6, 0.6):
                    b = a + twist + (0 if side > 0 else math.pi)
                    d.line((*P(bx, by), *P(bx + math.sin(b) * 8, by - math.cos(b) * 8)), fill=WHITE, width=int(2.4 * S))
    return down(image, 64, 64, blur=0.3)


def spr_diamond():
    image = canvas(32, 32)
    d = ImageDraw.Draw(image)
    d.polygon([P(16, 1), P(31, 16), P(16, 31), P(1, 16)], fill=(255, 255, 255, 150), outline=WHITE, width=int(2.4 * S))
    return down(image, 32, 32)


def leaf_shape(cx, cy, length, width, angle):
    pts = []
    steps = 40
    for side in (1, -1):
        for i in range(steps + 1):
            t = i / steps if side == 1 else 1 - i / steps
            x = (t - 0.5) * length
            y = side * math.sin(math.pi * t) * width / 2
            pts.append((x, y))
    a = math.radians(angle)
    return [P(cx + x * math.cos(a) - y * math.sin(a), cy + x * math.sin(a) + y * math.cos(a)) for x, y in pts]


def spr_leaf():
    image = canvas(32, 32)
    d = ImageDraw.Draw(image)
    d.polygon(leaf_shape(16, 16, 28, 14, -40), fill=WHITE)
    d.line((*P(6, 26), *P(26, 6)), fill=(150, 150, 150, 255), width=int(1.2 * S))
    return down(image, 32, 32)


def spr_swirl():
    image = canvas(64, 64)
    d = ImageDraw.Draw(image)
    for arm in range(2):
        pts = []
        for i in range(60):
            t = i / 59
            a = t * 3.2 + arm * math.pi
            r = 4 + t * 26
            pts.append(P(32 + math.cos(a) * r, 32 + math.sin(a) * r))
        d.line(pts, fill=WHITE, width=int(3 * S), joint="curve")
    return down(image, 64, 64, blur=0.6)


def spr_puff():
    image = canvas(64, 64)
    d = ImageDraw.Draw(image)
    for x, y, r in ((26, 34, 16), (40, 30, 14), (32, 24, 12), (36, 40, 12)):
        d.ellipse((*P(x - r, y - r), *P(x + r, y + r)), fill=(255, 255, 255, 170))
    return down(image, 64, 64, blur=3.5)


def ring(dash):
    image = canvas(64, 64)
    d = ImageDraw.Draw(image)
    n = 16 if dash == "dash" else 24
    for i in range(n):
        a0 = 360 * i / n
        span = 360 / n * (0.55 if dash == "dash" else 0.25)
        d.arc((*P(4, 4), *P(60, 60)), a0, a0 + span, fill=WHITE, width=int(3 * S))
    return down(image, 64, 64)


def spr_rays():
    image = canvas(128, 128)
    d = ImageDraw.Draw(image)
    for i in range(12):
        a = 2 * math.pi * i / 12
        w = 0.11
        d.polygon([P(64, 64), P(64 + 64 * math.cos(a - w), 64 + 64 * math.sin(a - w)),
                   P(64 + 64 * math.cos(a + w), 64 + 64 * math.sin(a + w))], fill=WHITE)
    rays = down(image, 128, 128, blur=1.5)
    # fade out from the centre
    mask = Image.new("L", (128, 128), 0)
    md = ImageDraw.Draw(mask)
    for i in range(32, 0, -1):
        md.ellipse((64 - i * 2, 64 - i * 2, 64 + i * 2, 64 + i * 2), fill=int(255 * (1 - i / 33)))
    alpha = Image.eval(rays.getchannel("A"), lambda v: v)
    alpha = Image.composite(alpha, Image.new("L", (128, 128), 0), mask)
    rays.putalpha(alpha)
    return rays


def spr_bolt():
    image = canvas(32, 64)
    d = ImageDraw.Draw(image)
    d.line((*P(18, 0), *P(8, 22), *P(22, 34), *P(10, 50), *P(18, 64)), fill=WHITE, width=int(2.4 * S), joint="curve")
    glow = down(image, 32, 64, blur=1.2)
    glow.alpha_composite(down(image, 32, 64))
    return glow


def crescent(size, cut=0.62):
    image = canvas(size, size)
    d = ImageDraw.Draw(image)
    d.ellipse((*P(2, 2), *P(size - 2, size - 2)), fill=WHITE)
    off = size * (1 - cut) * 0.9
    d.ellipse((*P(2 + off, 2 - off * 0.3), *P(size - 2 + off, size - 2 - off * 0.3)), fill=(0, 0, 0, 0))
    return down(image, size, size)


def spr_flower():
    image = canvas(32, 32)
    d = ImageDraw.Draw(image)
    for i in range(5):
        a = 2 * math.pi * i / 5
        x, y = 16 + math.sin(a) * 8, 16 - math.cos(a) * 8
        d.ellipse((*P(x - 7, y - 7), *P(x + 7, y + 7)), fill=(249, 168, 212, 255) if i % 2 else (251, 207, 232, 255))
    d.ellipse((*P(12, 12), *P(20, 20)), fill=(253, 224, 71, 255))
    return down(image, 32, 32)


def spr_bobber():
    image = canvas(32, 64)
    d = ImageDraw.Draw(image)
    d.line((*P(16, 0), *P(16, 20)), fill=(229, 231, 235, 255), width=int(1.4 * S))
    d.pieslice((*P(4, 20), *P(28, 44)), 180, 360, fill=(220, 38, 38, 255))
    d.pieslice((*P(4, 20), *P(28, 44)), 0, 180, fill=(249, 250, 251, 255))
    d.ellipse((*P(4, 20), *P(28, 44)), outline=(17, 17, 17, 255), width=int(1.4 * S))
    d.ellipse((*P(13, 16), *P(19, 22)), fill=(17, 17, 17, 255))
    return down(image, 32, 64)


def spr_keyring():
    image = canvas(32, 32)
    d = ImageDraw.Draw(image)
    d.ellipse((*P(3, 3), *P(29, 29)), outline=WHITE, width=int(3.2 * S))
    return down(image, 32, 32, blur=0.2)


def spr_shield():
    image = canvas(32, 32)
    d = ImageDraw.Draw(image)
    d.polygon([P(16, 2), P(28, 6), P(28, 15), P(16, 30), P(4, 15), P(4, 6)], fill=(255, 255, 255, 90), outline=WHITE,
              width=int(2.6 * S))
    return down(image, 32, 32)


def spr_house():
    image = canvas(32, 32)
    d = ImageDraw.Draw(image)
    d.line((*P(3, 15), *P(16, 4), *P(29, 15)), fill=WHITE, width=int(2.6 * S), joint="curve")
    d.rectangle((*P(7, 15), *P(25, 29)), outline=WHITE, width=int(2.6 * S))
    d.rectangle((*P(13, 20), *P(19, 29)), fill=WHITE)
    return down(image, 32, 32)


def spr_hole():
    image = canvas(64, 64)
    d = ImageDraw.Draw(image)
    for i in range(10, 0, -1):
        r = 30 * i / 10
        a = int(255 * (1 - i / 11))
        d.ellipse((*P(32 - r, 32 - r), *P(32 + r, 32 + r)), fill=(168, 85, 247, a))
    d.ellipse((*P(20, 20), *P(44, 44)), fill=(0, 0, 0, 255))
    d.ellipse((*P(20, 20), *P(44, 44)), outline=(216, 180, 254, 255), width=int(1.4 * S))
    return down(image, 64, 64, blur=0.5)


def spr_drop():
    image = canvas(32, 48)
    d = ImageDraw.Draw(image)
    pts = []
    for i in range(0, 101):
        t = i / 100
        y = 2 + t * 44
        w = 12 * math.sin(math.pi * min(1, t * 0.75 + 0.25)) * min(1, t * 2.2)
        pts.append((16 + w, y))
    pts += [(32 - x, y) for x, y in reversed(pts)]
    d.polygon([P(x, y) for x, y in pts], fill=WHITE)
    return down(image, 32, 48)


def spr_petal():
    image = canvas(16, 8)
    d = ImageDraw.Draw(image)
    d.ellipse((*P(1, 1), *P(15, 7)), fill=WHITE)
    return down(image, 16, 8)


def spr_bubble():
    image = canvas(16, 16)
    d = ImageDraw.Draw(image)
    d.ellipse((*P(1.5, 1.5), *P(14.5, 14.5)), outline=WHITE, width=int(1.6 * S))
    d.ellipse((*P(4.5, 4), *P(7, 6.5)), fill=WHITE)
    return down(image, 16, 16)


def spr_meniscus():
    image = canvas(16, 64)
    d = ImageDraw.Draw(image)
    d.ellipse((*P(1, 2), *P(15, 62)), fill=WHITE)
    return down(image, 16, 64, blur=1.8)


def spr_spark():
    image = canvas(32, 32)
    d = ImageDraw.Draw(image)
    soft_dot(d, 16, 16, 9, 140)
    d.polygon(star_points(16, 16, 4, 15, 2.6), fill=WHITE)
    return down(image, 32, 32, blur=0.3)


def spr_ember():
    image = canvas(16, 16)
    soft_dot(ImageDraw.Draw(image), 8, 8, 7.5)
    return down(image, 16, 16, blur=0.3)


# Caps (white body, grey rim) ---------------------------------------------------------------------------------

def cap(draw_fn, w=32, h=48):
    image = canvas(w, h)
    draw_fn(ImageDraw.Draw(image))
    return down(image, w, h)


def outline_poly(d, pts, width=2.2):
    d.polygon([P(x, y) for x, y in pts], fill=WHITE, outline=RIM, width=int(width * S))


def cap_flame(d):
    # a flame lying on its side, its round base against the bar end, its tongues pointing out
    pts = [(30, 8)]
    for i in range(0, 41):
        t = i / 40
        pts.append((30 - 26 * t, 8 + 16 * t - 7 * math.sin(math.pi * t) + 3 * math.sin(3 * math.pi * t)))
    for i in range(0, 41):
        t = i / 40
        pts.append((4 + 26 * t, 24 + 16 * t + 7 * math.sin(math.pi * t) - 3 * math.sin(3 * math.pi * t)))
    pts.append((30, 40))
    outline_poly(d, pts)
    d.polygon([P(30, 16), P(14, 24), P(30, 32)], fill=RIM)


def cap_crystal(d):
    outline_poly(d, [(30, 24), (16, 2), (6, 14), (12, 24), (6, 34), (16, 46)])
    d.line((*P(16, 3), *P(16, 45)), fill=RIM, width=int(1.4 * S))


def cap_thorn(d):
    outline_poly(d, [(31, 24), (2, 6), (14, 18), (4, 24), (14, 30), (2, 42)])


def cap_star(d):
    pts = star_points(18, 24, 4, 17, 5)
    d.polygon(pts, fill=WHITE, outline=RIM, width=int(1.8 * S))


def cap_bolt(d):
    outline_poly(d, [(22, 1), (6, 27), (16, 27), (10, 47), (28, 19), (17, 19)])


def cap_rock(d):
    outline_poly(d, [(31, 8), (14, 3), (5, 16), (11, 26), (6, 38), (20, 46), (31, 38)])
    d.line((*P(14, 12), *P(20, 22), *P(16, 34)), fill=RIM, width=int(1.4 * S))


def cap_drop(d):
    pts = []
    for i in range(0, 101):
        t = i / 100
        y = 4 + t * 40
        w = 12 * math.sin(math.pi * min(1, t * 0.75 + 0.25)) * min(1, t * 2.2)
        pts.append((16 + w, y))
    pts += [(32 - x, y) for x, y in reversed(pts)]
    outline_poly(d, pts)


def cap_crescent(d):
    d.ellipse((*P(2, 6), *P(38, 42)), fill=WHITE, outline=RIM, width=int(1.8 * S))
    d.ellipse((*P(12, 2), *P(48, 38)), fill=(0, 0, 0, 0))


def cap_ring(d):
    d.ellipse((*P(3, 11), *P(29, 37)), outline=WHITE, width=int(3 * S))
    d.ellipse((*P(11, 19), *P(21, 29)), fill=WHITE, outline=RIM, width=int(1.2 * S))


def cap_leaf(d):
    d.polygon(leaf_shape(16, 24, 30, 18, 0), fill=WHITE, outline=RIM, width=int(1.8 * S))
    d.line((*P(2, 24), *P(30, 24)), fill=RIM, width=int(1.2 * S))


def cap_flower(d):
    for i in range(5):
        a = 2 * math.pi * i / 5
        x, y = 16 + math.sin(a) * 8, 24 - math.cos(a) * 8
        d.ellipse((*P(x - 7, y - 7), *P(x + 7, y + 7)), fill=(249, 168, 212, 255) if i % 2 else (251, 207, 232, 255))
    d.ellipse((*P(12, 20), *P(20, 28)), fill=(253, 224, 71, 255))


ART = {
    "pat_embers": pat_embers, "pat_facets": pat_facets, "pat_veins": pat_veins, "pat_runes": pat_runes,
    "pat_smoke": pat_smoke, "pat_sheen": pat_sheen, "pat_brushed": pat_brushed, "pat_hoof": pat_hoof,
    "pat_cracks": pat_cracks, "pat_stitch": pat_stitch, "pat_ripple": pat_ripple, "pat_wave": pat_wave,
    "pat_seams": pat_seams, "pat_stars": pat_stars, "pat_stripes": pat_stripes, "pat_lightning": pat_lightning,
    "spr_glow": spr_glow, "spr_flame": spr_flame, "spr_star4": spr_star4, "spr_shard": spr_shard,
    "spr_diamond": spr_diamond, "spr_leaf": spr_leaf, "spr_swirl": spr_swirl, "spr_puff": spr_puff,
    "spr_ring_dash": lambda: ring("dash"), "spr_ring_dot": lambda: ring("dot"), "spr_rays": spr_rays,
    "spr_bolt": spr_bolt, "spr_crescent": lambda: crescent(64), "spr_flower": spr_flower, "spr_bobber": spr_bobber,
    "spr_keyring": spr_keyring, "spr_shield": spr_shield, "spr_house": spr_house, "spr_hole": spr_hole,
    "spr_drop": spr_drop, "spr_petal": spr_petal, "spr_bubble": spr_bubble, "spr_meniscus": spr_meniscus,
    "spr_ember": spr_ember, "spr_spark": spr_spark,
    "cap_flame": lambda: cap(cap_flame), "cap_crystal": lambda: cap(cap_crystal), "cap_thorn": lambda: cap(cap_thorn),
    "cap_star": lambda: cap(cap_star), "cap_bolt": lambda: cap(cap_bolt), "cap_rock": lambda: cap(cap_rock),
    "cap_drop": lambda: cap(cap_drop), "cap_crescent": lambda: cap(cap_crescent), "cap_ring": lambda: cap(cap_ring),
    "cap_leaf": lambda: cap(cap_leaf), "cap_flower": lambda: cap(cap_flower),
}


def main():
    codex = sys.argv[1]
    out = os.path.join(codex, "Modules", "Bars", "Media")
    os.makedirs(out, exist_ok=True)
    images = {}
    for name, fn in ART.items():
        image = fn()
        image.save(os.path.join(out, name + ".tga"))
        images[name] = image
    if len(sys.argv) > 2:
        cell = 140
        cols = 8
        rows = (len(images) + cols - 1) // cols
        sheet = Image.new("RGBA", (cols * cell, rows * cell), (26, 21, 30, 255))
        for i, (name, image) in enumerate(images.items()):
            scale = min(120 / image.width, 120 / image.height, 4)
            shown = image.resize((max(1, int(image.width * scale)), max(1, int(image.height * scale))), Image.NEAREST)
            x = (i % cols) * cell + (cell - shown.width) // 2
            y = (i // cols) * cell + (cell - shown.height) // 2
            sheet.alpha_composite(shown, (x, y))
        sheet.save(sys.argv[2])
    print("wrote %d files to %s" % (len(images), out))


if __name__ == "__main__":
    main()
