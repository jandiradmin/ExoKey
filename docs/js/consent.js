// Statistics of the Exo project pages. Google Analytics counts from the start (the owner's decision, 28 Dec 2026): without cookies in the EEA,
// the United Kingdom and Switzerland (Google applies the region itself), with cookies elsewhere; a notice says so until "OK". "OK" is not a consent:
// it turns no cookies on in Europe. Who declined stays uncounted, "Cookies" at the bottom of the page changes the choice.
// Impact (partner links) still waits for "Accept". Our own Matomo counts visits without cookies.
// <script src="/js/consent.js" data-ga="G-…" data-impact="https://…js" data-matomo="2" defer></script>
// data-ga, data-impact and data-matomo are optional (with data-matomo alone there is no banner); data-noquery: the address is counted without what follows "?" and "#".
(function () {
  var me = document.currentScript.dataset, KEY = "exo-consent", YEAR = 365 * 864e5, root = document.documentElement;
  var NO_COOKIES = ["AT", "BE", "BG", "HR", "CY", "CZ", "DK", "EE", "FI", "FR", "DE", "GR", "HU", "IE", "IT", "LV", "LT", "LU", "MT", "NL", "PL", "PT", "RO", "SK", "SI", "ES", "SE", "IS", "LI", "NO", "GB", "CH"];
  // title, text, text about Impact, OK, don't count, count, accept, decline, details
  var T = {
    uk: ["Статистика відвідувань", "Відвідування рахують Google Analytics і наш Matomo. Google отримує вашу IP-адресу, а за межами Європи ще й ставить cookies. Вимкнути це можна за посиланням Cookies унизу сторінки.",
      "Відвідування рахують Google Analytics і наш Matomo. Google отримує вашу IP-адресу, а за межами Європи ще й ставить cookies. Партнерські переходи через Impact теж потребують cookies: Impact завантажиться, лише якщо ви приймете. «Відхилити» вимикає і Google Analytics, і Impact.",
      "Зрозуміло", "Не рахувати мене", "Рахувати", "Прийняти", "Відхилити", "Докладніше"],
    en: ["Visit statistics", "Visits are counted by Google Analytics and our own Matomo. Google receives your IP address and, outside Europe, sets cookies. You can turn this off with the Cookies link at the bottom of the page.",
      "Visits are counted by Google Analytics and our own Matomo. Google receives your IP address and, outside Europe, sets cookies. Partner links with Impact need cookies too: Impact is loaded only if you accept. “Decline” turns off both Google Analytics and Impact.",
      "OK", "Don’t count me", "Count my visits", "Accept", "Decline", "Details"],
    ru: ["Статистика посещений", "Посещения считают Google Analytics и наш Matomo. Google получает ваш IP-адрес, а за пределами Европы ещё и ставит cookies. Отключить это можно по ссылке Cookies внизу страницы.",
      "Посещения считают Google Analytics и наш Matomo. Google получает ваш IP-адрес, а за пределами Европы ещё и ставит cookies. Партнёрским переходам через Impact тоже нужны cookies: Impact загрузится, только если вы примете. «Отклонить» отключает и Google Analytics, и Impact.",
      "Понятно", "Не считать меня", "Считать", "Принять", "Отклонить", "Подробнее"]
  };
  function lang() { var l = root.lang.slice(0, 2); return T[l] ? l : "en"; }

  // {ok, note, at}: ok false = declined, kept for good; note = only "OK" on the notice, which doesn't cover Impact
  function read() {
    try { var v = JSON.parse(localStorage.getItem(KEY)); if (v && (v.ok === false || Date.now() - v.at < YEAR)) return v; } catch (e) {}
    return null;
  }
  function save(ok) {
    var v = { ok: ok, at: Date.now() };
    if (ok && !me.impact) { if (!state || !state.ok || state.note) v.note = true; }      // an earlier "Accept" stays one
    state = v;
    try { localStorage.setItem(KEY, JSON.stringify(v)); } catch (e) {}
  }

  function script(src) { var s = document.createElement("script"); s.async = true; s.src = src; document.head.appendChild(s); }

  // the pages report clicks with gtag(): for those who declined the call does nothing
  window.gtag = function () {};
  var state = read(), ga = false, impact = false, address = location.origin + location.pathname;
  function count() {
    if (ga || !me.ga) return;
    ga = true;
    window.dataLayer = window.dataLayer || [];
    window.gtag = function () { window.dataLayer.push(arguments); };
    var no = { ad_storage: "denied", ad_user_data: "denied", ad_personalization: "denied" };
    window.gtag("consent", "default", Object.assign({ analytics_storage: "denied", region: NO_COOKIES }, no));
    window.gtag("consent", "default", Object.assign({ analytics_storage: "granted" }, no));
    window.gtag("js", new Date());
    var set = { allow_google_signals: false, allow_ad_personalization_signals: false };
    if ("noquery" in me) set.page_location = address;
    window.gtag("config", me.ga, set);
    script("https://www.googletagmanager.com/gtag/js?id=" + me.ga);
  }
  function partner() {
    if (impact || !me.impact) return;
    impact = true;
    window.ire_o = "impactStat";
    window.impactStat = window.impactStat || function () { (window.impactStat.a = window.impactStat.a || []).push(arguments); };
    script(me.impact);
    window.impactStat("transformLinks");
    window.impactStat("trackImpression");
  }

  // cookies left after a refusal; only Impact's while its question is open
  function clean(names) {
    var host = location.hostname, up = host.split(".").slice(-2).join(".");
    document.cookie.split(";").forEach(function (c) {
      var n = c.split("=")[0].trim();
      if (!names.test(n)) return;
      ["", "; domain=" + host, "; domain=." + host, "; domain=." + up].forEach(function (d) { document.cookie = n + "=; Max-Age=0; path=/" + d; });
    });
  }

  if (me.matomo) {
    var u = "https://dredgers.com.ua/stats/", q = window._paq = window._paq || [];
    if ("noquery" in me) q.push(["setCustomUrl", address]);
    q.push(["disableCookies"], ["setDoNotTrack", true], ["trackPageView"], ["enableLinkTracking"], ["setTrackerUrl", u + "matomo.php"], ["setSiteId", me.matomo]);
    script(u + "matomo.js");
  }
  if (!me.ga && !me.impact) return;       // only Matomo: nothing to say

  var box = null, manage = false, ALL = /^(_ga|_gid|_gat|_pk_|IR_)/, PARTNER = /^IR_/;
  function texts() {
    if (!box) return;
    var t = T[lang()], l = lang();
    box.setAttribute("aria-label", t[0]);
    box.querySelector("b").textContent = t[0];
    box.querySelector("span").textContent = t[me.impact ? 2 : 1] + " ";
    var b = box.querySelectorAll("button"), a = box.querySelector("a");
    b[0].textContent = t[me.impact ? 7 : 4]; b[1].textContent = t[me.impact ? 6 : manage ? 5 : 3];
    a.textContent = t[8]; a.href = "https://exokey.top" + (l === "uk" ? "" : "/" + l) + "/privacy/#cookies";
  }
  function hide() { if (box) { box.remove(); box = null; } }
  function choose(ok) {
    var was = ga || impact;
    save(ok); hide();
    if (ok) { count(); partner(); } else { clean(ALL); if (was) location.reload(); }      // a loaded script can't be taken out of the page
  }
  function ask() {
    if (box) return;
    var css = document.createElement("style");
    css.textContent = ".exo-consent{position:fixed;z-index:40;left:max(12px,env(safe-area-inset-left,0px));bottom:calc(12px + env(safe-area-inset-bottom,0px));box-sizing:border-box;width:min(420px,calc(100vw - 24px));padding:16px;border-radius:14px;border:1px solid #3c4250;background:#14171c;color:#eef0f3;font:400 14px/1.5 \"IBM Plex Sans\",\"Helvetica Neue\",Arial,sans-serif;box-shadow:0 12px 40px rgba(0,0,0,.45);text-align:left}"
      + ".exo-consent b{display:block;font-size:15px;font-weight:600;margin-bottom:4px}.exo-consent p{margin:0;color:#c3c9d3}.exo-consent a{color:#eef0f3;text-decoration:underline}"
      + ".exo-consent div{display:grid;grid-template-columns:1fr 1fr;gap:8px;margin-top:12px}.exo-consent button{all:unset;box-sizing:border-box;cursor:pointer;text-align:center;padding:10px 12px;border-radius:10px;border:1px solid #6b7280;color:#eef0f3;font-weight:600}"
      + ".exo-consent button[hidden]{display:none}.exo-consent button[hidden]+button{grid-column:1/-1}.exo-consent button:hover{background:#2a2f38}.exo-consent button:focus-visible,.exo-consent a:focus-visible{outline:2px solid #ffb547;outline-offset:2px}@media print{.exo-consent{display:none}}";
    document.head.appendChild(css);
    box = document.createElement("section");
    box.className = "exo-consent";
    box.innerHTML = "<b></b><p><span></span><a></a></p><div><button type=\"button\"></button><button type=\"button\"></button></div>";
    var b = box.querySelectorAll("button");
    b[0].onclick = function () { choose(false); };
    b[1].onclick = function () { choose(true); };
    b[0].hidden = !me.impact && !manage;       // the notice has one button, "Cookies" opens both
    texts();
    document.body.appendChild(box);
  }

  // the choice can be changed later: a link in the footer
  var foot = document.querySelector("footer");
  if (foot) {
    var links = foot.querySelectorAll("a"), last = links[links.length - 1], a = document.createElement("a");
    a.href = "#cookies"; a.textContent = "Cookies";
    a.onclick = function (e) { e.preventDefault(); hide(); manage = true; ask(); box.querySelector("button").focus(); };
    if (last) last.after(" · ", a); else foot.append(a);
  }
  new MutationObserver(texts).observe(root, { attributes: true, attributeFilter: ["lang"] });

  if (!state && navigator.globalPrivacyControl) state = { ok: false };       // the browser has already said no
  if (state && !state.ok) { clean(ALL); return; }
  count();
  if (me.impact && !(state && !state.note)) { clean(PARTNER); ask(); }
  else if (state) partner();
  else ask();
})();
