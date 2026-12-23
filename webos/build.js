// Builds dist/, the LG TV (webOS) app: the screens in src/ (the Apple TV app's, for the LG remote) with the website's
// 604 page images, verse boxes and Arabic text (website/pages, website/data), its surah table, juz starts and reciters
// (website/reader.html), the subject passages and titles (data/subject-titles.json) and where the name of Allah is
// (data/allah.json, made by tools/webos_allah.py). Version: flutter_app/pubspec.yaml, as every other version of the app.
// `node build.js --fhd` makes dist-fhd/, the 1280×720 package LG needs for Full HD TVs (the same screens, drawn at
// 1920×1080 and scaled to 2/3 by tv.css). `npm run package` / `npm run package:fhd` then make the .ipk (ares-package).
const fs = require("fs"), path = require("path");
const ROOT = path.join(__dirname, "..");
const FHD = process.argv.includes("--fhd");
// `node build.js --tizen` makes ../tizen/dist/, the Samsung TV (Tizen) app: the same screens and data, with
// ../tizen/tizen.js (remote keys, exit) in place of LG's webOSTV.js and a config.xml in place of appinfo.json.
const TIZEN = process.argv.includes("--tizen");
const TZ = path.join(ROOT, "tizen");
const WEB = path.join(ROOT, "website"), SRC = path.join(__dirname, "src");
const OUT = TIZEN ? path.join(TZ, "dist") : path.join(__dirname, FHD ? "dist-fhd" : "dist");
const version = (fs.readFileSync(path.join(ROOT, "flutter_app", "pubspec.yaml"), "utf8").match(/^version:\s*([\d.]+)/m) || [])[1];
if (!version) throw new Error("no version in flutter_app/pubspec.yaml");
fs.rmSync(OUT, { recursive: true, force: true });
fs.mkdirSync(path.join(OUT, "fonts"), { recursive: true });
fs.mkdirSync(path.join(OUT, "pages"), { recursive: true });

// The website reader's tables: surahs [n, Arabic name, English name, first page], juz starts, reciters.
const reader = fs.readFileSync(path.join(WEB, "reader.html"), "utf8");
const table = name => {
  const m = reader.match(new RegExp("const " + name + " = (\\[[\\s\\S]*?\\]);"));
  if (!m) throw new Error(name + " not found in website/reader.html");
  return Function('"use strict"; return ' + m[1].replace(/\/\/[^\n]*/g, ""))();
};
const surahs = table("SURAHS"), juz = table("JUZ"), reciters = table("RECITERS");
if (surahs.length !== 114 || juz.length !== 30 || reciters.length < 20) throw new Error("unexpected tables in website/reader.html");

const boxesFile = JSON.parse(fs.readFileSync(path.join(WEB, "data", "ayah_boxes.json"), "utf8"));
if (boxesFile.w !== 1024 || boxesFile.h !== 1656) throw new Error("page size changed");
const boxes = boxesFile.pages;
const counts = {};
Object.keys(boxes).forEach(p => boxes[p].forEach(b => { counts[b.s] = Math.max(counts[b.s] || 0, b.a); }));
surahs.forEach(s => { s.push(counts[s[0]]); if (!s[4]) throw new Error("no verses for surah " + s[0]); });
const text = JSON.parse(fs.readFileSync(path.join(WEB, "data", "ayah_text.json"), "utf8"));
const allah = JSON.parse(fs.readFileSync(path.join(__dirname, "data", "allah.json"), "utf8"));
const subjects = JSON.parse(fs.readFileSync(path.join(ROOT, "data", "subject-titles.json"), "utf8")).map(x => {
  const f = x.from.split(":").map(Number), t = x.to.split(":").map(Number);
  return [f[0], f[1], t[0], t[1], x.en || "", x.ar || "", x.fr || ""];
});
if (subjects.length !== 556) throw new Error("expected 556 subject passages");

// The same translations and tafsirs as the other apps (MushafMac TextLibrary.swift), fetched per surah when shown.
const editions = [
  { id: "en.sahih", title: "English — Saheeh International", kind: "translation", src: ["aq"] },
  { id: "en.pickthall", title: "English — Pickthall", kind: "translation", src: ["aq"] },
  { id: "fr.hamidullah", title: "Français — Hamidullah", kind: "translation", src: ["aq"] },
  { id: "qc-tr-136", title: "Français — Montada Islamic Foundation", kind: "translation", src: ["qtr", 136] },
  { id: "qc-tr-779", title: "Français — Rashid Maash", kind: "translation", src: ["qtr", 779] },
  { id: "ar.muyassar", title: "التفسير الميسر — Al-Muyassar", kind: "tafsir", rtl: true, src: ["aq"] },
  { id: "ar.jalalayn", title: "تفسير الجلالين — Al-Jalalayn", kind: "tafsir", rtl: true, src: ["aq"] },
  { id: "qe-french_mokhtasar", title: "Français — Al-Mukhtasar (Exégèse abrégée)", kind: "tafsir", src: ["enc", "french_mokhtasar"] },
  { id: "qc-tafsir-169", title: "English — Ibn Kathir (abridged)", kind: "tafsir", src: ["qtf", 169] },
  { id: "qc-tafsir-168", title: "English — Ma'arif al-Qur'an", kind: "tafsir", src: ["qtf", 168] },
  { id: "qc-tafsir-817", title: "English — Tazkirul Quran", kind: "tafsir", src: ["qtf", 817] },
];

