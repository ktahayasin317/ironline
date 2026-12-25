"""Generates lightweight UI art that complements the Poly Haven CC0 textures."""
from __future__ import annotations

import math
import random
from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter, ImageFont

ROOT = Path(__file__).resolve().parents[1]
UI = ROOT / "assets" / "ui"
UI.mkdir(parents=True, exist_ok=True)
random.seed(73)


def grain_overlay(size=(512, 512), path=UI / "noise.png"):
    img = Image.new("L", size)
    px = img.load()
    for y in range(size[1]):
        for x in range(size[0]):
            px[x, y] = random.randint(105, 150)
    img.save(path)


def vignette(path=UI / "vignette.png"):
    w, h = 512, 512
    img = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    px = img.load()
    for y in range(h):
        for x in range(w):
            dx = (x / (w - 1) - 0.5) * 2
            dy = (y / (h - 1) - 0.5) * 2
            r = min(1.0, math.sqrt(dx * dx + dy * dy) / 1.35)
            a = int(255 * max(0.0, r - 0.42) ** 1.55)
            px[x, y] = (0, 4, 7, a)
    img.save(path)


def tactical_grid(path=UI / "map_grid.png"):
    img = Image.new("RGBA", (1024, 1024), (5, 15, 20, 255))
    d = ImageDraw.Draw(img, "RGBA")
    for i in range(0, 1025, 64):
        d.line((i, 0, i, 1024), fill=(111, 180, 182, 26), width=1)
        d.line((0, i, 1024, i), fill=(111, 180, 182, 26), width=1)
    for i in range(0, 1025, 256):
        d.line((i, 0, i, 1024), fill=(111, 180, 182, 50), width=2)
        d.line((0, i, 1024, i), fill=(111, 180, 182, 50), width=2)
    img.save(path)


def emblem():
    # Transparent brand mark for the menu and README.
    s = 768
    img = Image.new("RGBA", (s, s), (0, 0, 0, 0))
    d = ImageDraw.Draw(img, "RGBA")
    c = s // 2
    amber = (242, 181, 68, 255)
    teal = (82, 214, 200, 255)
    pale = (229, 244, 242, 255)

    def hexagon(r):
        return [(c + r * math.cos(math.radians(a + 30)), c + r * math.sin(math.radians(a + 30))) for a in range(0, 360, 60)]

    d.polygon(hexagon(310), fill=(7, 17, 23, 225), outline=(48, 84, 96, 255))
    d.line(hexagon(310) + [hexagon(310)[0]], fill=(60, 100, 112, 255), width=5)
    inner = hexagon(258)
    d.line(inner + [inner[0]], fill=amber, width=10)
    for cx in (c - 370, c + 370):
        d.line((cx, c, cx + (-70 if cx < c else 70), c), fill=teal, width=8)
    d.line((c, c - 350, c, c - 290), fill=teal, width=8)
    d.line((c, c + 290, c, c + 350), fill=teal, width=8)
    d.line((c - 92, c - 138, c + 92, c - 138), fill=pale, width=30)
    d.line((c, c - 138, c, c + 152), fill=pale, width=30)
    d.line((c - 92, c + 152, c + 92, c + 152), fill=pale, width=30)
    pts = [(c, c - 75), (c + 74, c), (c, c + 75), (c - 74, c)]
    d.polygon(pts, fill=amber)
    d.ellipse((c - 24, c - 24, c + 24, c + 24), fill=(7, 17, 23, 255))
    d.ellipse((c - 9, c - 9, c + 9, c + 9), fill=teal)
    # thin tick marks around the hex
    for a in range(0, 360, 30):
        if a % 90 == 0:
            continue
        r0, r1 = 322, 336
        x0, x1 = c + r0 * math.cos(math.radians(a)), c + r1 * math.cos(math.radians(a))
        y0, y1 = c + r0 * math.sin(math.radians(a)), c + r1 * math.sin(math.radians(a))
        d.line((x0, y0, x1, y1), fill=(82, 214, 200, 150), width=3)
    img.save(UI / "emblem.png")


def map_preview():
    """A background tactical map rendered from the same coordinates as the game."""
    w = h = 1024
    img = Image.new("RGB", (w, h), (12, 25, 26))
    d = ImageDraw.Draw(img, "RGBA")
    for y in range(0, h, 4):
        for x in range(0, w, 4):
            v = 22 + 12 * math.sin(x * 0.018) * math.cos(y * 0.013) + random.randint(-4, 4)
            d.rectangle((x, y, x + 3, y + 3), fill=(int(v * 0.72), int(v * 1.0), int(v * 0.74)))
    # contour lines
    for k in range(14):
        pts = []
        for x in range(0, w + 8, 8):
            y = int(110 + k * 64 + 42 * math.sin(x * 0.009 + k * 0.8) + 20 * math.sin(x * 0.023 + k))
            pts.append((x, y))
        d.line(pts, fill=(107, 160, 140, 45), width=2)
    # rivers / dry channels
    for off, col in ((0, (36, 87, 96, 180)), (7, (20, 51, 60, 170))):
        pts = []
        for z in range(0, 1025, 12):
            x = int(w * 0.24 + 120 * math.sin(z * 0.008) + 35 * math.sin(z * 0.025) + off)
            pts.append((x, z))
        d.line(pts, fill=col, width=8)
    # roads
    roads = [
        [(512, 1000), (480, 800), (512, 640), (520, 350), (512, 0)],
        [(512, 1000), (360, 820), (250, 650), (320, 420), (400, 200), (512, 0)],
        [(512, 1000), (700, 790), (770, 640), (740, 450), (660, 230), (512, 0)],
    ]
    for pts in roads:
        d.line(pts, fill=(174, 150, 107, 110), width=11, joint="curve")
        d.line(pts, fill=(216, 194, 148, 60), width=2, joint="curve")
    # compound slabs
    for cx, cy in ((250, 650), (384, 430), (512, 520), (648, 344), (762, 246), (512, 900), (512, 124)):
        d.rounded_rectangle((cx - 54, cy - 42, cx + 54, cy + 42), radius=6, fill=(30, 43, 46, 200), outline=(103, 124, 122, 150), width=2)
        d.rectangle((cx - 34, cy - 24, cx + 4, cy + 8), fill=(18, 28, 32, 230), outline=(121, 142, 138, 90))
        d.rectangle((cx + 8, cy + 4, cx + 36, cy + 28), fill=(18, 28, 32, 230), outline=(121, 142, 138, 90))
    img = img.filter(ImageFilter.GaussianBlur(0.6))
    d = ImageDraw.Draw(img, "RGBA")
    for i in range(0, w, 64):
        d.line((i, 0, i, h), fill=(160, 210, 200, 20), width=1)
        d.line((0, i, w, i), fill=(160, 210, 200, 20), width=1)
    for i in range(0, w, 256):
        d.line((i, 0, i, h), fill=(160, 210, 200, 45), width=2)
        d.line((0, i, w, i), fill=(160, 210, 200, 45), width=2)
    img.save(UI / "tactical_map.png")


def stamp():
    img = Image.new("RGBA", (1000, 120), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    try:
        font = ImageFont.truetype(str(ROOT / "assets/fonts/Rajdhani-Bold.ttf"), 72)
    except OSError:
        font = ImageFont.load_default()
    d.text((12, 10), "IRONLINE // COMBINED ARMS", fill=(225, 238, 235, 135), font=font)
    img.save(UI / "stamp.png")


if __name__ == "__main__":
    grain_overlay()
    vignette()
    tactical_grid()
    emblem()
    map_preview()
    stamp()
    print("UI art generated in", UI)
