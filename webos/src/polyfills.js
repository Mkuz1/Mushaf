// For the browsers of older LG TVs (webOS 4: Chromium 53), what tv.js uses beyond what esbuild rewrites.
if (!String.prototype.padStart) {
  String.prototype.padStart = function (n, c) { var s = String(this); c = c || " "; while (s.length < n) s = c + s; return s.slice(-Math.max(n, String(this).length)); };
}
if (!Element.prototype.closest) {
  Element.prototype.closest = function (sel) { var el = this; while (el && el.nodeType === 1) { if (el.matches ? el.matches(sel) : el.webkitMatchesSelector(sel)) return el; el = el.parentNode; } return null; };
}
if (!window.URLSearchParams) {
  window.URLSearchParams = function (q) {
    var o = {}; String(q || "").replace(/^\?/, "").split("&").forEach(function (p) { if (!p) return; var kv = p.split("="); o[decodeURIComponent(kv[0])] = decodeURIComponent(kv[1] || ""); });
    this.get = function (k) { return Object.prototype.hasOwnProperty.call(o, k) ? o[k] : null; };
  };
}