const icons = {};
for (const f of fs.readdirSync(path.join(__dirname, "icons"))) {
  if (f.endsWith(".svg")) icons[f.slice(0, -4)] = fs.readFileSync(path.join(__dirname, "icons", f), "utf8").trim().replace(/ xmlns="[^"]*"/, "").replace(/ fill="currentColor"/, "");
}

(async () => {
  const data = { version, surahs, juz, reciters, boxes, text, allah, subjects, editions, icons };
  fs.writeFileSync(path.join(OUT, "data.js"), "// Generated by build.js\nwindow.MUSHAF_DATA = " + JSON.stringify(data) + ";\n");

  // One script for older TVs too: the code is brought down to the browser of webOS 4 (Chromium 53).
  const joined = ["polyfills.js", "texts.js", "tv.js"].map(f => fs.readFileSync(path.join(SRC, f), "utf8")).join("\n;\n");
  const esbuild = require("esbuild");
  const out = await esbuild.transform(joined, { target: "chrome53", loader: "js", legalComments: "none" });
  fs.writeFileSync(path.join(OUT, "app.js"), out.code);

  const html = fs.readFileSync(path.join(SRC, "index.html"), "utf8");
  fs.writeFileSync(path.join(OUT, "index.html"), FHD ? html.replace("width=1920, height=1080", "width=1280, height=720")
    : TIZEN ? html.replace('<script src="webOSTV.js"></script>', '<script src="tizen.js"></script>') : html);
  fs.copyFileSync(path.join(SRC, "tv.css"), path.join(OUT, "tv.css"));
  if (TIZEN) fs.copyFileSync(path.join(TZ, "tizen.js"), path.join(OUT, "tizen.js"));
  else fs.copyFileSync(path.join(__dirname, "lib", "webOSTV.js"), path.join(OUT, "webOSTV.js"));   // LG's library (Apache 2.0)
  const fonts = [[path.join(ROOT, "flutter_app", "assets", "fonts", "AmiriQuran-Regular.ttf"), "amiri_quran.ttf"],
    [path.join(ROOT, "flutter_app", "assets", "fonts", "Amiri-Regular.ttf"), "amiri_regular.ttf"],
    [path.join(ROOT, "flutter_app", "assets", "fonts", "Amiri-Bold.ttf"), "amiri_bold.ttf"]]
    .concat(["inter.ttf", "ibmplexsansarabic_medium.ttf", "ibmplexsansarabic_semibold.ttf"].map(f => [path.join(__dirname, "fonts", f), f]));
  for (const [from, to] of fonts) fs.copyFileSync(from, path.join(OUT, "fonts", to));
  let pages = 0;
  for (let p = 1; p <= 604; p++) {
    const f = "page" + String(p).padStart(3, "0") + ".png";
    fs.copyFileSync(path.join(WEB, "pages", f), path.join(OUT, "pages", f));
    pages++;
  }
  for (const f of ["icon.png", "largeIcon.png"]) fs.copyFileSync(path.join(__dirname, "assets", f), path.join(OUT, f));
  if (TIZEN) {
    fs.copyFileSync(path.join(TZ, "assets", "icon-512x423.png"), path.join(OUT, "tizen-icon.png"));
    fs.writeFileSync(path.join(OUT, "config.xml"), fs.readFileSync(path.join(TZ, "config.xml.in"), "utf8").split("@VERSION@").join(version));
    console.log(`tizen/dist/ ready (1920x1080): Mushaf ${version}, ${pages} pages, ${Object.keys(text).length} verses`);
    return;
  }
  fs.copyFileSync(path.join(__dirname, "assets", FHD ? "splash-1280x720.png" : "splash.png"), path.join(OUT, "splash.png"));

  const appinfo = {
    id: "com.koussa.mushaf",
    version,
    vendor: "Mkoussa",
    type: "web",
    main: "index.html",
    title: "Mushaf — Madinah Quran",
    icon: "icon.png",
    largeIcon: "largeIcon.png",
    splashBackground: "splash.png",
    bgColor: "#031c14",
    resolution: FHD ? "1280x720" : "1920x1080",
    disableBackHistoryAPI: true,
    requiredMemory: 160,
    requiredACG: [],   // no Luna (system) APIs: only the web and its own storage
  };
  fs.writeFileSync(path.join(OUT, "appinfo.json"), JSON.stringify(appinfo, null, 2) + "\n");
  let size = 0;
  (function walk(d) { for (const f of fs.readdirSync(d)) { const p = path.join(d, f), st = fs.statSync(p); if (st.isDirectory()) walk(p); else size += st.size; } })(OUT);
  console.log(`${path.basename(OUT)}/ ready (${appinfo.resolution}): Mushaf ${version}, ${pages} pages, ${Object.keys(text).length} verses, ${(size / 1e6).toFixed(1)} MB`);
})().catch(e => { console.error(e); process.exit(1); });
