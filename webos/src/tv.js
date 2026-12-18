// Mushaf for LG TV (webOS): the Apple TV app (MushafTV/) for the LG remote. The Madinah Mus'haf's 604 pages (shipped in
// the package, so reading works offline), the spread with the odd page on the right, three page styles with the name of
// Allah in red, the subject colours and their titles, verse by verse recitation from 26 reciters with the range and
// repeats, translation and tafsir beside the pages or as a list, bookmarks, and the Sadaqa Jariyah opening page.
// Data: data.js (build.js: the website's page images, verse boxes and text, webos/data/allah.json, data/subject-titles.json).
(() => {
  "use strict";

  const D = window.MUSHAF_DATA, TX = window.MUSHAF_TEXTS;
  const TOTAL = 604, PW = 1024, PH = 1656, ASPECT = PW / PH;

  // ───────────── Storage ─────────────
  const store = {
    get(k, d) { try { const v = localStorage.getItem("mushaf_" + k); return v === null ? d : JSON.parse(v); } catch (e) { return d; } },
    set(k, v) { try { localStorage.setItem("mushaf_" + k, JSON.stringify(v)); } catch (e) { /* no storage */ } },
  };
  const params = new URLSearchParams(location.search);
  const CI = params.get("screen");   // screenshots: ?screen=…&lang=ar|en|fr (see shots.js)
  const guessLang = () => { const l = (navigator.language || "en").slice(0, 2); return l === "fr" ? "fr" : l === "ar" ? "ar" : "en"; };

  // ───────────── Text ─────────────
  let lang = params.get("lang") || store.get("lang", guessLang());
  if (["en", "fr", "ar"].indexOf(lang) < 0) lang = "en";
  function t(en) {
    let s = lang === "en" ? en : ((TX[en] || [])[lang === "fr" ? 0 : 1] || en);
    for (let i = 1; i < arguments.length; i++) s = s.replace(/%[ds]/, num(arguments[i]));
    return s;
  }
  const num = n => lang === "ar" ? String(n).replace(/\d/g, d => "٠١٢٣٤٥٦٧٨٩"[d]) : String(n);
  const esc = s => String(s == null ? "" : s).replace(/[&<>"]/g, c => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;" }[c]));
  const icon = name => (D.icons[name] || "").replace("<svg ", '<svg class="ic" aria-hidden="true" ');
  const LANGS = [["ar", "العربية"], ["en", "English"], ["fr", "Français"]];

  // ───────────── The Quran's structure (from the page data) ─────────────
  const SURAHS = D.surahs.map(s => ({ n: s[0], ar: s[1], en: s[2], page: s[3], ayahs: s[4] }));
  const MEDINAN = [2, 3, 4, 5, 8, 9, 13, 22, 24, 33, 47, 48, 49, 55, 57, 58, 59, 60, 61, 62, 63, 64, 65, 66, 76, 98, 99, 110];
  const key = (s, a) => s + ":" + a;
  const parse = k => { const p = String(k).split(":"); return { s: +p[0], a: +p[1] }; };
  const ORDER = [], INDEX = {}, PAGE_OF = {};
  for (let p = 1; p <= TOTAL; p++) {
    (D.boxes[p] || []).forEach(b => {
      const k = key(b.s, b.a);
      if (PAGE_OF[k]) return;
      PAGE_OF[k] = p; INDEX[k] = ORDER.length; ORDER.push(k);
    });
  }
  const ayahsOn = p => (D.boxes[p] || []).map(b => key(b.s, b.a)).filter((k, i, l) => l.indexOf(k) === i);
  const firstAyah = p => ayahsOn(p)[0] || "1:1";
  const nextKey = k => ORDER[INDEX[k] + 1] || null;
  const prevKey = k => INDEX[k] > 0 ? ORDER[INDEX[k] - 1] : null;
  const surahName = n => { const s = SURAHS[n - 1]; return s ? (lang === "ar" ? s.ar : s.en) : String(n); };
  const juzOf = p => { let j = 1; D.juz.forEach((st, i) => { if (p >= st) j = i + 1; }); return j; };
  let META = store.get("meta", null);   // hizb quarters from alquran.cloud (as the Apple TV app), when online
  function hizbOf(p) {
    if (!META || !META.quarters) return null;
    let q = 0;
    META.quarters.forEach((k, i) => { if ((PAGE_OF[k] || 999) <= p) q = i; });
    return Math.floor(q / 4) + 1;
  }
  const ayahTitle = k => { const x = parse(k); return `${num(x.s)}. ${surahName(x.s)} · ` + t("Ayah %d", x.a); };

  // The subjects (the 556 ruku' passages), their colours and titles: Subjects.swift.
  const SUBJECTS = D.subjects.map((x, i) => ({ i, from: key(x[0], x[1]), to: key(x[2], x[3]), en: x[4], ar: x[5], fr: x[6] }));
  const SUBJECT_COLORS = ["#E9A23B", "#4F9BD9", "#D9607A", "#8E6CC9", "#C77D4A", "#B5579E"];
  function subjectOf(k) {
    const at = INDEX[k];
    let found = null;
    for (let lo = 0, hi = SUBJECTS.length - 1; lo <= hi;) {
      const mid = (lo + hi) >> 1;
      if (INDEX[SUBJECTS[mid].from] <= at) { found = SUBJECTS[mid]; lo = mid + 1; } else hi = mid - 1;
    }
    return found;
  }
  const subjectTitle = s => s[lang] || s.en;

  // ───────────── Settings (kept between launches) ─────────────
  const EDITIONS = D.editions;
  const edition = id => EDITIONS.filter(e => e.id === id)[0] || EDITIONS[0];
  const DEFAULT_TEXTS = { en: ["en.sahih", "qc-tafsir-169"], fr: ["fr.hamidullah", "qe-french_mokhtasar"], ar: ["en.sahih", "ar.muyassar"] };
  const S = Object.assign({
    page: 1, style: "coloured", dual: true, translation: DEFAULT_TEXTS[lang][0], tafsir: DEFAULT_TEXTS[lang][1],
    display: "both", textTafsir: false, subjects: false, bookmarks: [], lastAyah: null, lastListening: false, helpSeen: false,
    reciter: "Salaah_AbdulRahman_Bukhatir_128kbps", scope: "surah", verseRepeat: 1, rangeRepeat: 1,
    // Memorisation (as Memorise.swift): hide the words, first-word hint, dim the others while reciting, Allah in black,
    // the surahs memorised (1 revising, 2 memorised) with their last revision, the khatmah plan.
    memoHide: false, memoHint: false, memoDim: false, allahBlack: false, surahStates: {}, revisedOn: {},
    khatmahDays: null, khatmahStart: null, khatmahDone: 0,
  }, store.get("settings", {}));
  const save = () => store.set("settings", S);
  const REPEATS = [1, 2, 3, 5, 7, 10, 0];   // 0: without end
  const repeatLabel = n => n === 0 ? "∞" : n === 1 ? t("Once") : num(n) + "×";

  // What is on screen.
  const U = {
    dedication: true, sidebar: true, full: false, mode: "mushaf", sideTab: "surahs",
    ayahMode: false, selected: null, panel: false, panelText: "translation", textSura: 1, modals: [], exitAsk: false,
    revealed: {},   // memorising: words revealed per ayah (not kept)
  };

  // ───────────── Pages ─────────────
  const rightPage = () => S.dual ? (S.page % 2 === 1 ? S.page : S.page - 1) : S.page;
  const leftPage = () => S.dual && rightPage() + 1 <= TOTAL ? rightPage() + 1 : null;
  const visible = () => [rightPage()].concat(leftPage() ? [leftPage()] : []);
  function go(p) { S.page = Math.min(Math.max(p, 1), TOTAL); save(); preload(); }
  /** Forward is towards the end of the Quran: to the left, in an Arabic book. */
  function turn(forward) { go(rightPage() + (forward ? 1 : -1) * (S.dual ? 2 : 1)); }
  const canForward = () => (leftPage() || rightPage()) < TOTAL;
  const canBack = () => rightPage() > 1;
  const pageUrl = p => "pages/page" + String(p).padStart(3, "0") + ".png";
  const preloaded = {};
  function preload() {
    const r = rightPage();
    [r + 2, r + 3, r - 2, r - 1].forEach(p => {
      if (p < 1 || p > TOTAL || preloaded[p]) return;
      preloaded[p] = new Image(); preloaded[p].src = pageUrl(p);
    });
  }
  const isBookmarked = () => visible().some(p => S.bookmarks.indexOf(p) >= 0);
  function toggleBookmark(page) {
    const pages = page ? [page] : visible();
    const marked = pages.filter(p => S.bookmarks.indexOf(p) >= 0);
    if (marked.length) S.bookmarks = S.bookmarks.filter(p => marked.indexOf(p) < 0);
    else S.bookmarks = S.bookmarks.concat([page || rightPage()]).sort((a, b) => a - b);
    save();
  }

  // ───────────── Memorisation (Memorise.swift) ─────────────
  // Every word's place (data/words.json): its ayah, position, line and x, width; the ayah's number is its last glyph.
  const WORDS = {};
  function wordsOn(p) {
    if (WORDS[p]) return WORDS[p];
    const raw = D.words && D.words[p];
    if (!raw) return null;
    const g = [];
    for (let i = 0; i < raw.g.length; i += 6) {
      g.push({ k: key(raw.g[i], raw.g[i + 1]), pos: Math.abs(raw.g[i + 2]), marker: raw.g[i + 2] < 0, line: raw.g[i + 3], x: raw.g[i + 4], w: raw.g[i + 5] });
    }
    return (WORDS[p] = { lines: raw.l, g });
  }
  /** Words of an ayah, its number excluded. */
  function wordCount(k) {
    const p = PAGE_OF[k];
    for (let q = p; q <= Math.min(p + 1, TOTAL); q++) {
      const w = wordsOn(q), m = w && w.g.filter(g => g.k === k && g.marker)[0];
      if (m) return m.pos - 1;
    }
    return 0;
  }
  function revealNext(k) {
    const n = (U.revealed[k] || 0) + 1;
    U.revealed[k] = n > wordCount(k) ? 0 : n;
  }
  /** OK on the pages while the words are hidden: the next hidden word in reading order. Wraps. */
  function revealNextInView() {
    const ks = [].concat.apply([], visible().map(ayahsOn));
    for (let i = 0; i < ks.length; i++) {
      if ((U.revealed[ks[i]] || 0) < wordCount(ks[i])) { revealNext(ks[i]); return; }
    }
    U.revealed = {};
  }
  function revealAll(on) {
    U.revealed = {};
    if (on) visible().forEach(p => ayahsOn(p).forEach(k => { U.revealed[k] = 999; }));
  }
  const surahState = n => S.surahStates[n] || 0;
  const SURAH_STATES = ["Not yet", "Revising", "Memorised"];
  const today = () => { const d = new Date(); return d.getFullYear() * 10000 + (d.getMonth() + 1) * 100 + d.getDate(); };
  /** Surahs being revised (not yet today), then memorised ones not revised for a week, oldest first. */
  function dueToday() {
    const now = Date.now(), week = 7 * 86400000;
    const ns = Object.keys(S.surahStates).map(Number).sort((a, b) => a - b);
    const revising = ns.filter(n => S.surahStates[n] === 1 && !(S.revisedOn[n] && new Date(S.revisedOn[n]).toDateString() === new Date().toDateString()));
    const stale = ns.filter(n => S.surahStates[n] === 2 && now - (S.revisedOn[n] || 0) >= week).sort((a, b) => (S.revisedOn[a] || 0) - (S.revisedOn[b] || 0));
    return revising.concat(stale);
  }
  const KHATMAH = [7, 10, 15, 20, 30, 60];
  const pagesPerDay = () => Math.ceil(TOTAL / (S.khatmahDays || 30));
  function nextPortion() {
    const first = S.khatmahDone * pagesPerDay() + 1;
    return first > TOTAL ? null : [first, Math.min(first + pagesPerDay() - 1, TOTAL)];
  }
  function khatmahDay() {
    if (!S.khatmahStart) return 1;
    const a = new Date(S.khatmahStart), b = new Date();
    a.setHours(0, 0, 0, 0); b.setHours(0, 0, 0, 0);
    return Math.round((b - a) / 86400000) + 1;
  }
  /** What hiding the words draws on page p (scale s, page w×h): paper over the lines, a faint bar where each hidden
   *  word was, then the page's ink again where words are shown (the verse numbers, those revealed) and faintly for the
   *  hints. Returns the html and the columns shown, so the name of Allah stays red only there. */
  function hiddenLayers(p, s, w, h, mask) {
    const W = wordsOn(p);
    if (!W) return { html: "", shown: null };
    const px = v => (v * s).toFixed(1);
    const lines = Object.keys(W.lines).map(Number);
    let left = Infinity, right = -Infinity;
    W.g.forEach(g => { left = Math.min(left, g.x); right = Math.max(right, g.x + g.w); });
    left -= 8; right += 8;
    const band = {};
    lines.forEach(l => {
      const r = W.lines[l], up = W.lines[l - 1], dn = W.lines[l + 1];
      band[l] = [up ? (up[1] + r[0]) / 2 : r[0] - 22, dn ? (r[1] + dn[0]) / 2 : r[1] + 10];
    });
    let html = "";
    // One sheet per line, each a pixel taller so no seam shows between them.
    lines.forEach(l => { html += `<i class="mm" style="left:${px(left)}px;top:${px(band[l][0])}px;width:${px(right - left)}px;height:${((band[l][1] - band[l][0]) * s + 1).toFixed(1)}px"></i>`; });
    const shown = [], hints = [];
    W.g.forEach(g => {
      const b = band[g.line], col = [g.x - 1, b[0], g.w + 2, b[1] - b[0]];
      if (g.marker || g.pos <= (U.revealed[g.k] || 0)) shown.push(col);
      else if (S.memoHint && g.pos === 1) hints.push(col);
      else {
        const r = W.lines[g.line], bh = Math.max((r[1] - r[0]) * 0.16, 6), mid = (r[0] + r[1]) / 2;
        html += `<i class="mbar" style="left:${px(g.x + 2)}px;top:${px(mid - bh / 2)}px;width:${px(Math.max(g.w - 4, 1))}px;height:${px(bh)}px"></i>`;
      }
    });
    const cut = (c, cls) => `<i class="${cls}" style="left:${px(c[0])}px;top:${px(c[1])}px;width:${px(c[2])}px;height:${px(c[3])}px">`
      + `<b style="left:${px(-c[0])}px;top:${px(-c[1])}px;width:${w}px;height:${h}px;${mask}"></b></i>`;
    html += shown.map(c => cut(c, "mshow")).join("") + hints.map(c => cut(c, "mshow mhint")).join("");
    return { html, shown };
  }

  // ───────────── Translation and tafsir (the same sources as the other apps, fetched per surah) ─────────────
  const TL = { data: {}, loading: {}, failed: {} };
  function stripHtml(h) {
    h = String(h || "").replace(/<sup[^>]*>[\s\S]*?<\/sup>/g, "");
    h = h.replace(/<(p|div|br|h\d|li)[^>]*>/gi, "\n").replace(/<[^>]+>/g, "");
    const ta = document.createElement("textarea"); ta.innerHTML = h;
    return ta.value.replace(/\n{3,}/g, "\n\n").trim();
  }
  async function getJson(url) {
    const r = await fetch(url, { headers: { Accept: "application/json" } });
    if (!r.ok) throw new Error("http " + r.status);
    return r.json();
  }
  async function fetchSurah(ed, sura) {
    const src = ed.src, out = [];
    if (src[0] === "aq") {
      const j = await getJson(`https://api.alquran.cloud/v1/surah/${sura}/${ed.id}`);
      j.data.ayahs.forEach(a => { out[a.numberInSurah - 1] = a.text; });
    } else if (src[0] === "qtr") {
      const j = await getJson(`https://api.quran.com/api/v4/quran/translations/${src[1]}?chapter_number=${sura}&fields=verse_key`);
      j.translations.forEach((x, i) => { const k = x.verse_key ? parse(x.verse_key).a - 1 : i; out[k] = stripHtml(x.text); });
    } else if (src[0] === "qtf") {
      for (let page = 1; page;) {
        const j = await getJson(`https://api.quran.com/api/v4/tafsirs/${src[1]}/by_chapter/${sura}?per_page=50&page=${page}`);
        j.tafsirs.forEach(x => { out[parse(x.verse_key).a - 1] = stripHtml(x.text); });
        page = j.pagination && j.pagination.next_page;
      }
    } else {
      const j = await getJson(`https://quranenc.com/api/v1/translation/sura/${src[1]}/${sura}`);
      j.result.forEach(x => { out[+x.aya - 1] = stripHtml(x.translation); });
    }
    return out;
  }
  function textOf(edId, k) {
    const x = parse(k), tag = edId + "/" + x.s;
    if (TL.data[tag]) return TL.data[tag][x.a - 1] || "";
    if (!TL.loading[tag] && !TL.failed[tag]) {
      TL.loading[tag] = true;
      fetchSurah(edition(edId), x.s)
        .then(list => { TL.data[tag] = list; })
        .catch(() => { TL.failed[tag] = true; setTimeout(() => { delete TL.failed[tag]; }, 15000); })
        .then(() => { delete TL.loading[tag]; render(); });
    }
    return TL.failed[tag] ? false : null;   // null: loading, false: failed
  }

  // ───────────── Recitation (everyayah.com, verse by verse, as the apps) ─────────────
  const audio = new Audio();
  const A = { current: null, playing: false, loading: false, error: false, basmala: false, end: null, start: null, verseLeft: 1, rangeLeft: 1 };
  const reciterName = () => { const r = D.reciters.filter(x => x[0] === S.reciter)[0] || D.reciters[0]; return lang === "ar" ? r[2] : r[1]; };
  function lastOfSurah(s) { return key(s, SURAHS[s - 1].ayahs); }
  function recite(from) {
    A.start = from;
    A.end = S.scope === "ayah" ? from : S.scope === "surah" ? lastOfSurah(parse(from).s) : null;
    A.rangeLeft = S.rangeRepeat || Infinity;
    A.verseLeft = S.verseRepeat || Infinity;
    loadAyah(from, true);
  }
  function loadAyah(k, withBasmala) {
    const x = parse(k);
    A.current = k;
    A.basmala = withBasmala && x.a === 1 && x.s !== 1 && x.s !== 9;
    const f = A.basmala ? [1, 1] : [x.s, x.a];
    A.loading = true; A.error = false;
    audio.src = `https://everyayah.com/data/${S.reciter}/${String(f[0]).padStart(3, "0")}${String(f[1]).padStart(3, "0")}.mp3`;
    const p = audio.play();
    if (p && p.catch) p.catch(() => {});
    A.playing = true;
    moved();
  }
  function stopRecitation() {
    audio.pause(); audio.removeAttribute("src");
    try { audio.load(); } catch (e) { /* nothing loaded */ }
    Object.assign(A, { current: null, playing: false, loading: false, basmala: false });
    S.lastListening = false; save();
    render();
  }
  function togglePause() {
    if (!A.current) { reciteFromPage(); return; }
    if (audio.paused) { const p = audio.play(); if (p && p.catch) p.catch(() => {}); A.playing = true; }
    else { audio.pause(); A.playing = false; }
    render();
  }
  function skip(forward) {
    if (!A.current) return;
    const k = forward ? nextKey(A.current) : prevKey(A.current);
    if (k) { A.verseLeft = S.verseRepeat || Infinity; loadAyah(k, true); }
  }
  audio.addEventListener("ended", () => {
    if (!A.current) return;
    if (A.basmala) { loadAyah(A.current, false); return; }
    if (A.verseLeft > 1) { A.verseLeft--; audio.currentTime = 0; const p = audio.play(); if (p && p.catch) p.catch(() => {}); return; }
    const next = nextKey(A.current);
    if (A.current === A.end || !next) {
      if (--A.rangeLeft > 0) { A.verseLeft = S.verseRepeat || Infinity; loadAyah(A.start, true); return; }
      stopRecitation(); return;
    }
    A.verseLeft = S.verseRepeat || Infinity;
    loadAyah(next, true);
  });
  audio.addEventListener("playing", () => { A.loading = false; A.playing = true; renderDock(); });
  audio.addEventListener("waiting", () => { A.loading = true; renderDock(); });
  audio.addEventListener("error", () => {
    if (!A.current || !audio.getAttribute("src")) return;
    audio.removeAttribute("src");
    Object.assign(A, { current: null, playing: false, loading: false, error: true });
    render();
  });
  function reciteFromPage() {
    const s = U.selected && visible().indexOf(PAGE_OF[U.selected]) >= 0 ? U.selected : firstAyah(rightPage());
    recite(s);
  }
  /** Keeps the recited verse on screen, and remembers it for "Continue Listening". */
  function moved() {
    if (A.current) {
      S.lastAyah = A.current; S.lastListening = true; save();
      if (U.mode === "text") { if (parse(A.current).s !== U.textSura) U.textSura = parse(A.current).s; }
      else if (visible().indexOf(PAGE_OF[A.current]) < 0) go(PAGE_OF[A.current]);
    }
    render();
    if (U.mode === "text" && A.current) {
      const el = document.querySelector(`[data-k="v-${A.current}"]`);
      if (el && document.activeElement && document.activeElement.closest && document.activeElement.closest("#textlist")) focusEl(el);
    }
  }

  // ───────────── Verses ─────────────
  function startAyahMode() {
    if (A.current && visible().indexOf(PAGE_OF[A.current]) >= 0) U.selected = A.current;
    else if (!U.selected || visible().indexOf(PAGE_OF[U.selected]) < 0) U.selected = firstAyah(rightPage());
    U.ayahMode = true;
  }
  function moveSelection(forward) {
    const k = U.selected && (forward ? nextKey(U.selected) : prevKey(U.selected));
    if (!k) return;
    U.selected = k;
    if (visible().indexOf(PAGE_OF[k]) < 0) go(PAGE_OF[k]);
  }
  function showText(kind) {
    if (!U.selected) U.selected = firstAyah(rightPage());
    U.panelText = kind; U.panel = true; U.ayahMode = true;
  }
  function toggleTextMode() {
    if (U.mode === "mushaf") { U.textSura = parse(U.selected || A.current || firstAyah(rightPage())).s; U.mode = "text"; }
    else U.mode = "mushaf";
  }

  // ───────────── Screens ─────────────
  const app = document.getElementById("app");
  const exitApp = () => { stopRecitation(); window.close(); };

  function render(focusKey) {
    document.documentElement.lang = lang;
    document.documentElement.dir = lang === "ar" ? "rtl" : "ltr";
    document.body.className = "lang-" + lang;
    const keep = focusKey || (document.activeElement && document.activeElement.dataset ? document.activeElement.dataset.k : null);
    const scrolls = {};
    Array.prototype.forEach.call(app.querySelectorAll(".scroll[id]"), el => { scrolls[el.id] = el.scrollTop; });
    let html;
    if (U.dedication) html = dedication();
    else {
      const side = !U.full && U.sidebar;
      html = `<div id="ui" class="${U.full ? "full" : ""}">
        ${side ? `<aside id="side">${sidebar()}</aside>` : ""}
        <section id="col">
          ${U.full ? "" : `<header id="top">${topBar()}</header>`}
          <div id="body">${U.mode === "mushaf" ? reader() : textMode()}${U.panel ? `<aside id="panel">${versePanel()}</aside>` : ""}</div>
          ${U.full ? "" : `<footer id="dock">${dock()}</footer>`}
        </section></div>`;
    }
    const top = U.modals[U.modals.length - 1];
    if (top) html += `<div class="veil">${modal(top)}</div>`;
    if (U.exitAsk) html += `<div class="veil">${exitPopup()}</div>`;
    app.innerHTML = html;
    Object.keys(scrolls).forEach(id => { const el = document.getElementById(id); if (el) el.scrollTop = scrolls[id]; });
    if (!U.dedication && U.mode === "mushaf") layoutPages();
    // The side menu shows the current surah or juz (as the Apple TV app scrolls to it), unless the remote is in it.
    const list = document.getElementById("sidelist"), cur = list && list.querySelector(".on");
    if (cur && !(document.activeElement && list.contains(document.activeElement) && keep && keep.indexOf("tab-") !== 0)) {
      const want = cur.offsetTop - (list.clientHeight - cur.offsetHeight) / 2;
      if (Math.abs(list.scrollTop - want) > list.clientHeight / 2 - cur.offsetHeight) list.scrollTop = want;
    }
    shrinkToFit(".title-line, .np-title");
    let el = keep && scope().querySelector(`[data-k="${keep}"]`);
    if (!el || el.disabled) el = defaultFocus().split("|").map(q => scope().querySelector(q)).filter(x => x && !x.disabled)[0];
    if (!el || el.disabled) el = scope().querySelector(".f:not([disabled])");
    if (el) focusEl(el, true);
  }
  function renderDock() {
    const d = document.getElementById("dock");
    if (!d) return;
    const k = document.activeElement && document.activeElement.dataset && document.activeElement.dataset.k;
    d.innerHTML = dock();
    shrinkToFit(".np-title");
    const el = k && d.querySelector(`[data-k="${k}"]`);
    if (el) focusEl(el, true);
  }
  /** Where the remote can go: the popup on top, else the opening page, else the reader. */
  function scope() {
    const v = app.querySelectorAll(".veil");
    return v.length ? v[v.length - 1] : app;
  }
  function defaultFocus() {
    if (U.exitAsk) return '[data-k="stay"]';
    const top = U.modals[U.modals.length - 1];
    if (top) return ".f.on|.row-btn|.f";
    if (U.dedication) return '[data-k="begin"]';
    return U.mode === "mushaf" ? "#reader" : ".verse";
  }
  function shrinkToFit(sel) {
    Array.prototype.forEach.call(app.querySelectorAll(sel), el => {
      const base = parseFloat(getComputedStyle(el).fontSize);
      let size = base;
      while (el.scrollWidth > el.clientWidth + 1 && size > base * 0.7) { size -= 1; el.style.fontSize = size + "px"; }
    });
  }
  const btn = (k, act, inner, cls, extra) => `<button class="f ${cls || ""}" data-k="${k}" data-act="${act}" ${extra || ""}>${inner}</button>`;
  const iconBtn = (k, act, name, label, on, disabled) =>
    btn(k, act, icon(name), "icon-btn" + (on ? " on" : ""), `aria-label="${esc(label)}" title="${esc(label)}"${disabled ? " disabled" : ""}`);

  // The opening page: this app is a sadaqa jariyah (DedicationView.swift).
  function dedication() {
    const first = S.page === 1 && !S.lastAyah;
    const ded = { en: "On behalf of Mohamad Koussa and Dima Ghannoum<br>and their families", fr: "Au nom de Mohamad Koussa et Dima Ghannoum<br>et de leurs familles", ar: "عن محمد كوسا وديما غنوم<br>وعائلاتهم" }[lang];
    const dua = { en: "O Allah, place it in the scale of their good deeds.", fr: "Ô Allah, place-la dans la balance de leurs bonnes actions." }[lang];
    const hadith = { en: "“When a person dies, their deeds end except for three: an ongoing charity…” — Muslim", fr: "« Quand l'homme meurt, ses œuvres cessent sauf trois : une aumône continue… » — Muslim" }[lang];
    const resumeAyah = S.lastAyah && PAGE_OF[S.lastAyah] === S.page ? S.lastAyah : null;
    const resume = [surahName(parse(firstAyah(S.page)).s), t("Page %d", S.page)].concat(resumeAyah ? [t("Ayah %d", parse(resumeAyah).a)] : []).join(" · ");
    const orn = '<div class="orn"><i></i><b></b><i></i></div>';
    return `<div id="ded"><div class="stars"></div><div class="ded-card">
      <div class="bism amiri">بِسْمِ ٱللَّهِ ٱلرَّحْمَٰنِ ٱلرَّحِيمِ</div>${orn}
      <div class="sj amiri">صدقة جارية</div>${lang !== "ar" ? `<div class="sj-latin">${lang === "fr" ? "SADAQA JARIYA" : "SADAQA JARIYAH"}</div>` : ""}
      <div class="ded ${lang === "ar" ? "amiri" : "serif"}">${ded}</div>${orn}
      <div class="dua amiri">اللَّهُمَّ اجْعَلْهُ فِي مِيزَانِ حَسَنَاتِهِمْ</div>${dua ? `<div class="dua-t serif">${dua}</div>` : ""}
      <div class="hadith amiri">إِذَا مَاتَ الإِنْسَانُ انْقَطَعَ عَمَلُهُ إِلَّا مِنْ ثَلَاثٍ: صَدَقَةٍ جَارِيَةٍ… — رواه مسلم</div>${hadith ? `<div class="hadith-t serif">${hadith}</div>` : ""}
      <div class="langs">${LANGS.map(l => btn("lang-" + l[0], "lang:" + l[0], l[1], "chip" + (l[0] === lang ? " on" : ""))).join("")}</div>
      <div class="starts">${btn("begin", "begin", t(first ? "Begin Reading" : "Continue Reading"), "gold-btn")}
        ${!first && S.lastAyah && S.lastListening ? btn("listen", "continue-listening", icon("play-fill") + `<span>${t("Continue Listening")}</span>`, "pill") : ""}
        ${!first ? btn("start", "start-over", t("Start from the Beginning"), "pill plain") : ""}</div>
      ${!first ? `<div class="resume">${esc(resume)}</div>` : ""}
    </div></div>`;
  }

  // The title bar: "2. Al-Baqarah · Page 2 / Juz' 1 · Hizb 1" and the tablet's buttons.
  function topBar() {
    const r = rightPage(), s = parse(firstAyah(r)).s, h = hizbOf(r);
    return `${iconBtn("t-side", "sidebar", "sidebar-simple", t("Side menu"), U.sidebar)}
      <div class="titles"><div class="title-line">${num(s)}. ${esc(surahName(s))} · ${t("Page %d", r)}</div>
        <div class="sub">${t("Juz %d", juzOf(r))}${h ? " · " + t("Hizb %d", h) : ""}</div></div>
      <div class="pager" dir="ltr">${iconBtn("t-next", "turn:1", "caret-left", t("Next page"), false, !canForward())}
        <div class="pageno num">${num(r)}</div>${iconBtn("t-prev", "turn:-1", "caret-right", t("Previous page"), false, !canBack())}</div>
      ${iconBtn("t-text", "textmode", U.mode === "mushaf" ? "book-open-text" : "book-open", U.mode === "mushaf" ? t("Translation & Tafsir") : t("Mushaf"), U.mode === "text")}
      ${iconBtn("t-subj", "subjects", "palette", t("Subjects"), S.subjects)}
      ${iconBtn("t-mark", "bookmark", isBookmarked() ? "bookmark-simple-fill" : "bookmark-simple", t("Bookmark"), isBookmarked())}
      ${iconBtn("t-memo", "memorise", S.memoHide ? "eye-slash" : "brain", t("Memorise"), S.memoHide)}
      ${iconBtn("t-dual", "dual", "book-open", t("Two pages"), S.dual)}
      ${iconBtn("t-full", "full", "arrows-out", t("Full screen"))}
      ${iconBtn("t-set", "settings", "gear-six", t("Settings"))}
      ${iconBtn("t-help", "help", "question", t("Help"))}`;
  }

  // The side menu: surahs, juz, bookmarks.
  function sidebar() {
    const r = rightPage(), cs = parse(firstAyah(r)).s, tabs = [["surahs", "list-bullets", "Surahs"], ["juz", "squares-four", "Juz"], ["bookmarks", "bookmark-simple", "Bookmarks"]];
    let list = "";
    if (U.sideTab === "surahs") {
      list = SURAHS.map(s => btn("s-" + s.n, "page:" + s.page, `<span class="badge num">${num(s.n)}</span>
        <span class="grow"><b>${esc(s.en)}</b><small>${t(MEDINAN.indexOf(s.n) >= 0 ? "Madani" : "Makki")} · ${t("%d verses", s.ayahs)} · ${t("Page %d", s.page)}</small></span>
        <span class="ar-name amiri">${esc(s.ar)}</span>`, "item" + (s.n === cs ? " on" : ""))).join("");
    } else if (U.sideTab === "juz") {
      list = D.juz.map((p, i) => btn("j-" + (i + 1), "page:" + p, `<span class="badge num">${num(i + 1)}</span>
        <span class="grow"><b>${t("Juz %d", i + 1)}</b><small>${t("Page %d", p)} · ${esc(surahName(parse(firstAyah(p)).s))}</small></span>`, "item" + (juzOf(r) === i + 1 ? " on" : ""))).join("");
    } else {
      list = S.bookmarks.length ? S.bookmarks.map(p => btn("b-" + p, "page:" + p, `<span class="badge mark">${icon("bookmark-simple-fill")}</span>
        <span class="grow"><b>${t("Page %d", p)} · ${esc(surahName(parse(firstAyah(p)).s))}</b></span>`, "item" + (visible().indexOf(p) >= 0 ? " on" : ""))).join("")
        : `<p class="empty">${t("No bookmarks yet. Add one with the bookmark button in the top bar.")}</p>`;
    }
    return `<div class="side-tabs">${tabs.map(x => btn("tab-" + x[0], "sidetab:" + x[0], icon(x[1]), "side-tab" + (U.sideTab === x[0] ? " on" : ""), `aria-label="${t(x[2])}"`)).join("")}</div>
      <div class="side-title">${t(tabs.filter(x => x[0] === U.sideTab)[0][2])}</div>
      <div class="scroll" id="sidelist">${list}</div>`;
  }

  // The pages, laid out in layoutPages() once the space is known.
  function reader() {
    const hint = U.full && !U.ayahMode ? t("Back: leave full screen") : U.ayahMode ? t("◀ ▶ move between verses · OK: options · Back: done")
      : S.memoHide ? t("OK: reveal the next word · ◀ ▶ turn the pages · ▲ top bar · ▼ player")
      : t("◀ ▶ turn the pages · OK: choose a verse · ▲ top bar · ▼ player");
    return `<div id="reader" class="f style-${S.style}${S.subjects ? " with-key" : ""}" data-k="reader" data-act="reader" tabindex="0">
      ${S.subjects ? `<div class="keybar">${subjectKey()}</div>` : ""}
      <div class="spread" dir="ltr"></div><div class="hint">${esc(hint)}</div></div>`;
  }
  function subjectKey() {
    const shown = [];
    visible().slice().sort((a, b) => a - b).forEach(p => ayahsOn(p).forEach(k => { const s = subjectOf(k); if (s && shown.indexOf(s) < 0) shown.push(s); }));
    return shown.map(s => `<span class="key-item"><i style="background:${SUBJECT_COLORS[s.i % 6]}"></i><span>${esc(subjectTitle(s))}</span></span>`).join("");
  }
  function layoutPages() {
    const rd = document.getElementById("reader"), spread = rd && rd.querySelector(".spread");
    if (!spread) return;
    const pages = (leftPage() ? [leftPage()] : []).concat([rightPage()]);   // book order: the later page on the left
    const coloured = S.style === "coloured", fr = coloured ? 34 : 0, gap = coloured ? 10 : 2;
    const avW = spread.clientWidth - 56, avH = spread.clientHeight;
    let h = avH - fr, w = h * ASPECT;
    const perW = (avW - gap * (pages.length - 1)) / pages.length - fr;
    if (w > perW) { w = perW; h = w / ASPECT; }
    spread.innerHTML = pages.map(p => pageHtml(p, Math.floor(w), Math.floor(h), p === rightPage())).join(`<span style="width:${gap}px"></span>`);
  }
  function pageHtml(p, w, h, outerRight) {
    const s = w / PW, url = pageUrl(p), mask = `-webkit-mask-image:url(${url});mask-image:url(${url})`;
    const rect = (r, dx, dy) => `left:${(r[0] * s - dx).toFixed(1)}px;top:${(r[1] * s - dy).toFixed(1)}px;width:${(r[2] * s + 2 * dx).toFixed(1)}px;height:${(r[3] * s + 2 * dy).toFixed(1)}px`;
    let hl = "";
    (D.boxes[p] || []).forEach(b => {
      const k = key(b.s, b.a);
      let cls = null, style = "";
      if (U.ayahMode && U.selected === k) cls = "chosen";
      else if (A.current === k) cls = "recited";
      else if (S.subjects) { const sj = subjectOf(k); if (sj) { cls = "subject"; style = `background:${SUBJECT_COLORS[sj.i % 6]};`; } }
      if (cls) b.r.forEach(r => { hl += `<i class="hl ${cls}" style="${style}${rect(r, 3, 2)}"></i>`; });
    });
    const hidden = S.memoHide ? hiddenLayers(p, s, w, h, mask) : { html: "", shown: null };
    // With the words hidden, only the names of Allah still showing are red.
    const showing = r => !hidden.shown || hidden.shown.some(c => r[0] + r[2] / 2 >= c[0] && r[0] + r[2] / 2 <= c[0] + c[2] && r[1] + r[3] / 2 >= c[1] && r[1] + r[3] / 2 <= c[1] + c[3]);
    let allah = "";
    if (S.style === "coloured" && !S.allahBlack) {
      (D.allah[p] || []).filter(showing).forEach(r => {
        const x = r[0] * s - 1, y = r[1] * s - 2;
        allah += `<i class="allah" style="${rect(r, 1, 2)}"><b style="left:${(-x).toFixed(1)}px;top:${(-y).toFixed(1)}px;width:${w}px;height:${h}px;${mask}"></b></i>`;
      });
    }
    // Dimming the verses but the one recited.
    let dim = "";
    if (S.memoDim && A.current) (D.boxes[p] || []).forEach(b => { if (key(b.s, b.a) !== A.current) b.r.forEach(r => { dim += `<i class="mdim" style="${rect(r, 2, 1)}"></i>`; }); });
    const marked = S.bookmarks.indexOf(p) >= 0;
    return `<div class="pg" data-page="${p}"><div class="paper" style="width:${w}px;height:${h}px">${hl}<div class="ink" style="${mask}"></div>${hidden.html}${allah}${dim}</div>
      ${marked || S.style === "coloured" ? `<span class="ribbon ${marked ? "marked" : ""} ${outerRight ? "r" : "l"}"></span>` : ""}</div>`;
  }

  // Translation & Tafsir: the surah's verses as a list (TextModeView.swift).
  function textMode() {
    const s = SURAHS[U.textSura - 1];
    let rows = "";
    for (let a = 1; a <= s.ayahs; a++) {
      const k = key(s.n, a);
      const tr = S.display !== "arabic" ? textOf(S.translation, k) : "";
      const tf = S.textTafsir ? textOf(S.tafsir, k) : "";
      rows += `<button class="f verse${A.current === k ? " recited" : ""}" data-k="v-${k}" data-act="recite:${k}">
        <span class="vnum num">${num(a)}</span>
        ${S.display !== "translation" ? `<p class="quran" dir="rtl">${esc(D.text[k] || "")}</p>` : ""}
        ${S.display !== "arabic" ? textBlock(tr, edition(S.translation)) : ""}
        ${S.textTafsir ? `<div class="tafsir-label">${t("Tafsir")} · ${esc(edition(S.tafsir).title)}</div>${textBlock(tf, edition(S.tafsir))}` : ""}</button>`;
    }
    return `<div id="textmode"><div class="text-head">
        <div class="pager">${iconBtn("x-prev", "sura:-1", lang === "ar" ? "caret-right" : "caret-left", t("Previous surah"), false, s.n === 1)}
        <div class="text-title"><b>${num(s.n)}. ${esc(surahName(s.n))}</b><small>${t(MEDINAN.indexOf(s.n) >= 0 ? "Madani" : "Makki")} · ${t("%d verses", s.ayahs)}</small></div>
        ${iconBtn("x-next", "sura:1", lang === "ar" ? "caret-left" : "caret-right", t("Next surah"), false, s.n === 114)}</div>
        <div class="chips">${[["arabic", "Arabic"], ["translation", "Translation"], ["both", "Both"]].map(x => btn("d-" + x[0], "display:" + x[0], t(x[1]), "chip" + (S.display === x[0] ? " on" : ""))).join("")}
        ${btn("d-tafsir", "texttafsir", t("Tafsir"), "chip" + (S.textTafsir ? " on" : ""))}</div></div>
      <div class="scroll" id="textlist">${rows}</div></div>`;
  }
  function textBlock(txt, ed) {
    if (txt === null) return `<p class="muted">${t("Loading the text…")}</p>`;
    if (txt === false) return `<p class="muted">${t("Couldn't load the text. Check the connection.")}</p>`;
    return `<p class="${ed.rtl ? "rtl amiri" : ""}" dir="${ed.rtl ? "rtl" : "ltr"}">${esc(txt).replace(/\n+/g, "<br>")}</p>`;
  }

  // The verse panel beside the pages: the selected verse with its translation or tafsir.
  function versePanel() {
    const k = U.selected || firstAyah(rightPage()), ed = edition(U.panelText === "tafsir" ? S.tafsir : S.translation), txt = textOf(ed.id, k);
    let body;
    if (txt === null || txt === false) body = textBlock(txt, ed);
    else body = txt.split(/\n+/).filter(x => x.trim()).map((para, i) => `<button class="f para" data-k="para-${i}" data-act="none"><p class="${ed.rtl ? "rtl amiri" : ""}" dir="${ed.rtl ? "rtl" : "ltr"}">${esc(para)}</p></button>`).join("");
    return `<div class="panel-head"><b class="title-line">${esc(ayahTitle(k))}</b>${iconBtn("p-close", "closepanel", "x", t("Close"))}</div>
      <div class="chips">${btn("p-tr", "paneltext:translation", t("Translation"), "chip wide" + (U.panelText === "translation" ? " on" : ""))}${btn("p-tf", "paneltext:tafsir", t("Tafsir"), "chip wide" + (U.panelText === "tafsir" ? " on" : ""))}</div>
      <div class="scroll" id="panellist"><p class="quran" dir="rtl">${esc(D.text[k] || "")}</p><div class="ed-title">${esc(ed.title)}</div>${body}</div>`;
  }

  // The player: previous verse, play, next verse, what is recited, the recitation options.
  function dock() {
    const now = A.current ? `<span class="wave${A.playing ? " on" : ""}">${icon("waveform")}</span><span class="np"><b class="np-title">${esc(ayahTitle(A.current))}</b><small>${esc(reciterName())}</small></span>`
      : `<span class="np muted">${A.error ? `<span class="err">${t("Couldn't play the recitation. Check the connection.")}</span>` : t(S.memoHide ? "OK on the pages: reveal the next word · ▶‖ to recite" : "OK on the pages: choose a verse · ▶‖ to recite")}</span>`;
    return `<div class="transport" dir="ltr">${iconBtn("d-prev", "skip:-1", "skip-back-fill", t("Previous verse"), false, !A.current)}
      ${btn("d-play", "play", icon(A.current && A.playing ? "pause-fill" : "play-fill"), "play-btn", `aria-label="${t("Play")}"`)}
      ${iconBtn("d-next", "skip:1", "skip-forward-fill", t("Next verse"), false, !A.current)}</div>
      ${now}<span class="spacer"></span>${A.current && A.loading ? '<span class="spin"></span>' : ""}
      ${btn("d-rec", "recitation", icon("sliders-horizontal") + `<span>${t("Recitation")}</span>`, "pill")}`;
  }

  // Popups: the verse's options, settings, recitation, a list to choose from, the remote's guide.
  function modal(m) {
    if (m.type === "help") return help();
    let rows = "";
    if (m.type === "actions") {
      const k = U.selected, marked = S.bookmarks.indexOf(PAGE_OF[k]) >= 0;
      rows = [["a-recite", "recite:" + k, t("Recite from this verse")], ["a-tr", "showtext:translation", t("Translation")], ["a-tf", "showtext:tafsir", t("Tafsir")],
        ["a-mark", "markpage:" + PAGE_OF[k], t(marked ? "Remove bookmark" : "Bookmark this page")], ["a-cancel", "pop", t("Cancel")]]
        .map(x => btn(x[0], x[1], x[2], "row-btn" + (x[0] === "a-cancel" ? " cancel" : ""))).join("");
      return `<div class="sheet small"><h2>${esc(ayahTitle(k))}</h2><div class="rows">${rows}</div></div>`;
    }
    const row = (k, act, label, value) => btn(k, act, `<span class="grow">${label}</span><span class="val">${value}</span>${icon("caret-" + (lang === "ar" ? "left" : "right"))}`, "row-btn");
    const toggle = (k, act, label, on) => btn(k, act, `<span class="grow">${label}</span><span class="val">${t(on ? "On" : "Off")}</span><span class="switch${on ? " on" : ""}"><i></i></span>`, "row-btn");
    if (m.type === "settings") {
      rows = row("s-lang", "pick:lang", t("Language"), LANGS.filter(l => l[0] === lang)[0][1])
        + row("s-style", "pick:style", t("Page style"), t({ coloured: "Coloured", classic: "Classic", night: "Night" }[S.style]))
        + toggle("s-dual", "dual", t("Two pages side by side"), S.dual)
        + toggle("s-subj", "subjects", t("Colour each subject"), S.subjects)
        + toggle("s-allah", "memo:allah", t("The name of Allah in black"), S.allahBlack)
        + '<div class="gap"></div>'
        + row("s-tr", "pick:translation", t("Translation"), esc(edition(S.translation).title))
        + row("s-tf", "pick:tafsir", t("Tafsir"), esc(edition(S.tafsir).title))
        + '<div class="gap"></div>'
        + btn("s-help", "help", t("How to use the remote"), "row-btn") + btn("s-open", "opening", t("Opening page"), "row-btn");
      return `<div class="sheet"><h2>${t("Settings")}</h2><div class="rows scroll" id="setlist">${rows}</div><p class="foot">${t("Version %s", D.version)}</p></div>`;
    }
    if (m.type === "memorise") {
      const sect = title => `<div class="sect">${title}</div>`;
      rows = toggle("m-hide", "memo:hide", t("Hide the words"), S.memoHide)
        + (S.memoHide ? toggle("m-hint", "memo:hint", t("First word as a hint"), S.memoHint)
          + btn("m-all", "memo:showall", t("Show the whole page"), "row-btn") + btn("m-none", "memo:hideall", t("Hide them all again"), "row-btn") : "")
        + toggle("m-dim", "memo:dim", t("Dim the other verses while reciting"), S.memoDim)
        + toggle("m-allah", "memo:allah", t("The name of Allah in black"), S.allahBlack)
        + sect(t("Khatmah plan"));
      const portion = S.khatmahDays ? nextPortion() : null;
      if (portion) {
        rows += `<div class="info">${t("Day %d of %d", khatmahDay(), S.khatmahDays)} · ${t("%d pages a day", pagesPerDay())}</div>`
          + btn("m-read", "page:" + portion[0], t("Read pages %d to %d", portion[0], portion[1]), "row-btn")
          + btn("m-done", "memo:done", t("Today's portion is read"), "row-btn")
          + btn("m-stop", "memo:stop", t("Stop the plan"), "row-btn");
      } else {
        if (S.khatmahDays) rows += `<div class="info">${t("Khatmah complete, may Allah accept it.")}</div>`;
        rows += KHATMAH.map(d => btn("m-k" + d, "memo:khatmah:" + d, t("Finish the Quran in %d days", d), "row-btn")).join("");
      }
      const due = dueToday();
      if (due.length) {
        rows += sect(t("To revise today")) + due.map(n => btn("m-due" + n, "memo:revised:" + n,
          `<span class="grow">${num(n)}. ${esc(surahName(n))}</span><span class="val">${t("Mark as revised")}</span>`, "row-btn")).join("");
      }
      rows += sect(t("Surahs memorised")) + SURAHS.map(x => btn("m-s" + x.n, "memo:cycle:" + x.n,
        `<span class="dot st${surahState(x.n)}"></span><span class="grow">${num(x.n)}. ${esc(surahName(x.n))}</span><span class="val">${t(SURAH_STATES[surahState(x.n)])}</span>`, "row-btn")).join("");
      return `<div class="sheet"><h2>${t("Memorisation")}</h2><div class="rows scroll" id="memolist">${rows}</div><p class="foot">${t("OK on a surah changes its state")}</p></div>`;
    }
    if (m.type === "recitation") {
      rows = row("r-reciter", "pick:reciter", t("Reciter"), esc(reciterName()))
        + row("r-scope", "pick:scope", t("Play"), t({ ayah: "This ayah", surah: "To end of surah", quran: "Continue through Quran" }[S.scope]))
        + row("r-vrep", "pick:verseRepeat", t("Repeat each ayah"), repeatLabel(S.verseRepeat))
        + row("r-rrep", "pick:rangeRepeat", t("Repeat selection"), repeatLabel(S.rangeRepeat))
        + '<div class="gap"></div>'
        + (A.current ? btn("r-stop", "stop-close", t("Stop recitation"), "row-btn") : btn("r-start", "recite-page", t("Recite from this page"), "row-btn"));
      return `<div class="sheet"><h2>${t("Recitation")}</h2><div class="rows">${rows}</div></div>`;
    }
    // A list to choose from.
    const items = pickItems(m.what);
    rows = items.list.map((x, i) => btn("o-" + i, "choose:" + i, `<span class="grow">${esc(x[1])}</span>${x[0] === items.value ? icon("check") : ""}`, "row-btn" + (x[0] === items.value ? " on" : ""))).join("");
    return `<div class="sheet"><h2>${esc(items.title)}</h2><div class="rows scroll" id="picklist">${rows}</div></div>`;
  }
  function pickItems(what) {
    switch (what) {
      case "lang": return { title: t("Language"), value: lang, list: LANGS };
      case "style": return { title: t("Page style"), value: S.style, list: [["coloured", t("Coloured")], ["classic", t("Classic")], ["night", t("Night")]] };
      case "translation": return { title: t("Translation"), value: S.translation, list: EDITIONS.filter(e => e.kind === "translation").map(e => [e.id, e.title]) };
      case "tafsir": return { title: t("Tafsir"), value: S.tafsir, list: EDITIONS.filter(e => e.kind === "tafsir").map(e => [e.id, e.title]) };
      case "reciter": return { title: t("Reciter"), value: S.reciter, list: D.reciters.map(r => [r[0], lang === "ar" ? r[2] : r[1]]) };
      case "scope": return { title: t("Play"), value: S.scope, list: [["ayah", t("This ayah")], ["surah", t("To end of surah")], ["quran", t("Continue through Quran")]] };
      default: return { title: t(what === "verseRepeat" ? "Repeat each ayah" : "Repeat selection"), value: S[what], list: REPEATS.map(n => [n, repeatLabel(n)]) };
    }
  }
  function choose(what, value) {
    if (what === "lang") setLanguage(value);
    else if (what === "reciter") { S.reciter = value; if (A.current) loadAyah(A.current, false); }
    else S[what] = value;
    save();
  }
  function setLanguage(l) {
    if (l === lang) return;
    lang = l; store.set("lang", l);
    S.translation = DEFAULT_TEXTS[l][0]; S.tafsir = DEFAULT_TEXTS[l][1]; save();
  }

  // How to use the LG remote: once after the opening page, and from the title bar and the settings.
  function help() {
    const items = [["caret-left", "Turn the pages", "On the pages, press left and right. Left goes forward, as in a printed mushaf. The Magic Remote's wheel turns them too."],
      ["check", "Choose a verse", "Press OK on the pages to select a verse, then left and right to move from verse to verse. OK again for its options: recite from it, translation, tafsir, bookmark. Back stops selecting."],
      ["play-fill", "Listen", "▶‖ (Play/Pause) recites from the page, or from the selected verse, and pauses. The verse being recited is highlighted and the pages turn with it. ■ stops."],
      ["sidebar-simple", "The top bar and the side menu", "Press up for the top bar: pages, translation and tafsir, subjects, bookmark, two pages, full screen, settings and this help. From its first button, press left into the side menu: surahs, juz and bookmarks."],
      ["sliders-horizontal", "The player", "Press down from the pages for the player: previous and next verse, play, and the recitation options (reciter, range and repeats)."],
      ["x", "Back", "Back closes a panel or a menu, and leaves full screen. On the pages, it leaves the app the TV's way."]];
    return `<div id="help"><h1>${t("Using the LG remote")}</h1><div class="help-grid">${items.map(x => `<div class="help-item"><span class="help-ic">${icon(x[0])}</span>
      <div><b>${t(x[1])}</b><p>${t(x[2])}</p></div></div>`).join("")}</div>${btn("gotit", "pop", t("Got it"), "gold-btn")}</div>`;
  }
  function exitPopup() {
    return `<div class="sheet small"><h2>${t("Leave Mushaf?")}</h2><div class="rows">${btn("leave", "leave", t("Leave"), "row-btn")}${btn("stay", "stay", t("Stay"), "row-btn")}</div></div>`;
  }

  // ───────────── Focus and the remote ─────────────
  function focusEl(el, instant) {
    try { el.focus({ preventScroll: true }); } catch (e) { el.focus(); }
    const box = el.closest && el.closest(".scroll");
    if (!box || box === el) return;
    // Rectangles are on screen (2/3 in the Full HD package), scrollTop in layout pixels.
    const sc = Math.min(1, (window.innerWidth || 1920) / 1920);
    const r = el.getBoundingClientRect(), b = box.getBoundingClientRect(), m = 24 * sc;
    let delta = 0;
    if (r.top < b.top + m) delta = (r.top - b.top - m) / sc;
    else if (r.bottom > b.bottom - m) delta = Math.min(r.bottom - b.bottom + m, r.top - b.top - m) / sc;
    if (delta) box.scrollTop += delta;
  }
  function focusables() {
    return Array.prototype.filter.call(scope().querySelectorAll(".f"), el => !el.disabled && el.offsetParent !== null);
  }
  /** Moves to the nearest element in that direction (centres, not edges: the focused item is scaled up). */
  function move(dir) {
    const a = document.activeElement, list = focusables();
    if (!a || list.indexOf(a) < 0) { if (list[0]) focusEl(list[0]); return; }
    const c = a.getBoundingClientRect();
    let best = null, bestScore = Infinity;
    list.forEach(el => {
      if (el === a) return;
      const r = el.getBoundingClientRect();
      const ry = (r.top + r.bottom) / 2, cy = (c.top + c.bottom) / 2, rx = (r.left + r.right) / 2, cx = (c.left + c.right) / 2;
      let primary, ortho;
      if (dir === "down") { primary = r.top - c.bottom; ortho = gap(r.left, r.right, c.left, c.right); if (ry < cy + 4) return; }
      else if (dir === "up") { primary = c.top - r.bottom; ortho = gap(r.left, r.right, c.left, c.right); if (ry > cy - 4) return; }
      else if (dir === "right") { primary = r.left - c.right; ortho = gap(r.top, r.bottom, c.top, c.bottom); if (rx < cx + 4) return; }
      else { primary = c.left - r.right; ortho = gap(r.top, r.bottom, c.top, c.bottom); if (rx > cx - 4) return; }
      // Ties (a wide element like the pages faces a whole row): the one nearest its centre.
      const centre = dir === "up" || dir === "down" ? Math.abs(rx - cx) : Math.abs(ry - cy);
      // Something in line (same row, same column) beats anything off to the side, however close.
      const score = Math.max(primary, 0) + ortho * 3 + (ortho > 0 ? 1000 : 0) + centre * 0.05;
      if (score < bestScore) { bestScore = score; best = el; }
    });
    if (best) focusEl(best);
  }
  const gap = (a1, a2, b1, b2) => a2 < b1 ? b1 - a2 : b2 < a1 ? a1 - b2 : 0;

  function back() {
    if (U.exitAsk) { U.exitAsk = false; render(); return; }
    if (U.modals.length) { const m = U.modals.pop(); render(m.from); return; }
    if (!U.dedication) {
      const a = document.activeElement, onReader = a && a.id === "reader";
      if (U.mode === "mushaf" && !onReader) { render("reader"); return; }
      if (U.ayahMode) { U.ayahMode = false; render(); return; }
      if (U.panel) { U.panel = false; render("reader"); return; }
      if (U.full) { U.full = false; render("reader"); return; }
      if (U.mode === "text") { U.mode = "mushaf"; render("reader"); return; }
    }
    // The TV's own behaviour (webOSTV.js): its exit popup on webOS 6 and later, the Home launcher before.
    // Elsewhere (a browser, for testing) the app's own popup.
    if (window.PalmSystem && window.webOS && webOS.platformBack) { stopRecitation(); webOS.platformBack(); return; }
    U.exitAsk = true; render();
  }
  function open(m) { m.from = document.activeElement && document.activeElement.dataset ? document.activeElement.dataset.k : null; U.modals.push(m); render(); }

  const KEY = { LEFT: 37, UP: 38, RIGHT: 39, DOWN: 40, OK: 13, BACK: 461, ESC: 27, BACKSPACE: 8, PLAY: 415, PAUSE: 19, PLAYPAUSE: 10252, STOP: 413, FF: 417, RW: 412, CH_UP: 33, CH_DOWN: 34 };
  document.addEventListener("keydown", e => {
    const a = document.activeElement, k = e.keyCode;
    if (k === KEY.BACK || k === KEY.ESC || k === KEY.BACKSPACE) { e.preventDefault(); back(); return; }
    const free = !U.dedication && !U.modals.length && !U.exitAsk;
    if (k === KEY.PLAY || k === KEY.PAUSE || k === KEY.PLAYPAUSE) {
      e.preventDefault();
      if (k === KEY.PLAY && A.current && !A.playing) togglePause();
      else if (k === KEY.PAUSE && A.current && A.playing) togglePause();
      else if (k === KEY.PLAYPAUSE || !A.current) { if (!U.dedication) togglePause(); }
      return;
    }
    if (k === KEY.STOP) { e.preventDefault(); if (A.current) stopRecitation(); return; }
    if (k === KEY.FF || k === KEY.RW) { e.preventDefault(); skip(k === KEY.FF); render(); return; }
    if ((k === KEY.CH_UP || k === KEY.CH_DOWN) && free && U.mode === "mushaf") { e.preventDefault(); turn(k === KEY.CH_UP); render(); return; }
    const dirs = { 37: "left", 38: "up", 39: "right", 40: "down" };
    if (dirs[k]) {
      e.preventDefault();
      // The pages: left and right turn them (left goes forward, as in a printed mushaf) or move between verses.
      if (free && a && a.id === "reader" && (k === KEY.LEFT || k === KEY.RIGHT)) {
        if (U.ayahMode) moveSelection(k === KEY.LEFT); else turn(k === KEY.LEFT);
        render("reader");
        return;
      }
      move(dirs[k]);
      return;
    }
    if (k === KEY.OK && a && a.classList.contains("f")) {
      e.preventDefault();
      if (!a.disabled && a.dataset.act) act(a.dataset.act);
    }
  });
  // The Magic Remote: the pointer focuses, a click presses, the wheel turns the pages or scrolls a list.
  app.addEventListener("mouseover", e => {
    const el = e.target.closest && e.target.closest(".f");
    if (el && el !== document.activeElement && !el.disabled && scope().contains(el)) { try { el.focus({ preventScroll: true }); } catch (x) { el.focus(); } }
  });
  app.addEventListener("click", e => {
    const el = e.target.closest && e.target.closest(".f");
    if (!el || el.disabled || !scope().contains(el)) return;
    if (el.id === "reader") { readerClicked(e); return; }
    if (el.dataset.act) act(el.dataset.act);
  });
  let wheelAt = 0;
  app.addEventListener("wheel", e => {
    e.preventDefault();
    const now = Date.now();
    const box = e.target.closest && e.target.closest(".scroll");
    if (box) { box.scrollTop += e.deltaY > 0 ? 160 : -160; return; }
    if (now - wheelAt < 350) return;
    wheelAt = now;
    if (!U.modals.length && !U.dedication && U.mode === "mushaf" && e.target.closest && e.target.closest("#reader")) { turn(e.deltaY > 0); render(); }
  }, { passive: false });
  /** A click with the pointer on a verse selects it; OK on the remote starts the verse mode or opens the options. */
  function readerClicked(e) {
    const pg = e && e.target.closest && e.target.closest(".paper");
    if (pg) {
      const p = +pg.parentNode.dataset.page, r = pg.getBoundingClientRect(), s = PW / r.width;
      const x = (e.clientX - r.left) * s, y = (e.clientY - r.top) * s;
      const hit = (D.boxes[p] || []).filter(b => b.r.some(q => x >= q[0] - 6 && x <= q[0] + q[2] + 6 && y >= q[1] - 10 && y <= q[1] + q[3] + 10))[0];
      if (hit) {
        const k = key(hit.s, hit.a);
        if (S.memoHide && !U.ayahMode) { revealNext(k); render("reader"); return; }
        if (U.ayahMode && U.selected === k) { open({ type: "actions" }); return; }
        U.selected = k; U.ayahMode = true; render("reader"); return;
      }
    }
    act("reader");
  }

  // ───────────── Actions ─────────────
  function act(a) {
    const i = a.indexOf(":"), name = i < 0 ? a : a.slice(0, i), arg = i < 0 ? "" : a.slice(i + 1);
    switch (name) {
      case "none": return;
      case "reader":
        if (U.ayahMode) open({ type: "actions" });
        else if (S.memoHide) { revealNextInView(); render("reader"); }
        else { startAyahMode(); render("reader"); }
        return;
      case "memorise": open({ type: "memorise" }); return;
      case "memo": {
        const sub = arg.split(":"), n = +sub[1];
        switch (sub[0]) {
          case "hide": S.memoHide = !S.memoHide; U.revealed = {}; U.ayahMode = false; break;
          case "hint": S.memoHint = !S.memoHint; break;
          case "dim": S.memoDim = !S.memoDim; break;
          case "allah": S.allahBlack = !S.allahBlack; break;
          case "showall": revealAll(true); U.modals = []; render("reader"); return;
          case "hideall": revealAll(false); U.modals = []; render("reader"); return;
          case "khatmah": S.khatmahDays = n; S.khatmahStart = Date.now(); S.khatmahDone = 0; break;
          case "done": S.khatmahDone++; break;
          case "stop": S.khatmahDays = null; S.khatmahStart = null; S.khatmahDone = 0; break;
          case "revised": S.revisedOn[n] = Date.now(); break;
          case "cycle": { const st = (surahState(n) + 1) % 3; if (st) S.surahStates[n] = st; else delete S.surahStates[n]; break; }
        }
        save(); break;
      }
      case "lang": setLanguage(arg); break;
      case "begin": U.dedication = false; if (!S.helpSeen) { S.helpSeen = true; save(); U.modals.push({ type: "help", from: "reader" }); } break;
      case "continue-listening": U.dedication = false; if (S.lastAyah) { go(PAGE_OF[S.lastAyah]); recite(S.lastAyah); return; } break;
      case "start-over": go(1); U.dedication = false; break;
      case "sidebar": U.sidebar = !U.sidebar; break;
      case "sidetab": U.sideTab = arg; render("tab-" + arg); return;
      case "page": go(+arg); U.ayahMode = false; U.modals = []; U.revealed = {}; if (U.mode !== "mushaf") U.mode = "mushaf"; render("reader"); return;
      case "turn": turn(+arg > 0); break;
      case "textmode": toggleTextMode(); render(U.mode === "text" ? "t-text" : "reader"); return;
      case "subjects": S.subjects = !S.subjects; save(); break;
      case "bookmark": toggleBookmark(); break;
      case "markpage": toggleBookmark(+arg); U.modals.pop(); render("reader"); return;
      case "dual": S.dual = !S.dual; save(); preload(); break;
      case "full": U.mode = "mushaf"; U.full = true; render("reader"); return;
      case "settings": open({ type: "settings" }); return;
      case "help": open({ type: "help" }); return;
      case "recitation": open({ type: "recitation" }); return;
      case "opening": U.modals = []; U.dedication = true; break;
      case "pick": open({ type: "picker", what: arg }); return;
      case "choose": {
        const m = U.modals[U.modals.length - 1], items = pickItems(m.what);
        choose(m.what, items.list[+arg][0]);
        U.modals.pop(); render(m.from); return;
      }
      case "pop": { const m = U.modals.pop(); render(m && m.from); return; }
      case "play": togglePause(); return;
      case "skip": skip(+arg > 0); return;
      case "recite": U.modals = []; U.ayahMode = U.mode === "mushaf" && U.ayahMode; recite(arg); return;
      case "recite-page": U.modals = []; reciteFromPage(); return;
      case "stop-close": U.modals = []; stopRecitation(); return;
      case "showtext": U.modals = []; showText(arg); render("reader"); return;
      case "paneltext": U.panelText = arg; break;
      case "closepanel": U.panel = false; render("reader"); return;
      case "sura": U.textSura = Math.min(114, Math.max(1, U.textSura + +arg)); render(); { const l = document.getElementById("textlist"); if (l) l.scrollTop = 0; } return;
      case "display": S.display = arg; save(); break;
      case "texttafsir": S.textTafsir = !S.textTafsir; save(); break;
      case "leave": exitApp(); return;
      case "stay": U.exitAsk = false; break;
    }
    render();
  }

  // ───────────── Start ─────────────
  // The hizb quarters (alquran.cloud, as the Apple TV app), kept for next time.
  function loadMeta() {
    if (META) return;
    getJson("https://api.alquran.cloud/v1/meta").then(j => {
      META = { quarters: j.data.hizbQuarters.references.map(r => key(r.surah, r.ayah)) };
      store.set("meta", META);
      if (!U.dedication) render();
    }).catch(() => {});
  }
  // Screenshots (shots.js): the same screens as the Apple TV app's review shots.
  if (CI) {
    U.dedication = CI === "dedication";
    Object.assign(S, { page: 3, style: "coloured", dual: true, subjects: false, bookmarks: [3], lastAyah: "2:25", lastListening: true, helpSeen: true });
    const p = +(params.get("page") || 0);
    switch (CI) {
      case "subjects": S.subjects = true; S.page = 50; break;
      case "ayah": U.ayahMode = true; U.selected = "2:6"; break;
      case "actions": U.ayahMode = true; U.selected = "2:6"; U.modals.push({ type: "actions" }); break;
      case "listen": Object.assign(A, { current: "2:25", playing: true }); S.page = 5; break;
      case "night": S.style = "night"; S.page = 22; break;
      case "classic": S.style = "classic"; S.page = 106; break;
      case "full": U.full = true; S.page = 582; break;
      case "single": S.dual = false; U.sidebar = true; U.sideTab = "juz"; S.page = 1; break;
      case "text": U.mode = "text"; U.textSura = 36; S.display = "arabic"; break;
      case "settings": U.modals.push({ type: "settings" }); break;
      case "recitation": U.modals.push({ type: "recitation" }); break;
      case "reciters": U.modals.push({ type: "recitation" }, { type: "picker", what: "reciter" }); break;
      case "help": U.modals.push({ type: "help" }); break;
      case "bookmarks": U.sideTab = "bookmarks"; S.bookmarks = [3, 50, 106, 293, 582]; break;
      case "exit": U.exitAsk = true; break;
      // Memorisation (page 50: Al Imran's first verses, three names of Allah).
      case "memo-red": S.page = 50; break;
      case "memo-black": S.page = 50; S.allahBlack = true; break;
      case "memo-hidden": S.page = 50; S.memoHide = true; break;
      case "memo-revealed": S.page = 50; S.memoHide = true; U.revealed = { "3:1": 9, "3:2": 9, "3:3": 4 }; break;
      case "memo-hint": S.page = 50; S.memoHide = true; S.memoHint = true; U.revealed = { "3:1": 9, "3:2": 2 }; break;
      case "memo-dim": S.page = 50; S.memoDim = true; Object.assign(A, { current: "3:5", playing: true }); break;
      case "memorise":
        S.page = 50; Object.assign(S, { surahStates: { 1: 2, 112: 2, 113: 2, 114: 2, 67: 1, 36: 1 }, revisedOn: { 112: Date.now() - 9 * 86400000 },
          khatmahDays: 30, khatmahStart: Date.now() - 3 * 86400000, khatmahDone: 2 });
        U.modals.push({ type: "memorise" }); break;
    }
    if (p) S.page = p;
  } else loadMeta();
  if (!CI) document.addEventListener("visibilitychange", () => { if (document.hidden && A.current && A.playing) { audio.pause(); A.playing = false; render(); } });
  window.addEventListener("resize", () => render());
  preload();
  render();
  if (document.fonts && document.fonts.ready) document.fonts.ready.then(() => render());
})();
