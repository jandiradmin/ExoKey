// Cookie banner of the Exo project pages. Google Analytics and Impact are loaded only after "Accept"; until then nothing is
// asked from them. Our own Matomo counts visits without cookies and needs no consent.
// <script src="/js/consent.js" data-ga="G-…" data-impact="https://…js" data-matomo="2" defer></script>
// data-ga, data-impact and data-matomo are optional (with data-matomo alone there is no banner); data-noquery: the address is counted without what follows "?" and "#".
(function () {
  var me = document.currentScript.dataset, KEY = "exo-consent", YEAR = 365 * 864e5, root = document.documentElement;
  var T = {
    uk: ["Cookies для статистики", "Ми хочемо рахувати відвідування через Google Analytics. Він ставить cookies і отримує вашу IP-адресу. Без вашої згоди він не завантажується, сторінка працює й без нього.", "Прийняти", "Відхилити", "Докладніше"],
    en: ["Cookies for statistics", "We'd like to count visits with Google Analytics. It sets cookies and receives your IP address. It isn't loaded unless you agree, and the page works without it.", "Accept", "Decline", "Details"],
    ru: ["Cookies для статистики", "Мы хотим считать посещения через Google Analytics. Он ставит cookies и получает ваш IP-адрес. Без вашего согласия он не загружается, страница работает и без него.", "Принять", "Отклонить", "Подробнее"]
  };
  if (me.impact) {
    T.uk[1] = T.uk[1].replace("Google Analytics. Він ставить cookies і отримує", "Google Analytics та партнерські переходи через Impact. Вони ставлять cookies і отримують").replace("він не завантажується", "вони не завантажуються").replace("без нього", "без них");
    T.en[1] = T.en[1].replace("Google Analytics. It sets cookies and receives", "Google Analytics and partner links with Impact. They set cookies and receive").replace("It isn't", "They aren't").replace("without it.", "without them.");
    T.ru[1] = T.ru[1].replace("Google Analytics. Он ставит cookies и получает", "Google Analytics и партнёрские переходы через Impact. Они ставят cookies и получают").replace("он не загружается", "они не загружаются").replace("без него", "без них");
  }
  function lang() { var l = root.lang.slice(0, 2); return T[l] ? l : "en"; }

  function read() {
    try { var v = JSON.parse(localStorage.getItem(KEY)); if (v && Date.now() - v.at < YEAR) return v.ok; } catch (e) {}
    return null;
  }
  function save(ok) { try { localStorage.setItem(KEY, JSON.stringify({ ok: ok, at: Date.now() })); } catch (e) {} }

  function script(src) { var s = document.createElement("script"); s.async = true; s.src = src; document.head.appendChild(s); }

  // the pages report clicks with gtag(): before "Accept" the call does nothing and nothing is kept for later
  window.gtag = function () {};
  var on = false, address = location.origin + location.pathname;
  function start() {
    if (on) return;
    on = true;
    if (me.ga) {
      window.dataLayer = window.dataLayer || [];
      window.gtag = function () { window.dataLayer.push(arguments); };
      window.gtag("js", new Date());
      if ("noquery" in me) window.gtag("config", me.ga, { page_location: address }); else window.gtag("config", me.ga);
      script("https://www.googletagmanager.com/gtag/js?id=" + me.ga);
    }
    if (me.impact) {
      window.ire_o = "impactStat";
      window.impactStat = window.impactStat || function () { (window.impactStat.a = window.impactStat.a || []).push(arguments); };
      script(me.impact);
      window.impactStat("transformLinks");
      window.impactStat("trackImpression");
    }
  }

  // cookies left from the time before the banner, or after the consent was taken back
  function clean() {
    var host = location.hostname, up = host.split(".").slice(-2).join(".");
    document.cookie.split(";").forEach(function (c) {
      var n = c.split("=")[0].trim();
      if (!/^(_ga|_gid|_gat|_pk_|IR_)/.test(n)) return;
      ["", "; domain=" + host, "; domain=." + host, "; domain=." + up].forEach(function (d) { document.cookie = n + "=; Max-Age=0; path=/" + d; });
    });
  }

  if (me.matomo) {
    var u = "https://dredgers.com.ua/stats/", q = window._paq = window._paq || [];
    if ("noquery" in me) q.push(["setCustomUrl", address]);
    q.push(["disableCookies"], ["setDoNotTrack", true], ["trackPageView"], ["enableLinkTracking"], ["setTrackerUrl", u + "matomo.php"], ["setSiteId", me.matomo]);
    script(u + "matomo.js");
  }
  if (!me.ga && !me.impact) return;       // only Matomo: nothing to ask about

  var box = null;
  function texts() {
    if (!box) return;
    var t = T[lang()], l = lang();
    box.setAttribute("aria-label", t[0]);
    box.querySelector("b").textContent = t[0];
    box.querySelector("span").textContent = t[1] + " ";
    var b = box.querySelectorAll("button"), a = box.querySelector("a");
    b[0].textContent = t[3]; b[1].textContent = t[2];
    a.textContent = t[4]; a.href = "https://exokey.top" + (l === "uk" ? "" : "/" + l) + "/privacy/#cookies";
  }
  function hide() { if (box) { box.remove(); box = null; } }
  function choose(ok) {
    var was = on;
    save(ok); hide();
    if (ok) start(); else { clean(); if (was) location.reload(); }      // a loaded script can't be taken out of the page
  }
  function ask() {
    if (box) return;
    var css = document.createElement("style");
    css.textContent = ".exo-consent{position:fixed;z-index:40;left:max(12px,env(safe-area-inset-left,0px));bottom:calc(12px + env(safe-area-inset-bottom,0px));box-sizing:border-box;width:min(420px,calc(100vw - 24px));padding:16px;border-radius:14px;border:1px solid #3c4250;background:#14171c;color:#eef0f3;font:400 14px/1.5 \"IBM Plex Sans\",\"Helvetica Neue\",Arial,sans-serif;box-shadow:0 12px 40px rgba(0,0,0,.45);text-align:left}"
      + ".exo-consent b{display:block;font-size:15px;font-weight:600;margin-bottom:4px}.exo-consent p{margin:0;color:#c3c9d3}.exo-consent a{color:#eef0f3;text-decoration:underline}"
      + ".exo-consent div{display:grid;grid-template-columns:1fr 1fr;gap:8px;margin-top:12px}.exo-consent button{all:unset;box-sizing:border-box;cursor:pointer;text-align:center;padding:10px 12px;border-radius:10px;border:1px solid #6b7280;color:#eef0f3;font-weight:600}"
      + ".exo-consent button:hover{background:#2a2f38}.exo-consent button:focus-visible,.exo-consent a:focus-visible{outline:2px solid #ffb547;outline-offset:2px}@media print{.exo-consent{display:none}}";
    document.head.appendChild(css);
    box = document.createElement("section");
    box.className = "exo-consent";
    box.innerHTML = "<b></b><p><span></span><a></a></p><div><button type=\"button\"></button><button type=\"button\"></button></div>";
    var b = box.querySelectorAll("button");
    b[0].onclick = function () { choose(false); };
    b[1].onclick = function () { choose(true); };
    texts();
    document.body.appendChild(box);
  }

  // the choice can be changed later: a link in the footer
  var foot = document.querySelector("footer");
  if (foot) {
    var links = foot.querySelectorAll("a"), last = links[links.length - 1], a = document.createElement("a");
    a.href = "#cookies"; a.textContent = "Cookies";
    a.onclick = function (e) { e.preventDefault(); ask(); box.querySelector("button").focus(); };
    if (last) last.after(" · ", a); else foot.append(a);
  }
  new MutationObserver(texts).observe(root, { attributes: true, attributeFilter: ["lang"] });

  var ok = read();
  if (ok === null && navigator.globalPrivacyControl) ok = false;       // the browser has already said no
  if (ok) start(); else { clean(); if (ok === null) ask(); }
})();
