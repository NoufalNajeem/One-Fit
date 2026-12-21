#!/usr/bin/env python3
"""Draws the Fit One app icon (flame + heartbeat) into assets/icon/.

  python3 -I tool/make_app_icon.py

Outputs
  icon.png             1024 square, opaque, full bleed (iOS and old Android)
  icon_foreground.png  1024, transparent, artwork inside the adaptive-icon safe zone
Background colour for the adaptive icon is set in pubspec.yaml (#0D0F14).
Then run: dart run flutter_launcher_icons
"""
from pathlib import Path
from PIL import Image, ImageChops, ImageDraw, ImageFilter

OUT = Path(__file__).resolve().parent.parent / 'assets/icon'
S = 2048
ORANGE_L, ORANGE_D = (255, 143, 80), (255, 87, 34)
DARK = (13, 15, 20)
WHITE = (255, 255, 255)


def gradient(size, c1, c2):
    gy = Image.linear_gradient('L').resize((size, size))
    gx = gy.rotate(90)
    g = ImageChops.add(gx, gy, scale=2.0)
    return Image.composite(Image.new('RGB', (size, size), c2),
                           Image.new('RGB', (size, size), c1), g)


def bez(p0, p1, p2, p3, n=60):
    pts = []
    for i in range(n + 1):
        t = i / n
        u = 1 - t
        pts.append((u**3*p0[0] + 3*u*u*t*p1[0] + 3*u*t*t*p2[0] + t**3*p3[0],
                    u**3*p0[1] + 3*u*u*t*p1[1] + 3*u*t*t*p2[1] + t**3*p3[1]))
    return pts


def artwork():
    """Flame + heartbeat on a transparent 2048 canvas, centred."""
    layer = Image.new('RGBA', (S, S), (0, 0, 0, 0))
    outer = (bez((1024, 1700), (640, 1700), (420, 1420), (470, 1100))
             + bez((470, 1100), (500, 900), (640, 820), (650, 560))
             + bez((650, 560), (840, 700), (1030, 560), (990, 300))
             + bez((990, 300), (1330, 520), (1630, 860), (1600, 1180))
             + bez((1600, 1180), (1580, 1480), (1340, 1700), (1024, 1700)))
    mask = Image.new('L', (S, S), 0)
    ImageDraw.Draw(mask).polygon(outer, fill=255)
    layer.paste(gradient(S, ORANGE_L, ORANGE_D), (0, 0), mask)
    inner = (bez((1024, 1620), (800, 1620), (700, 1450), (760, 1260))
             + bez((760, 1260), (820, 1100), (930, 1050), (980, 880))
             + bez((980, 880), (1150, 1000), (1330, 1130), (1320, 1300))
             + bez((1320, 1300), (1310, 1500), (1190, 1620), (1024, 1620)))
    m2 = Image.new('L', (S, S), 0)
    ImageDraw.Draw(m2).polygon(inner, fill=255)
    layer.paste(Image.new('RGB', (S, S), (255, 205, 150)), (0, 0), m2)
    d = ImageDraw.Draw(layer)
    line = [(300, 1230), (720, 1230), (820, 1040), (940, 1460),
            (1070, 930), (1180, 1230), (1750, 1230)]
    d.line(line, fill=WHITE, width=70, joint='curve')
    for x, y in (line[0], line[-1]):
        d.ellipse([x - 35, y - 35, x + 35, y + 35], fill=WHITE)
    return layer


def place(art, scale, shift=(0, 0)):
    """Scale the artwork about its visual centre and centre it on the canvas."""
    bbox = art.getbbox()
    cx, cy = (bbox[0] + bbox[2]) / 2, (bbox[1] + bbox[3]) / 2
    size = int(S * scale)
    scaled = art.resize((size, size), Image.LANCZOS)
    out = Image.new('RGBA', (S, S), (0, 0, 0, 0))
    out.paste(scaled, (int(S / 2 - cx * scale) + shift[0],
                       int(S / 2 - cy * scale) + shift[1]), scaled)
    return out


def main():
    art = artwork()

    # Full-bleed icon: dark square, soft glow, artwork large.
    bg = Image.new('RGBA', (S, S), DARK + (255,))
    glow = Image.new('RGBA', (S, S), (0, 0, 0, 0))
    ImageDraw.Draw(glow).ellipse([S*.18, S*.2, S*.82, S*.86], fill=(255, 107, 44, 110))
    glow = glow.filter(ImageFilter.GaussianBlur(120))
    bg = Image.alpha_composite(bg, glow)
    full = Image.alpha_composite(bg, place(art, 1.0))
    full.convert('RGB').resize((1024, 1024), Image.LANCZOS).save(OUT / 'icon.png')

    # Adaptive foreground: full-size artwork; flutter_launcher_icons adds a 16% inset.
    fg_glow = Image.alpha_composite(Image.new('RGBA', (S, S), (0, 0, 0, 0)), glow)
    fg = Image.alpha_composite(fg_glow, place(art, 1.0))
    fg.resize((1024, 1024), Image.LANCZOS).save(OUT / 'icon_foreground.png')
    print('wrote', OUT)


if __name__ == '__main__':
    main()
