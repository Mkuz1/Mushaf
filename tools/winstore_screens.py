"""Microsoft Store screenshots for Mushaf (2880 x 1800 PNG, EN/AR/FR).

Takes the real app screens in play-assets/screenshots/tablet-<lang>/ (the same Flutter UI the
Windows app shows) and puts each one in a Windows 11 style window on a green and gold backdrop,
with a headline and a sub-line. Writes store/winstore/screenshots/<lang>/NN-<screen>.png.

    python3 tools/winstore_screens.py

Fonts (Inter, IBM Plex Sans Arabic; SIL Open Font License) are in tools/fonts/.
"""
import math
import os

from PIL import Image, ImageDraw, ImageFilter, ImageFont

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
FONTS = os.path.join(ROOT, "tools", "fonts")
SRC = os.path.join(ROOT, "play-assets", "screenshots")
OUT = os.path.join(ROOT, "store", "winstore", "screenshots")
W, H = 2880, 1800

GOLD = (217, 182, 108)
GOLD_LIGHT = (240, 214, 150)
WHITE = (246, 244, 236)
TOP = (18, 70, 52)
BOTTOM = (5, 22, 16)

SLIDES = [
    ("2-coloured", {
        "en": ("The Madinah Mushaf,\non your PC", "The real printed pages, two side by side like an open Mushaf"),
        "ar": ("مصحف المدينة\nعلى حاسوبك", "الصفحات المطبوعة الأصلية، صفحتان متقابلتان كمصحف مفتوح"),
        "fr": ("Le Mushaf de Médine,\nsur votre PC", "Les vraies pages imprimées, côte à côte comme un Mushaf ouvert"),
    }),
    ("3-recitation", {
        "en": ("Listen ayah by ayah,\nfollow every word", "The ayah being recited is highlighted and the page follows"),
        "ar": ("استمع آيةً بآية\nوتابع كل كلمة", "الآية المتلوّة مظلّلة والصفحة تتبعها"),
        "fr": ("Écoutez verset par verset,\nsuivez chaque mot", "Le verset récité est surligné et la page suit"),
    }),
    ("4-reciters", {
        "en": ("26 beloved reciters,\nrepeat to memorise", "Choose a range and repeat an ayah or a passage up to ∞"),
        "ar": ("٢٦ قارئًا\nوكرّر لتحفظ", "اختر نطاقًا وكرّر الآية أو المقطع حتى ∞"),
        "fr": ("26 récitateurs,\nrépétez pour mémoriser", "Choisissez un passage et répétez-le autant que vous voulez"),
    }),
    ("7-fullscreen", {
        "en": ("Just you\nand the Quran", "Fullscreen reading with nothing in the way"),
        "ar": ("أنت والقرآن\nفقط", "قراءة بملء الشاشة دون أي مشتّت"),
        "fr": ("Vous et le Coran,\nrien d'autre", "Lecture plein écran, sans distraction"),
    }),
    ("8-night", {
        "en": ("Night mode\nfor late reading", "Gentle on the eyes, with classic and coloured pages too"),
        "ar": ("الوضع الليلي\nلقراءة الليل", "مريح للعين، مع المصحف الكلاسيكي والملوّن أيضًا"),
        "fr": ("Mode nuit\npour lire le soir", "Doux pour les yeux, avec aussi les pages classiques et colorées"),
    }),
    ("1-opening", {
        "en": ("A Sadaqa Jariyah,\nfree forever", "No ads, no accounts, no tracking. Works offline"),
        "ar": ("صدقة جارية\nمجانية للأبد", "بدون إعلانات ولا حسابات ولا تتبّع، ويعمل دون إنترنت"),
        "fr": ("Une Sadaqa Jariya,\ngratuite pour toujours", "Sans pub, sans compte, sans pistage. Fonctionne hors ligne"),
    }),
]


def font(lang, bold, size):
    if lang == "ar":
        name = "ibmplexsansarabic_semibold.ttf" if bold else "ibmplexsansarabic_medium.ttf"
        return ImageFont.truetype(os.path.join(FONTS, name), size)
    f = ImageFont.truetype(os.path.join(FONTS, "inter.ttf"), size)
    try:
        f.set_variation_by_axes([32, 800 if bold else 450])   # optical size, weight
    except Exception:
        pass
    return f


def star(cx, cy, r, inner=0.62):
    pts = []
    for i in range(16):
        a = math.pi / 8 * i - math.pi / 2
        rr = r if i % 2 == 0 else r * inner
        pts.append((cx + rr * math.cos(a), cy + rr * math.sin(a)))
    return pts


