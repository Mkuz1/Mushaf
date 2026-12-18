#!/usr/bin/env python3
"""Makes the LG TV app's icons and splash screens from the app icon (flutter_app/assets/AppIcon.png):
webos/assets/icon.png (80x80) and largeIcon.png (130x130) for the TV's launcher, splash.png (1920x1080) and
splash-1280x720.png, and store/lgstore/icon_400x400.png for the LG Content Store (square, opaque, square corners:
the icon's art inside its gold border, without the rounded tile and its transparent corners)."""
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parent.parent
art = Image.open(ROOT / 'flutter_app' / 'assets' / 'AppIcon.png').convert('RGBA').crop((122, 122, 902, 902))
square = Image.new('RGB', art.size, (8, 51, 38))
square.paste(art, (0, 0), art)

for size, out in [(80, 'webos/assets/icon.png'), (130, 'webos/assets/largeIcon.png'), (400, 'store/lgstore/icon_400x400.png')]:
    square.resize((size, size), Image.LANCZOS).save(ROOT / out)


def splash(w, h, out):
    top, bottom = (8, 51, 38), (3, 28, 20)   # the Apple TV app's emerald gradient (Theme.swift)
    img = Image.new('RGB', (w, h))
    px = img.load()
    for y in range(h):
        c = tuple(round(top[i] + (bottom[i] - top[i]) * y / (h - 1)) for i in range(3))
        for x in range(w):
            px[x, y] = c
    s = round(h * 0.30)
    icon = square.resize((s, s), Image.LANCZOS)
    mask = Image.new('L', (s, s), 0)
    ImageDraw.Draw(mask).rounded_rectangle((0, 0, s - 1, s - 1), radius=round(s * 0.2), fill=255)
    img.paste(icon, ((w - s) // 2, round(h * 0.27)), mask)
    font = ImageFont.truetype(str(ROOT / 'flutter_app' / 'assets' / 'fonts' / 'Amiri-Bold.ttf'), round(h * 0.06))
    d = ImageDraw.Draw(img)
    d.text((w / 2, h * 0.27 + s + h * 0.08), "Mushaf", font=font, fill=(219, 184, 107), anchor='mm')
    img.save(ROOT / out)


splash(1920, 1080, 'webos/assets/splash.png')
splash(1280, 720, 'webos/assets/splash-1280x720.png')
print('icons and splash screens written')
