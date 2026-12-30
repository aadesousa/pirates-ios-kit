#!/usr/bin/env python3
"""Draws the app icon (own drawing, no game art) into icons/. Needs Pillow; run only to change the icon."""
import math
from pathlib import Path

from PIL import Image, ImageDraw

N = 1024
SIZES = {"AppIcon60x60@2x.png": 120, "AppIcon60x60@3x.png": 180,
         "AppIcon76x76@2x~ipad.png": 152, "AppIcon83.5x83.5@2x~ipad.png": 167}
image = Image.new("RGB", (N, N))
d = ImageDraw.Draw(image)
for y in range(N):  # an evening sky
    t = y / N
    d.line([(0, y), (N, y)], fill=(int(28 + 170 * t), int(44 + 84 * t), int(92 - 10 * t)))
gold, black, bone = (222, 178, 74), (18, 16, 20), (236, 230, 214)
d.rectangle((214, 120, 246, 900), fill=gold)
d.ellipse((200, 84, 260, 144), fill=gold)
top = [(246 + 6 * i, 190 + 26 * math.sin(i / 14)) for i in range(101)]  # a black flag in the wind
low = [(x, y + 400) for x, y in reversed(top)]
d.polygon(top + low, fill=black)
d.line([(396, 262), (724, 530)], fill=bone, width=34)
d.line([(724, 262), (396, 530)], fill=bone, width=34)
d.ellipse((476, 280, 644, 440), fill=bone)
d.rounded_rectangle((514, 400, 606, 486), 20, fill=bone)
d.ellipse((502, 334, 548, 386), fill=black)
d.ellipse((572, 334, 618, 386), fill=black)
for row, colour in enumerate(((24, 82, 122), (14, 58, 96), (8, 38, 70))):  # the sea
    y0 = 800 + 76 * row
    d.polygon([(x, y0 + 22 * math.sin(x / 62 + row * 2)) for x in range(0, N + 8, 8)] + [(N, N), (0, N)], fill=colour)
out = Path(__file__).parent / "icons"
out.mkdir(exist_ok=True)
for name, size in SIZES.items():
    image.resize((size, size), Image.LANCZOS).save(out / name)
