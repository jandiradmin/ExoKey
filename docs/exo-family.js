/* "More Exo apps" block for every page of exokey.top: clickable cards (icon, name, platforms, description).
   Include with <script src="/exo-family.js" defer></script>. Renders into <div id="exo-family"></div> if the page has one,
   otherwise right before <footer> (or at the end of <body>). Follows the page language (<html lang>, also when it changes),
   leaves out the app of the current page. Keep the texts in UK/EN/RU. */
(function () {
  var path = location.pathname;
  var current = /^\/exocalc/.test(path) ? "calc" : /^\/exotools/.test(path) ? "tools" : /^\/generator/.test(path) ? "gen" :
    /^\/feedback/.test(path) ? "" : "key";
  var mono = current === "key"; // exokey.top itself is black and white

  var ICON = {
    key: '<svg viewBox="0 0 56 56" aria-hidden="true"><rect x="1" y="1" width="54" height="54" rx="14" fill="#000" stroke="#3a3a3a" stroke-width="1.5"/><g transform="translate(7 7) scale(.35)"><path d="M86 10 H38 A28 28 0 0 0 10 38 V82 A28 28 0 0 0 38 110 H82 A28 28 0 0 0 110 82 V34" fill="none" stroke="#fff" stroke-width="12" stroke-linecap="round"/><circle cx="101" cy="19" r="8" fill="#3DD68C"/><path d="M40 49 H78 M69 40 L78 49 L69 58 M80 71 H42 M51 62 L42 71 L51 80" fill="none" stroke="#3DD68C" stroke-width="8" stroke-linecap="round" stroke-linejoin="round"/></g></svg>',
    calc: '<svg viewBox="0 0 56 56" aria-hidden="true"><rect x="2" y="2" width="52" height="52" rx="14" fill="#57d18b"/><rect x="12" y="11" width="32" height="10" rx="3" fill="#0e1013" opacity=".85"/><g fill="#0e1013" opacity=".85"><rect x="12" y="26" width="8" height="7" rx="2"/><rect x="24" y="26" width="8" height="7" rx="2"/><rect x="36" y="26" width="8" height="7" rx="2"/><rect x="12" y="37" width="8" height="7" rx="2"/><rect x="24" y="37" width="8" height="7" rx="2"/><rect x="36" y="37" width="8" height="7" rx="2"/></g></svg>',
    cmd: '<svg viewBox="0 0 56 56" aria-hidden="true"><rect x="2" y="2" width="52" height="52" rx="14" fill="#337af2"/><rect x="10" y="12" width="17" height="32" rx="3" fill="#fff" opacity=".92"/><rect x="29" y="12" width="17" height="32" rx="3" fill="#fff" opacity=".55"/><g fill="#337af2"><rect x="13" y="17" width="11" height="2.5" rx="1"/><rect x="13" y="23" width="9" height="2.5" rx="1"/><rect x="13" y="29" width="11" height="2.5" rx="1"/></g></svg>',
    tools: '<img src="/media/exotools/icon.svg" alt="" width="48" height="48">',
    gen: '<svg viewBox="0 0 56 56" aria-hidden="true"><rect x="1" y="1" width="54" height="54" rx="14" fill="#161A22" stroke="#2E3440" stroke-width="1.5"/><g transform="translate(7 7) scale(.35)"><path d="M86 10 H38 A28 28 0 0 0 10 38 V82 A28 28 0 0 0 38 110 H82 A28 28 0 0 0 110 82 V34" fill="none" stroke="#F2F4F8" stroke-width="12" stroke-linecap="round"/><circle cx="101" cy="19" r="8" fill="#FF5CA8"/><g transform="translate(60 60) scale(1.68) translate(-60 -60)"><path d="M60 38 C62 52 68 58 82 60 C68 62 62 68 60 82 C58 68 52 62 38 60 C52 58 58 52 60 38 Z" fill="#FF5CA8"/></g></g></svg>'
  };
  // id, name, url, platforms, description, call to action — per language
  var T = {
    uk: { eyebrow: "Родина Exo", h2: "Ще програми Exo, теж безкоштовні", apps: [
      ["key", "ExoKey", "/", "macOS · iPhone (бета) · Windows (скоро)", "Перемикач розкладки: ghbdsn → привіт. Помилки, підказки ШІ й переклад, усе локально.", "Детальніше й завантажити"],
      ["calc", "ExoCalc", "/exocalc/", "macOS · Windows · iPhone", "Калькулятор-блокнот: пишете рядками, результат одразу праворуч. Валюти, одиниці, час і дати.", "Детальніше й завантажити"],
      ["cmd", "ExoCommander", "https://exocommander.top", "macOS", "Двопанельний файловий менеджер для Mac: F-клавіші, SFTP, архіви, черга копіювання, термінал.", "Завантажити"],
      ["tools", "ExoIPtools", "/exotools/", "macOS · Windows · Android", "Ping, traceroute, MTR, DNS, whois, сканер портів і тест швидкості в одному вікні.", "Детальніше й завантажити"],
      ["gen", "ExoGenerator", "/generator/", "Онлайн · Windows · macOS", "Ніки для ігор і Wi‑Fi, назви компаній, читабельні паролі й перевірка пароля.", "Відкрити онлайн"]] },
    en: { eyebrow: "The Exo family", h2: "More Exo apps, also free", apps: [
      ["key", "ExoKey", "/", "macOS · iPhone (beta) · Windows (soon)", "Keyboard layout switcher: руддщ → hello. Typos, AI suggestions and translation, all on your device.", "Details & download"],
      ["calc", "ExoCalc", "/exocalc/", "macOS · Windows · iPhone", "A notepad calculator: type line by line, see results on the right. Currencies, units, time and dates.", "Details & download"],
      ["cmd", "ExoCommander", "https://exocommander.top", "macOS", "A dual-pane file manager for Mac: F-keys, SFTP, archives, copy queue, terminal.", "Download"],
      ["tools", "ExoIPtools", "/exotools/", "macOS · Windows · Android", "Ping, traceroute, MTR, DNS, whois, port scan and speed test in one window.", "Details & download"],
      ["gen", "ExoGenerator", "/generator/", "Web · Windows · macOS", "Gamer tags and Wi‑Fi names, company names, readable passwords and a strength check.", "Open online"]] },
    ru: { eyebrow: "Семейство Exo", h2: "Ещё программы Exo, тоже бесплатные", apps: [
      ["key", "ExoKey", "/", "macOS · iPhone (бета) · Windows (скоро)", "Переключатель раскладки: ghbdtn → привет. Опечатки, подсказки ИИ и перевод, всё локально.", "Подробнее и скачать"],
      ["calc", "ExoCalc", "/exocalc/", "macOS · Windows · iPhone", "Калькулятор-блокнот: пишете строками, результат сразу справа. Валюты, единицы, время и даты.", "Подробнее и скачать"],
      ["cmd", "ExoCommander", "https://exocommander.top", "macOS", "Двухпанельный файловый менеджер для Mac: F-клавиши, SFTP, архивы, очередь копирования, терминал.", "Скачать"],
      ["tools", "ExoIPtools", "/exotools/", "macOS · Windows · Android", "Ping, traceroute, MTR, DNS, whois, сканер портов и тест скорости в одном окне.", "Подробнее и скачать"],
      ["gen", "ExoGenerator", "/generator/", "Онлайн · Windows · macOS", "Ники для игр и Wi‑Fi, названия компаний, читаемые пароли и проверка пароля.", "Открыть онлайн"]] }
  };

  var css = ".exofam{padding:56px 0 40px;font-family:'IBM Plex Sans','Helvetica Neue',Arial,sans-serif}" +
    ".exofam .exofam-in{max-width:1160px;margin:0 auto;padding:0 max(20px,env(safe-area-inset-right,0px)) 0 max(20px,env(safe-area-inset-left,0px))}" +
    ".exofam .exofam-eb{font:600 12px/1 'IBM Plex Sans',Arial,sans-serif;letter-spacing:.16em;text-transform:uppercase;opacity:.6}" +
    ".exofam h2{font:700 clamp(24px,3.2vw,36px)/1.15 Unbounded,'Helvetica Neue',Arial,sans-serif;margin:12px 0 24px;text-wrap:balance}" +
    ".exofam-grid{display:grid;grid-template-columns:repeat(4,minmax(0,1fr));gap:14px}" +
    "@media (max-width:1000px){.exofam-grid{grid-template-columns:repeat(2,minmax(0,1fr))}}@media (max-width:560px){.exofam-grid{grid-template-columns:minmax(0,1fr)}}" +
    ".exofam-card{display:flex;flex-direction:column;gap:12px;padding:18px;border:1px solid rgba(128,128,128,.35);border-radius:16px;color:inherit;text-decoration:none;min-width:0;transition:border-color .15s,transform .15s}" +
    ".exofam-card:hover{border-color:currentColor;transform:translateY(-2px)}.exofam-card:focus-visible{outline:2px solid currentColor;outline-offset:3px}" +
    ".exofam-head{display:grid;grid-template-columns:48px minmax(0,1fr);gap:12px;align-items:center}.exofam-head svg,.exofam-head img{width:48px;height:48px;display:block}" +
    ".exofam-card h3{font:700 17px/1.2 Unbounded,'Helvetica Neue',Arial,sans-serif;margin:0}.exofam-plat{font-size:13px;opacity:.6;margin-top:4px}" +
    ".exofam-card p{margin:0;font-size:15px;line-height:1.5;opacity:.75}" +
    ".exofam-go{margin-top:auto;font-weight:600;font-size:14px;display:inline-flex;gap:6px;align-items:center}.exofam-go::after{content:'→';transition:transform .15s}.exofam-card:hover .exofam-go::after{transform:translateX(3px)}" +
    ".exofam.mono .exofam-head svg,.exofam.mono .exofam-head img{filter:grayscale(1)}" +
    "@media (prefers-reduced-motion:reduce){.exofam-card,.exofam-go::after{transition:none}}";

  function esc(s) { return String(s).replace(/[&<>"]/g, function (c) { return { "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;" }[c]; }); }

  var box;
  function render() {
    var l = (document.documentElement.lang || "en").slice(0, 2);
    var L = T[l] || T.en;
    box.innerHTML = '<div class="exofam-in"><div class="exofam-eb">' + esc(L.eyebrow) + '</div><h2>' + esc(L.h2) + '</h2><div class="exofam-grid">' +
      L.apps.filter(function (a) { return a[0] !== current; }).map(function (a) {
        return '<a class="exofam-card" href="' + a[2] + '" data-promo="' + a[1] + '"><div class="exofam-head">' + ICON[a[0]] +
          '<div><h3>' + a[1] + '</h3><div class="exofam-plat">' + esc(a[3]) + '</div></div></div><p>' + esc(a[4]) +
          '</p><span class="exofam-go">' + esc(a[5]) + '</span></a>';
      }).join("") + '</div></div>';
  }

  function init() {
    var st = document.createElement("style"); st.textContent = css; document.head.appendChild(st);
    box = document.getElementById("exo-family");
    if (!box) {
      box = document.createElement("section");
      var f = document.querySelector("body > footer, footer");
      if (f) f.parentNode.insertBefore(box, f); else document.body.appendChild(box);
    }
    box.classList.add("exofam");
    if (mono) box.classList.add("mono");
    box.setAttribute("aria-label", "Exo");
    render();
    new MutationObserver(render).observe(document.documentElement, { attributes: true, attributeFilter: ["lang"] });
    box.addEventListener("click", function (e) {
      var a = e.target.closest("[data-promo]");
      if (a && typeof gtag === "function") gtag("event", "promo_click", { app: a.dataset.promo, site_lang: document.documentElement.lang, transport_type: "beacon" });
    });
  }
  if (document.readyState === "loading") document.addEventListener("DOMContentLoaded", init); else init();
})();
