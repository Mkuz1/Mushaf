#!/usr/bin/env python3
"""Generates the sync code word list for the Flutter app (flutter_app/lib/sync/sync_words.dart) and the Mac app
(MushafMac/Sources/MushafMac/SyncWords.swift) from data/sync-words.txt. Both must hold the same words in the same order."""
from pathlib import Path

root = Path(__file__).resolve().parent.parent
words = [l.strip() for l in (root / 'data/sync-words.txt').read_text().splitlines() if l.strip() and not l.startswith('#')]
assert len(set(words)) == len(words) and all(w.isalpha() and w.islower() for w in words)
lines, cur = [], '  '
for w in words:
    item = f"'{w}', "
    if len(cur) + len(item) > 118:
        lines.append(cur.rstrip())
        cur = '  '
    cur += item
lines.append(cur.rstrip())
(root / 'flutter_app/lib/sync/sync_words.dart').write_text(
    '// Generated from data/sync-words.txt by tools/sync_words.py. Do not edit by hand.\n\n'
    '/// The words of sync codes (EFF short word list 1, CC BY 3.0 US, with words unsuitable for a Quran app removed).\n'
    'const syncWords = <String>[\n' + '\n'.join(lines) + '\n];\n')
swift, cur = [], '    '
for w in words:
    item = f'"{w}", '
    if len(cur) + len(item) > 118:
        swift.append(cur.rstrip())
        cur = '    '
    cur += item
swift.append(cur.rstrip())
(root / 'MushafMac/Sources/MushafMac/SyncWords.swift').write_text(
    '// Generated from data/sync-words.txt by tools/sync_words.py. Do not edit by hand.\n\n'
    '/// The words of sync codes (EFF short word list 1, CC BY 3.0 US, with words unsuitable for a Quran app removed).\n'
    'let syncWords: [String] = [\n' + '\n'.join(swift) + '\n]\n')
print(f'{len(words)} words')
