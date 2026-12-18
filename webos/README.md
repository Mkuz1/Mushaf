# Mushaf for LG TV (webOS)

The Apple TV app's screens and features (`MushafTV/`) for LG TVs, webOS 4 and later (the 2018 TVs on; checked in
Chromium at 1920×1080 and 1280×720, not yet on a TV): the opening page (Sadaqa Jariyah, language, Continue
Reading / Listening); the side menu (surahs, juz, bookmarks), the title bar and the player; the spread (odd page on
the right) or one page, Coloured (gold and green frame, the name of Allah in red), Classic and Night pages, full
screen, the subject colours with their titles; verse mode (OK, then left/right) with its options; recitation verse
by verse (26 reciters from everyayah.com, Salah Bukhatir by default; this ayah / to end of surah / on through the
Quran; repeats); translation or tafsir beside the pages and the Translation & Tafsir view (the same editions and
sources as the other apps, fetched per surah); memorisation (as `Memorise.swift`, without recording or marking
mistakes: hide the words with the verse numbers kept, OK on the pages or a pointer click on a verse reveals the next
word, first-word hint, dim the other verses while reciting, the name of Allah in black, khatmah plan, surahs
memorised and those to revise today); settings; the remote's guide. Not on the TV yet: sync between devices.

- `src/`: the app (`tv.js`, `texts.js` French and Arabic, `tv.css`, `index.html`, `polyfills.js`).
- `build.js`: makes `dist/` with the website's 604 page images (`website/pages`, in the package, so reading works
  offline), verse boxes and Arabic text (`website/data`), the surah, juz and reciter tables (`website/reader.html`),
  the subject passages (`data/subject-titles.json`), `data/allah.json` and `data/words.json`; the code is brought down to Chromium 53
  (esbuild). The version is `flutter_app/pubspec.yaml`'s; LG refuses the same version twice.
- `data/allah.json`: where each name of Allah is on the pages, from `tools/webos_allah.py` (the rule of
  `PageWords.swift`, on the bundled text, so the TV doesn't need quran.com for it). 3 ayahs stay uncoloured.
- `data/words.json`: every word's line, x and width (`tools/webos_words.py`, from `data/ayahinfo_1024.db`), for
  hiding the words when memorising.
- `npm run package`: `out/com.koussa.mushaf_<version>_all.ipk`, the 1920×1080 package for 4K TVs.
  `npm run package:fhd`: `out-fhd/…ipk`, 1280×720 for Full HD TVs (`tv.css` scales the layout to 2/3). Upload both.
- `node test.js [dist|dist-fhd]`: drives the app with the remote's keys (arrows, OK, Back, Play/Pause, channel
  keys) with stand-in network answers, 47 checks (memorisation included), including Down from the pages reaching the player.
- `node shots.js [dir]`: screenshots of every screen in ar/en/fr (`?screen=…&lang=…`); `node ux-doc.js shots out.pdf`.
- Icons and splash: `tools/webos_assets.py` (from `flutter_app/assets/AppIcon.png`). Phosphor icons (MIT,
  `icons/LICENSE`), Inter and IBM Plex Sans Arabic (OFL), Amiri from `flutter_app/assets/fonts`.
- Remote: arrows move the focus (on the pages: turn them, or move between verses), OK presses, Back goes back (on
  the pages: `webOS.platformBack()`, the TV's exit popup on webOS 6+, the launcher before), Play/Pause/Stop/FF/REW
  for the recitation, Channel Up/Down turn the pages; the Magic Remote pointer focuses and clicks, its wheel turns
  the pages and scrolls lists. Focus moves to the nearest item in line, by centres (the Azkar 1.0.31 lesson).
- CI: `.github/workflows/webos.yml` (artifact "webos").
