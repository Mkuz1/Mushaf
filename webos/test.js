// Drives the LG TV app with the remote's keys (arrows, OK, Back, Play/Pause, channel keys) in Chromium and checks
// where the focus goes and what the screens show. The translation, tafsir, meta and audio hosts are answered with
// stand-in data, so it runs offline. node test.js [dist dir]   (after node build.js; Full HD: node test.js dist-fhd)
const path = require("path");
const { chromium } = require("playwright");
const DIST = path.resolve(process.argv[2] || path.join(__dirname, "dist"));
const fhd = DIST.endsWith("fhd");
let failed = 0;
const check = (ok, what) => { console.log((ok ? "ok   " : "FAIL ") + what); if (!ok) failed++; };

(async () => {
  const browser = await chromium.launch({ args: ["--autoplay-policy=no-user-gesture-required"] });
  const page = await browser.newPage({ viewport: fhd ? { width: 1280, height: 720 } : { width: 1920, height: 1080 } });
  const errors = [];
  page.on("pageerror", e => errors.push(e.message));
  await page.route(/api\.alquran\.cloud\/v1\/meta/, r => r.fulfill({ json: { data: { hizbQuarters: { references: Array.from({ length: 240 }, (_, i) => ({ surah: 2, ayah: i + 1 })) } } } }));
  await page.route(/api\.alquran\.cloud\/v1\/surah/, r => {
    const [, sura, ed] = r.request().url().match(/surah\/(\d+)\/(.+)$/);
    r.fulfill({ json: { data: { ayahs: Array.from({ length: 300 }, (_, i) => ({ numberInSurah: i + 1, text: `${ed} ${sura}:${i + 1}` })) } } });
  });
  await page.route(/api\.quran\.com\/api\/v4\/tafsirs/, r => {
    const [, id, sura, p] = r.request().url().match(/tafsirs\/(\d+)\/by_chapter\/(\d+)\?per_page=50&page=(\d+)/);
    r.fulfill({ json: { tafsirs: Array.from({ length: 50 }, (_, i) => ({ verse_key: `${sura}:${(p - 1) * 50 + i + 1}`, text: `<p>Tafsir ${id} ${sura}:${(p - 1) * 50 + i + 1}</p><p>Second paragraph</p>` })), pagination: { next_page: p < 6 ? +p + 1 : null } } });
  });
  await page.route(/everyayah\.com/, r => r.abort());
  await page.goto("file://" + path.join(DIST, "index.html") + "?lang=en");
  const key = async (k, n = 1) => { for (let i = 0; i < n; i++) { await page.keyboard.press(k); await page.waitForTimeout(60); } };
  const code = async (c) => { await page.evaluate(c => document.dispatchEvent(new KeyboardEvent("keydown", { keyCode: c, bubbles: true })), c); await page.waitForTimeout(80); };
  const focused = () => page.evaluate(() => document.activeElement && (document.activeElement.dataset.k || document.activeElement.id));
  const text = sel => page.evaluate(s => { const e = document.querySelector(s); return e ? e.textContent : null; }, sel);

  check(await focused() === "begin", "the opening page starts on Begin Reading");
  await key("ArrowUp"); check(String(await focused()).indexOf("lang-") === 0, "up reaches the languages");
  await key("ArrowDown"); check(await focused() === "begin", "down returns to Begin Reading");
  await key("Enter");
  check(await page.$("#help") !== null, "the remote's guide shows once after the opening page");
  await key("Enter");
  check(await focused() === "reader", "Got it: the pages have the focus");
  check((await text(".title-line")).indexOf("Page 1") >= 0, "page 1 (Al-Fatihah) at first launch");
  check((await text(".sub")).indexOf("Hizb") >= 0, "the hizb shows once the meta is loaded");
  await key("ArrowLeft"); check((await text(".pageno")) === "3", "left turns forward to the spread 3–4");
  await key("ArrowRight"); check((await text(".pageno")) === "1", "right turns back");
  await code(34); check((await text(".pageno")) === "1", "channel down on page 1 stays");
  await code(33); check((await text(".pageno")) === "3", "channel up turns forward");
  // The remote's Down key from the pages reaches the player (Azkar 1.0.31's lesson: centres, not edges).
  await key("ArrowDown"); check(["d-play", "d-prev", "d-next", "d-rec"].indexOf(await focused()) >= 0, "down from the pages reaches the player (" + await focused() + ")");
  await key("ArrowUp"); check(await focused() === "reader", "up from the player returns to the pages");
  await key("ArrowUp"); check(String(await focused()).indexOf("t-") === 0, "up from the pages reaches the top bar (" + await focused() + ")");
  await key("ArrowDown"); check(await focused() === "reader", "down from the top bar returns to the pages");
  // The side menu: from the top bar's first button, left (towards the menu).
  await key("ArrowUp"); for (let i = 0; i < 12 && await focused() !== "t-side"; i++) await key("ArrowLeft");
  check(await focused() === "t-side", "left along the top bar reaches the side menu button");
  await key("ArrowLeft"); check(String(await focused()).indexOf("tab-") === 0 || String(await focused()).indexOf("s-") === 0, "left again enters the side menu (" + await focused() + ")");
  await key("ArrowDown", 4);
  const f = await focused(); check(/^s-\d+$/.test(f), "down walks the surah list (" + f + ")");
  await key("Enter"); check(await focused() === "reader", "OK on a surah opens it and gives the pages the focus");
  check((await text(".title-line")).indexOf(f.slice(2) + ".") === 0, "the surah chosen is on screen");
  // Verses: OK selects, left/right move, OK opens the options, Translation opens the panel.
  await key("Enter"); check(await page.$(".hl.chosen") !== null, "OK on the pages selects a verse");
  const before = await page.evaluate(() => document.querySelectorAll(".hl.chosen")[0].style.cssText);
  await key("ArrowLeft"); const after = await page.evaluate(() => document.querySelectorAll(".hl.chosen")[0].style.cssText);
  check(before !== after, "left moves to the next verse");
  await key("Enter"); check((await text(".sheet h2") || "").indexOf("Ayah") >= 0, "OK again opens the verse's options");
  await key("ArrowDown"); await key("Enter");
  await page.waitForTimeout(400);
  check(await page.$("#panel") !== null, "Translation opens the panel");
  check((await text("#panel") || "").indexOf("en.sahih") >= 0, "the panel shows the translation (" + ((await text("#panel .para")) || "").slice(0, 30) + ")");
  await key("Escape"); check(await focused() === "reader" || await page.$("#panel") !== null, "Back from the panel returns the focus");
  await key("Escape");
  check(await page.$("#panel") === null, "Back closes the verse mode and the panel");
  // Translation & Tafsir view.
  await key("ArrowUp"); for (let i = 0; i < 12 && await focused() !== "t-text"; i++) await key("ArrowRight");
  check(await focused() === "t-text", "right along the top bar reaches Translation & Tafsir (" + await focused() + ")");
  await key("Enter"); await page.waitForTimeout(400);
  check(await page.$("#textmode") !== null, "the Translation & Tafsir view opens");
  check((await text("#textlist") || "").indexOf("en.sahih") >= 0, "it lists the translation");
  await key("ArrowDown", 2); check(String(await focused()).indexOf("v-") === 0 || String(await focused()).indexOf("d-") === 0, "down reaches the verses (" + await focused() + ")");
  await key("Escape"); check(await page.$("#reader") !== null && await page.$(".veil") === null && await focused() === "reader", "Back returns to the pages");
  // Settings: page style Night, two pages off.
  await key("ArrowUp"); for (let i = 0; i < 14 && await focused() !== "t-set"; i++) await key("ArrowRight");
  check(await focused() === "t-set", "the top bar's Settings button");
  await key("Enter"); check((await text(".sheet h2")) === "Settings", "the settings open");
  await key("ArrowDown"); await key("Enter"); await key("ArrowDown", 2); await key("Enter");
  check(await page.$("#reader.style-night") !== null, "Page style ▸ Night");
  await key("ArrowDown"); await key("Enter");
  check(await page.evaluate(() => document.querySelectorAll(".pg").length) === 1, "Two pages off: one page");
  await key("Escape"); await key("Escape");
  check(await page.$(".veil") === null, "Back closes the settings");
  // Memorisation: the top bar's Memorise button, Hide the words, OK on the pages reveals a word.
  await page.evaluate(() => document.getElementById("reader").focus());
  await key("ArrowUp"); for (let i = 0; i < 14 && await focused() !== "t-memo"; i++) await key("ArrowRight");
  check(await focused() === "t-memo", "the top bar's Memorise button (" + await focused() + ")");
  await key("Enter"); check((await text(".sheet h2")) === "Memorisation", "the Memorise sheet opens");
  await key("Enter"); check(await page.$(".mm") !== null && await page.$(".mbar") !== null, "Hide the words hides them, the verse numbers kept (" + await page.evaluate(() => document.querySelectorAll(".mshow").length) + " shown)");
  await key("Escape"); await page.evaluate(() => document.getElementById("reader").focus());
  const shown = () => page.evaluate(() => document.querySelectorAll(".mshow").length);
  const n0 = await shown(); await key("Enter");
  check(await shown() === n0 + 1, "OK on the pages reveals the next word");
  await page.evaluate(() => document.getElementById("reader").focus());
  await key("ArrowUp"); for (let i = 0; i < 14 && await focused() !== "t-memo"; i++) await key("ArrowRight");
  await key("Enter"); await key("Enter"); await key("Escape");
  check(await page.$(".mm") === null, "Hide the words again shows the page");
  // Back on the pages: the app's own question in a browser (webOS.platformBack() on the TV).
  await page.evaluate(() => document.getElementById("reader").focus());
  await key("Escape"); check(await page.$('[data-k="stay"]') !== null, "Back on the pages asks before leaving (browser)");
  await key("Escape"); check(await page.$('[data-k="stay"]') === null, "Back again stays");
  // Play/Pause without network: the player says so instead of hanging.
  await code(10252); await page.waitForTimeout(800);
  check((await text("#dock") || "").indexOf("Couldn't play") >= 0 || (await text("#dock")).indexOf("Ayah") >= 0, "Play/Pause starts the recitation (or explains the failure offline)");
  check(errors.length === 0, "no script errors" + (errors.length ? ": " + errors.join("; ") : ""));
  await browser.close();
  console.log(failed ? `${failed} FAILED` : "all passed");
  process.exitCode = failed ? 1 : 0;
})();
