#!/usr/bin/env python3
"""Builds webos/data/allah.json: where the name of Allah is on each page image, for the LG TV app's Coloured
pages (the other apps find it at run time from quran.com's words; the TV app ships it, so it works offline).

The same rule as MushafMac/Sources/MushafMac/PageWords.swift: each ayah's Uthmani text
(website/data/ayah_text.json) is split on spaces, a saktah sign glued to its word is a glyph of its own, and
an ayah is coloured only when its token count matches its glyphs in data/ayahinfo_1024.db (the last glyph is
the ayah's number). Output: {"<page>": [[x, y, w, h], ...]} in page-image pixels (1024 x 1656)."""
import json
import re
import sqlite3
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
text = json.loads((ROOT / 'website' / 'data' / 'ayah_text.json').read_text(encoding='utf-8'))
db = sqlite3.connect(ROOT / 'data' / 'ayahinfo_1024.db')

glyphs = {}
for s, a, pos, page, x0, x1, y0, y1 in db.execute(
        'SELECT sura_number, ayah_number, position, page_number, min_x, max_x, min_y, max_y FROM glyphs'):
    glyphs.setdefault((s, a), {})[pos] = (page, x0, y0, x1 - x0, y1 - y0)


def normalize(word):
    out = []
    for ch in word:
        u = ord(ch)
        if u in (0x0622, 0x0623, 0x0625, 0x0671):
            out.append('ا')
        elif u == 0x0649:
            out.append('ي')
        elif u == 0x0629:
            out.append('ه')
        elif 0x0621 <= u <= 0x063A or 0x0641 <= u <= 0x064A:
            out.append(ch)
    return ''.join(out)


NAME = re.compile('^(و|ف)?(ب|ت|ل)?ا?لله(م)?$')


def glyph_count(token):
    letters = any(0x0621 <= ord(c) <= 0x064A or ord(c) == 0x0671 for c in token)
    return 2 if letters and '\u06DC' in token else 1


pages, skipped = {}, []
for key, ayah in text.items():
    s, a = map(int, key.split(':'))
    g, found = 1, []
    for token in (t for t in ayah.split(' ') if t):
        if NAME.match(normalize(token)):
            found.append(g)
        g += glyph_count(token)
    have = glyphs.get((s, a), {})
    if len(have) != g:
        skipped.append(key)
        continue
    for pos in found:
        page, x, y, w, h = have[pos]
        pages.setdefault(str(page), []).append([x, y, w, h])

out = ROOT / 'webos' / 'data' / 'allah.json'
out.write_text(json.dumps(pages, separators=(',', ':')) + '\n', encoding='utf-8')
print(f'{out.relative_to(ROOT)}: {sum(map(len, pages.values()))} names on {len(pages)} pages; ayahs left uncoloured: {skipped}')
