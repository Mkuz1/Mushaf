// The UX scenario document LG asks for with a submission (store/lgstore/ux_scenario.pdf): every screen (English
// screenshots from shots.js), what each button does and the remote's keys. node ux-doc.js <shots dir> <out.pdf>
const path = require("path"), fs = require("fs");
const { chromium } = require("playwright");
const [dir, out] = [path.resolve(process.argv[2] || "shots"), path.resolve(process.argv[3] || "ux_scenario.pdf")];
const version = (fs.readFileSync(path.join(__dirname, "..", "flutter_app", "pubspec.yaml"), "utf8").match(/^version:\s*([\d.]+)/m) || [])[1];
const img = n => "data:image/png;base64," + fs.readFileSync(path.join(dir, `en-${n}.png`)).toString("base64");
const S = [
  ["dedication", "1. Opening page (entry)", ["Shown at every launch: the app is a Sadaqa Jariyah (ongoing charity).", "Language: العربية, English, Français (the whole app changes at once).", "Begin Reading (first launch) or Continue Reading: opens the pages at the last page read.", "Continue Listening: resumes the recitation at the last verse recited. Start from the Beginning: page 1.", "Back: the TV's exit behaviour (webOS.platformBack())."]],
  ["help", "2. Using the LG remote", ["Shown once after the first opening page, and from the top bar's Help button and Settings.", "Got it (OK) or Back: closes it."]],
  ["reader", "3. The pages (main screen)", ["Side menu (Surahs, Juz, Bookmarks), title bar, the pages, the player.", "The pages have the focus (mint frame): Left / Right turn the pages; left goes forward, as in a printed mushaf. Channel Up / Down and the Magic Remote's wheel turn them too.", "Up: the title bar. Down: the player. From the title bar's first button, Left/Right enters the side menu.", "Title bar: side menu on/off, next page / page number / previous page, Translation & Tafsir view, subject colours, bookmark, two pages, full screen, settings, help.", "Back on the pages: the TV's exit behaviour (webOS.platformBack())."]],
  ["subjects", "4. Subject colours", ["The palette button colours each of the 556 passages, with their titles above the pages."]],
  ["ayah", "5. Choosing a verse", ["OK on the pages selects a verse (gold). Left / Right move from verse to verse, turning the page when needed.", "OK again: the verse's options. Back: stops selecting. The Magic Remote pointer: click a verse to select it."]],
  ["actions", "6. Verse options", ["Recite from this verse, Translation, Tafsir (open the panel beside the pages), Bookmark this page / Remove bookmark, Cancel.", "Back: closes."]],
  ["listen", "7. Listening", ["The verse being recited is highlighted green; the pages turn with it.", "Player: previous verse, Play/Pause, next verse, the verse and reciter, Recitation options.", "Remote keys: Play, Pause, Play/Pause, Stop, Fast-forward (next verse), Rewind (previous verse).", "Audio: MP3 from everyayah.com. Without network a message says the recitation couldn't be played."]],
  ["recitation", "8. Recitation options", ["Reciter (26), Play (this ayah, to end of surah, continue through the Quran), Repeat each ayah, Repeat selection (once to ∞), Recite from this page / Stop recitation.", "OK on a row opens its list; OK on an item chooses it and goes back. Back: closes."]],
  ["text", "9. Translation & Tafsir view", ["The surah verse by verse: Arabic, Translation or Both, with Tafsir on or off; previous / next surah.", "OK on a verse recites from it. Texts load from alquran.cloud, quran.com and quranenc.com; without network a message says so.", "Back: the pages."]],
  ["night", "10. Page styles", ["Coloured (gold and green frame, the name of Allah in red), Classic, Night (light ink on dark)."]],
  ["full", "11. Full screen", ["Only the pages. Left / Right still turn them. Back: leaves full screen."]],
  ["settings", "12. Settings", ["Language, page style, two pages side by side, colour each subject, translation, tafsir, how to use the remote, opening page; the version.", "Back: closes."]],
];
const keys = [["Arrows", "Move the focus (every item shows a focused state). On the pages: Left/Right turn the pages or move between verses."], ["OK", "Press the focused item; on the pages: choose a verse, then its options."], ["Back", "Close a popup, the verse mode, the panel, full screen or the translation view; on the pages, the TV's exit behaviour."], ["Play / Pause / Stop", "Recite from the page or the chosen verse, pause, stop."], ["FF / REW", "Next / previous verse while reciting."], ["Channel Up / Down", "Turn the pages forward / back."], ["Magic Remote", "The pointer focuses items, OK (click) presses them or selects a verse, the wheel turns the pages or scrolls lists."], ["Other keys", "Number and colour keys are not used; HOME, EXIT and volume are left to the TV."]];
const html = `<!doctype html><html><head><meta charset="utf-8"><style>
@page { size: A4 landscape; margin: 14mm; }
body { font: 11pt/1.45 Helvetica, Arial, sans-serif; color: #111; }
h1 { font-size: 22pt; margin: 0 0 4pt; } h2 { font-size: 15pt; margin: 0 0 8pt; color: #0d785c; }
.page { page-break-after: always; display: flex; gap: 14pt; align-items: flex-start; }
.page img { width: 62%; border-radius: 6pt; box-shadow: 0 0 0 1px #ccc; } ul { margin: 0; padding-left: 16pt; } li { margin-bottom: 5pt; }
table { border-collapse: collapse; width: 100%; } td { border: 1px solid #ccc; padding: 5pt 8pt; vertical-align: top; } td:first-child { font-weight: bold; width: 22%; }
.cover { page-break-after: always; }
</style></head><body>
<div class="cover"><h1>Mushaf — Madinah Quran for LG TV: UX scenario</h1><p>App ID com.koussa.mushaf · version ${version} · webOS web app, 1920×1080 (4K package) and 1280×720 (Full HD package) · languages: Arabic, English, French · free, no account, no ads.</p>
<p>The Madinah Mushaf (King Fahd Complex printing, Hafs, 604 pages, shipped in the package) to read with the remote, verse-by-verse recitation from 26 reciters, translation and tafsir, bookmarks and subject colours.</p>
<h2>Screen flow</h2><p>Opening page → (first launch: Using the LG remote) → the pages · Title bar → Translation & Tafsir view, Settings → lists, Help · Player → Recitation options → lists · Pages: OK → verse selected → OK → verse options → Translation / Tafsir panel. Back always returns one level; on the pages it calls webOS.platformBack().</p>
<h2>Remote control</h2><table>${keys.map(([k, v]) => `<tr><td>${k}</td><td>${v}</td></tr>`).join("")}</table></div>
${S.map(([n, h, items]) => `<div class="page"><img src="${img(n)}"><div><h2>${h}</h2><ul>${items.map(i => `<li>${i}</li>`).join("")}</ul></div></div>`).join("")}
</body></html>`;
(async () => {
  const b = await chromium.launch(); const p = await b.newPage();
  await p.setContent(html, { waitUntil: "load" });
  await p.pdf({ path: out, format: "A4", landscape: true, printBackground: true });
  await b.close(); console.log("written", out);
})();
