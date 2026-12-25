// Text typed in the wrong keyboard layout: the same keys in another layout. Runs in the browser only, sends nothing.
// Standard PC layouts: US, Ukrainian (enhanced), Russian.
var ExoLayouts = (function () {
  var EN = "`qwertyuiop[]asdfghjkl;'\\zxcvbnm,./" + "~QWERTYUIOP{}ASDFGHJKL:\"|ZXCVBNM<>?" + "@#$^&";
  var CYR = {
    uk: "'йцукенгшщзхїфівапролджєґячсмитьбю." + "₴ЙЦУКЕНГШЩЗХЇФІВАПРОЛДЖЄҐЯЧСМИТЬБЮ," + "\"№;:?",
    ru: "ёйцукенгшщзхъфывапролджэ\\ячсмитьбю." + "ЁЙЦУКЕНГШЩЗХЪФЫВАПРОЛДЖЭ/ЯЧСМИТЬБЮ," + "\"№;:?"
  };
  function table(from, to) {
    var a = Array.from(from), b = Array.from(to), m = {};
    a.forEach(function (c, i) { if (!(c in m)) m[c] = b[i]; });
    return m;
  }
  var maps = {};
  Object.keys(CYR).forEach(function (l) { maps["en-" + l] = table(EN, CYR[l]); maps[l + "-en"] = table(CYR[l], EN); });
  // the other apostrophes people get in Ukrainian text
  maps["uk-en"]["’"] = maps["uk-en"]["ʼ"] = "`";
  function convert(text, dir) {
    var m = maps[dir];
    return Array.from(text.normalize("NFC")).map(function (c) { return Object.prototype.hasOwnProperty.call(m, c) ? m[c] : c; }).join("");
  }
  // Mostly Cyrillic letters → it should have been English; otherwise English keys → the page's Cyrillic language
  function guess(text, cyr) {
    var c = (text.match(/[\u0400-\u04FF]/g) || []).length, l = (text.match(/[A-Za-z]/g) || []).length;
    if (c <= l) return "en-" + cyr;
    if (/[іїєґ]/i.test(text)) return "uk-en";
    if (/[ыэъё]/i.test(text)) return "ru-en";
    return cyr + "-en";
  }
  return { convert: convert, guess: guess };
})();
if (typeof module !== "undefined") module.exports = ExoLayouts;
