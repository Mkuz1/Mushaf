// Checks the Samsung TV build (tizen/dist, `node ../webos/build.js --tizen`) in Chromium with a stand-in for the
// TV's tizen object: the remote keys are registered, Back (10009) works, Back on the pages asks before leaving and
// Leave closes the app through tizen.application, Channel Up/Down (427/428) turn the pages.
// The full remote walk-through is ../webos/test.js (node ../webos/test.js ../tizen/dist). node test.js
const path = require("path");
const { chromium } = require(require.resolve("playwright", { paths: [path.join(__dirname, "..", "webos")] }));
const URL = "file://" + path.join(__dirname, "dist", "index.html");
let failed = 0;
const ok = (c, m) => { console.log((c ? "ok   " : "FAIL ") + m); if (!c) failed++; };
// Seller Office rejects a package whose <widget version> is not [0-255].[0-255].[0-65535].
{ const cfg = require("fs").readFileSync(require("path").join(__dirname, "dist", "config.xml"), "utf8"), v = (cfg.match(/<widget[^>]*\sversion="([^"]*)"/) || [])[1];
  ok(!cfg.includes("@VERSION@") && /^\d{1,3}\.\d{1,3}\.\d{1,5}$/.test(v || ""), "config.xml version is filled in: " + v); }
(async () => {
  const browser = await chromium.launch();
  const page = await browser.newPage({ viewport: { width: 1920, height: 1080 } });
  const errors = [];
  page.on("pageerror", e => errors.push(e.message));
  await page.route(/alquran\.cloud|quran\.com|everyayah\.com/, r => r.abort());
  await page.addInitScript(() => {
    window.__reg = []; window.__exit = 0;
    window.tizen = {
      tvinputdevice: {
        getSupportedKeys: () => ["MediaPlay", "MediaPause", "MediaPlayPause", "MediaStop", "MediaFastForward", "MediaRewind", "ChannelUp", "ChannelDown"].map(name => ({ name })),
        registerKey: k => window.__reg.push(k),
      },
      application: { getCurrentApplication: () => ({ exit: () => { window.__exit++; } }) },
    };
  });
  await page.goto(URL + "?lang=en");
  await page.waitForTimeout(600);
  const code = async c => { await page.evaluate(c => document.dispatchEvent(new KeyboardEvent("keydown", { keyCode: c, bubbles: true })), c); await page.waitForTimeout(150); };
  const focused = () => page.evaluate(() => document.activeElement && (document.activeElement.dataset.k || document.activeElement.id));
  const title = () => page.evaluate(() => (document.querySelector(".title-line") || {}).textContent || "");
  ok((await page.evaluate(() => window.__reg)).length === 8, "media and channel keys registered");
  ok(!(await page.$("script[src='webOSTV.js']")), "no LG library in the Samsung build");
  await code(13);   // Begin Reading
  if (await page.$("#help")) await code(13);   // the remote's guide
  ok(await focused() === "reader", "the pages have the focus");
  const t1 = await title();
  await code(427);
  const t2 = await title();
  ok(t1 !== t2, "Channel Up (427) turns the page forward: " + t2.trim().slice(0, 40));
  await code(428);
  ok(await title() === t1, "Channel Down (428) turns it back");
  await code(10009);
  ok(await focused() === "stay", "Back (10009) on the pages asks before leaving");
  await code(10009);
  ok(await focused() === "reader", "Back again stays");
  await code(10009);
  await page.focus("[data-k='leave']"); await code(13);
  ok(await page.evaluate(() => window.__exit) === 1, "Leave closes the app through tizen.application");
  ok(errors.length === 0, "no page errors " + errors.join(" | "));
  await browser.close();
  console.log(failed ? `${failed} failed` : "all ok");
  process.exit(failed ? 1 : 0);
})();
