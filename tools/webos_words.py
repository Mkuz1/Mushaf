#!/usr/bin/env python3
"""Builds webos/data/words.json: every word's place on the page images, for the LG TV app's memorisation (hiding
the words and revealing them one by one, as Memorise.swift and memorise.dart do from the same database).

From data/ayahinfo_1024.db. Output: {"<page>": {"l": {"<line>": [top, bottom]}, "g": [sura, ayah, position, line,
x, width, ...]}} in page-image pixels (1024 x 1656); a negative position marks the ayah's number (its last glyph)."""
import json
import sqlite3
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
db = sqlite3.connect(ROOT / 'data' / 'ayahinfo_1024.db')
last = dict(((s, a), n) for s, a, n in db.execute(
    'SELECT sura_number, ayah_number, MAX(position) FROM glyphs GROUP BY sura_number, ayah_number'))
pages = {}
for page, line, s, a, pos, x0, x1, y0, y1 in db.execute(
        'SELECT page_number, line_number, sura_number, ayah_number, position, min_x, max_x, min_y, max_y '
        'FROM glyphs ORDER BY page_number, glyph_id'):
    p = pages.setdefault(str(page), {'l': {}, 'g': []})
    top, bottom = p['l'].get(str(line), (y0, y1))
    p['l'][str(line)] = [min(top, y0), max(bottom, y1)]
    p['g'] += [s, a, -pos if pos == last[(s, a)] else pos, line, x0, x1 - x0]
out = ROOT / 'webos' / 'data' / 'words.json'
out.write_text(json.dumps(pages, separators=(',', ':')))
print(out, out.stat().st_size, 'bytes,', sum(len(p['g']) // 6 for p in pages.values()), 'glyphs')