def backdrop():
    grad = Image.new("RGB", (1, H))
    for y in range(H):
        t = y / H
        grad.putpixel((0, y), tuple(int(TOP[i] * (1 - t) + BOTTOM[i] * t) for i in range(3)))
    img = grad.resize((W, H))
    glow = Image.new("L", (W // 4, H // 4), 0)
    ImageDraw.Draw(glow).ellipse((W * 0.05 / 4, -H * 0.12 / 4, W * 0.95 / 4, H * 0.34 / 4), fill=120)
    glow = glow.filter(ImageFilter.GaussianBlur(W * 0.03)).resize((W, H))
    img = Image.composite(Image.new("RGB", (W, H), (70, 110, 70)), img, glow.point(lambda v: int(v * 0.55)))
    pat = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(pat)
    step = int(W / 6.5)
    for yy in range(-step, H + step, step):
        for xx in range(-step, W + step, step):
            off = step // 2 if (yy // step) % 2 else 0
            d.polygon(star(xx + off, yy, step * 0.42), outline=GOLD + (22,), width=4)
    return Image.alpha_composite(img.convert("RGBA"), pat)


def window(img, width, radius=20):
    """The screen as a Windows 11 window: small rounded corners, a hairline edge and a soft shadow."""
    h = int(img.height * width / img.width)
    win = img.convert("RGB").resize((width, h), Image.LANCZOS)
    pad = int(width * 0.06)
    out = Image.new("RGBA", (width + 2 * pad, h + 2 * pad), (0, 0, 0, 0))
    sh = Image.new("L", (out.width // 4, out.height // 4), 0)
    ImageDraw.Draw(sh).rounded_rectangle((pad // 4, (pad + pad // 3) // 4, (pad + width) // 4, (pad + h + pad // 3) // 4), radius=radius // 4, fill=165)
    out.paste((0, 0, 0, 255), (0, 0), sh.filter(ImageFilter.GaussianBlur(pad // 8)).resize(out.size))
    mask = Image.new("L", (width, h), 0)
    ImageDraw.Draw(mask).rounded_rectangle((0, 0, width - 1, h - 1), radius=radius, fill=255)
    out.paste(win, (pad, pad), mask)
    ImageDraw.Draw(out).rounded_rectangle((pad, pad, pad + width - 1, pad + h - 1), radius=radius, outline=GOLD + (150,), width=3)
    return out, pad


def wrap(d, text, f, max_w, kw):
    lines, cur = [], ""
    for wd in text.split(" "):
        t = (cur + " " + wd).strip()
        if d.textlength(t, font=f, **kw) <= max_w or not cur:
            cur = t
        else:
            lines.append(cur)
            cur = wd
    return lines + [cur]


def compose(bg, lang, screen, headline, sub, out):
    img = bg.copy()
    d = ImageDraw.Draw(img)
    rtl = lang == "ar"
    kw = {"direction": "rtl", "language": "ar"} if rtl else {}
    margin = int(W * 0.08)
    size_h = 112
    fh = font(lang, True, size_h)
    while max(d.textlength(l, font=fh, **kw) for l in headline.split("\n")) > W - 2 * margin and size_h > 40:
        size_h -= 4
        fh = font(lang, True, size_h)
    y = int(H * 0.045)
    for i, line in enumerate(headline.split("\n")):
        lw = d.textlength(line, font=fh, **kw)
        d.text(((W - lw) / 2, y), line, font=fh, fill=WHITE if i == 0 else GOLD_LIGHT, **kw)
        y += int(size_h * (1.3 if rtl else 1.15))
    fs = font(lang, False, int(size_h * 0.42))
    y += int(size_h * 0.15)
    for line in wrap(d, sub, fs, W - 2 * margin, kw):
        lw = d.textlength(line, font=fs, **kw)
        d.text(((W - lw) / 2, y), line, font=fs, fill=(205, 214, 206), **kw)
        y += int(size_h * 0.58)
    top = y + int(H * 0.03)
    shot = Image.open(os.path.join(SRC, f"tablet-{lang}", f"{screen}.jpg"))
    frame, pad = window(shot, int(W * 0.70))
    img.alpha_composite(frame, ((W - frame.width) // 2, top - pad))
    img.convert("RGB").save(out)


def main():
    bg = backdrop()
    for lang in ("en", "ar", "fr"):
        os.makedirs(os.path.join(OUT, lang), exist_ok=True)
        for n, (screen, copy) in enumerate(SLIDES, 1):
            out = os.path.join(OUT, lang, f"{n:02d}-{screen.split('-', 1)[1]}.png")
            compose(bg, lang, screen, *copy[lang], out)
            print(out)


if __name__ == "__main__":
    main()
