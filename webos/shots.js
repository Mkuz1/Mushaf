// Screenshots of the LG TV app (1920×1080, as the TV shows it) for review and the LG Content Store:
// node shots.js [out dir] [dist dir] — every screen in Arabic, English and French (?screen=…&lang=…, see tv.js).
const path = require("path"), fs = require("fs");
const { chromium } = require("playwright");
const OUT = path.resolve(process.argv[2] || "shots"), DIST = path.resolve(process.argv[3] || path.join(__dirname, "dist"));
const SCREENS = (process.env.SCREENS || "dedication,reader,subjects,ayah,actions,listen,night,classic,full,single,text,bookmarks,settings,recitation,reciters,help").split(",");
const LANGS = (process.env.LANGS || "ar,en,fr").split(",");
(async () => {
  fs.mkdirSync(OUT, { recursive: true });
  const browser = await chromium.launch({ args: ["--allow-file-access-from-files"] });
  const vw = DIST.endsWith("fhd") ? { width: 1280, height: 720 } : { width: 1920, height: 1080 };
  for (const lang of LANGS) {
    for (const screen of SCREENS) {
      const page = await browser.newPage({ viewport: vw, deviceScaleFactor: 1 });
      const errors = [];
      page.on("pageerror", e => errors.push(e.message));
      await page.goto("file://" + path.join(DIST, "index.html") + `?screen=${screen}&lang=${lang}`);
      await page.evaluate(() => document.fonts.ready);
      await page.waitForTimeout(700);
      await page.screenshot({ path: path.join(OUT, `${lang}-${screen}.png`) });
      if (errors.length) { console.error(lang, screen, errors); process.exitCode = 1; }
      await page.close();
    }
  }
  await browser.close();
  console.log("screenshots in", OUT);
})();
